package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.mergeSavedFilters
import com.qinghui.tasks.data.parseSavedTaskFilter
import com.qinghui.tasks.data.toFilterJson
import com.qinghui.tasks.data.ProjectFolder
import com.qinghui.tasks.data.parseProjectTags
import com.qinghui.tasks.data.toJsonArray
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID

data class SyncResult(
    val pulled: Int,
    val pushed: Int,
    val deleted: Int,
    val conflicts: Int,
    val categories: List<TaskCategory>?,
    val projects: List<TaskProject>?,
    val kanbanStatuses: List<TaskKanbanStatus>?,
    val projectFolders: List<ProjectFolder>?,
)

data class SyncConnectionTestResult(
    val taskCount: Int,
    val projectCount: Int,
    val categoryCount: Int,
    val kanbanStatusCount: Int,
    val projectFolderCount: Int,
    val reminderFileMissing: Boolean,
)

class SiyuanSyncClient(context: Context) {
    private val appContext = context.applicationContext
    private val database = TaskDatabase(appContext)
    private val settings = SiyuanSettingsStore(appContext)
    private val projectStore = TaskProjectStore(appContext)
    private val categoryStore = TaskCategoryStore(appContext)
    private val filterStore = TaskFilterStore(appContext)
    private val dataPath = "/data/storage/petal/siyuan-plugin-task-note-management/reminder.json"
    private val categoriesPath = "/data/storage/petal/siyuan-plugin-task-note-management/categories.json"
    private val projectsPath = "/data/storage/petal/siyuan-plugin-task-note-management/project.json"
    private val projectFoldersPath = "/data/storage/petal/siyuan-plugin-task-note-management/project_folders.json"
    private val settingsPath = "/data/storage/petal/siyuan-plugin-task-note-management/reminder-settings.json"
    private val categoryTombstonesKey = "_qinghuiCategoryTombstones"
    private val savedFiltersKey = "_qinghuiSavedFilters"

