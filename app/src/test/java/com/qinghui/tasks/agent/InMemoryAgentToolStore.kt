package com.qinghui.tasks.agent

/**
 * Deterministic in-memory [AgentToolStore] for tool-executor tests.
 *
 * This is a test double, not a second specification: when production store semantics change,
 * update the assertions here instead of copying production rules into this class.
 */
class InMemoryAgentToolStore(
    projects: List<AgentProject> = listOf(
        AgentProject("inbox", "收集箱"),
        AgentProject("work", "工作"),
    ),
    categories: List<AgentCategory> = listOf(
        AgentCategory("work", "工作"),
        AgentCategory("life", "生活"),
    ),
    tags: List<AgentTag> = emptyList(),
    filters: List<AgentFilter> = emptyList(),
    tasks: Map<String, AgentTask> = emptyMap(),
    operations: Map<String, AgentOperation> = emptyMap(),
    initialRevision: Long = 1,
    externalEvents: List<AgentExternalEvent> = emptyList(),
    private val clock: () -> Long = System::currentTimeMillis,
) : AgentToolStore {
    private val projectItems = projects.toMutableList()
    private val categoryItems = categories.toMutableList()
    private val tagItems = tags.toMutableList()
    private val filterItems = filters.toMutableList()

    val tasks: MutableMap<String, AgentTask> = linkedMapOf<String, AgentTask>().apply { putAll(tasks) }
    val operations: MutableMap<String, AgentOperation> = linkedMapOf<String, AgentOperation>().apply { putAll(operations) }
    val externalEvents: MutableList<AgentExternalEvent> = externalEvents.toMutableList()
    private val purgedTasks = mutableSetOf<String>()

    private var revision: Long = initialRevision

    val currentRevision: Long get() = revision

    override suspend fun metadata(): AgentMetadataSnapshot = snapshotMetadata()

    fun snapshotMetadata(): AgentMetadataSnapshot = AgentMetadataSnapshot(
        revision = revision,
        projects = projectItems.toList(),
        categories = categoryItems.toList(),
        tags = tagItems.toList(),
        filters = filterItems.toList(),
        kanbanStatuses = listOf("doing", "short_term", "long_term", "completed", "abandoned", "done", "review")
            .map { AgentKanbanStatus(it, it) },
    )

    override suspend fun listTasks(query: AgentTaskQuery): AgentTaskPage {
        val filtered = tasks.entries
            .filter { (id, task) ->
                if (query.status == "deleted") {
                    task.deleted && id !in purgedTasks
                } else {
                    !task.deleted
                }
            }
            .map { it.value }
            .filter { query.projectId == null || it.projectId == query.projectId }
            .filter { query.categoryId == null || it.categoryId == query.categoryId }
            .filter {
                when (query.status) {
                    "open" -> !it.completed
                    "completed" -> it.completed
                    else -> true
                }
            }
            .filter { task ->
                task.matchesSearch(query.query.orEmpty(), projectItems, categoryItems)
            }
            .filter { task ->
                if (query.from == null && query.to == null) {
                    true
                } else {
                    val date = task.dueDate ?: task.endDate ?: return@filter false
                    (query.from == null || date >= query.from) &&
                        (query.to == null || date <= query.to)
                }
            }
            .sortedWith(
                compareBy<AgentTask> { it.dueDate ?: "9999-12-31" }
                    .thenBy { if (it.allDay) "00:00" else it.dueTime ?: "99:99" }
                    .thenBy { it.id },
            )
        val includeExternal = query.status == "all" &&
            query.categoryId == null && query.projectId == null
        val external = if (includeExternal) {
            externalEvents
                .filter { event -> event.startDate <= (query.to ?: "9999-12-31") }
                .filter { event -> event.endDate >= (query.from ?: "0000-01-01") }
                .filter { event -> event.matchesSearch(query.query.orEmpty()) }
        } else {
            emptyList()
        }
        val truncated = filtered.size > query.limit
        val externalTruncated = external.size > query.limit
        return AgentTaskPage(
            tasks = filtered.take(query.limit),
            revision = revision,
            truncated = truncated,
            externalEvents = external.take(query.limit),
            externalTruncated = externalTruncated,
            externalStatus = if (includeExternal) "ok" else "not_included",
            externalFrom = query.from.orEmpty(),
            externalTo = query.to.orEmpty(),
        )
    }

    override suspend fun getExternalEvent(id: String): AgentExternalEvent? {
        if (!id.startsWith("external::")) return null
        return externalEvents.firstOrNull { it.id == id }
    }

    override suspend fun getTask(id: String, includeDeleted: Boolean): AgentTask? {
        val task = tasks[id] ?: return null
        return if (includeDeleted || !task.deleted) task else null
    }

    override suspend fun createTask(task: AgentTask): AgentMutation {
        if (tasks.containsKey(task.id)) {
            throw AgentToolFailure("VERSION_CONFLICT", "任务已存在：${task.id}")
        }
        tasks[task.id] = task
        revision += 1
        return AgentMutation(task, revision)
    }

    override suspend fun updateTask(task: AgentTask, expectedVersion: Long): AgentMutation {
        val current = tasks[task.id]
            ?: throw AgentToolFailure("NOT_FOUND", "任务不存在：${task.id}")
        if (current.deleted) {
            throw AgentToolFailure("NOT_FOUND", "任务已删除：${task.id}")
        }
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "任务版本已变化，请重新读取后再试")
        }
        val updated = task.copy(version = current.version + 1)
        tasks[task.id] = updated
        revision += 1
        return AgentMutation(updated, revision)
    }

    override suspend fun deleteTask(taskId: String, expectedVersion: Long): AgentMutation? {
        val current = tasks[taskId] ?: return null
        if (current.deleted) {
            return AgentMutation(current, revision)
        }
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "任务版本已变化，请重新读取后再试")
        }
        val updated = current.copy(
            deleted = true,
            deletedAt = clock(),
            updatedAt = clock(),
            version = current.version + 1,
        )
        tasks[taskId] = updated
        revision += 1
        return AgentMutation(updated, revision)
    }

    override suspend fun getOperation(operationId: String): AgentOperation? = operations[operationId]

    override suspend fun putOperation(operation: AgentOperation) {
        operations[operation.id] = operation
    }

    override suspend fun restoreTask(taskId: String, expectedVersion: Long): AgentMutation {
        val current = tasks[taskId]
            ?: throw AgentToolFailure("NOT_FOUND", "任务不存在：$taskId")
        if (!current.deleted) {
            return AgentMutation(current, revision, replayed = true)
        }
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "任务版本已变化，请重新读取后再试")
        }
        val updated = current.copy(
            deleted = false,
            deletedAt = null,
            updatedAt = clock(),
            version = current.version + 1,
        )
        tasks[taskId] = updated
        revision += 1
        return AgentMutation(updated, revision)
    }

    override suspend fun purgeTask(taskId: String, expectedVersion: Long): AgentMutation {
        val current = tasks[taskId]
            ?: throw AgentToolFailure("NOT_FOUND", "任务不存在：$taskId")
        if (!current.deleted) {
            throw AgentToolFailure("INVALID_ARGUMENT", "任务不在最近删除中")
        }
        if (taskId in purgedTasks) {
            return AgentMutation(current, revision, replayed = true)
        }
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "任务版本已变化，请重新读取后再试")
        }
        val updated = current.copy(updatedAt = clock(), version = current.version + 1)
        tasks[taskId] = updated
        purgedTasks += taskId
        revision += 1
        return AgentMutation(updated, revision)
    }

    override suspend fun createProject(project: AgentProject): AgentProject {
        projectItems += project.copy(version = maxOf(project.version, 1L))
        revision += 1
        return projectItems.last()
    }

    override suspend fun updateProject(project: AgentProject, expectedVersion: Long): AgentProject {
        val index = projectItems.indexOfFirst { it.id == project.id }
        if (index < 0) throw AgentToolFailure("PROJECT_NOT_FOUND", "清单不存在：${project.id}")
        val current = projectItems[index]
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "清单已变化，请重新读取后再试")
        }
        val updated = project.copy(version = current.version + 1)
        projectItems[index] = updated
        revision += 1
        return updated
    }

    override suspend fun createCategory(category: AgentCategory): AgentCategory {
        categoryItems += category.copy(version = maxOf(category.version, 1L))
        revision += 1
        return categoryItems.last()
    }

    override suspend fun updateCategory(category: AgentCategory, expectedVersion: Long): AgentCategory {
        val index = categoryItems.indexOfFirst { it.id == category.id }
        if (index < 0) throw AgentToolFailure("CATEGORY_NOT_FOUND", "分类不存在：${category.id}")
        val current = categoryItems[index]
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "分类已变化，请重新读取后再试")
        }
        val updated = category.copy(version = current.version + 1)
        categoryItems[index] = updated
        revision += 1
        return updated
    }

    override suspend fun deleteCategory(categoryId: String, expectedVersion: Long): Long {
        val current = categoryItems.firstOrNull { it.id == categoryId }
            ?: throw AgentToolFailure("CATEGORY_NOT_FOUND", "分类不存在：$categoryId")
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "分类已变化，请重新读取后再试")
        }
        val inUse = tasks.values.count { !it.deleted && it.categoryId == categoryId }
        if (inUse > 0) {
            throw AgentToolFailure("CATEGORY_IN_USE", "分类仍有 $inUse 个任务，请先改用其他分类")
        }
        categoryItems.removeAll { it.id == categoryId }
        revision += 1
        return revision
    }

    override suspend fun createTag(tag: AgentTag): AgentTag {
        if (projectItems.none { it.id == tag.projectId }) {
            throw AgentToolFailure("PROJECT_NOT_FOUND", "清单不存在：${tag.projectId}")
        }
        tagItems += tag.copy(version = maxOf(tag.version, 1L))
        revision += 1
        return tagItems.last()
    }

    override suspend fun updateTag(tag: AgentTag, expectedVersion: Long): AgentTag {
        val index = tagItems.indexOfFirst { it.id == tag.id }
        if (index < 0) throw AgentToolFailure("TAG_NOT_FOUND", "标签不存在：${tag.id}")
        val current = tagItems[index]
        if (current.projectId != tag.projectId) {
            throw AgentToolFailure("INVALID_ARGUMENT", "标签不能移到其他清单")
        }
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "标签已变化，请重新读取后再试")
        }
        val updated = tag.copy(version = current.version + 1)
        tagItems[index] = updated
        tasks.replaceAll { _, task ->
            if (tag.id in task.tagNames) {
                task.copy(updatedAt = clock(), version = task.version + 1)
            } else {
                task
            }
        }
        revision += 1
        return updated
    }

    override suspend fun deleteTag(tagId: String, expectedVersion: Long): Long {
        val current = tagItems.firstOrNull { it.id == tagId }
            ?: throw AgentToolFailure("TAG_NOT_FOUND", "标签不存在：$tagId")
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "标签已变化，请重新读取后再试")
        }
        tagItems.removeAll { it.id == tagId }
        tasks.replaceAll { _, task ->
            if (current.name in task.tagNames) {
                task.copy(
                    tagNames = task.tagNames - current.name,
                    updatedAt = clock(),
                    version = task.version + 1,
                )
            } else {
                task
            }
        }
        revision += 1
        return revision
    }

    override suspend fun createFilter(filter: AgentFilter): AgentFilter {
        filterItems += filter.copy(version = maxOf(filter.version, 1L))
        revision += 1
        return filterItems.last()
    }

    override suspend fun updateFilter(filter: AgentFilter, expectedVersion: Long): AgentFilter {
        val index = filterItems.indexOfFirst { it.id == filter.id }
        if (index < 0) throw AgentToolFailure("FILTER_NOT_FOUND", "筛选器不存在：${filter.id}")
        val current = filterItems[index]
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "筛选器已变化，请重新读取后再试")
        }
        val updated = filter.copy(version = current.version + 1)
        filterItems[index] = updated
        revision += 1
        return updated
    }

    override suspend fun deleteFilter(filterId: String, expectedVersion: Long): Long {
        val current = filterItems.firstOrNull { it.id == filterId }
            ?: throw AgentToolFailure("FILTER_NOT_FOUND", "筛选器不存在：$filterId")
        if (current.version != expectedVersion) {
            throw AgentToolFailure("VERSION_CONFLICT", "筛选器已变化，请重新读取后再试")
        }
        filterItems.removeAll { it.id == filterId }
        revision += 1
        return revision
    }
}
