package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.ProjectFolder
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.mergeSavedFilters
import com.qinghui.tasks.data.parseSavedTaskFilter
import com.qinghui.tasks.data.toFilterJson
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.time.Instant

data class HttpSyncResult(
    val pulled: Int,
    val pushed: Int,
    val duplicates: Int,
    val conflicts: Int,
    val revision: Long,
)

data class HttpServerInfo(
    val workspaceName: String,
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
            val config = settings.config() ?: error("请先配置清辉服务器地址和 Token")
            var pulled = 0
            var pushed = 0
            var duplicates = 0
            var conflicts = 0

            applyMetadata(request(config, "GET", "/v1/metadata"))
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
            observed.filter { it.dirty }.forEach { task ->
                if (task.hasHttpSyncConflict) return@forEach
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
                        rows += taskFromHttp(entity, responseRevision)
                    }
                }
                repository.applySyncResult(rows, pendingTasks, deleteIds)
                revision = maxOf(revision, responseRevision)
                settings.recordRevision(revision)
            }

            syncFilters(config)
            applyMetadata(request(config, "GET", "/v1/metadata"))
            HttpSyncResult(pulled, pushed, duplicates, conflicts, revision)
        } finally {
            database.close()
            repository.close()
        }
    }

    fun testConnection(baseUrl: String, token: String): HttpServerInfo {
        val normalized = baseUrl.trim().trimEnd('/')
        val uri = URI(normalized)
        require(uri.scheme == "https" || uri.scheme == "http") { "服务器地址必须以 http:// 或 https:// 开头" }
        val config = HttpConnectionConfig(normalized, token.ifBlank { settings.token() }, settings.deviceId())
        if (config.token.isBlank()) error("请填写 API Token")
        val response = request(config, "GET", "/v1/me")
        return HttpServerInfo(
            workspaceName = response.optString("workspaceName", "清辉清单"),
            revision = response.optLong("revision", 0L),
        )
    }

    fun decodeRemoteTask(json: String, revision: Long): Task =
        taskFromHttp(JSONObject(json), revision)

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
            rows[id] = taskFromHttp(entity, change.optLong("revision", 0L))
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
        val local = projectStore.all().associateBy { it.id }.toMutableMap()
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
        val local = statusStore.all().associateBy { it.projectId to it.id }.toMutableMap()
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
                val message = runCatching {
                    JSONObject(text).optJSONObject("error")?.optString("message")
                }.getOrNull().orEmpty()
                throw IOException(message.ifBlank { "服务器返回 HTTP $status" })
            }
            if (text.isBlank()) JSONObject() else JSONObject(text)
        } finally {
            connection.disconnect()
        }
    }

    private fun Task.toHttpJson(project: TaskProject?): JSONObject = JSONObject().apply {
        put("id", id)
        put("parentId", parentId ?: JSONObject.NULL)
        put("projectId", projectId)
        put("projectName", project?.name ?: if (projectId == "inbox") "收集箱" else projectId)
        put("categoryId", categoryId)
        put("kanbanColumnId", if (kanbanStatus.isBlank()) JSONObject.NULL else "${projectId}__$kanbanStatus")
        put("title", title)
        put("note", note)
        if (url.isBlank()) put("url", JSONObject.NULL) else put("url", url)
        put("priority", priority.wireValue)
        put("status", when {
            completed -> "completed"
            isAbandoned -> "cancelled"
            else -> "open"
        })
        put("completed", completed)
        put("pinned", pinned)
        put("dueDate", dueDate.takeIf(String::isNotBlank) ?: JSONObject.NULL)
        put("dueTime", dueTime.takeIf(String::isNotBlank) ?: JSONObject.NULL)
        put("endDate", endDate.takeIf(String::isNotBlank) ?: JSONObject.NULL)
        put("endTime", endTime.takeIf(String::isNotBlank) ?: JSONObject.NULL)
        put("timezone", java.time.ZoneId.systemDefault().id)
        put("allDay", scheduleTime.isBlank())
        put("sortOrder", 0)
        put("version", serverVersion)
        put("createdAt", createdAt)
        put("updatedAt", Instant.ofEpochMilli(updatedAt).toString())
        put("checklistItems", JSONArray().apply {
            checklistItems.forEach { item ->
                put(
                    JSONObject()
                        .put("id", item.id)
                        .put("title", item.title)
                        .put("completed", item.completed),
                )
            }
        })
        put("reminderTimes", JSONArray().apply {
            reminderTimeStrings().forEach(::put)
        })
        put("tagIds", JSONArray().apply { tagIds.forEach(::put) })
        val taskTags = project?.tags.orEmpty().filter { it.id in tagIds }
        put("tagNames", JSONArray().apply { taskTags.forEach { put(it.name) } })
        put("tags", JSONArray().apply {
            taskTags.forEach { tag ->
                put(JSONObject().put("id", tag.id).put("name", tag.name).put("color", tag.color))
            }
        })
        if (repeatJson.isBlank()) put("repeat", JSONObject.NULL)
        else runCatching { put("repeat", JSONObject(repeatJson)) }
    }

    private fun Task.reminderTimeStrings(): List<String> = runCatching {
        val array = JSONArray(reminderTimesJson)
        buildList {
            for (index in 0 until array.length()) {
                when (val value = array.opt(index)) {
                    is String -> if (value.isNotBlank()) add(value)
                    is JSONObject -> value.optString("time", "").takeIf(String::isNotBlank)?.let(::add)
                }
            }
        }.distinct()
    }.getOrDefault(emptyList())

    private fun isDeleted(entity: JSONObject): Boolean =
        !entity.isNull("deletedAt") && entity.optString("deletedAt").isNotBlank()

    private fun mutationId(deviceId: String, task: Task): String =
        "and:$deviceId:${task.id}:${task.updatedAt}:${task.serverVersion}:${if (task.deleted) "d" else "u"}"

    private fun taskFromHttp(json: JSONObject, fallbackRevision: Long): Task {
        val id = json.optString("id", "").ifBlank { error("服务器任务缺少 ID") }
        val checklist = buildList {
            val array = json.optJSONArray("checklistItems") ?: JSONArray()
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val title = item.optString("title", "").trim()
                if (title.isBlank()) continue
                add(
                    TaskChecklistItem(
                        id = item.optString("id", "check_$index"),
                        title = title,
                        completed = item.optBoolean("completed", false),
                    ),
                )
            }
        }
        val reminderTimes = buildList {
            val array = json.optJSONArray("reminderTimes") ?: JSONArray()
            for (index in 0 until array.length()) {
                array.optString(index, "").takeIf(String::isNotBlank)?.let(::add)
            }
        }
        val tags = buildList {
            val array = json.optJSONArray("tagIds") ?: JSONArray()
            for (index in 0 until array.length()) {
                array.optString(index, "").takeIf(String::isNotBlank)?.let(::add)
            }
        }
        val status = json.optString("status", "open")
        val completed = json.optBoolean("completed", status == "completed")
        val updatedAt = runCatching { Instant.parse(json.optString("updatedAt")).toEpochMilli() }
            .getOrDefault(System.currentTimeMillis())
        val deletedAt = json.optString("deletedAt", "")
        val columnRaw = json.optString("kanbanColumnId", "").takeUnless { it == "null" }.orEmpty()
        return Task(
            id = id,
            title = json.optString("title", "未命名任务"),
            note = json.optString("note", "").takeUnless { it == "null" }.orEmpty(),
            checklistItemsJson = TaskChecklistItems.encode(checklist),
            tagIdsJson = TaskTagIds.encode(tags),
            dueDate = json.optString("dueDate", "").takeUnless { it == "null" }.orEmpty(),
            dueTime = json.optString("dueTime", "").takeUnless { it == "null" }.orEmpty(),
            endDate = json.optString("endDate", "").takeUnless { it == "null" }.orEmpty(),
            endTime = json.optString("endTime", "").takeUnless { it == "null" }.orEmpty(),
            url = json.optString("url", "").takeUnless { it == "null" }.orEmpty(),
            reminderTimesJson = if (reminderTimes.isEmpty()) "" else JSONArray(reminderTimes).toString(),
            repeatJson = json.optJSONObject("repeat")?.toString().orEmpty(),
            priority = TaskPriority.fromWire(json.optString("priority", "none")),
            kanbanStatus = columnRaw.substringAfterLast("__", columnRaw),
            categoryId = json.optString("categoryId", "life").takeUnless { it == "null" }.orEmpty().ifBlank { "life" },
            projectId = json.optString("projectId", "inbox").ifBlank { "inbox" },
            parentId = json.optString("parentId", "").takeUnless { it == "null" || it.isBlank() },
            completed = completed,
            pinned = json.optBoolean("pinned", false),
            createdAt = json.optString("createdAt", Instant.now().toString()),
            updatedAt = updatedAt,
            dirty = false,
            deleted = deletedAt.isNotBlank() && deletedAt != "null",
            serverVersion = json.optLong("version", 0L),
            serverRevision = fallbackRevision,
            httpRemoteJson = json.toString(),
        )
    }
}