    suspend fun sync(): SyncResult = withContext(Dispatchers.IO) {
        val base = normalizeBaseUrl(settings.baseUrl())
        val token = settings.token()
        require(base.startsWith("http://") || base.startsWith("https://")) { "请输入有效的 SiYuan 地址" }
        require(token.isNotBlank()) { "请填写 SiYuan API Token" }

        val mergedCategories = syncCategories(base, token)
        categoryStore.save(mergedCategories)
        categoryStore.markSynced()
        val deletedCategoryIds = mergedCategories.filter { it.deletedAt != null }.mapTo(mutableSetOf()) { it.id }
        reassignDeletedCategoryTasks(mergedCategories)
        syncProjectMetadata(base, token)
        val snapshot = getRemote(base, token)
        val remote = snapshot.data
        val local = database.all(includeDeleted = true)
        require(!snapshot.missing || local.none { it.baselineJson.isNotBlank() }) {
            "SiYuan 的 reminder.json 不存在，但本地有已同步任务；为保护数据，本次同步已停止"
        }
        val localById = local.associateBy { it.id }
        var merged = JSONObject(remote.toString())
        val finalRows = mutableMapOf<String, Task>()
        val toPush = mutableListOf<Task>()
        val toDeleteRemote = mutableListOf<Task>()
        val deleteIds = mutableSetOf<String>()
        var pulled = 0
        var conflicts = 0

        // Import new or clean remote rows first. Dirty local rows are checked against their last
        // synced snapshot so a desktop edit is never silently replaced by a phone edit.
        val remoteIds = remote.keys().asSequence().toSet()
        remoteIds.forEach { id ->
            val remoteJson = remote.optJSONObject(id) ?: return@forEach
            val importedTask = Task.fromSiYuan(id, remoteJson, localById[id])
            val remoteTask = if (!importedTask.deleted && importedTask.categoryId in deletedCategoryIds) {
                importedTask.copy(categoryId = "life", updatedAt = System.currentTimeMillis(), dirty = true)
            } else importedTask
            val localTask = localById[id]
            if (localTask == null) {
                finalRows[id] = remoteTask
                if (remoteTask.dirty) toPush += remoteTask
                pulled++
            } else if (localTask.deleted) {
                if (localTask.baselineJson.isBlank() || canonical(remoteJson) != canonical(localTask.baselineJson)) {
                    finalRows[id] = localTask.copy(
                        conflictRemoteJson = remoteJson.toString(),
                        conflictRemoteDeleted = false,
                    )
                    conflicts++
                } else {
                    toDeleteRemote += localTask
                }
            } else if (!localTask.dirty) {
                if (canonical(remoteJson) != canonical(localTask.baselineJson)) pulled++
                finalRows[id] = remoteTask
            } else {
                if (localTask.baselineJson.isBlank()) {
                    finalRows[id] = localTask.copy(
                        conflictRemoteJson = remoteJson.toString(),
                        conflictRemoteDeleted = false,
                    )
                    conflicts++
                    return@forEach
                }
                val remoteChanged = localTask.baselineJson.isNotBlank() &&
                    canonical(remoteJson) != canonical(localTask.baselineJson)
                if (remoteChanged) {
                    finalRows[id] = localTask.copy(
                        conflictRemoteJson = remoteJson.toString(),
                        conflictRemoteDeleted = false,
                    )
                    conflicts++
                } else {
                    finalRows[id] = localTask
                    toPush += localTask
                }
            }
        }

        local.filter { it.id !in remoteIds }.forEach { task ->
            if (task.deleted) {
                // Confirm the deletion while retaining the local recovery snapshot.
                deleteIds += task.id
            } else if (task.dirty && task.baselineJson.isBlank()) {
                finalRows[task.id] = task
                toPush += task
            } else if (task.dirty) {
                // The desktop copy disappeared while this device had edits. Keep the local row
                // and report the conflict; do not recreate it automatically.
                finalRows[task.id] = task.copy(
                    conflictRemoteJson = "",
                    conflictRemoteDeleted = true,
                )
                conflicts++
            } else {
                deleteIds += task.id
            }
            // Clean rows missing on the server are treated as desktop deletions.
        }

        if (toPush.isNotEmpty() || toDeleteRemote.isNotEmpty()) {
            val latest = getRemote(base, token)
            require(!latest.missing || snapshot.missing) {
                "SiYuan 的 reminder.json 在同步时消失；已停止写入以保护数据"
            }
            val safeToPush = toPush.filter { task ->
                val original = remote.optJSONObject(task.id)
                val current = latest.data.optJSONObject(task.id)
                val unchanged = when {
                    original == null -> current == null
                    current == null -> false
                    else -> canonical(original) == canonical(current)
                }
                if (unchanged) true else {
                    finalRows[task.id] = if (current == null) {
                        task.copy(conflictRemoteJson = "", conflictRemoteDeleted = true)
                    } else {
                        task.copy(conflictRemoteJson = current.toString(), conflictRemoteDeleted = false)
                    }
                    conflicts++
                    false
                }
            }
            val safeToDelete = toDeleteRemote.filter { task ->
                val original = remote.optJSONObject(task.id)
                val current = latest.data.optJSONObject(task.id)
                val unchanged = current == null || (original != null && canonical(original) == canonical(current))
                if (unchanged) true else {
                    finalRows[task.id] = task.copy(
                        conflictRemoteJson = current?.toString().orEmpty(),
                        conflictRemoteDeleted = false,
                    )
                    conflicts++
                    false
                }
            }

            // Rebase on the freshest file so tasks added during this sync are kept.
            merged = JSONObject(latest.data.toString())
            latest.data.keys().asSequence().forEach { id ->
                val raw = latest.data.optJSONObject(id) ?: return@forEach
                val priorLocal = localById[id]
                val originalRemote = remote.optJSONObject(id)
                if (priorLocal == null || (!priorLocal.dirty && !priorLocal.deleted)) {
                    if (originalRemote == null || canonical(raw) != canonical(originalRemote)) pulled++
                    finalRows[id] = Task.fromSiYuan(id, raw, finalRows[id] ?: priorLocal)
                } else if (priorLocal.dirty &&
                    (priorLocal.baselineJson.isBlank() || canonical(raw) != canonical(priorLocal.baselineJson))
                ) {
                    val staged = finalRows[id] ?: priorLocal
                    finalRows[id] = staged.copy(conflictRemoteJson = raw.toString(), conflictRemoteDeleted = false)
                }
            }
            finalRows.keys.toList().forEach { id ->
                val priorLocal = localById[id]
                if (priorLocal != null && !priorLocal.dirty && !latest.data.has(id)) finalRows.remove(id)
            }
            deleteIds.clear()
            local.filter { !latest.data.has(it.id) && (!it.dirty || it.deleted) }.forEach { deleteIds += it.id }

            toPush.clear()
            toPush.addAll(safeToPush)
            safeToPush.forEach { task -> merged.put(task.id, task.asSiYuanJson()) }
            safeToDelete.forEach { task ->
                merged.remove(task.id)
                deleteIds += task.id
            }
            if (safeToPush.isNotEmpty() || safeToDelete.isNotEmpty()) {
                if (!latest.missing) backupSnapshot(latest.data)
                putRemote(base, token, merged)
            }
        }

        val cleanRows = finalRows.values.map { task ->
            if (toPush.any { it.id == task.id }) {
                val json = task.asSiYuanJson()
                task.copy(
                    dirty = false,
                    remoteJson = json.toString(),
                    baselineJson = json.toString(),
                    updatedAt = System.currentTimeMillis(),
                    conflictRemoteJson = "",
                    conflictRemoteDeleted = false,
                )
            } else if (task.dirty) task
            else {
                val json = merged.optJSONObject(task.id) ?: remote.optJSONObject(task.id) ?: task.asSiYuanJson()
                task.copy(
                    dirty = false,
                    remoteJson = json.toString(),
                    baselineJson = json.toString(),
                )
            }
        }
        database.applySyncResult(cleanRows, local, deleteIds)
        SyncResult(
            pulled,
            toPush.size,
            deleteIds.size,
            conflicts,
            mergedCategories,
            getProjects(base, token),
            getKanbanStatuses(base, token),
            getProjectFolders(base, token),
        )
    }

