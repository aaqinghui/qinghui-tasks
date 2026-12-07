package com.qinghui.tasks.agent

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
    private val clock: () -> Long = System::currentTimeMillis,
) : AgentToolStore {
    private val projectItems = projects.toMutableList()
    private val categoryItems = categories.toMutableList()
    private val tagItems = tags.toMutableList()
    private val filterItems = filters.toMutableList()

    val tasks: MutableMap<String, AgentTask> = linkedMapOf<String, AgentTask>().apply { putAll(tasks) }
    val operations: MutableMap<String, AgentOperation> = linkedMapOf<String, AgentOperation>().apply { putAll(operations) }

    private var revision: Long = initialRevision

    val currentRevision: Long get() = revision

    override suspend fun metadata(): AgentMetadataSnapshot = snapshotMetadata()

    fun snapshotMetadata(): AgentMetadataSnapshot = AgentMetadataSnapshot(
        revision = revision,
        projects = projectItems.toList(),
        categories = categoryItems.toList(),
        tags = tagItems.toList(),
        filters = filterItems.toList(),
    )

    override suspend fun listTasks(query: AgentTaskQuery): AgentTaskPage {
        val filtered = tasks.values
            .filterNot { it.deleted }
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
                val needle = query.query?.trim().orEmpty()
                needle.isEmpty() || task.title.contains(needle, ignoreCase = true) ||
                    task.note.contains(needle, ignoreCase = true)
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
                    .thenBy { it.dueTime ?: "99:99" }
                    .thenBy { it.id },
            )
        val truncated = filtered.size > query.limit
        return AgentTaskPage(
            tasks = filtered.take(query.limit),
            revision = revision,
            truncated = truncated,
        )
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
}
