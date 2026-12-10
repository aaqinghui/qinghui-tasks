package com.qinghui.tasks.agent

import com.qinghui.tasks.interaction.QhControlPolicy

import android.content.Context
import com.qinghui.tasks.TaskFilterStore
import com.qinghui.tasks.data.AgentOperationRecord
import com.qinghui.tasks.data.EXTERNAL_CALENDAR_ID_PREFIX
import com.qinghui.tasks.data.ExternalCalendarCoverage
import com.qinghui.tasks.data.ExternalCalendarStore
import com.qinghui.tasks.data.ExternalEventOccurrence
import com.qinghui.tasks.data.isExternalCalendarWindowCovered
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.OrganizerRepository
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.TaskFilterDateScope
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.toFilterJson
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskProjectStore
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import com.qinghui.tasks.data.Task as DbTask
import com.qinghui.tasks.notifications.NotificationScheduler

/**
 * Production Agent tool store backed by the task database and organizer stores.
 *
 * Local revision tokens are opaque to the model. Android uses [Task.updatedAt] because the domain
 * model has no separate local version field; Harmony uses its native task version. Both reject a
 * stale write and never overwrite a newer task silently. Task writes mark rows dirty for sync,
 * external calendar events stay in their own read-only cache. Harmony counterpart:
 * harmony/entry/src/main/ets/agent/TaskRepositoryAgentToolStore.ets.
 */
