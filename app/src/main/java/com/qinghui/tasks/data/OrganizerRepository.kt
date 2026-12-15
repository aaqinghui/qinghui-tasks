// IO facade for organizer entities used by the UI and Agent: day plans, list templates and backup
// entries. UI/Agent mutations carry a TaskWorkspace generation so an account switch cancels them,
// and reads open a short-lived TaskDatabase on Dispatchers.IO.
// Harmony counterpart: harmony/entry/src/main/ets/data/OrganizerStore.ets.
package com.qinghui.tasks.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.time.LocalDate
import com.qinghui.tasks.sync.TaskProjectStore

internal data class OrganizerOverview(
    val dayPlan: OrganizerRow?,
    val metadataEdits: List<OrganizerRow>,
    val templates: List<OrganizerRow>,
)

internal class OrganizerRepository(context: Context) {
    private val appContext = context.applicationContext

    suspend fun overview(date: LocalDate): OrganizerOverview = read { store ->
        OrganizerOverview(
            store.row(OrganizerKey(OrganizerKind.DayPlan, date.toString())),
            listOf(OrganizerKind.Project, OrganizerKind.Tag, OrganizerKind.BoardColumns).flatMap(store::rows)
                .filter { it.dirty && !it.hidden },
            store.rows(OrganizerKind.ListTemplate).filterNot { it.hidden },
        )
    }

    suspend fun backupEntries(): List<BackupOrganizerEntry> = read { store ->
        // Hidden rows are local presentation choices and are not exported.
        listOf(OrganizerKind.Tag, OrganizerKind.DayPlan, OrganizerKind.ListTemplate, OrganizerKind.BoardColumns).flatMap { kind ->
            store.rows(kind).filterNot { it.hidden }.map {
                BackupOrganizerEntry(kind.wire, it.key.id, it.snapshot.data, it.editedAt)
            }
        }
    }

    // S3 applies a merged remote snapshot. Manual file imports use the atomic restore
    // path in TaskRepository and never write organizer entries through this method.
    suspend fun mergeS3BackupEntries(entries: List<BackupOrganizerEntry>) = read { store ->
        for (item in entries) {
            val kind = OrganizerKind.fromWire(item.kind) ?: continue
            val key = OrganizerKey(kind, item.id)
            val local = store.row(key)
            // Older backups without a timestamp can only fill missing entries.
            if (local == null || item.updatedAt > local.editedAt) {
                store.edit(key, JSONObject(item.data))
            }
        }
    }

    suspend fun hasPendingEdits(): Boolean = read { store ->
        OrganizerKind.entries.any { kind -> store.rows(kind).any { it.dirty } }
    }

    suspend fun dayPlans(start: LocalDate, count: Int): List<DayPlanItem> = read { store ->
        (0 until count).flatMap { offset ->
            val date = start.plusDays(offset.toLong())
            store.row(OrganizerKey(OrganizerKind.DayPlan, date.toString()))?.data?.dayPlanItems().orEmpty()
        }
    }

    suspend fun saveDayPlan(generation: Long, date: LocalDate, items: List<DayPlanItem>) = edit(generation) { store ->
        store.edit(OrganizerKey(OrganizerKind.DayPlan, date.toString()), dayPlanJson(items))
    }

    suspend fun resolve(generation: Long, key: OrganizerKey, useServer: Boolean) = edit(generation) {
        it.resolve(key, useServer)
    }

    suspend fun saveProject(generation: Long, project: TaskProject) = edit(generation) { store ->
        require(project.id != "inbox")
        val name = project.name.trim()
        require(name.isNotEmpty() && name.codePointCount(0, name.length) <= 120) { "请输入 1 到 120 字的清单名称" }
        val updated = project.copy(name = name)
        store.edit(OrganizerKey(OrganizerKind.Project, project.id), organizerProjectData(updated))
        TaskProjectStore(appContext).savePresentation(updated)
    }

    suspend fun saveTags(generation: Long, projectId: String, tags: List<ProjectTag>) = edit(generation) { store ->
        store.importOrEditTags(projectId, tags)
    }

