package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.ProjectFolder
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.mergeSavedFilters
import com.qinghui.tasks.data.parseSavedTaskFilter
import com.qinghui.tasks.data.toFilterJson
import com.qinghui.tasks.data.tasksInParentOrder
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI

data class HttpSyncResult(
    val pulled: Int,
    val pushed: Int,
    val duplicates: Int,
    val conflicts: Int,
    val revision: Long,
)

class HttpSyncClient(context: Context) {
    private val appContext = context.applicationContext
    private val settings = HttpSettingsStore(appContext)
    private val repository = TaskRepository(appContext)
    private val database = TaskDatabase(appContext)
    private val categoryStore = TaskCategoryStore(appContext)
    private val projectStore = TaskProjectStore(appContext)
    private val folderStore = ProjectFolderStore(appContext)
    private val statusStore = TaskKanbanStatusStore(appContext)
    private val filterStore = TaskFilterStore(appContext)

    suspend fun sync(): HttpSyncResult = withContext(Dispatchers.IO) {
        try {
            val config = settings.config() ?: error("请先登录清辉服务器")
            var pulled = 0
            var pushed = 0
            var duplicates = 0
            var conflicts = 0

            val organizer = HttpOrganizerSync(database.organizer(), config.deviceId) { method, path, body ->
                request(config, method, path, body)
            }
            val metadata = request(config, "GET", "/v1/metadata")
            organizer.seedMetadata(metadata, projectStore.legacy())
            val originalBoardColumns = statusStore.legacy()
            applyMetadata(metadata)
            val organizerSupported = organizer.pull()
            if (organizerSupported) organizer.importLegacyBoardColumns(originalBoardColumns, projectStore.all(), metadata)
            organizer.push(OrganizerKind.Project)
            val unavailableProjects = organizer.missingServerProjectIds()
            if (organizerSupported) {
                organizer.push(OrganizerKind.Tag) { it !in unavailableProjects }
                organizer.push(OrganizerKind.BoardColumns) { it !in unavailableProjects }
            }
            var revision = settings.lastRevision()
            while (true) {
                val response = request(
                    config,
                    "POST",
                    "/v1/sync/pull",
                    JSONObject()
                        .put("sinceRevision", revision)
                        .put("deviceId", config.deviceId)
                        .put("limit", 500),
                )
                val batch = applyPulledChanges(response.optJSONArray("changes") ?: JSONArray())
                pulled += batch.first
                conflicts += batch.second
                revision = response.optLong("revision", revision)
                settings.recordRevision(revision)
                if (!response.optBoolean("hasMore", false)) break
            }

            val projectById = projectStore.all().associateBy { it.id }
            val observed = repository.all(includeDeleted = true)
            val mutations = JSONArray()
            val pendingTasks = mutableListOf<Task>()
            tasksInParentOrder(observed).filter { it.dirty }.forEach { task ->
                if (task.hasHttpSyncConflict || task.projectId in unavailableProjects) return@forEach
                pendingTasks += task
                mutations.put(
                    JSONObject()
                        .put("mutationId", mutationId(config.deviceId, task))
                        .put("entityType", "task")
                        .put("entityId", task.id)
                        .put("op", if (task.deleted) "delete" else "upsert")
                        .put("baseVersion", task.serverVersion)
                        .apply {
                            if (!task.deleted) {
                                put("entity", task.toHttpJson(projectById[task.projectId]))
                            }
                        },
                )
            }

            if (mutations.length() > 0) {
                val response = request(
                    config,
                    "POST",
                    "/v1/sync/push",
                    JSONObject()
                        .put("baseRevision", revision)
                        .put("deviceId", config.deviceId)
                        .put("mutations", mutations),
                )
                val accepted = response.optJSONArray("accepted") ?: JSONArray()
                val duplicateIds = response.optJSONArray("duplicates") ?: JSONArray()
                pushed += accepted.length()
                duplicates += duplicateIds.length()
                val responseRevision = response.optLong("revision", revision)
                val entities = response.optJSONArray("entities") ?: JSONArray()
                val rows = mutableListOf<Task>()
                val deleteIds = mutableSetOf<String>()
                pendingTasks.forEachIndexed { index, local ->
                    val entity = entities.optJSONObject(index) ?: return@forEachIndexed
                    if (isDeleted(entity)) {
                        deleteIds += local.id
                    } else {
                        rows += taskFromHttp(entity, responseRevision, local)
                    }
                }
                val acknowledgedMutations = buildSet {
                    for (receipts in listOf(accepted, duplicateIds)) {
                        for (index in 0 until receipts.length()) add(receipts.optString(index))
                    }
                }
                val acknowledgedIds = pendingTasks.filter { mutationId(config.deviceId, it) in acknowledgedMutations }
                    .mapTo(hashSetOf()) { it.id }
                repository.applySyncResult(rows, pendingTasks, deleteIds, acknowledgedIds)
                revision = maxOf(revision, responseRevision)
                settings.recordRevision(revision)
            }

            if (organizerSupported) {
                organizer.push(OrganizerKind.DayPlan) { id -> (database.byId(id)?.serverVersion ?: 0L) > 0L }
                organizer.push(OrganizerKind.ListTemplate)
            }
            syncFilters(config)
            val refreshedMetadata = request(config, "GET", "/v1/metadata")
            organizer.seedMetadata(refreshedMetadata, projectStore.legacy())
            applyMetadata(refreshedMetadata)
            HttpSyncResult(pulled, pushed, duplicates, conflicts, revision)
        } finally {
            database.close()
            repository.close()
        }
    }

