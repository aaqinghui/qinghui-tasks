// S3 channel: the remote object is a full backup snapshot (TaskBackup v1) used for sync, backup
// and the local-first fallback when no HTTP server is configured.
// Sync is read-merge-conditional-write: GET (with ETag), merge by updatedAt per entity, PUT only
// with If-Match / If-None-Match, retrying the whole merge on 412/409 instead of overwriting.
// Equal updatedAt with different task content is reported as a conflict, never resolved silently.
// Harmony counterparts: data/S3BackupService.ets and data/RemoteStoreTransport.ets.
package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.ProjectFolder
import com.qinghui.tasks.data.OrganizerRepository
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskBackup
import com.qinghui.tasks.data.TaskBackupPayload
import com.qinghui.tasks.data.BackupOrganizerEntry
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.sameTaskContent
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.mergeSavedFilters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.security.MessageDigest
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

data class S3SyncResult(
    val pulled: Int,
    val pushed: Int,
    val remoteObjectMissing: Boolean,
)

private data class S3ObjectSnapshot(val payload: TaskBackupPayload?, val etag: String?)

private class S3PreconditionFailed : Exception()

class S3SyncClient(context: Context) {
    private val appContext = context.applicationContext
    private val settings = S3SettingsStore(appContext)
    private val database = TaskDatabase(appContext)
    private val categoryStore = TaskCategoryStore(appContext)
    private val projectStore = TaskProjectStore(appContext)
    private val kanbanStatusStore = TaskKanbanStatusStore(appContext)
    private val projectFolderStore = ProjectFolderStore(appContext)
    private val filterStore = TaskFilterStore(appContext)
    private val organizerRepository = OrganizerRepository(appContext)

    suspend fun testConnection(): String = withContext(Dispatchers.IO) {
        val config = settings.config() ?: error("请先填写完整的 S3 连接信息")
        val snapshot = readObject(config)
        if (snapshot.payload == null) "连接成功：已连接到 S3，备份对象尚不存在"
        else "连接成功：读取任务 ${snapshot.payload.tasks.size} 条，项目 ${snapshot.payload.projects.size} 个"
    }