    suspend fun saveManagedTag(generation: Long, projectId: String, tagId: String?, name: String): ManagedTagSave =
        TaskWorkspace.edit(generation) {
            withContext(Dispatchers.IO) {
                TaskDatabase(appContext).use { it.saveManagedTag(projectId, tagId, name) }
            }
        }

    suspend fun hideTag(generation: Long, projectId: String, tag: ProjectTag) = edit(generation) { store ->
        store.edit(OrganizerKey(OrganizerKind.Tag, tag.id), tag.organizerData(projectId, deleted = true))
    }

    suspend fun saveTemplate(generation: Long, projectId: String, templateId: String, name: String, base: LocalDate) =
        TaskWorkspace.edit(generation) {
            withContext(Dispatchers.IO) {
                require(TaskProjectStore(appContext).all().any { it.id == projectId && it.id != "inbox" && !it.archived }) {
                    "清单已不可用"
                }
                TaskDatabase(appContext).use { db ->
                    val tasks = db.activeProjectTasks(projectId)
                    val template = captureListTemplate(name, tasks, base)
                    db.organizer().edit(OrganizerKey(OrganizerKind.ListTemplate, templateId), template.toJson())
                }
            }
        }

    suspend fun applyTemplate(
        generation: Long,
        templateId: String,
        projectId: String,
        name: String,
        base: LocalDate,
    ): List<Task> = TaskWorkspace.edit(generation) {
        require(name.isNotBlank() && name.codePointCount(0, name.length) <= 120) { "请输入 1 到 120 字的清单名称" }
        withContext(Dispatchers.IO) {
            TaskDatabase(appContext).use { db ->
                val template = db.organizer().row(OrganizerKey(OrganizerKind.ListTemplate, templateId))
                    ?.data?.toListTemplate() ?: error("模板已不可用")
                val tasks = template.instantiate(projectId, base)
                db.insertTemplateProject(projectId, name.trim(), tasks).also { TaskEvents.notifyChanged(appContext) }
            }
        }
    }

    private suspend fun <T> read(block: (OrganizerStore) -> T): T = withContext(Dispatchers.IO) {
        TaskDatabase(appContext).use { block(it.organizer()) }
    }

    private suspend fun <T> edit(generation: Long, block: (OrganizerStore) -> T): T =
        TaskWorkspace.edit(generation) { read(block) }
}

internal fun organizerName(name: String): JSONObject = JSONObject().put("name", name)

internal fun organizerProjectData(project: TaskProject): JSONObject =
    organizerName(project.name).put("color", project.color).put("archived", project.archived)

internal fun ProjectTag.organizerData(projectId: String, deleted: Boolean = false): JSONObject =
    organizerName(name).put("projectId", projectId).put("color", color).put("deleted", deleted)

internal fun OrganizerStore.projectOverlay(legacy: List<TaskProject>): List<TaskProject> {
    val projects = legacy.associateBy { it.id }.toMutableMap()
    val tagsByProject = rows(OrganizerKind.Tag).groupBy { it.data.optString("projectId") }
    // Projects created through the organizer store get ranks after every legacy project so the
    // existing navigation order stays stable.
    val firstNewOrder = (legacy.filter { it.id != "inbox" }.maxOfOrNull { it.sort } ?: 0) + 10
    rows(OrganizerKind.Project).forEachIndexed { index, row ->
        val project = projects[row.key.id] ?: TaskProject(row.key.id, row.label, "#5479D4", firstNewOrder + index)
        if (row.key.id != "inbox") {
            projects[row.key.id] = project.copy(
                name = row.label,
                color = row.data.optString("color", project.color).ifBlank { project.color },
                archived = row.data.optBoolean("archived", project.archived),
            )
        }
    }
    return projects.values.map { project ->
        val tags = project.tags.associateBy { it.id }.toMutableMap()
        tagsByProject[project.id].orEmpty().forEach { row ->
            // A hidden or deleted tag row removes the tag from the overlay instead of renaming it.
            if (row.hidden || row.data.optBoolean("deleted", false)) tags.remove(row.key.id)
            else tags[row.key.id] = ProjectTag(row.key.id, row.label, row.data.optString("color", "#5479D4").ifBlank { "#5479D4" })
        }
        project.copy(tags = tags.values.toList())
    }.sortedWith(compareBy<TaskProject> { it.sort }.thenBy { it.id })
}
