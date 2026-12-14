// HTTP sync client. One sync run: push categories, pull organizer, pull task pages, resume the
// local outbox, then push staged task mutations and refresh metadata for the echoes.
// The revision cursor is persisted after every pulled page so an interrupted sync resumes instead
// of refetching everything; any 401 clears the local session. Protocol: docs/API.md.
// Harmony counterparts: harmony/entry/src/main/ets/data/SyncEngine.ets and HttpSyncClient.ets.
package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.markDeleted
import com.qinghui.tasks.data.taskTimestamp
import com.qinghui.tasks.data.ProjectFolder
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.parseSavedTaskFilter
import com.qinghui.tasks.data.sameTaskContent
import com.qinghui.tasks.data.toFilterJson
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
            var conflicts = 0

            val organizer = HttpOrganizerSync(database.organizer(), config.deviceId) { method, path, body ->
                request(config, method, path, body)
            }
            val metadata = request(config, "GET", "/v1/metadata")
            val categoryPushes = if (metadata.optBoolean("categoryWrites")) {
                HttpCategorySync(categoryStore, config.deviceId) { path, body -> request(config, "PUT", path, body) }.push(metadata)
            } else 0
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
            val taskPush = HttpTaskPush(database, config.deviceId) { body ->
                request(config, "POST", "/v1/sync/push", body.put("baseRevision", revision))
            }
            var pulledPages = 0
            // Pull pages until the server reports no more changes or the policy cap is reached;
            // record each page's revision so a crash resumes from the last applied change.
            while (pulledPages < QhControlPolicy.syncPullMaxPages) {
                pulledPages++
                val response = request(
                    config,
                    "POST",
                    "/v1/sync/pull",
                    JSONObject()
                        .put("sinceRevision", revision)
                        .put("deviceId", config.deviceId)
                        .put("limit", QhControlPolicy.syncPullLimit),
                )
                if (!validTaskPullPage(response, revision)) throw IOException("同步响应不完整，请检查服务器后重试。")
                val batch = applyPulledChanges(response.getJSONArray("changes"), config.deviceId)
                pulled += batch.first
                conflicts += batch.second
                revision = response.getLong("revision")
                settings.recordRevision(revision)
                if (!response.getBoolean("hasMore")) break
            }
            // Resume queued writes only after the pull so imported/zero-version tasks
            // either gain a server version or become conflicts instead of overwriting.
            taskPush.resume()

            val projectById = projectStore.all().associateBy { it.id }
            taskPush.stageAndSend(
                repository.all(includeDeleted = true), projectById, if (organizerSupported) unavailableProjects else emptySet(),
            )
            if (organizerSupported) {
                organizer.push(OrganizerKind.DayPlan) { id -> (database.byId(id)?.serverVersion ?: 0L) > 0L }
                organizer.push(OrganizerKind.ListTemplate)
            }
            syncFilters(config)
            val refreshedMetadata = request(config, "GET", "/v1/metadata")
            organizer.seedMetadata(refreshedMetadata, projectStore.legacy())
            applyMetadata(refreshedMetadata)
            if (taskPush.rejections.isNotEmpty()) throw IOException(taskPush.rejections.values.distinct().joinToString("；"))
            HttpSyncResult(pulled, taskPush.pushed + categoryPushes, taskPush.duplicates, conflicts + taskPush.conflicts, revision)
        } finally {
            database.close()
            repository.close()
        }
    }

    fun decodeRemoteTask(json: String, revision: Long, previous: Task? = null): Task =
        taskFromHttp(JSONObject(json), revision, previous)

    internal suspend fun applyPulledChanges(changes: JSONArray, deviceId: String): Pair<Int, Int> {
        if (changes.length() == 0) return 0 to 0
        val rows = linkedMapOf<String, Task>()
        val observed = linkedMapOf<String, Task?>()
        var conflicts = 0

        for (index in 0 until changes.length()) {
            val change = changes.getJSONObject(index)
            val entity = change.getJSONObject("entity")
            val id = change.getString("entityId")
            if (!entity.has("id")) entity.put("id", id)
            val initial = if (observed.containsKey(id)) observed[id] else database.byId(id).also { observed[id] = it }
            val current = rows[id] ?: initial
            val remoteVersion = entity.optLong("version", 0L)
            val remoteDeleted = change.optString("operation") == "delete" || entity.httpDeleted()
            val revision = change.optLong("revision")
            // A lower version is stale. An equal version is also skipped when the row is dirty or
            // already holds a remote snapshot: re-applying would either clobber a local edit or
            // repeat a change already merged.
            if (current != null && (remoteVersion < current.serverVersion ||
                    (remoteVersion == current.serverVersion && (current.dirty || current.httpRemoteJson.isNotBlank())))) continue

            val knownConflict = current?.httpConflictRemoteJson?.let {
                runCatching { JSONObject(it).optLong("version") }.getOrDefault(0)
            } ?: 0
            // Never replace a stored conflict with an older remote change.
            if (remoteVersion < knownConflict) continue

            if (current != null) {
                val decision = QhControlPolicy.syncPullDecision(
                    localDirty = current.dirty,
                    localServerVersion = current.serverVersion,
                    localServerRevision = current.serverRevision,
                    localConflictVersion = knownConflict,
                    remoteVersion = remoteVersion,
                    changeRevision = revision,
                    remoteUpdatedBy = entity.optString("updatedBy", "")
                        .takeUnless { it == "null" }
                        .orEmpty(),
                    deviceId = deviceId,
                    localVersion = current.localVersion,
                    localDeleted = current.deleted,
                    remoteDeleted = remoteDeleted,
                )
                if (decision == "ignore") continue
                // A matching delete echo can be a sparse tombstone. Fall through to
                // trash merging rather than decoding an incomplete active task.
                if (decision == "acknowledge" && !(remoteDeleted && remoteVersion == current.localVersion)) {
                    // Server echo of our own write: adopt the remote row only when the server
                    // version caught up with the local edit counter; otherwise keep local content
                    // and just advance the known versions.
                    if (remoteVersion >= current.localVersion) {
                        rows[id] = taskFromHttp(entity, revision, current)
                    } else {
                        rows[id] = current.copy(
                            serverVersion = maxOf(current.serverVersion, remoteVersion),
                            serverRevision = maxOf(current.serverRevision, revision),
                            httpConflictRemoteJson = "",
                            httpConflictRemoteDeleted = false,
                        )
                    }
                    continue
                }
                if (decision == "conflict") {
                    // Keep the raw remote entity so the conflict UI can compare fields without a
                    // second request; only a newer remote conflict replaces the stored one.
                    if (remoteVersion > knownConflict) {
                        rows[id] = current.copy(
                            httpConflictRemoteJson = entity.toString(),
                            httpConflictRemoteDeleted = remoteDeleted,
                        )
                        conflicts++
                    }
                    continue
                }
            }
            if (remoteDeleted) {
                // Tombstones stay local so the trash can show them. Purge metadata is merged
                // separately because older servers do not send purgedAt at all.
                val deletedAt = taskTimestamp(entity.opt("deletedAt")) ?: current?.deletedAt ?: System.currentTimeMillis()
                val snapshot = if (entity.optString("title").takeUnless { it == "null" }?.isNotBlank() == true) {
                    taskFromHttp(entity, revision, current)
                } else current
                if (snapshot != null) {
                    val base = current?.takeIf { it.deleted } ?: snapshot
                    val remotePurgedAt = taskTimestamp(entity.opt("purgedAt"))
                    val remoteKnowsPurge = entity.has("purgedAt")
                    val trash = mergeRemoteTrashDeletion(base, remotePurgedAt, remoteKnowsPurge)
                    val applied = base.markDeleted(deletedAt, pending = false).copy(
                        deletedAt = deletedAt, serverVersion = remoteVersion, serverRevision = revision,
                        purgedAt = trash.purgedAt,
                        dirty = trash.dirty,
                        httpRemoteJson = entity.put("deletedAt", deletedAt).toString(),
                        httpConflictRemoteJson = "", httpConflictRemoteDeleted = false,
                    )
                    rows[id] = if (current != null && !sameTaskContent(current, applied)) {
                        applied.copy(localVersion = maxOf(applied.localVersion, current.localVersion + 1))
                    } else {
                        applied
                    }
                }
            } else {
                val applied = taskFromHttp(entity, revision, current)
                rows[id] = if (current != null && !sameTaskContent(current, applied)) {
                    applied.copy(localVersion = maxOf(applied.localVersion, current.localVersion + 1))
                } else {
                    applied
                }
            }
        }
        repository.applySyncResult(rows.values.toList(), observed.values.filterNotNull(), emptySet())
        return rows.size to conflicts
    }

    private fun applyMetadata(root: JSONObject) {
        HttpCategorySync.metadataRows(root).forEach { (category, _) -> categoryStore.mergeRemote(category) }
        mergeProjects(root.optJSONArray("projects") ?: JSONArray())
        mergeFolders(root.optJSONArray("folders") ?: JSONArray())
        mergeStatuses(root.optJSONArray("kanbanStatuses") ?: JSONArray())
        filterStore.merge(decodeFilters(root.optJSONArray("filters") ?: JSONArray()))
    }

    private fun syncFilters(config: HttpConnectionConfig) {
        val local = filterStore.all(includeDeleted = true)
        val requestBody = JSONObject().put(
            "filters",
            JSONArray().apply { local.forEach { put(it.toFilterJson()) } },
        )
        val response = request(config, "POST", "/v1/filters/sync", requestBody)
        filterStore.acknowledge(local, decodeFilters(response.getJSONArray("filters")))
    }

    private fun decodeFilters(array: JSONArray) = buildList {
        for (index in 0 until array.length()) {
            val raw = array.getJSONObject(index)
            check(raw.getString("id").isNotBlank() && raw.getLong("updatedAt") > 0) { "筛选器数据不完整，请重新同步。" }
            add(checkNotNull(parseSavedTaskFilter(raw)) { "筛选器数据不完整，请重新同步。" })
        }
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
        // Last-writer-wins by modifiedAt, with tags merged by name so two devices do not create
        // duplicate labels for the same text.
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
                    // Session revoked or expired: stop retrying with this token and make the UI
                    // ask for a fresh login.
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

}

internal data class RemoteTrashDeletion(val purgedAt: Long?, val dirty: Boolean)

internal fun mergeRemoteTrashDeletion(
    base: Task,
    remotePurgedAt: Long?,
    remoteKnowsPurge: Boolean,
): RemoteTrashDeletion {
    val purgedAt = when {
        base.dirty -> base.purgedAt ?: remotePurgedAt
        remoteKnowsPurge -> remotePurgedAt
        else -> base.purgedAt
    }
    return RemoteTrashDeletion(
        purgedAt = purgedAt,
        dirty = base.dirty && base.purgedAt != null && remoteKnowsPurge && remotePurgedAt == null,
    )
}