    suspend fun sync(): S3SyncResult = withContext(Dispatchers.IO) {
        val config = settings.config() ?: error("请先填写完整的 S3 连接信息")
        // The merge is recomputed after every precondition failure so the next PUT is based on the
        // object another device just wrote, not on the stale first read.
        repeat(MAX_WRITE_ATTEMPTS) { attempt ->
            val localTasks = database.all(includeDeleted = true)
            val snapshot = readObject(config, localTasks.associateBy { it.id })
            val localCategories = categoryStore.all()
            val localProjects = projectStore.all()
            val localStatuses = kanbanStatusStore.all()
            val localFolders = projectFolderStore.all()
            val localFilters = filterStore.all(includeDeleted = true)
            val localOrganizer = organizerRepository.backupEntries()
            val remote = snapshot.payload

            val mergedCategories = mergeCategories(localCategories, remote?.categories.orEmpty(), categoryStore.hasSaved())
            val deletedCategoryIds = mergedCategories.filter { it.deletedAt != null }.mapTo(mutableSetOf()) { it.id }
            val mergedTasks = mergeTasks(localTasks, remote?.tasks.orEmpty()).map { task ->
                // A category tombstone would otherwise leave tasks pointing at a hidden category;
                // move them to the default category and let the edit sync back.
                if (!task.deleted && task.categoryId in deletedCategoryIds) {
                    task.copy(categoryId = "life", updatedAt = System.currentTimeMillis(), dirty = true)
                } else task
            }
            val mergedOrganizer = mergeOrganizer(localOrganizer, remote?.organizer.orEmpty())
            val tagTombstones = mergedOrganizer
                .filter { it.kind == OrganizerKind.Tag.wire && JSONObject(it.data).optBoolean("deleted") }
                .mapTo(hashSetOf()) { it.id }
            val mergedProjects = mergeProjects(localProjects, remote?.projects.orEmpty(), projectStore.hasSaved())
                .map { project -> project.copy(tags = project.tags.filterNot { it.id in tagTombstones }) }
            val mergedStatuses = mergeById(localStatuses, remote?.kanbanStatuses.orEmpty(), { it.projectId to it.id }, kanbanStatusStore.hasSaved())
                .sortedWith(compareBy<TaskKanbanStatus> { it.projectId }.thenBy { it.sort }.thenBy { it.id })
            val mergedFolders = mergeById(localFolders, remote?.projectFolders.orEmpty(), { it.id }, projectFolderStore.hasSaved())
                .sortedWith(compareBy<ProjectFolder> { it.parentId }.thenBy { it.sort }.thenBy { it.name })
            val mergedFilters = mergeSavedFilters(localFilters, remote?.taskFilters.orEmpty())

            val unchanged = remote != null &&
                sameById(mergedTasks, remote.tasks, { it.id }) &&
                sameById(mergedCategories, remote.categories, { it.id }) &&
                sameById(mergedProjects, remote.projects, { it.id }) &&
                sameById(mergedStatuses, remote.kanbanStatuses, { it.projectId to it.id }) &&
                sameById(mergedFolders, remote.projectFolders, { it.id }) &&
                sameById(mergedFilters, remote.taskFilters, { it.id }) &&
                sameById(mergedOrganizer, remote.organizer, { it.kind to it.id })

            if (!unchanged) {
                // Skip the PUT when the merge equals the remote snapshot; this keeps no-op
                // background syncs from rewriting the object and bumping its ETag.
                val bytes = TaskBackup.encode(
                    mergedTasks,
                    mergedCategories,
                    mergedProjects,
                    mergedStatuses,
                    mergedFolders,
                    mergedFilters,
                    mergedOrganizer,
                )
                try {
                    putObject(config, bytes, snapshot.etag)
                } catch (_: S3PreconditionFailed) {
                    if (attempt == MAX_WRITE_ATTEMPTS - 1) error("S3 对象被其他设备连续更新；本次未覆盖，请稍后重试")
                    return@repeat
                }
            }

            val existingLocalIds = localTasks.mapTo(mutableSetOf()) { it.id }
            val rowsForDatabase = mergedTasks
            database.applySyncResult(rowsForDatabase, localTasks, emptySet())
            categoryStore.save(mergedCategories)
            categoryStore.markSynced()
            projectStore.save(mergedProjects)
            kanbanStatusStore.save(mergedStatuses)
            projectFolderStore.save(mergedFolders)
            filterStore.merge(mergedFilters)
            filterStore.markSynced()
            organizerRepository.mergeBackup(mergedOrganizer)
            val remoteIds = remote?.tasks?.mapTo(mutableSetOf()) { it.id }.orEmpty()
            val pulled = rowsForDatabase.count { it.id !in existingLocalIds && !it.deleted }
            val pushed = mergedTasks.count { it.id !in remoteIds || remote?.tasks?.firstOrNull { remoteTask -> remoteTask.id == it.id }?.let { remoteTask -> it.updatedAt > remoteTask.updatedAt } == true }
            return@withContext S3SyncResult(pulled, pushed, snapshot.payload == null)
        }
        error("S3 同步失败：超过条件写入重试次数")
    }

    private fun mergeTasks(local: List<Task>, remote: List<Task>): List<Task> {
        val localById = local.associateBy { it.id }
        val remoteById = remote.associateBy { it.id }
        val ids = (localById.keys + remoteById.keys).toSortedSet()
        return ids.mapNotNull { id ->
            val localTask = localById[id]
            val remoteTask = remoteById[id]
            when {
                localTask == null -> remoteTask
                remoteTask == null -> localTask
                localTask.updatedAt > remoteTask.updatedAt -> localTask
                remoteTask.updatedAt > localTask.updatedAt ->
                    if (sameTaskContent(localTask, remoteTask)) {
                        remoteTask
                    } else {
                        remoteTask.copy(
                            localVersion = maxOf(remoteTask.localVersion, localTask.localVersion + 1),
                        )
                    }
                sameTaskContent(localTask, remoteTask) -> localTask
                // Equal timestamps with different content have no safe winner; fail the sync so
                // neither version is lost.
                else -> error("S3 同步冲突：任务“${localTask.title}”两端更新时间相同但内容不同，本次未覆盖")
            }
        }
    }

    private fun mergeProjects(local: List<TaskProject>, remote: List<TaskProject>, localAuthoritative: Boolean): List<TaskProject> {
        val localById = local.associateBy { it.id }
        val remoteById = remote.associateBy { it.id }
        return mergeById(local, remote, { it.id }, localAuthoritative).map { project ->
            val localProject = localById[project.id]
            val remoteProject = remoteById[project.id]
            val chosen = when {
                localProject == null -> remoteProject ?: project
                remoteProject == null -> localProject
                localProject.modifiedAt > remoteProject.modifiedAt -> localProject
                remoteProject.modifiedAt > localProject.modifiedAt -> remoteProject
                localAuthoritative -> localProject
                else -> remoteProject
            }
            val tags = (localById[project.id]?.tags.orEmpty() + remoteById[project.id]?.tags.orEmpty()).distinctBy { it.id }
            chosen.copy(tags = tags)
        }
    }