class TaskDatabaseAgentToolStore(
    context: Context,
    private val tasks: TaskRepository,
) : AgentToolStore {
    private val appContext = context.applicationContext
    private val projectStore = TaskProjectStore(appContext)
    private val categoryStore = TaskCategoryStore(appContext)
    private val filterStore = TaskFilterStore(appContext)
    private val kanbanStatusStore = com.qinghui.tasks.sync.TaskKanbanStatusStore(appContext)

    override suspend fun metadata(): AgentMetadataSnapshot {
        val projects = projectStore.all()
        val categories = categoryStore.active()
        val filters = filterStore.all()
        val tagVersions = tagVersions()
        val tags = projects.flatMap { project ->
            project.tags.map { tag ->
                AgentTag(
                    id = tag.id,
                    projectId = project.id,
                    name = tag.name,
                    color = tag.color,
                    version = tagVersions[tag.id] ?: 1L,
                )
            }
        }.distinctBy { it.id }
        return AgentMetadataSnapshot(
            revision = metadataRevision(projects, categories, filters),
            projects = projects.map { it.toAgentProject() },
            categories = categories.map { it.toAgentCategory() },
            tags = tags,
            filters = filters.map { it.toAgentFilter() },
            kanbanStatuses = kanbanStatusStore.all().map { status ->
                AgentKanbanStatus(
                    id = status.id,
                    name = status.name,
                    projectId = status.projectId,
                    color = status.color,
                    sort = status.sort,
                )
            },
        )
    }

    /**
     * Lists tasks and merges the external projection for the default all-status query unless a
     * list/category filter is set; keyword and date windows still apply to both halves.
     * `revision` is max(metadata revision, newest task updatedAt); external events never move it.
     */
    override suspend fun listTasks(query: AgentTaskQuery): AgentTaskPage {
        val metadata = metadata()
        val includeDeleted = query.status == "deleted"
        val all = tasks.all(includeDeleted = includeDeleted)
        val filtered = all.asSequence()
            .filter { task ->
                when (query.status) {
                    "deleted" -> task.deleted && task.purgedAt == null
                    "completed" -> !task.deleted && task.completed
                    "open" -> !task.deleted && !task.completed
                    else -> !task.deleted
                }
            }
            .filter { task -> query.projectId == null || task.projectId == query.projectId }
            .filter { task -> query.categoryId == null || task.categoryId == query.categoryId }
            .filter { task -> query.from == null || (task.scheduleDate.isNotBlank() && task.scheduleDate >= query.from) }
            .filter { task -> query.to == null || (task.scheduleDate.isNotBlank() && task.scheduleDate <= query.to) }
            .map { it.toAgentTask(metadata) }
            .filter { it.matchesSearch(query.query.orEmpty(), metadata.projects, metadata.categories) }
            .toList()
        val limited = filtered.take(query.limit)
        val external = externalEvents(query)
        return AgentTaskPage(
            tasks = limited,
            revision = maxOf(metadata.revision, filtered.maxOfOrNull { it.updatedAt } ?: 0L),
            truncated = filtered.size > limited.size,
            externalEvents = external.events,
            externalTruncated = external.truncated,
            externalStatus = external.status,
            externalFrom = external.from,
            externalTo = external.to,
            externalReason = external.reason,
            externalFetchedAt = external.fetchedAt,
            externalCoverageFrom = external.coverageFrom,
            externalCoverageTo = external.coverageTo,
            warnings = external.warnings,
        )
    }

    /**
     * Resolves `external::<id>` against the separate calendar cache. Returns null when the id has
     * no prefix, the cache database has never been created, or the event is gone.
     */
    override suspend fun getExternalEvent(id: String): AgentExternalEvent? = withContext(Dispatchers.IO) {
        val rawId = id.removePrefix(EXTERNAL_CALENDAR_ID_PREFIX)
        if (rawId.isEmpty() || rawId == id) return@withContext null
        if (!appContext.getDatabasePath(ExternalCalendarStore.DATABASE_NAME).exists()) {
            return@withContext null
        }
        val store = ExternalCalendarStore(appContext)
        try {
            store.event(rawId)?.toAgentExternalEvent()
        } finally {
            store.close()
        }
    }

    override suspend fun getTask(id: String, includeDeleted: Boolean): AgentTask? {
        val task = tasks.agentTask(id) ?: return null
        // Deleted rows are only reachable through tools that explicitly opt in (restore/purge).
        if (task.deleted && !includeDeleted) return null
        return task.toAgentTask(metadata())
    }

    /** Idempotent by deterministic id: an existing live row is returned as [AgentMutation.replayed]. */
    override suspend fun createTask(task: AgentTask): AgentMutation {
        val metadata = metadata()
        val existing = tasks.agentTask(task.id)
        if (existing != null && !existing.deleted) {
            return AgentMutation(existing.toAgentTask(metadata), metadata.revision, replayed = true)
        }
        val saved = tasks.insertAgentTask(task.toDbTask(metadata, existing = null))
        NotificationScheduler.schedule(appContext, saved)
        return AgentMutation(saved.toAgentTask(metadata), metadata.revision)
    }

    /** Applies the version check inside the repository transaction; null means a stale version. */
    override suspend fun updateTask(task: AgentTask, expectedVersion: Long): AgentMutation {
        val metadata = metadata()
        val saved = tasks.updateAgentTask(task.id, expectedVersion) { current ->
            task.toDbTask(metadata, existing = current)
        } ?: throw AgentToolFailure(QhControlPolicy.agentConflictCode, "任务已变化，请重新读取后再试")
        NotificationScheduler.schedule(appContext, saved)
        return AgentMutation(saved.toAgentTask(metadata), metadata.revision)
    }

    /** Soft delete (trash); null means the row disappeared or the version no longer matches. */
    override suspend fun deleteTask(taskId: String, expectedVersion: Long): AgentMutation? {
        val metadata = metadata()
        val deleted = tasks.deleteAgentTask(taskId, expectedVersion)
            ?: return null
        NotificationScheduler.cancel(appContext, deleted.id)
        return AgentMutation(deleted.toAgentTask(metadata), metadata.revision)
    }

    /**
     * Restores into the original list when it still exists and is not archived, otherwise into
     * inbox. Purged rows are not recoverable and report INVALID_ARGUMENT.
     */
    override suspend fun restoreTask(taskId: String, expectedVersion: Long): AgentMutation {
        val metadata = metadata()
        val current = tasks.agentTask(taskId)
            ?: throw AgentToolFailure("NOT_FOUND", "任务不存在：$taskId")
        val agentTask = current.toAgentTask(metadata)
        if (!current.deleted) {
            return AgentMutation(agentTask, metadata.revision, replayed = true)
        }
        if (current.purgedAt != null) {
            throw AgentToolFailure("INVALID_ARGUMENT", "任务已彻底删除，无法恢复")
        }
        if (current.title.isBlank()) {
            throw AgentToolFailure("INVALID_ARGUMENT", "任务没有可恢复的标题")
        }
        if (agentTask.version != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "任务版本已变化，请重新读取后再试")
        }
        val project = projectStore.all().firstOrNull { it.id == current.projectId && !it.archived }
            // An archived/deleted list must not receive new visible tasks, so fall back to inbox.
            ?: projectStore.all().first { it.id == "inbox" }
        val restored = tasks.restore(taskId, project)
        NotificationScheduler.schedule(appContext, restored)
        val nextMetadata = metadata()
        return AgentMutation(restored.toAgentTask(nextMetadata), nextMetadata.revision)
    }

    /** Tombstones a trashed row; repeating the purge is a replay, not an error. */
    override suspend fun purgeTask(taskId: String, expectedVersion: Long): AgentMutation {
        val metadata = metadata()
        val current = tasks.agentTask(taskId)
            ?: throw AgentToolFailure("NOT_FOUND", "任务不存在：$taskId")
        val agentTask = current.toAgentTask(metadata)
        if (!current.deleted) {
            throw AgentToolFailure("INVALID_ARGUMENT", "任务不在最近删除中")
        }
        if (current.purgedAt != null) {
            return AgentMutation(agentTask, metadata.revision, replayed = true)
        }
        if (agentTask.version != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "任务版本已变化，请重新读取后再试")
        }
        val purged = tasks.purgeFromTrash(listOf(taskId)).firstOrNull()
            ?: throw AgentToolFailure(QhControlPolicy.agentConflictCode, "任务版本已变化，请重新读取后再试")
        NotificationScheduler.cancel(appContext, purged.id)
        val nextMetadata = metadata()
        return AgentMutation(purged.toAgentTask(nextMetadata), nextMetadata.revision)
    }

    override suspend fun createProject(project: AgentProject): AgentProject {
        val existing = projectStore.all()
        val created = TaskProject(
            id = project.id.ifBlank { "project_agent_${UUID.randomUUID()}" },
            name = project.name.trim(),
            color = project.color,
            sort = (existing.filterNot { it.id == "inbox" }.maxOfOrNull { it.sort } ?: 0) + 10,
            modifiedAt = System.currentTimeMillis(),
        )
        OrganizerRepository(appContext).saveProject(TaskWorkspace.generation.value, created)
        return created.toAgentProject()
    }

    override suspend fun updateProject(project: AgentProject, expectedVersion: Long): AgentProject {
        val current = projectStore.all().firstOrNull { it.id == project.id && it.id != "inbox" }
            ?: throw AgentToolFailure("PROJECT_NOT_FOUND", "清单不存在：${project.id}")
        if (current.modifiedAt.coerceAtLeast(1L) != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "清单已变化，请重新读取后再试")
        }
        val updated = current.copy(
            name = project.name.trim(),
            color = project.color,
            archived = project.archived,
            modifiedAt = maxOf(System.currentTimeMillis(), current.modifiedAt + 1),
        )
        OrganizerRepository(appContext).saveProject(TaskWorkspace.generation.value, updated)
        return updated.toAgentProject()
    }

    override suspend fun createCategory(category: AgentCategory): AgentCategory {
        val created = TaskCategory(
            id = category.id.ifBlank { "category_agent_${UUID.randomUUID()}" },
            name = category.name.trim(),
            color = category.color,
            icon = category.icon,
            updatedAt = maxOf(System.currentTimeMillis(), 1L),
        )
        categoryStore.save(categoryStore.all() + created, markDirty = true)
        return created.toAgentCategory()
    }

    override suspend fun updateCategory(category: AgentCategory, expectedVersion: Long): AgentCategory {
        val current = categoryStore.active().firstOrNull { it.id == category.id }
            ?: throw AgentToolFailure("CATEGORY_NOT_FOUND", "分类不存在：${category.id}")
        if (current.updatedAt.coerceAtLeast(1L) != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "分类已变化，请重新读取后再试")
        }
        val updated = current.copy(
            name = category.name.trim(),
            color = category.color,
            icon = category.icon,
            updatedAt = maxOf(System.currentTimeMillis(), current.updatedAt + 1),
        )
        categoryStore.save(
            categoryStore.all().map { if (it.id == updated.id) updated else it },
            markDirty = true,
        )
        return updated.toAgentCategory()
    }

    override suspend fun deleteCategory(categoryId: String, expectedVersion: Long): Long {
        val current = categoryStore.active().firstOrNull { it.id == categoryId }
            ?: throw AgentToolFailure("CATEGORY_NOT_FOUND", "分类不存在：$categoryId")
        if (current.updatedAt.coerceAtLeast(1L) != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "分类已变化，请重新读取后再试")
        }
        val inUse = tasks.all().count { !it.deleted && it.categoryId == categoryId }
        if (inUse > 0) {
            throw AgentToolFailure("CATEGORY_IN_USE", "分类「${current.name}」仍有 $inUse 个任务，请先改用其他分类")
        }
        val now = maxOf(System.currentTimeMillis(), current.updatedAt + 1)
        categoryStore.save(
            categoryStore.all().map {
                if (it.id == categoryId) it.copy(updatedAt = now, deletedAt = now) else it
            },
            markDirty = true,
        )
        return metadata().revision
    }

    override suspend fun createTag(tag: AgentTag): AgentTag {
        val created = ProjectTag(
            id = tag.id.ifBlank { "tag_agent_${UUID.randomUUID()}" },
            name = tag.name.trim(),
            color = tag.color,
        )
        OrganizerRepository(appContext).saveTags(
            TaskWorkspace.generation.value,
            tag.projectId,
            listOf(created),
        )
        return metadata().tags.firstOrNull { it.id == created.id }
            ?: throw AgentToolFailure("INTERNAL", "标签保存后读取失败")
    }

    override suspend fun updateTag(tag: AgentTag, expectedVersion: Long): AgentTag {
        val current = metadata().tags.firstOrNull { it.id == tag.id }
            ?: throw AgentToolFailure("TAG_NOT_FOUND", "标签不存在：${tag.id}")
        if (current.projectId != tag.projectId) {
            throw AgentToolFailure("INVALID_ARGUMENT", "标签不能移到其他清单")
        }
        if (current.version != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "标签已变化，请重新读取后再试")
        }
        OrganizerRepository(appContext).saveTags(
            TaskWorkspace.generation.value,
            current.projectId,
            listOf(ProjectTag(current.id, tag.name.trim(), tag.color)),
        )
        return metadata().tags.firstOrNull { it.id == current.id }
            ?: throw AgentToolFailure("INTERNAL", "标签保存后读取失败")
    }

    override suspend fun deleteTag(tagId: String, expectedVersion: Long): Long {
        val current = metadata().tags.firstOrNull { it.id == tagId }
            ?: throw AgentToolFailure("TAG_NOT_FOUND", "标签不存在：$tagId")
        if (current.version != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "标签已变化，请重新读取后再试")
        }
        OrganizerRepository(appContext).hideTag(
            TaskWorkspace.generation.value,
            current.projectId,
            ProjectTag(current.id, current.name, current.color),
        )
        val now = System.currentTimeMillis()
        val changed = tasks.all().filter { !it.deleted && tagId in TaskTagIds.decode(it.tagIdsJson) }.map {
            it.copy(
                tagIdsJson = TaskTagIds.encode(TaskTagIds.decode(it.tagIdsJson) - tagId),
                updatedAt = now,
                dirty = true,
            )
        }
        if (changed.isNotEmpty()) {
            tasks.upsertAll(changed)
        }
        return metadata().revision
    }

    override suspend fun createFilter(filter: AgentFilter): AgentFilter {
        val created = filterStore.storeDefinition(null, filter.name, filter.criteria.toFilterCriteria(), filter.id)
            ?: throw AgentToolFailure("INTERNAL", "筛选器保存失败")
        return created.toAgentFilter()
    }

    override suspend fun updateFilter(filter: AgentFilter, expectedVersion: Long): AgentFilter {
        val current = filterStore.all().firstOrNull { it.id == filter.id }
            ?: throw AgentToolFailure("FILTER_NOT_FOUND", "筛选器不存在：${filter.id}")
        if (current.version.coerceAtLeast(1L) != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "筛选器已变化，请重新读取后再试")
        }
        val updated = filterStore.storeDefinition(
            current,
            filter.name,
            filter.criteria.toFilterCriteria(),
        ) ?: throw AgentToolFailure(QhControlPolicy.agentConflictCode, "筛选器已变化，请重新读取后再试")
        return updated.toAgentFilter()
    }

    override suspend fun deleteFilter(filterId: String, expectedVersion: Long): Long {
        val current = filterStore.all().firstOrNull { it.id == filterId }
            ?: throw AgentToolFailure("FILTER_NOT_FOUND", "筛选器不存在：$filterId")
        if (current.version.coerceAtLeast(1L) != expectedVersion) {
            throw AgentToolFailure(QhControlPolicy.agentConflictCode, "筛选器已变化，请重新读取后再试")
        }
        filterStore.delete(current)
        return metadata().revision
    }

    override suspend fun getOperation(operationId: String): AgentOperation? {
        val record = tasks.agentOperation(operationId) ?: return null
        return record.toAgentOperation()
    }

    override suspend fun putOperation(operation: AgentOperation) {
        // Preserve the original createdAt when a PENDING row is completed by the same operation.
        val createdAt = tasks.agentOperation(operation.id)?.createdAt ?: operation.createdAt
        tasks.putAgentOperation(operation.toRecord(createdAt))
    }

    /** Opaque revision for the whole metadata snapshot; derived from each store's edit time. */
    private fun metadataRevision(
        projects: List<TaskProject>,
        categories: List<TaskCategory>,
        filters: List<SavedTaskFilter>,
    ): Long = maxOf(
        1L,
        projects.maxOfOrNull { it.modifiedAt } ?: 0L,
        categories.maxOfOrNull { it.updatedAt } ?: 0L,
        filters.maxOfOrNull { it.updatedAt } ?: 0L,
    )

    /** Organizer edits bump `editedAt`; combine it with the synced version so a local edit
     * invalidates older expectedVersion values. Legacy-only tags fall back to version 1. */
    private fun tagVersions(): Map<String, Long> = TaskDatabase(appContext).use { database ->
        database.organizer().rows(OrganizerKind.Tag).associate { row ->
            row.key.id to maxOf(row.snapshot.version, row.editedAt, 1L)
        }
    }

    private fun Map<String, Any?>.toFilterCriteria(): TaskFilterCriteria {
        val allowed = setOf("projectId", "categoryId", "tagId", "priority", "dateScope", "includeCompleted")
        val unknown = keys - allowed
        if (unknown.isNotEmpty()) {
            throw AgentToolFailure("INVALID_ARGUMENT", "不支持的筛选条件：${unknown.joinToString()}")
        }
        fun stringValue(key: String): String? = this[key]?.let {
            it as? String ?: throw AgentToolFailure("INVALID_ARGUMENT", "$key 必须是字符串")
        }
        val dateScope = stringValue("dateScope") ?: TaskFilterDateScope.All.name
        val scope = TaskFilterDateScope.entries.firstOrNull { it.name == dateScope }
            ?: throw AgentToolFailure("INVALID_ARGUMENT", "dateScope 不合法")
        val includeCompleted = this["includeCompleted"]?.let {
            it as? Boolean ?: throw AgentToolFailure("INVALID_ARGUMENT", "includeCompleted 必须是布尔值")
        } ?: false
        return TaskFilterCriteria(
            projectId = stringValue("projectId") ?: "全部",
            categoryId = stringValue("categoryId") ?: "全部",
            tagId = stringValue("tagId") ?: "全部",
            priority = stringValue("priority") ?: "全部",
            dateScope = scope,
            includeCompleted = includeCompleted,
        )
    }

    private fun TaskProject.toAgentProject() = AgentProject(
        id = id,
        name = name,
        color = color,
        archived = archived,
        version = modifiedAt.coerceAtLeast(1L),
    )

    private fun TaskCategory.toAgentCategory() = AgentCategory(
        id = id,
        name = name,
        color = color,
        icon = icon,
        version = updatedAt.coerceAtLeast(1L),
    )

    private fun SavedTaskFilter.toAgentFilter() = AgentFilter(
        id = id,
        name = name,
        criteria = jsonToMap(criteria.toFilterJson()),
        version = version.coerceAtLeast(1L),
    )

    private fun Task.toAgentTask(metadata: AgentMetadataSnapshot): AgentTask {
        val projectTags = metadata.projects
            .firstOrNull { it.id == projectId }
            ?.let { project -> metadata.tags.filter { it.projectId == project.id } }
            .orEmpty()
        val tagNames = TaskTagIds.decode(tagIdsJson).mapNotNull { id ->
            projectTags.firstOrNull { it.id == id }?.name
        }
        return AgentTask(
            id = id,
            title = title,
            note = note,
            url = url.takeIf { it.isNotBlank() },
            projectId = projectId,
            categoryId = categoryId.takeIf { it.isNotBlank() },
            priority = priority.wireValue,
            pinned = pinned,
            completed = completed,
            status = when {
                completed -> "completed"
                isAbandoned -> "abandoned"
                else -> "open"
            },
            dueDate = dueDate.takeIf { it.isNotBlank() },
            dueTime = dueTime.takeIf { it.isNotBlank() },
            endDate = endDate.takeIf { it.isNotBlank() },
            endTime = endTime.takeIf { it.isNotBlank() },
            deadlineDate = deadlineDate.takeIf { it.isNotBlank() },
            timezone = timezone,
            allDay = allDay,
            parentId = parentId?.takeIf { it.isNotBlank() },
            checklistItems = checklistItems.map { item ->
                AgentChecklistItem(
                    id = item.id,
                    title = item.title,
                    completed = item.completed,
                )
            },
            kanbanStatus = kanbanStatus,
            sortOrder = sortOrder,
            tagNames = tagNames,
            reminderTimes = decodeStringList(reminderTimesJson),
            repeat = repeatJson.takeIf { it.isNotBlank() }?.let { jsonToMap(JSONObject(it)) },
            // The local revision token handed to the model; it must change on every write.
            version = updatedAt,
            createdAt = parseInstant(createdAt) ?: updatedAt,
            updatedAt = updatedAt,
            completedAt = completedAt,
            deleted = deleted,
            deletedAt = deletedAt,
        )
    }

    private fun AgentTask.toDbTask(metadata: AgentMetadataSnapshot, existing: Task?): DbTask {
        val projectTags = metadata.tags.filter { it.projectId == projectId }
        val tagIds = tagNames.mapNotNull { name ->
            projectTags.firstOrNull { it.name == name }?.id
        }
        val unknown = tagNames.filterNot { name -> projectTags.any { it.name == name } }
        if (unknown.isNotEmpty()) {
            // Unknown names are rejected instead of created so a typo cannot mint metadata.
            throw AgentToolFailure(
                "TAG_NOT_FOUND",
                "项目中不存在标签：${unknown.joinToString("、")}",
            )
        }
        val base = existing ?: DbTask(
            id = id.ifBlank { UUID.randomUUID().toString() },
            title = title,
            createdAt = Instant.ofEpochMilli(createdAt).toString(),
        )
        return base.copy(
            title = title,
            note = note,
            url = url.orEmpty(),
            projectId = projectId,
            categoryId = categoryId?.takeIf { it.isNotBlank() } ?: "life",
            tagIdsJson = TaskTagIds.encode(tagIds),
            dueDate = dueDate.orEmpty(),
            dueTime = dueTime.orEmpty(),
            endDate = endDate.orEmpty(),
            endTime = endTime.orEmpty(),
            deadlineDate = deadlineDate.orEmpty(),
            timezone = timezone.ifBlank { base.timezone },
            allDay = allDay,
            priority = com.qinghui.tasks.data.TaskPriority.fromWire(priority),
            pinned = pinned,
            completed = completed,
            completedAt = completedAt,
            parentId = parentId?.takeIf { it.isNotBlank() },
            checklistItemsJson = TaskChecklistItems.encode(
                checklistItems.map { item ->
                    TaskChecklistItem(id = item.id, title = item.title, completed = item.completed)
                },
            ),
            kanbanStatus = kanbanStatus,
            sortOrder = sortOrder,
            reminderTimesJson = if (reminderTimes.isEmpty()) "" else JSONArray(reminderTimes).toString(),
            repeatJson = repeat?.let { mapToJson(it).toString() }.orEmpty(),
            updatedAt = maxOf(updatedAt, System.currentTimeMillis()),
            dirty = true,
            // Keep the existing trash flag: task_update must not silently undelete a row.
            deleted = existing?.deleted ?: false,
        )
    }

    private fun AgentOperationRecord.toAgentOperation() = AgentOperation(
        id = id,
        tool = tool,
        status = when (status) {
            AgentOperationRecord.DONE -> AgentOperationStatus.DONE
            else -> AgentOperationStatus.PENDING
        },
        taskId = taskId.takeIf { it.isNotBlank() },
        expectedVersion = expectedVersion,
        intent = intentJson.takeIf { it.isNotBlank() }?.let { jsonToMap(JSONObject(it)) }.orEmpty(),
        result = resultJson.takeIf { it.isNotBlank() }?.let { jsonToMap(JSONObject(it)) },
        error = error.takeIf { it.isNotBlank() },
        updatedAt = updatedAt,
    )

    private fun AgentOperation.toRecord(createdAt: Long) = AgentOperationRecord(
        id = id,
        tool = tool,
        status = when (status) {
            AgentOperationStatus.DONE -> AgentOperationRecord.DONE
            else -> AgentOperationRecord.PENDING
        },
        taskId = taskId.orEmpty(),
        expectedVersion = expectedVersion,
        intentJson = if (intent.isEmpty()) "" else mapToJson(intent).toString(),
        resultJson = result?.let { mapToJson(it).toString() }.orEmpty(),
        error = error.orEmpty(),
        createdAt = createdAt,
        updatedAt = updatedAt,
    )

    private fun parseInstant(raw: String): Long? =
        runCatching { Instant.parse(raw).toEpochMilli() }.getOrNull()

    private fun decodeStringList(raw: String): List<String> = runCatching {
        val array = JSONArray(raw)
        buildList {
            for (index in 0 until array.length()) {
                val value = array.optString(index, "").trim()
                if (value.isNotEmpty()) add(value)
            }
        }
    }.getOrDefault(emptyList())

    private fun jsonToMap(json: JSONObject): Map<String, Any?> = buildMap {
        val keys = json.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            put(key, jsonValue(json.opt(key)))
        }
    }

    private fun jsonValue(value: Any?): Any? = when (value) {
        null, JSONObject.NULL -> null
        is JSONObject -> jsonToMap(value)
        is JSONArray -> buildList {
            for (index in 0 until value.length()) add(jsonValue(value.opt(index)))
        }
        else -> value
    }

    private fun mapToJson(map: Map<String, Any?>): JSONObject = JSONObject().apply {
        map.forEach { (key, value) -> put(key, toJsonValue(value)) }
    }

    private fun toJsonValue(value: Any?): Any = when (value) {
        null -> JSONObject.NULL
        is Map<*, *> -> JSONObject().apply {
            value.forEach { (key, item) -> put(key.toString(), toJsonValue(item)) }
        }
        is List<*> -> JSONArray().apply { value.forEach { put(toJsonValue(it)) } }
        else -> value
    }

    /** External events only join the default all-status query without list or category narrowing. */
    private fun includeExternalEvents(query: AgentTaskQuery): Boolean =
        query.status == "all" && query.projectId == null && query.categoryId == null

    private suspend fun externalEvents(query: AgentTaskQuery): ExternalAgentEventResult =
        withContext(Dispatchers.IO) {
            val today = LocalDate.now()
            val from = query.from ?: today.minusDays(30).toString()
            val to = query.to ?: today.plusDays(90).toString()
            if (!includeExternalEvents(query)) {
                return@withContext ExternalAgentEventResult(
                    status = "not_included",
                    from = from,
                    to = to,
                    reason = "当前清单、分类或状态筛选不包含外部日程。",
                )
            }
            if (!appContext.getDatabasePath(ExternalCalendarStore.DATABASE_NAME).exists()) {
                return@withContext ExternalAgentEventResult(
                    status = "not_configured",
                    from = from,
                    to = to,
                    reason = "尚未配置外部日历。",
                )
            }
            val store = ExternalCalendarStore(appContext)
            try {
                val subscriptions = store.subscriptions().filter { it.enabled }
                if (subscriptions.isEmpty()) {
                    return@withContext ExternalAgentEventResult(
                        status = "not_configured",
                        from = from,
                        to = to,
                        reason = "没有启用的外部日历订阅。",
                    )
                }
                val matched = store.events(from, to)
                    .asSequence()
                    .map { it.toAgentExternalEvent() }
                    .filter { it.matchesSearch(query.query.orEmpty()) }
                    .sortedWith(
                        compareBy<AgentExternalEvent> { it.startDate }
                            .thenBy { if (it.allDay) "00:00" else it.startTime.ifBlank { "99:99" } }
                            .thenBy { it.title },
                    )
                    .toList()
                val coverage = store.coverage()
                val covered = isExternalCalendarWindowCovered(coverage, from, to)
                val syncing = subscriptions.all { it.lastSyncedAt.isBlank() }
                // First sync has no coverage yet; callers should retry instead of trusting an empty cache.
                val cacheMiss = !covered && !syncing
                val reason = when {
                    cacheMiss -> "外部日历缓存未覆盖查询范围，结果可能不完整。"
                    syncing -> "外部日历正在首次同步。"
                    else -> ""
                }
                ExternalAgentEventResult(
                    events = matched.take(query.limit),
                    truncated = matched.size > query.limit,
                    status = when {
                        cacheMiss -> "cache_miss"
                        syncing -> "syncing"
                        else -> "ok"
                    },
                    from = from,
                    to = to,
                    reason = reason,
                    fetchedAt = subscriptions.mapNotNull { it.lastSyncedAt.takeIf(String::isNotBlank) }.maxOrNull().orEmpty(),
                    coverageFrom = coverage.minOfOrNull(ExternalCalendarCoverage::from).orEmpty(),
                    coverageTo = coverage.maxOfOrNull(ExternalCalendarCoverage::to).orEmpty(),
                    warnings = if (cacheMiss) listOf(reason) else emptyList(),
                )
            } catch (_: Exception) {
                ExternalAgentEventResult(
                    status = "error",
                    from = from,
                    to = to,
                    reason = "外部日历读取失败。",
                    warnings = listOf("外部日历读取失败，本次结果只包含清辉任务。"),
                )
            } finally {
                store.close()
            }
        }
}

private data class ExternalAgentEventResult(
    val events: List<AgentExternalEvent> = emptyList(),
    val truncated: Boolean = false,
    val status: String,
    val from: String,
    val to: String,
    val reason: String = "",
    val fetchedAt: String = "",
    val coverageFrom: String = "",
    val coverageTo: String = "",
    val warnings: List<String> = emptyList(),
)

private fun ExternalEventOccurrence.toAgentExternalEvent(): AgentExternalEvent = AgentExternalEvent(
    // Prefix is the read-only marker shared with the Agent executor; never strip it for task writes.
    id = EXTERNAL_CALENDAR_ID_PREFIX + id,
    title = title.ifBlank { "未命名日程" },
    description = description,
    location = location,
    startDate = startDate,
    endDate = endDate,
    startTime = startTime,
    endTime = endTime,
    allDay = allDay,
    timezone = timezone,
    status = status,
    sourceName = sourceName,
    calendarName = calendarName,
    calendarColor = calendarColor,
    recurring = recurring,
    url = url,
)