    fun decodeRemoteTask(json: String, revision: Long, previous: Task? = null): Task =
        taskFromHttp(JSONObject(json), revision, previous)

    private suspend fun applyPulledChanges(changes: JSONArray): Pair<Int, Int> {
        if (changes.length() == 0) return 0 to 0
        val rows = linkedMapOf<String, Task>()
        val deletes = linkedSetOf<String>()
        val observed = linkedMapOf<String, Task>()
        var applied = 0
        var conflicts = 0

        for (index in 0 until changes.length()) {
            val change = changes.optJSONObject(index) ?: continue
            if (change.optString("entityType") != "task") continue
            val entity = change.optJSONObject("entity") ?: continue
            val id = change.optString("entityId", entity.optString("id", ""))
            if (id.isBlank()) continue
            val current = observed[id] ?: database.byId(id)
            if (current != null) observed[id] = current
            val remoteVersion = entity.optLong("version", 0L)
            val remoteDeleted = change.optString("operation") == "delete" || isDeleted(entity)

            if (current != null && current.dirty && remoteVersion > current.serverVersion) {
                rows[id] = current.copy(
                    httpConflictRemoteJson = entity.toString(),
                    httpConflictRemoteDeleted = remoteDeleted,
                )
                deletes.remove(id)
                conflicts++
                continue
            }
            if (remoteDeleted) {
                if (current != null) {
                    rows.remove(id)
                    deletes += id
                    applied++
                }
                continue
            }
            if (current != null && current.dirty && remoteVersion <= current.serverVersion) {
                continue
            }
            if (current != null && !current.dirty && remoteVersion < current.serverVersion) {
                continue
            }
            rows[id] = taskFromHttp(entity, change.optLong("revision", 0L), rows[id] ?: current)
            deletes.remove(id)
            applied++
        }

        repository.applySyncResult(
            rows.values.toList(),
            observed.values.toList(),
            deletes,
        )
        return applied to conflicts
    }

    private fun applyMetadata(root: JSONObject) {
        mergeCategories(root.optJSONArray("categories") ?: JSONArray())
        mergeProjects(root.optJSONArray("projects") ?: JSONArray())
        mergeFolders(root.optJSONArray("folders") ?: JSONArray())
        mergeStatuses(root.optJSONArray("kanbanStatuses") ?: JSONArray())
        mergeFilters(root.optJSONArray("filters") ?: JSONArray())
    }

    private fun syncFilters(config: HttpConnectionConfig) {
        val local = filterStore.all(includeDeleted = true)
        val requestBody = JSONObject().put(
            "filters",
            JSONArray().apply { local.forEach { put(it.toFilterJson()) } },
        )
        val response = request(config, "POST", "/v1/filters/sync", requestBody)
        mergeFilters(response.optJSONArray("filters") ?: JSONArray())
    }

    private fun mergeFilters(array: JSONArray) {
        val remote = buildList {
            for (index in 0 until array.length()) {
                val raw = array.optJSONObject(index) ?: continue
                parseSavedTaskFilter(raw)?.let(::add)
            }
        }
        val merged = mergeSavedFilters(filterStore.all(includeDeleted = true), remote)
        filterStore.save(merged)
    }