    private fun mergeCategories(local: List<TaskCategory>, remote: List<TaskCategory>, localAuthoritative: Boolean): List<TaskCategory> {
        val localById = local.associateBy { it.id }
        val remoteById = remote.associateBy { it.id }
        return (localById.keys + remoteById.keys).mapNotNull { id ->
            val localCategory = localById[id]
            val remoteCategory = remoteById[id]
            when {
                localCategory == null -> remoteCategory
                remoteCategory == null -> localCategory
                localCategory.updatedAt > remoteCategory.updatedAt -> localCategory
                remoteCategory.updatedAt > localCategory.updatedAt -> remoteCategory
                localCategory.deletedAt != null -> localCategory
                remoteCategory.deletedAt != null -> remoteCategory
                localAuthoritative -> localCategory
                else -> remoteCategory
            }
        }
    }

    private fun <T, K> mergeById(local: List<T>, remote: List<T>, key: (T) -> K, localAuthoritative: Boolean): List<T> {
        val localByKey = local.associateBy(key)
        val remoteByKey = remote.associateBy(key)
        return (localByKey.keys + remoteByKey.keys).mapNotNull { id ->
            when {
                localByKey[id] == null -> remoteByKey[id]
                remoteByKey[id] == null -> localByKey[id]
                localAuthoritative -> localByKey[id]
                else -> remoteByKey[id]
            }
        }
    }

    private fun <T, K> sameById(first: List<T>, second: List<T>, key: (T) -> K): Boolean =
        first.associateBy(key) == second.associateBy(key)

    private fun mergeOrganizer(
        local: List<BackupOrganizerEntry>,
        remote: List<BackupOrganizerEntry>,
    ): List<BackupOrganizerEntry> =
        (local + remote).groupBy { it.kind to it.id }.values.mapNotNull { rows ->
            rows.maxByOrNull { it.updatedAt }
        }.sortedWith(
            compareBy<BackupOrganizerEntry> { it.kind }.thenBy { it.id },
        )

    private fun readObject(config: S3ConnectionConfig, previousTasks: Map<String, Task> = emptyMap()): S3ObjectSnapshot {
        val request = signedRequest(config, "GET", ByteArray(0), null)
        val response = request.connection
        val status = response.responseCode
        val body = readResponseBody(response, status)
        val etag = response.getHeaderField("ETag")?.trim()?.takeIf { it.isNotBlank() }
        response.disconnect()
        if (status == 404) {
            val xmlCode = Regex("<Code>([^<]+)</Code>").find(body)?.groupValues?.getOrNull(1)
            if (xmlCode == "NoSuchBucket") error("S3 Bucket 不存在或当前凭证无权访问")
            return S3ObjectSnapshot(null, null)
        }
        if (status !in 200..299) error("S3 读取失败：HTTP $status ${body.take(240)}")
        require(etag != null) { "S3 服务未返回 ETag，无法安全执行并发保护" }
        // decode() receives the local tasks so fields missing from older objects (deadline,
        // timezone) are not dropped on the next write.
        return S3ObjectSnapshot(TaskBackup.decode(body.toByteArray(Charsets.UTF_8), previousTasks), etag)
    }

    private fun putObject(config: S3ConnectionConfig, body: ByteArray, etag: String?) {
        // The first write must create the object only if it still does not exist; later writes must
        // match the ETag read before merging. S3 returns 412/409 (and 404 for a deleted If-Match
        // target) when another device won the race.
        val condition = if (etag == null) "if-none-match" to "*" else "if-match" to etag
        val request = signedRequest(config, "PUT", body, condition)
        val response = request.connection
        val status = response.responseCode
        val responseBody = readResponseBody(response, status)
        response.disconnect()
        if (status == 412 || status == 409 || (status == 404 && etag != null)) throw S3PreconditionFailed()
        if (status !in 200..299) error("S3 写入失败：HTTP $status ${responseBody.take(240)}")
    }

    private data class SignedRequest(val connection: HttpURLConnection)

