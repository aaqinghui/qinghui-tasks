// Backup/restore envelope (`qinghui.tasks.backup`, version 1) shared by S3 sync and file
// import/export. The payload is the full local state including sync bookkeeping, so restoring on
// another device can continue the same sync chain.
// decode() is strict about format, size limits and duplicate ids, but tolerant when old payloads
// omit fields: deadline/timezone come from previous rows, and allDay is inferred from clock times.
// Harmony counterpart: harmony/entry/src/main/ets/data/TaskBackup.ets.
package com.qinghui.tasks.data

import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.time.Instant

data class BackupOrganizerEntry(val kind: String, val id: String, val data: String, val updatedAt: Long = 0L)

data class TaskBackupPayload(
    val exportedAt: String,
    val tasks: List<Task>,
    val categories: List<TaskCategory>,
    val projects: List<TaskProject>,
    val kanbanStatuses: List<TaskKanbanStatus>,
    val projectFolders: List<ProjectFolder>,
    val taskFilters: List<SavedTaskFilter> = emptyList(),
    val organizer: List<BackupOrganizerEntry> = emptyList(),
)

object TaskBackup {
    const val MIME_TYPE = "application/json"
    // Hard caps reject hostile or corrupt files before allocating unbounded memory.
    const val MAX_BYTES = 25 * 1024 * 1024
    private const val FORMAT = "qinghui.tasks.backup"
    private const val VERSION = 1
    private const val MAX_TASKS = 100_000
    private const val MAX_COLLECTION_ITEMS = 1_000

    fun encode(
        tasks: List<Task>,
        categories: List<TaskCategory>,
        projects: List<TaskProject>,
        kanbanStatuses: List<TaskKanbanStatus>,
        projectFolders: List<ProjectFolder>,
        taskFilters: List<SavedTaskFilter> = emptyList(),
        organizer: List<BackupOrganizerEntry> = emptyList(),
    ): ByteArray {
        // The same caps apply in both directions. Never create an unreadable local or S3 backup.
        require(tasks.size <= MAX_TASKS) { "任务数量超出备份支持范围" }
        require(listOf(categories, projects, kanbanStatuses, projectFolders, taskFilters).all {
            it.size <= MAX_COLLECTION_ITEMS
        }) { "备份元数据数量超出支持范围" }
        require(organizer.size <= MAX_TASKS) { "备份中的组织记录过多" }
        val root = JSONObject()
            .put("format", FORMAT)
            .put("version", VERSION)
            .put("exportedAt", Instant.now().toString())
            .put("tasks", JSONArray().apply { tasks.forEach { put(it.toBackupJson()) } })
            .put("categories", JSONArray().apply { categories.forEach { put(it.toBackupJson()) } })
            .put("projects", JSONArray().apply { projects.forEach { put(it.toBackupJson()) } })
            .put("kanbanStatuses", JSONArray().apply { kanbanStatuses.forEach { put(it.toBackupJson()) } })
            .put("projectFolders", JSONArray().apply { projectFolders.forEach { put(it.toBackupJson()) } })
            .put("taskFilters", JSONArray().apply { taskFilters.forEach { put(it.toFilterJson()) } })
        if (organizer.isNotEmpty()) {
            // New backups carry the generic organizer array; legacy top-level arrays are written
            // too so builds that shipped before the organizer table can still restore.
            root.put("organizer", JSONArray().apply {
                organizer.forEach {
                    put(JSONObject().put("kind", it.kind).put("id", it.id)
                        .put("updatedAt", it.updatedAt).put("data", JSONObject(it.data)))
                }
            })
            putLegacyOrganizer(root, organizer, OrganizerKind.DayPlan, "dayPlans")
            putLegacyOrganizer(root, organizer, OrganizerKind.ListTemplate, "listTemplates")
            putLegacyOrganizer(root, organizer, OrganizerKind.BoardColumns, "boardColumns")
        }
        return root.toString(2).toByteArray(Charsets.UTF_8).also {
            require(it.size <= MAX_BYTES) { "备份文件将超过 25 MB，未写入备份" }
        }
    }