    suspend fun testConnection(baseUrl: String, apiToken: String): SyncConnectionTestResult = withContext(Dispatchers.IO) {
        val base = normalizeBaseUrl(baseUrl)
        val token = apiToken.trim()
        require(base.startsWith("http://") || base.startsWith("https://")) { "请输入有效的 SiYuan 地址" }
        require(token.isNotBlank()) { "请填写 SiYuan API Token" }

        val remote = getRemote(base, token)
        val categories = getCategories(base, token) ?: error("无法读取 categories.json")
        val projects = getProjects(base, token) ?: error("无法读取 project.json")
        val kanbanStatuses = getKanbanStatuses(base, token) ?: error("无法读取 statuses.json")
        val projectFolders = getProjectFolders(base, token) ?: error("无法读取 project_folders.json")
        SyncConnectionTestResult(
            taskCount = remote.data.length(),
            projectCount = projects.size,
            categoryCount = categories.size,
            kanbanStatusCount = kanbanStatuses.size,
            projectFolderCount = projectFolders.size,
            reminderFileMissing = remote.missing,
        )
    }

    private fun normalizeBaseUrl(raw: String): String {
        var value = raw.trim().trimEnd('/')
        if (value.isBlank()) return value
        if (!value.startsWith("http://") && !value.startsWith("https://")) value = "https://$value"
        // Android Emulator's loopback alias lets a host SiYuan server be reached from the AVD.
        val localAddress = Regex("^(https?://)(localhost|127\\.0\\.0\\.1)(:\\d+)?$").matchEntire(value)
        if (localAddress != null) {
            value = "${localAddress.groupValues[1]}10.0.2.2${localAddress.groupValues[3]}"
        }
        return value
    }

    private data class RemoteSnapshot(val data: JSONObject, val missing: Boolean)
    private data class FileSnapshot(val content: String, val missing: Boolean)