    private fun signedRequest(
        config: S3ConnectionConfig,
        method: String,
        body: ByteArray,
        condition: Pair<String, String>?,
    ): SignedRequest {
        val endpoint = URI(config.endpoint)
        require(endpoint.scheme == "https" || endpoint.scheme == "http") { "S3 Endpoint 必须使用 HTTP 或 HTTPS" }
        val host = endpoint.host ?: error("S3 Endpoint 缺少主机名")
        val port = endpoint.port
        val hostHeader = host.lowercase() + if (port == -1 || (endpoint.scheme == "https" && port == 443) || (endpoint.scheme == "http" && port == 80)) "" else ":$port"
        val prefix = endpoint.rawPath.orEmpty().trimEnd('/')
        // Encode each path segment for both the canonical URI and the signed request; a raw '/'
        // would otherwise be signed differently from what the URL sends.
        val key = config.objectKey.split('/').joinToString("/") { encodePathSegment(it) }
        require(key.isNotBlank() && key.split('/').none { it == "." || it == ".." }) { "S3 对象路径无效" }
        val canonicalUri = "$prefix/${encodePathSegment(config.bucket)}/$key"
        val url = URL("${endpoint.scheme}://${endpoint.rawAuthority}$canonicalUri")
        val now = Instant.now()
        val amzDate = AMZ_DATE.format(now)
        val dateStamp = DATE_STAMP.format(now)
        val payloadHash = sha256Hex(body)
        val headers = sortedMapOf(
            "host" to hostHeader,
            "x-amz-content-sha256" to payloadHash,
            "x-amz-date" to amzDate,
        )
        condition?.let { headers[it.first.lowercase()] = normalizeHeader(it.second) }
        val canonicalHeaders = headers.entries.joinToString(separator = "") { "${it.key}:${normalizeHeader(it.value)}\n" }
        val signedHeaders = headers.keys.joinToString(";")
        val canonicalRequest = "$method\n$canonicalUri\n\n$canonicalHeaders$signedHeaders\n$payloadHash"
        val scope = "$dateStamp/${config.region}/s3/aws4_request"
        val stringToSign = "AWS4-HMAC-SHA256\n$amzDate\n$scope\n${sha256Hex(canonicalRequest.toByteArray(Charsets.UTF_8))}"
        val dateKey = hmacSha256(("AWS4" + config.secretAccessKey).toByteArray(Charsets.UTF_8), dateStamp)
        val regionKey = hmacSha256(dateKey, config.region)
        val serviceKey = hmacSha256(regionKey, "s3")
        val signingKey = hmacSha256(serviceKey, "aws4_request")
        val signature = hmacSha256(signingKey, stringToSign).toHexString()
        val authorization = "AWS4-HMAC-SHA256 Credential=${config.accessKeyId}/$scope, SignedHeaders=$signedHeaders, Signature=$signature"

        val connection = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 10_000
            readTimeout = 30_000
            useCaches = false
            instanceFollowRedirects = false
            setRequestProperty("x-amz-date", amzDate)
            setRequestProperty("x-amz-content-sha256", payloadHash)
            setRequestProperty("Authorization", authorization)
            setRequestProperty("Accept", "application/json")
            if (condition != null) setRequestProperty(if (condition.first == "if-match") "If-Match" else "If-None-Match", condition.second)
        }
        if (method == "PUT") {
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")
            connection.setFixedLengthStreamingMode(body.size)
            connection.outputStream.use { it.write(body) }
        }
        return SignedRequest(connection)
    }

    private fun readResponseBody(connection: HttpURLConnection, status: Int): String {
        val input = (if (status >= 400) connection.errorStream else connection.inputStream) ?: return ""
        return input.use { stream ->
            if (status in 200..299) {
                TaskBackup.readLimited(stream).toString(Charsets.UTF_8)
            } else {
                val buffer = ByteArray(4_096)
                val count = stream.read(buffer)
                if (count <= 0) "" else String(buffer, 0, count, Charsets.UTF_8)
            }
        }
    }

    private fun normalizeHeader(value: String): String = value.trim().replace(Regex("\\s+"), " ")

    private fun sha256Hex(bytes: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(bytes).toHexString()

    private fun hmacSha256(key: ByteArray, value: String): ByteArray = Mac.getInstance("HmacSHA256").run {
        init(SecretKeySpec(key, "HmacSHA256"))
        doFinal(value.toByteArray(Charsets.UTF_8))
    }

    private fun ByteArray.toHexString(): String = joinToString("") { "%02x".format(it) }

    private fun encodePathSegment(value: String): String = buildString {
        value.toByteArray(Charsets.UTF_8).forEach { byte ->
            val char = byte.toInt() and 0xFF
            if ((char in 'a'.code..'z'.code) || (char in 'A'.code..'Z'.code) || (char in '0'.code..'9'.code) || char in listOf('-'.code, '_'.code, '.'.code, '~'.code)) {
                append(char.toChar())
            } else {
                append('%')
                append("0123456789ABCDEF"[char ushr 4])
                append("0123456789ABCDEF"[char and 0x0F])
            }
        }
    }

    private companion object {
        const val MAX_WRITE_ATTEMPTS = 3
        val AMZ_DATE: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'").withZone(ZoneOffset.UTC)
        val DATE_STAMP: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyyMMdd").withZone(ZoneOffset.UTC)
    }
}