    fun readLimited(input: InputStream): ByteArray {
        // Stream with a running cap so a huge file is rejected before the whole buffer is built.
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
        var total = 0
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            total += count
            require(total <= MAX_BYTES) { "备份文件超过 25 MB，已停止读取" }
            output.write(buffer, 0, count)
        }
        return output.toByteArray()
    }

    fun decode(bytes: ByteArray, previousTasks: Map<String, Task> = emptyMap()): TaskBackupPayload {
        // previousTasks lets a restore keep deadline/timezone values when the file predates those
        // fields; S3 sync passes the local snapshot for the same reason.
        require(bytes.isNotEmpty()) { "备份文件为空" }
        require(bytes.size <= MAX_BYTES) { "备份文件超过 25 MB" }
        val root = JSONObject(bytes.toString(Charsets.UTF_8))
        require(root.optString("format") == FORMAT) { "这不是清辉清单备份文件" }
        require(root.optInt("version", -1) == VERSION) { "暂不支持此备份版本" }
        val tasksArray = root.optJSONArray("tasks") ?: error("备份缺少任务数据")
        val categoriesArray = root.optJSONArray("categories") ?: error("备份缺少分类数据")
        val projectsArray = root.optJSONArray("projects") ?: error("备份缺少项目数据")
        require(tasksArray.length() <= MAX_TASKS) { "任务数量超出支持范围" }
        require(categoriesArray.length() <= MAX_COLLECTION_ITEMS) { "分类数量超出支持范围" }
        require(projectsArray.length() <= MAX_COLLECTION_ITEMS) { "项目数量超出支持范围" }

        val tasks = buildList {
            for (index in 0 until tasksArray.length()) {
                val raw = tasksArray.optJSONObject(index) ?: error("第 ${index + 1} 条任务数据格式错误")
                add(raw.toTask(previousTasks[raw.optString("id")]))
            }
        }
        require(tasks.map { it.id }.distinct().size == tasks.size) { "备份中存在重复的任务 ID" }
        val categories = buildList {
            for (index in 0 until categoriesArray.length()) {
                val raw = categoriesArray.optJSONObject(index) ?: error("第 ${index + 1} 个分类数据格式错误")
                add(raw.toCategory())
            }
        }
        require(categories.map { it.id }.distinct().size == categories.size) { "备份中存在重复的分类 ID" }
        val projects = buildList {
            for (index in 0 until projectsArray.length()) {
                val raw = projectsArray.optJSONObject(index) ?: error("第 ${index + 1} 个项目数据格式错误")
                add(raw.toProject())
            }
        }
        require(projects.map { it.id }.distinct().size == projects.size) { "备份中存在重复的项目 ID" }
        val statusesArray = root.optJSONArray("kanbanStatuses")
        val kanbanStatuses = if (statusesArray == null) TaskKanbanStatus.defaultStatuses else buildList {
            require(statusesArray.length() <= MAX_COLLECTION_ITEMS) { "看板状态数量超出支持范围" }
            for (index in 0 until statusesArray.length()) {
                val raw = statusesArray.optJSONObject(index) ?: error("第 ${index + 1} 个看板状态格式错误")
                add(raw.toKanbanStatus())
            }
        }.ifEmpty { TaskKanbanStatus.defaultStatuses }
        require(kanbanStatuses.map { it.projectId to it.id }.distinct().size == kanbanStatuses.size) { "备份中存在重复的看板状态 ID" }
        val foldersArray = root.optJSONArray("projectFolders")
        val projectFolders = if (foldersArray == null) emptyList() else buildList {
            require(foldersArray.length() <= MAX_COLLECTION_ITEMS) { "文件夹数量超出支持范围" }
            for (index in 0 until foldersArray.length()) {
                val raw = foldersArray.optJSONObject(index) ?: error("第 ${index + 1} 个文件夹格式错误")
                add(raw.toProjectFolder())
            }
        }
        require(projectFolders.map { it.id }.distinct().size == projectFolders.size) { "备份中存在重复的文件夹 ID" }
        val filtersArray = root.optJSONArray("taskFilters")
        val taskFilters = if (filtersArray == null) emptyList() else buildList {
            require(filtersArray.length() <= MAX_COLLECTION_ITEMS) { "筛选器数量超出支持范围" }
            for (index in 0 until filtersArray.length()) {
                val raw = filtersArray.optJSONObject(index) ?: error("第 ${index + 1} 个筛选器格式错误")
                parseSavedTaskFilter(raw)
                    ?.let(::add)
                    ?: error("第 ${index + 1} 个筛选器格式错误")
            }
        }
        require(taskFilters.map { it.id }.distinct().size == taskFilters.size) { "备份中存在重复的筛选器 ID" }
        val organization = decodeOrganizer(root)
        return TaskBackupPayload(
            root.optString("exportedAt"),
            tasks,
            categories,
            projects,
            kanbanStatuses,
            projectFolders,
            taskFilters,
            organization,
        )
    }

    private fun putLegacyOrganizer(
        root: JSONObject,
        organizer: List<BackupOrganizerEntry>,
        kind: OrganizerKind,
        key: String,
    ) {
        val rows = organizer.filter { it.kind == kind.wire }
        if (rows.isEmpty()) return
        root.put(key, JSONArray().apply {
            rows.forEach { put(JSONObject().put("id", it.id).put("data", JSONObject(it.data))) }
        })
    }

    private fun decodeOrganizer(root: JSONObject): List<BackupOrganizerEntry> {
        val entries = mutableListOf<BackupOrganizerEntry>()
        val organizerRows = root.optJSONArray("organizer")
        if (organizerRows != null) {
            require(organizerRows.length() <= MAX_TASKS) { "备份中的组织记录过多" }
            for (index in 0 until organizerRows.length()) {
                val raw = organizerRows.optJSONObject(index) ?: error("第 ${index + 1} 条组织记录格式错误")
                // Unknown kinds are skipped instead of failing so a newer backup stays readable.
                val kind = OrganizerKind.fromWire(raw.optString("kind")) ?: continue
                if (kind !in setOf(OrganizerKind.Tag, OrganizerKind.DayPlan, OrganizerKind.ListTemplate, OrganizerKind.BoardColumns)) continue
                entries += decodeOrganizerEntry(kind, raw)
            }
        }
        for ((key, kind) in listOf(
            "dayPlans" to OrganizerKind.DayPlan,
            "listTemplates" to OrganizerKind.ListTemplate,
            "boardColumns" to OrganizerKind.BoardColumns,
        )) {
            val rows = root.optJSONArray(key) ?: continue
            require(rows.length() <= MAX_TASKS) { "备份中的组织记录过多" }
            for (index in 0 until rows.length()) {
                val raw = rows.optJSONObject(index) ?: error("第 ${index + 1} 条组织记录格式错误")
                entries += decodeOrganizerEntry(kind, raw)
            }
        }
        // The organizer array and the legacy arrays can carry the same row; keep the first.
        return entries.distinctBy { it.kind to it.id }
    }

    private fun decodeOrganizerEntry(kind: OrganizerKind, raw: JSONObject): BackupOrganizerEntry {
        val id = raw.optString("id").takeIf { it.isNotBlank() } ?: error("组织记录缺少 ID")
        val data = raw.optJSONObject("data") ?: error("组织记录缺少数据")
        when (kind) {
            OrganizerKind.Tag -> {
                require(id.length <= 64) { "标签 ID 过长" }
                require(data.optString("projectId").isNotBlank()) { "标签缺少所属清单" }
            }
            OrganizerKind.DayPlan -> {
                java.time.LocalDate.parse(id)
                require(data.optJSONArray("items")?.length()?.let { it <= maxOrganizerItems } == true) {
                    "每日安排超过 500 项"
                }
                require(data.optJSONArray("items")?.length() == data.dayPlanItems().size) {
                    "每日安排有重复或无效的任务引用"
                }
            }
            OrganizerKind.ListTemplate -> data.toListTemplate()
            OrganizerKind.BoardColumns -> data.getJSONArray("columns")
            else -> error("不支持的组织记录")
        }
        return BackupOrganizerEntry(kind.wire, id, data.toString(), raw.optLong("updatedAt", 0L))
    }

    private fun Task.toBackupJson() = JSONObject()
        .put("id", id)
        .put("title", title)
        .put("note", note)
        .put("checklistItemsJson", checklistItemsJson)
        .put("tagIdsJson", tagIdsJson)
        .put("dueDate", dueDate)
        .put("deadlineDate", deadlineDate.ifBlank { JSONObject.NULL })
        .put("dueTime", dueTime)
        .put("endDate", endDate)
        .put("endTime", endTime)
        .put("timezone", timezone)
        .put("allDay", allDay)
        .put("url", url)
        .put("reminderTimesJson", reminderTimesJson)
        .put("repeatJson", repeatJson)
        .put("priority", priority.wireValue)
        .put("kanbanStatus", kanbanStatus)
        .put("categoryId", categoryId)
        .put("projectId", projectId)
        .put("parentId", parentId ?: JSONObject.NULL)
        .put("completed", completed)
        .put("completedAt", completedAt ?: JSONObject.NULL)
        .put("pinned", pinned)
        .put("sortOrder", sortOrder)
        .put("createdAt", createdAt)
        .put("updatedAt", updatedAt)
        .put("dirty", dirty)
        .put("deleted", deleted)
        .put("deletedAt", deletedAt ?: JSONObject.NULL)
        .put("purgedAt", purgedAt ?: JSONObject.NULL)
        .put("restorePending", restorePending)
        .put("conflictRemoteJson", conflictRemoteJson)
        .put("conflictRemoteDeleted", conflictRemoteDeleted)
        .put("remoteJson", remoteJson)
        .put("baselineJson", baselineJson)
        .put("serverVersion", serverVersion)
        .put("serverRevision", serverRevision)
        .put("updatedBy", updatedBy)
        .put("localVersion", localVersion)
        .put("httpRemoteJson", httpRemoteJson)
        .put("httpConflictRemoteJson", httpConflictRemoteJson)
        .put("httpConflictRemoteDeleted", httpConflictRemoteDeleted)

    private fun JSONObject.toTask(previous: Task?): Task {
        val id = optString("id", "")
        val title = optString("title", "")
        require(id.isNotBlank()) { "备份中有任务缺少 ID" }
        require(title.isNotBlank()) { "任务 $id 缺少标题" }
        val remote = runCatching { JSONObject(optString("remoteJson", "")) }.getOrElse { JSONObject() }
        val baseline = runCatching { JSONObject(optString("baselineJson", "")) }.getOrElse { JSONObject() }
        fun legacyString(key: String): String = when {
            remote.has(key) -> remote.optString(key, "").takeUnless { it == "null" }.orEmpty()
            baseline.has(key) -> baseline.optString(key, "").takeUnless { it == "null" }.orEmpty()
            else -> ""
        }
        return Task(
            id = id,
            title = title,
            note = optString("note", ""),
            checklistItemsJson = if (has("checklistItemsJson")) optString("checklistItemsJson", "").takeUnless { it == "null" }.orEmpty()
                else remote.optJSONArray("checklistItems")?.toString() ?: baseline.optJSONArray("checklistItems")?.toString().orEmpty(),
            tagIdsJson = if (has("tagIdsJson")) optString("tagIdsJson", "").takeUnless { it == "null" }.orEmpty()
                else remote.optJSONArray("tagIds")?.toString() ?: baseline.optJSONArray("tagIds")?.toString().orEmpty(),
            dueDate = optString("dueDate", ""),
            // Missing field means a pre-deadline backup: keep what this device already knows.
            deadlineDate = readDeadlineDate(previous?.deadlineDate.orEmpty()),
            dueTime = optString("dueTime", ""),
            endDate = if (has("endDate")) optString("endDate", "").takeUnless { it == "null" }.orEmpty() else legacyString("endDate"),
            endTime = if (has("endTime")) optString("endTime", "").takeUnless { it == "null" }.orEmpty() else legacyString("endTime"),
            timezone = optString("timezone", "").takeUnless { it == "null" }.orEmpty()
                .ifBlank { previous?.timezone.orEmpty() },
            allDay = if (has("allDay") && !isNull("allDay")) optBoolean("allDay")
            // Pre-allDay backups infer the flag from whether a clock time exists.
            else optString("dueTime", "").isBlank() && optString("endTime", "").isBlank(),
            url = if (has("url")) optString("url", "").takeUnless { it == "null" }.orEmpty() else legacyString("url"),
            reminderTimesJson = optString("reminderTimesJson", ""),
            repeatJson = keepLegacyInstanceDeadlines(optString("repeatJson", ""), previous),
            priority = TaskPriority.fromWire(optString("priority", "none")),
            kanbanStatus = if (has("kanbanStatus")) optString("kanbanStatus", "").takeUnless { it == "null" }.orEmpty() else legacyString("kanbanStatus"),
            categoryId = optString("categoryId", "life"),
            projectId = optString("projectId", "inbox"),
            parentId = if (isNull("parentId")) null else optString("parentId").takeIf { it.isNotBlank() },
            completed = optBoolean("completed", false),
            completedAt = if (optBoolean("completed", false)) {
                // Payloads that predate completedAt recover it from the stored remote snapshots;
                // otherwise a restore would silently drop the completion time.
                if (has("completedAt")) taskTimestamp(opt("completedAt"))
                else runCatching { JSONObject(optString("httpRemoteJson")).opt("completedAt") }
                    .getOrNull().let(::taskTimestamp)
                    ?: taskTimestamp(remote.opt("completedTime")) ?: taskTimestamp(baseline.opt("completedTime"))
            } else null,
            pinned = optBoolean("pinned", false),
            // S3-era payloads stored the rank as `sort`; both forms are accepted.
            sortOrder = parseTaskSortOrder(opt("sortOrder")) ?: parseTaskSortOrder(opt("sort")) ?: 0L,
            createdAt = optString("createdAt", "").ifBlank { error("任务 $id 缺少创建时间") },
            updatedAt = optLong("updatedAt", 0L),
            dirty = optBoolean("dirty", true),
            deleted = optBoolean("deleted", false),
            // Older backups only had deleted + updatedAt; keep that as the trash timestamp.
            deletedAt = if (optBoolean("deleted", false)) taskTimestamp(opt("deletedAt")) ?: taskTimestamp(opt("updatedAt")) else null,
            purgedAt = if (optBoolean("deleted", false)) taskTimestamp(opt("purgedAt")) else null,
            restorePending = optBoolean("restorePending", false),
            conflictRemoteJson = optString("conflictRemoteJson", ""),
            conflictRemoteDeleted = optBoolean("conflictRemoteDeleted", false),
            remoteJson = optString("remoteJson", ""),
            baselineJson = optString("baselineJson", ""),
            serverVersion = optLong("serverVersion", 0L),
            serverRevision = optLong("serverRevision", 0L),
            updatedBy = optString("updatedBy", ""),
            // Restoring must not lower the edit counter below the server version it already knows,
            // or the next echo acknowledgement would overwrite the restored content.
            localVersion = maxOf(optLong("localVersion", 0L), optLong("serverVersion", 0L)),
            httpRemoteJson = optString("httpRemoteJson", ""),
            httpConflictRemoteJson = optString("httpConflictRemoteJson", ""),
            httpConflictRemoteDeleted = optBoolean("httpConflictRemoteDeleted", false),
        )
    }

    private fun TaskCategory.toBackupJson() = JSONObject()
        .put("id", id)
        .put("name", name)
        .put("color", color)
        .put("icon", icon)
        .put("updatedAt", updatedAt)
        .put("deletedAt", deletedAt ?: JSONObject.NULL)

    private fun JSONObject.toCategory(): TaskCategory {
        val id = optString("id", "")
        require(id.isNotBlank()) { "备份中有分类缺少 ID" }
        return TaskCategory(
            id = id,
            name = optString("name", id),
            color = optString("color", "#27AE60"),
            icon = optString("icon", ""),
            updatedAt = optLong("updatedAt", 0L),
            deletedAt = if (isNull("deletedAt")) null else optLong("deletedAt").takeIf { it > 0L },
        )
    }

    private fun TaskProject.toBackupJson() = JSONObject()
        .put("id", id)
        .put("name", name)
        .put("color", color)
        .put("sort", sort)
        .put("folderId", folderId)
        .put("tags", tags.toJsonArray())
        .put("modifiedAt", modifiedAt)
        .put("archived", archived)

    private fun JSONObject.toProject(): TaskProject {
        val id = optString("id", "")
        require(id.isNotBlank()) { "备份中有项目缺少 ID" }
        return TaskProject(
            id = id,
            name = optString("name", id),
            color = optString("color", "#5479D4"),
            sort = optInt("sort", 0),
            folderId = optString("folderId", "").takeUnless { it == "null" }.orEmpty(),
            tags = parseProjectTags(optJSONArray("tags")),
            modifiedAt = optLong("modifiedAt", 0L),
            archived = optBoolean("archived", false),
        )
    }

    private fun TaskKanbanStatus.toBackupJson() = JSONObject()
        .put("id", id)
        .put("name", name)
        .put("color", color)
        .put("icon", icon)
        .put("isFixed", isFixed)
        .put("sort", sort)
        .put("projectId", projectId)

    private fun ProjectFolder.toBackupJson() = JSONObject()
        .put("id", id)
        .put("name", name)
        .put("sort", sort)
        .put("parentId", parentId)
        .put("icon", icon)
        .put("collapsed", collapsed)

    private fun JSONObject.toKanbanStatus(): TaskKanbanStatus {
        val id = optString("id", "").takeUnless { it == "null" }.orEmpty()
        require(id.isNotBlank()) { "备份中有看板状态缺少 ID" }
        return TaskKanbanStatus(
            id = id,
            name = optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id },
            color = optString("color", "#5479D4").takeUnless { it == "null" }.orEmpty().ifBlank { "#5479D4" },
            icon = optString("icon", "").takeUnless { it == "null" }.orEmpty(),
            isFixed = optBoolean("isFixed", false),
            sort = optInt("sort", 0),
            projectId = optString("projectId", "").takeUnless { it == "null" }.orEmpty(),
        )
    }

    private fun JSONObject.toProjectFolder(): ProjectFolder {
        val id = optString("id", "").takeUnless { it == "null" }.orEmpty()
        require(id.isNotBlank()) { "备份中有文件夹缺少 ID" }
        return ProjectFolder(
            id = id,
            name = optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id },
            sort = optInt("sort", 0),
            parentId = optString("parentId", "").takeUnless { it == "null" }.orEmpty(),
            icon = optString("icon", "📂").takeUnless { it == "null" }.orEmpty().ifBlank { "📂" },
            collapsed = optBoolean("collapsed", false),
        )
    }
}
