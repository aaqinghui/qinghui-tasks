// Organizer sync over the HTTP API: seed project/tag snapshots from /v1/metadata, pull the
// organizer change feed by cursor, and push dirty rows with per-row mutation ids.
// The endpoint is optional: a 404/405 marks organizer sync unsupported, so legacy servers still
// sync projects/categories/board columns through /v1/metadata.
// Harmony counterpart: harmony/entry/src/main/ets/data/OrganizerSync.ets.
package com.qinghui.tasks.sync

import com.qinghui.tasks.data.OrganizerKey
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.OrganizerSnapshot
import com.qinghui.tasks.data.OrganizerStore
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.boardData
import com.qinghui.tasks.data.readKanbanStatuses
import com.qinghui.tasks.data.dayPlanItems
import com.qinghui.tasks.data.organizerData
import com.qinghui.tasks.data.organizerProjectData
import org.json.JSONObject
import java.io.IOException
import java.net.URLEncoder

internal class HttpSyncFailure(val status: Int, val body: JSONObject, message: String) : IOException(message) {
    val code get() = body.optJSONObject("error")?.optString("code").orEmpty()
}

internal class HttpOrganizerSync(
    private val store: OrganizerStore,
    private val deviceId: String,
    private val request: (method: String, path: String, body: JSONObject?) -> JSONObject,
) {
    fun seedMetadata(metadata: JSONObject, legacy: List<TaskProject>) {
        val remote = buildList {
            val projects = metadata.optJSONArray("projects") ?: return@buildList
            for (index in 0 until projects.length()) {
                val raw = projects.optJSONObject(index) ?: continue
                val projectId = raw.optString("id").takeIf(String::isNotBlank) ?: continue
                val projectName = raw.optString("name", projectId)
                add(raw.metadataSnapshot(OrganizerKind.Project, projectId,
                    organizerProjectData(TaskProject(
                        id = projectId,
                        name = projectName,
                        color = raw.optString("color", "#5479D4").ifBlank { "#5479D4" },
                        archived = raw.optBoolean("archived", false),
                    ))))
                val tags = raw.optJSONArray("tags") ?: continue
                for (tagIndex in 0 until tags.length()) {
                    val tag = tags.optJSONObject(tagIndex) ?: continue
                    val tagId = tag.optString("id").takeIf(String::isNotBlank) ?: continue
                    val name = tag.optString("name").takeIf(String::isNotBlank) ?: continue
                    add(tag.metadataSnapshot(OrganizerKind.Tag, tagId,
                        ProjectTag(tagId, name, tag.optString("color", "#5479D4")).organizerData(projectId)))
                }
            }
        }
        val legacyEntities = buildMap {
            legacy.forEach { project ->
                if (project.id != "inbox") put(OrganizerKey(OrganizerKind.Project, project.id), organizerProjectData(project))
                project.tags.forEach { put(OrganizerKey(OrganizerKind.Tag, it.id), it.organizerData(project.id)) }
            }
        }
        store.seed(remote, legacyEntities)
    }

    fun importLegacyBoardColumns(
        local: List<TaskKanbanStatus>,
        projects: List<TaskProject>,
        metadata: JSONObject,
    ) {
        val remote = metadata.optJSONArray("kanbanStatuses")?.readKanbanStatuses().orEmpty().groupBy { it.projectId }
        val grouped = local.groupBy { it.projectId }
        val defaults = TaskKanbanStatus.defaultStatuses.associateBy { it.id }
        val workspace = grouped[""].orEmpty().filter { item -> defaults[item.id] != item }
        val candidates = buildMap {
            for (project in projects) {
                if (project.id == "inbox") continue
                val legacy = (workspace + grouped[project.id].orEmpty()).associateBy { it.id }.values.toList()
                val server = remote[project.id].orEmpty().associateBy { it.id }
                val custom = legacy.filter { column ->
                    val standard = defaults[column.id]
                    val existing = server[column.id]
                    column.copy(projectId = "") != standard && column.copy(projectId = project.id) != existing
                }
                if (custom.isNotEmpty()) put(OrganizerKey(OrganizerKind.BoardColumns, project.id), legacy.boardData())
            }
        }
        store.importIfMissing(candidates)
    }

    fun pull(): Boolean {
        var cursor = store.cursor()
        while (true) {
            val reply = try {
                request("GET", "/v1/organizer/changes?since=$cursor&limit=200", null)
            } catch (error: HttpSyncFailure) {
                // Older servers do not implement the feed; the caller then skips this pull and the
                // tag/board-column pushes, while project push still runs.
                if (error.status == 404 || error.status == 405) return false
                throw error
            }
            val changes = reply.getJSONArray("changes")
            val entities = buildList {
                for (index in 0 until changes.length()) {
                    val entity = changes.getJSONObject(index).getJSONObject("entity")
                    if (OrganizerKind.fromWire(entity.getString("kind")) != null) add(OrganizerSnapshot.fromJson(entity))
                }
            }
            val next = reply.getLong("nextCursor")
            val more = reply.getBoolean("hasMore")
            // A page without cursor progress would loop forever; fail the sync instead.
            check(next >= cursor && (!more || next > cursor)) { "组织同步游标无进展" }
            store.applyPage(entities, next)
            if (!more) return true
            cursor = next
        }
    }

    fun push(kind: OrganizerKind, dependencyReady: (String) -> Boolean = { true }) {
        // Push order follows the dependency graph: tags need their project, board columns need the
        // project, and day-plan items need the referenced tasks to exist on the server.
        store.rows(kind).filter { it.dirty && !it.hidden }.forEach { row ->
            val data = if (row.request.isBlank()) row.data else JSONObject(row.request).getJSONObject("data")
            val ready = when (kind) {
                OrganizerKind.Tag -> dependencyReady(data.getString("projectId"))
                OrganizerKind.BoardColumns -> dependencyReady(row.key.id)
                OrganizerKind.DayPlan -> data.dayPlanItems().all { dependencyReady(it.taskId) }
                else -> true
            }
            if (ready) pushRow(row.key)
        }
    }

    fun missingServerProjectIds(): Set<String> = missingServerIds(OrganizerKind.Project)

    private fun missingServerIds(kind: OrganizerKind): Set<String> = store.rows(kind)
        .filter { it.dirty && it.snapshot.version == 0L && (it.conflict?.version ?: 0L) <= 0L }
        .mapTo(hashSetOf()) { it.key.id }

    private fun pushRow(key: OrganizerKey) {
        val command = store.prepare(key, deviceId) ?: return
        val project = key.kind == OrganizerKind.Project
        val create = project && command.getLong("baseVersion") == 0L
        val encodedId = URLEncoder.encode(key.id, "UTF-8").replace("+", "%20")
        val method = when {
            create -> "POST"
            project -> "PATCH"
            else -> "PUT"
        }
        val path = when {
            create -> "/v1/projects"
            project -> "/v1/projects/$encodedId"
            else -> "/v1/organizer/${key.kind.wire}/$encodedId"
        }
        val body = if (project) JSONObject(command.toString()).apply {
            val data = getJSONObject("data")
            put("name", data.getString("name"))
            if (data.has("color")) put("color", data.getString("color"))
            if (data.has("archived")) put("archived", data.getBoolean("archived"))
            remove("data")
            if (create) put("id", key.id)
        } else command
        try {
            val reply = request(method, path, body)
            val remote = reply.snapshot(project) ?: error("服务器缺少组织写入回执")
            store.acknowledge(key, command, remote)
        } catch (error: HttpSyncFailure) {
            val remote = error.body.snapshot(project)
            when {
                // A true conflict carries the server entity so the user can compare and resolve.
                error.status == 409 && error.code == "CONFLICT" && remote != null ->
                    store.reject(key, command, remote)
                // Other client errors are permanent for this mutation: keep the edit and surface
                // the failure instead of retrying it forever.
                error.status in setOf(400, 404, 405, 409, 422) ->
                    store.reject(key, command, failure = when (error.status) {
                        404, 405 -> "服务器暂时无法接收这项编辑"
                        else -> "服务器拒绝了这项编辑（${error.code.ifBlank { error.status.toString() }}）"
                    })
                else -> throw error
            }
        }
    }

    private fun JSONObject.snapshot(project: Boolean): OrganizerSnapshot? = if (project) {
        optJSONObject("project")?.let { raw ->
            raw.metadataSnapshot(OrganizerKind.Project, raw.getString("id"), organizerProjectData(TaskProject(
                id = raw.getString("id"),
                name = raw.getString("name"),
                color = raw.optString("color", "#5479D4").ifBlank { "#5479D4" },
                archived = raw.optBoolean("archived", false),
            )))
        }
    } else optJSONObject("entity")?.let(OrganizerSnapshot::fromJson)

    private fun JSONObject.metadataSnapshot(kind: OrganizerKind, id: String, data: JSONObject) = OrganizerSnapshot(
        OrganizerKey(kind, id), optLong("version", -1L), optLong("modifiedAt", 0L), data.toString(),
    )
}
