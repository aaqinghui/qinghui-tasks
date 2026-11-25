package com.qinghui.tasks.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.time.LocalDate

internal data class OrganizerOverview(val dayPlan: OrganizerRow?, val metadataEdits: List<OrganizerRow>)

internal class OrganizerRepository(context: Context) {
    private val appContext = context.applicationContext

    suspend fun overview(date: LocalDate): OrganizerOverview = read { store ->
        OrganizerOverview(
            store.row(OrganizerKey(OrganizerKind.DayPlan, date.toString())),
            listOf(OrganizerKind.Project, OrganizerKind.Tag).flatMap(store::rows)
                .filter { it.dirty && !it.hidden },
        )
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
        store.edit(OrganizerKey(OrganizerKind.Project, project.id), organizerName(name))
    }

    suspend fun saveTags(generation: Long, projectId: String, tags: List<ProjectTag>) = edit(generation) { store ->
        store.importOrEditTags(projectId, tags)
    }

    suspend fun hideTag(generation: Long, projectId: String, tag: ProjectTag) = edit(generation) { store ->
        store.hide(OrganizerKey(OrganizerKind.Tag, tag.id), tag.organizerData(projectId))
    }

    private suspend fun <T> read(block: (OrganizerStore) -> T): T = withContext(Dispatchers.IO) {
        TaskDatabase(appContext).use { block(it.organizer()) }
    }

    private suspend fun <T> edit(generation: Long, block: (OrganizerStore) -> T): T =
        TaskWorkspace.edit(generation) { read(block) }
}

internal fun organizerName(name: String): JSONObject = JSONObject().put("name", name)

internal fun ProjectTag.organizerData(projectId: String): JSONObject =
    organizerName(name).put("projectId", projectId).put("color", color)

internal fun OrganizerStore.projectOverlay(legacy: List<TaskProject>): List<TaskProject> {
    val projects = legacy.associateBy { it.id }.toMutableMap()
    val tagsByProject = rows(OrganizerKind.Tag).groupBy { it.data.optString("projectId") }
    val firstNewOrder = (legacy.filter { it.id != "inbox" }.maxOfOrNull { it.sort } ?: 0) + 10
    rows(OrganizerKind.Project).forEachIndexed { index, row ->
        val project = projects[row.key.id] ?: TaskProject(row.key.id, row.label, "#5479D4", firstNewOrder + index)
        if (row.key.id != "inbox") projects[row.key.id] = project.copy(name = row.label)
    }
    return projects.values.map { project ->
        val tags = project.tags.associateBy { it.id }.toMutableMap()
        tagsByProject[project.id].orEmpty().forEach { row ->
            if (row.hidden) tags.remove(row.key.id)
            else tags[row.key.id] = ProjectTag(row.key.id, row.label, row.data.optString("color", "#5479D4").ifBlank { "#5479D4" })
        }
        project.copy(tags = tags.values.toList())
    }.sortedWith(compareBy<TaskProject> { it.sort }.thenBy { it.id })
}