    private fun mergeCategories(array: JSONArray) {
        val local = categoryStore.all().associateBy { it.id }.toMutableMap()
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").takeIf(String::isNotBlank) ?: continue
            val remote = TaskCategory(
                id = id,
                name = raw.optString("name", id),
                color = raw.optString("color", "#27AE60"),
                icon = raw.optString("icon", ""),
                updatedAt = raw.optLong("updatedAt", 0L),
            )
            val existing = local[id]
            if (existing == null || remote.updatedAt >= existing.updatedAt) local[id] = remote
        }
        categoryStore.save(local.values.sortedWith(compareBy<TaskCategory> { it.name }.thenBy { it.id }))
    }

    private fun mergeProjects(array: JSONArray) {
        val local = projectStore.legacy().associateBy { it.id }.toMutableMap()
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").takeIf(String::isNotBlank) ?: continue
            val remoteTags = parseTags(raw.optJSONArray("tags"))
            val existing = local[id]
            val remote = TaskProject(
                id = id,
                name = raw.optString("name", id).ifBlank { id },
                color = raw.optString("color", "#5479D4").ifBlank { "#5479D4" },
                sort = raw.optInt("sort", 0),
                folderId = raw.optString("folderId", "").takeUnless { it == "null" }.orEmpty(),
                tags = mergeTags(existing?.tags.orEmpty(), remoteTags),
                modifiedAt = raw.optLong("modifiedAt", 0L),
                archived = raw.optBoolean("archived", false),
            )
            if (existing == null || remote.modifiedAt >= existing.modifiedAt) local[id] = remote
        }
        projectStore.save(local.values.sortedBy { it.sort })
    }

    private fun mergeFolders(array: JSONArray) {
        val local = folderStore.all().associateBy { it.id }.toMutableMap()
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").takeIf(String::isNotBlank) ?: continue
            local[id] = ProjectFolder(
                id = id,
                name = raw.optString("name", id).ifBlank { id },
                sort = raw.optInt("sort", 0),
                parentId = raw.optString("parentId", "").takeUnless { it == "null" }.orEmpty(),
                icon = raw.optString("icon", "📂").ifBlank { "📂" },
                collapsed = raw.optBoolean("collapsed", false),
            )
        }
        folderStore.save(local.values.sortedWith(compareBy<ProjectFolder> { it.sort }.thenBy { it.name }))
    }

    private fun mergeStatuses(array: JSONArray) {
        if (array.length() == 0) return
        val local = statusStore.legacy().associateBy { it.projectId to it.id }.toMutableMap()
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").takeIf(String::isNotBlank) ?: continue
            val projectId = raw.optString("projectId", "").takeUnless { it == "null" }.orEmpty()
            local[projectId to id] = TaskKanbanStatus(
                id = id,
                name = raw.optString("name", id).ifBlank { id },
                color = raw.optString("color", "#5479D4").ifBlank { "#5479D4" },
                icon = raw.optString("icon", ""),
                isFixed = raw.optBoolean("isFixed", false),
                sort = raw.optInt("sort", 0),
                projectId = projectId,
            )
        }
        statusStore.save(local.values.sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id }))
    }

    private fun parseTags(array: JSONArray?): List<ProjectTag> = buildList {
        if (array == null) return@buildList
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val name = raw.optString("name", "").trim()
            if (name.isBlank()) continue
            add(
                ProjectTag(
                    id = raw.optString("id", "").ifBlank { "tag_${name.hashCode()}" },
                    name = name,
                    color = raw.optString("color", "#4772FA").ifBlank { "#4772FA" },
                ),
            )
        }
    }

    private fun mergeTags(local: List<ProjectTag>, remote: List<ProjectTag>): List<ProjectTag> {
        val result = local.associateBy { it.id }.toMutableMap()
        remote.forEach { tag ->
            val sameName = result.values.firstOrNull { it.name.equals(tag.name, ignoreCase = true) }
            if (sameName == null) result[tag.id] = tag
        }
        return result.values.toList()
    }

    private fun request(
        config: HttpConnectionConfig,
        method: String,
        path: String,
        body: JSONObject? = null,
    ): JSONObject {
        val connection = URI(config.baseUrl + path).toURL().openConnection() as HttpURLConnection
        return try {
            connection.requestMethod = method
            connection.connectTimeout = 15_000
            connection.readTimeout = 30_000
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("Authorization", "Bearer ${config.token}")
            connection.setRequestProperty("X-Device-Id", config.deviceId)
            if (body != null) {
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }
            val status = connection.responseCode
            val stream = if (status in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (status !in 200..299) {
                if (status == 401) {
                    settings.clearSession()
                    throw IOException("登录已失效，请重新登录")
                }
                val envelope = runCatching { JSONObject(text) }.getOrElse { JSONObject() }
                val message = envelope.optJSONObject("error")?.optString("message").orEmpty()
                throw HttpSyncFailure(status, envelope, message.ifBlank { "服务器返回 HTTP $status" })
            }
            if (text.isBlank()) JSONObject() else JSONObject(text)
        } finally {
            connection.disconnect()
        }
    }

    private fun isDeleted(entity: JSONObject): Boolean =
        !entity.isNull("deletedAt") && entity.optString("deletedAt").isNotBlank()

    private fun mutationId(deviceId: String, task: Task): String =
        "and:$deviceId:${task.id}:${task.updatedAt}:${task.serverVersion}:${if (task.deleted) "d" else "u"}"
}