    private fun getRemote(base: String, token: String): RemoteSnapshot {
        val file = getFile(base, token, dataPath)
        if (file.missing) return RemoteSnapshot(JSONObject(), missing = true)
        val parsed = JSONObject(file.content)
        if (parsed.has("code") && parsed.has("msg") && parsed.has("data")) {
            error("SiYuan 内核读取失败：${parsed.optInt("code")}")
        }
        return RemoteSnapshot(parsed, missing = false)
    }

    private fun getCategories(base: String, token: String): List<TaskCategory>? {
        return try {
            val file = getFile(base, token, categoriesPath)
            if (file.missing) return TaskCategory.defaultCategories
            val array = JSONArray(file.content)
            buildList {
                for (index in 0 until array.length()) {
                    val raw = array.optJSONObject(index) ?: continue
                    val id = raw.optString("id", "").takeUnless { it == "null" }.orEmpty()
                    if (id.isBlank()) continue
                    val name = raw.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id }
                    val color = raw.optString("color", "#27AE60").takeUnless { it == "null" }.orEmpty().ifBlank { "#27AE60" }
                    val icon = raw.optString("icon", "").takeUnless { it == "null" }.orEmpty()
                    add(TaskCategory(id, name, color, icon, raw.optLong("updatedAt", 0L)))
                }
            }.ifEmpty { TaskCategory.defaultCategories }
        } catch (_: Exception) {
            null
        }
    }

    private fun getProjects(base: String, token: String): List<TaskProject>? {
        return try {
            val file = getFile(base, token, projectsPath)
            if (file.missing) return TaskProject.defaultProjects
            val data = JSONObject(file.content)
            if (data.has("code") && data.has("msg") && data.has("data")) {
                error("SiYuan 内核读取失败：${data.optInt("code")}")
            }
            buildList {
                data.keys().forEach { id ->
                    if (id.startsWith("_")) return@forEach
                    val raw = data.optJSONObject(id) ?: return@forEach
                    if (raw.optBoolean("isSubscription", false)) return@forEach
                    val name = raw.optString("title", raw.optString("name", id))
                        .takeUnless { it == "null" }.orEmpty().ifBlank { id }
                    val color = raw.optString("color", "#5479D4")
                        .takeUnless { it == "null" }.orEmpty().ifBlank { "#5479D4" }
                    val archived = raw.optBoolean("archived", false) || raw.optString("status", "active") == "archived"
                    add(
                        TaskProject(
                            id = id,
                            name = name,
                            color = color,
                            sort = raw.optInt("sort", 0),
                            folderId = raw.optString("folderId", "").takeUnless { it == "null" }.orEmpty(),
                            tags = parseProjectTags(raw.optJSONArray("tags")),
                            modifiedAt = parseProjectModifiedAt(raw),
                            archived = archived,
                        ),
                    )
                }
            }.ensureInbox().sortedWith(
                compareBy<TaskProject> { if (it.id == "inbox") Int.MIN_VALUE else it.sort }.thenBy { it.name },
            )
        } catch (_: Exception) {
            null
        }
    }

    private fun syncCategories(base: String, token: String): List<TaskCategory> {
        val snapshot = getFile(base, token, categoriesPath)
        val remoteCategories = if (snapshot.missing) emptyList() else runCatching {
            val parsed = JSONArray(snapshot.content)
            buildList {
                for (index in 0 until parsed.length()) {
                    val raw = parsed.optJSONObject(index) ?: continue
                    val id = raw.optString("id", "").trim()
                    if (id.isBlank()) continue
                    add(
                        TaskCategory(
                            id = id,
                            name = raw.optString("name", id).ifBlank { id },
                            color = raw.optString("color", "#27AE60").ifBlank { "#27AE60" },
                            icon = raw.optString("icon", ""),
                            updatedAt = raw.optLong("updatedAt", 0L),
                        ),
                    )
                }
            }
        }.getOrElse { error("SiYuan 分类配置格式无效：${it.message ?: "JSON 错误"}") }

        val projectSnapshot = getFile(base, token, projectsPath)
        val projectData = if (projectSnapshot.missing) JSONObject() else JSONObject(projectSnapshot.content)
        if (projectData.has("code") && projectData.has("msg") && projectData.has("data")) {
            error("SiYuan 内核读取分类删除记录失败：${projectData.optInt("code")}")
        }
        val remoteTombstones = parseCategoryTombstones(projectData.optJSONArray(categoryTombstonesKey))
        val localCategories = categoryStore.all()
        val mergedById = linkedMapOf<String, TaskCategory>()
        fun mergeCategory(candidate: TaskCategory) {
            val existing = mergedById[candidate.id]
            if (existing == null || candidate.updatedAt > existing.updatedAt ||
                (candidate.updatedAt == existing.updatedAt && candidate.deletedAt != null && existing.deletedAt == null)
            ) {
                mergedById[candidate.id] = candidate
            }
        }
        remoteCategories.forEach(::mergeCategory)
        remoteTombstones.forEach(::mergeCategory)
        val remoteCategoryIds = remoteCategories.mapTo(mutableSetOf()) { it.id }
        localCategories.forEach { category ->
            val existsRemotely = category.id in remoteCategoryIds
            if (existsRemotely || snapshot.missing || category.id.startsWith("category_mobile_") || category.deletedAt != null) {
                mergeCategory(category)
            }
        }
        val merged = mergedById.values.toList()
        val activeCategories = merged.filter { it.deletedAt == null }
        val remoteActiveCategories = remoteCategories.filter { it.deletedAt == null }
        if (snapshot.missing || activeCategories != remoteActiveCategories) {
            putJsonFile(base, token, categoriesPath, "categories.json", JSONArray().apply {
                activeCategories.forEach { category ->
                    put(
                        JSONObject()
                            .put("id", category.id)
                            .put("name", category.name)
                            .put("color", category.color)
                            .put("icon", category.icon)
                            .put("updatedAt", category.updatedAt),
                    )
                }
            }.toString())
        }
        val tombstones = merged.filter { it.deletedAt != null }
        if (tombstones != remoteTombstones || (projectSnapshot.missing && tombstones.isNotEmpty())) {
            if (tombstones.isEmpty()) projectData.remove(categoryTombstonesKey)
            else projectData.put(categoryTombstonesKey, JSONArray().apply {
                tombstones.forEach { category ->
                    put(
                        JSONObject()
                            .put("id", category.id)
                            .put("name", category.name)
                            .put("color", category.color)
                            .put("icon", category.icon)
                            .put("updatedAt", category.updatedAt)
                            .put("deletedAt", category.deletedAt),
                    )
                }
            })
            if (projectData.length() > 0) putProjectData(base, token, projectData)
        }
        return merged
    }

    private fun parseCategoryTombstones(array: JSONArray?): List<TaskCategory> = buildList {
        if (array == null) return@buildList
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").trim()
            val deletedAt = raw.optLong("deletedAt", 0L)
            if (id.isBlank() || deletedAt <= 0L) continue
            add(
                TaskCategory(
                    id = id,
                    name = raw.optString("name", id).ifBlank { id },
                    color = raw.optString("color", "#27AE60").ifBlank { "#27AE60" },
                    icon = raw.optString("icon", ""),
                    updatedAt = raw.optLong("updatedAt", deletedAt),
                    deletedAt = deletedAt,
                ),
            )
        }
    }

    private fun reassignDeletedCategoryTasks(categories: List<TaskCategory>) {
        val deletedIds = categories.filter { it.deletedAt != null }.mapTo(mutableSetOf()) { it.id }
        if (deletedIds.isEmpty()) return
        database.all(includeDeleted = true).filter { !it.deleted && it.categoryId in deletedIds }.forEach { task ->
            database.save(task.copy(categoryId = "life", updatedAt = System.currentTimeMillis(), dirty = true))
        }
    }

    private fun syncProjectMetadata(base: String, token: String) {
        val localProjects = projectStore.all().associateBy { it.id }
        val snapshot = getFile(base, token, projectsPath)
        val projectData = if (snapshot.missing) JSONObject() else JSONObject(snapshot.content)
        if (projectData.has("code") && projectData.has("msg") && projectData.has("data")) {
            error("SiYuan 内核读取项目标签失败：${projectData.optInt("code")}")
        }
        var changed = false
        localProjects.values.forEach { project ->
            if (!projectData.has(project.id) && project.id.startsWith("project_mobile_")) {
                val modifiedAt = project.modifiedAt.takeIf { it > 0L } ?: System.currentTimeMillis()
                val now = java.time.Instant.ofEpochMilli(modifiedAt).toString()
                projectData.put(
                    project.id,
                    JSONObject()
                        .put("id", project.id)
                        .put("title", project.name)
                        .put("name", project.name)
                        .put("status", if (project.archived) "archived" else "active")
                        .put("color", project.color)
                        .put("priority", "none")
                        .put("createdTime", now)
                        .put("updatedTime", now)
                        .put("modifiedAt", modifiedAt)
                        .put("archived", project.archived)
                        .put("sort", project.sort)
                        .put("folderId", project.folderId)
                        .put("tags", project.tags.toJsonArray()),
                )
                changed = true
            }
        }
        val localFilters = filterStore.all(includeDeleted = true)
        val remoteFilters = buildList {
            val array = projectData.optJSONArray(savedFiltersKey) ?: JSONArray()
            for (index in 0 until array.length()) {
                val raw = array.optJSONObject(index) ?: continue
                parseSavedTaskFilter(raw)?.let(::add)
            }
        }
        val mergedFilters = mergeSavedFilters(localFilters, remoteFilters)
        if (mergedFilters != remoteFilters) {
            projectData.put(savedFiltersKey, JSONArray().apply {
                mergedFilters.forEach { put(it.toFilterJson()) }
            })
            changed = true
        }
        filterStore.merge(mergedFilters)
        filterStore.markSynced()
        projectData.keys().forEach { projectId ->
            val projectJson = projectData.optJSONObject(projectId) ?: return@forEach
            val localProject = localProjects[projectId]
            if (localProject != null && localProject.modifiedAt > parseProjectModifiedAt(projectJson)) {
                val modifiedAt = localProject.modifiedAt
                projectJson.put("title", localProject.name)
                    .put("name", localProject.name)
                    .put("color", localProject.color)
                    .put("sort", localProject.sort)
                    .put("folderId", localProject.folderId)
                    .put("archived", localProject.archived)
                    .put("status", if (localProject.archived) "archived" else "active")
                    .put("updatedTime", java.time.Instant.ofEpochMilli(modifiedAt).toString())
                    .put("modifiedAt", modifiedAt)
                changed = true
            }
            val localTags = localProject?.tags.orEmpty()
            val rawTags = projectJson.optJSONArray("tags")
            val remoteTags = parseProjectTags(rawTags)
            val mergedTags = (remoteTags + localTags).distinctBy { it.id }
            val needsLegacyNormalization = rawTags != null && (0 until rawTags.length()).any { index ->
                when (val tag = rawTags.opt(index)) {
                    is String -> true
                    is JSONObject -> tag.optString("id", "").isBlank()
                    else -> false
                }
            }
            if (mergedTags != remoteTags || needsLegacyNormalization) {
                projectJson.put("tags", mergedTags.toJsonArray())
                changed = true
            }
        }
        if (snapshot.missing && projectData.length() == 0) return
        if (changed) putProjectData(base, token, projectData)
    }

    private fun parseProjectModifiedAt(project: JSONObject): Long {
        project.optLong("modifiedAt", project.optLong("updatedAt", 0L)).takeIf { it > 0L }?.let { return it }
        return runCatching { java.time.Instant.parse(project.optString("updatedTime", "")).toEpochMilli() }.getOrDefault(0L)
    }

    private fun getKanbanStatuses(base: String, token: String): List<TaskKanbanStatus>? {
        return try {
            fun parseStatuses(array: JSONArray?, projectId: String = ""): List<TaskKanbanStatus> = buildList {
                if (array == null) return@buildList
                for (index in 0 until array.length()) {
                    val raw = array.optJSONObject(index) ?: continue
                    val id = raw.optString("id", "").takeUnless { it == "null" }.orEmpty()
                    if (id.isBlank()) continue
                    val name = raw.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id }
                    val color = raw.optString("color", "#5479D4").takeUnless { it == "null" }.orEmpty().ifBlank { "#5479D4" }
                    val icon = raw.optString("icon", "").takeUnless { it == "null" }.orEmpty()
                    add(TaskKanbanStatus(id, name, color, icon, raw.optBoolean("isFixed", false), raw.optInt("sort", index * 10), projectId))
                }
            }

            val settingsFile = getFile(base, token, settingsPath)
            val settings = if (settingsFile.missing) JSONObject() else JSONObject(settingsFile.content)
            if (settings.has("code") && settings.has("msg") && settings.has("data")) {
                error("SiYuan 内核读取失败：${settings.optInt("code")}")
            }
            val globalStatuses = parseStatuses(settings.optJSONArray("globalKanbanStatuses"))
                .ifEmpty { TaskKanbanStatus.defaultStatuses }
            val projectsFile = getFile(base, token, projectsPath)
            val projectStatuses = if (projectsFile.missing) emptyList() else {
                val projectData = JSONObject(projectsFile.content)
                if (projectData.has("code") && projectData.has("msg") && projectData.has("data")) {
                    error("SiYuan 内核读取失败：${projectData.optInt("code")}")
                }
                buildList {
                    projectData.keys().forEach { projectId ->
                        val project = projectData.optJSONObject(projectId) ?: return@forEach
                        addAll(parseStatuses(project.optJSONArray("kanbanStatuses"), projectId))
                    }
                }
            }
            (globalStatuses + projectStatuses)
                .distinctBy { it.projectId to it.id }
                .sortedWith(compareBy<TaskKanbanStatus> { it.projectId }.thenBy { it.sort }.thenBy { it.id })
        } catch (_: Exception) {
            null
        }
    }

    private fun getProjectFolders(base: String, token: String): List<ProjectFolder>? {
        return try {
            val file = getFile(base, token, projectFoldersPath)
            if (file.missing) return emptyList()
            val array = JSONArray(file.content)
            buildList {
                for (index in 0 until array.length()) {
                    val raw = array.optJSONObject(index) ?: continue
                    val id = raw.optString("id", "").takeUnless { it == "null" }.orEmpty()
                    if (id.isBlank()) continue
                    add(
                        ProjectFolder(
                            id = id,
                            name = raw.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id },
                            sort = raw.optInt("sort", 0),
                            parentId = raw.optString("parentId", "").takeUnless { it == "null" }.orEmpty(),
                            icon = raw.optString("icon", "📂").takeUnless { it == "null" }.orEmpty().ifBlank { "📂" },
                            collapsed = raw.optBoolean("collapsed", false),
                        ),
                    )
                }
            }.distinctBy { it.id }.sortedWith(compareBy<ProjectFolder> { it.sort }.thenBy { it.name })
        } catch (_: Exception) {
            null
        }
    }

    private fun List<TaskProject>.ensureInbox(): List<TaskProject> =
        if (any { it.id == "inbox" }) this else this + TaskProject.defaultProjects

    private fun getFile(base: String, token: String, path: String): FileSnapshot {
        val connection = request(base, token, "/api/file/getFile", "application/json")
        connection.requestMethod = "POST"
        connection.doOutput = true
        connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")
        connection.outputStream.use {
            it.write(JSONObject().put("path", path).toString().toByteArray(Charsets.UTF_8))
        }
        val status = connection.responseCode
        val bytes = (if (status >= 400 || status == 202) connection.errorStream else connection.inputStream)
            ?.use { it.readBytes() } ?: ByteArray(0)
        connection.disconnect()
        val body = bytes.toString(Charsets.UTF_8)
        if (status == 202 || status == 404) {
            val error = runCatching { JSONObject(body) }.getOrNull()
            if (error?.optInt("code") == 404) return FileSnapshot("", missing = true)
        }
        if (status != 200) error("SiYuan 读取失败：HTTP $status")
        require(body.isNotBlank()) { "SiYuan 返回了空文件，已停止同步以保护本地数据" }
        return FileSnapshot(body, missing = false)
    }

    private fun putRemote(base: String, token: String, json: JSONObject) {
        putJsonFile(base, token, dataPath, "reminder.json", json.toString())
    }

    private fun putProjectData(base: String, token: String, json: JSONObject) {
        putJsonFile(base, token, projectsPath, "project.json", json.toString())
    }

    private fun putJsonFile(base: String, token: String, path: String, filename: String, json: String) {
        val boundary = "----Qinghui${UUID.randomUUID().toString().replace("-", "")}"
        val connection = request(base, token, "/api/file/putFile", "multipart/form-data; boundary=$boundary")
        connection.requestMethod = "POST"
        connection.doOutput = true
        connection.setRequestProperty("Content-Type", "multipart/form-data; boundary=$boundary")
        connection.outputStream.bufferedWriter(Charsets.UTF_8).use { writer ->
            fun field(name: String, value: String) {
                writer.append("--$boundary\r\n")
                writer.append("Content-Disposition: form-data; name=\"$name\"\r\n\r\n")
                writer.append(value).append("\r\n")
            }
            field("path", path)
            field("isDir", "false")
            field("app", "siyuan-plugin-task-note-management")
            writer.append("--$boundary\r\n")
            writer.append("Content-Disposition: form-data; name=\"file\"; filename=\"$filename\"\r\n")
            writer.append("Content-Type: application/json; charset=utf-8\r\n\r\n")
            writer.append(json).append("\r\n")
            writer.append("--$boundary--\r\n")
        }
        val status = connection.responseCode
        val body = (if (status >= 400) connection.errorStream else connection.inputStream)
            ?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
        connection.disconnect()
        if (status !in 200..299) error("SiYuan 写入失败：HTTP $status")
        val response = runCatching { JSONObject(body) }.getOrNull()
        if (response != null && response.optInt("code", 0) != 0) {
            error("SiYuan 未确认保存成功：${response.optInt("code")}")
        }
    }

    private fun request(base: String, token: String, path: String, contentType: String): HttpURLConnection {
        val connection = (URL(base + path).openConnection() as HttpURLConnection).apply {
            connectTimeout = 10_000
            readTimeout = 15_000
            setRequestProperty("Authorization", "Token $token")
            setRequestProperty("Accept", "application/json")
            setRequestProperty("Content-Type", contentType)
        }
        return connection
    }

    private fun canonical(json: JSONObject): String = json.keys().asSequence().toList().sorted().joinToString(",", "{", "}") { key ->
        val value = json.opt(key)
        val normalized = when (value) {
            is JSONObject -> canonical(value)
            is JSONArray -> canonical(value)
            is String -> JSONObject.quote(value)
            else -> value?.toString() ?: "null"
        }
        "\"$key\":$normalized"
    }

    private fun canonical(array: JSONArray): String = (0 until array.length()).joinToString(",", "[", "]") { index ->
        when (val value = array.opt(index)) {
            is JSONObject -> canonical(value)
            is JSONArray -> canonical(value)
            is String -> JSONObject.quote(value)
            else -> value.toString()
        }
    }

    private fun canonical(raw: String): String = runCatching { canonical(JSONObject(raw)) }.getOrDefault(raw)

    private fun backupSnapshot(remote: JSONObject) {
        val directory = File(appContext.filesDir, "siyuan-backups").apply { mkdirs() }
        val timestamp = java.time.format.DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss")
            .withZone(java.time.ZoneId.systemDefault()).format(java.time.Instant.now())
        File(directory, "reminder-$timestamp.json").writeText(remote.toString(2), Charsets.UTF_8)
        directory.listFiles()?.sortedByDescending { it.lastModified() }?.drop(5)?.forEach { it.delete() }
    }
}
