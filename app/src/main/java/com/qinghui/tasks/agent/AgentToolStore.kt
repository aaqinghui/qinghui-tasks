package com.qinghui.tasks.agent

/**
 * Storage boundary for agent tools. Mutations take an opaque, locally meaningful
 * [expectedVersion] and must reject a stale value with `QhControlPolicy.agentConflictCode`; writes
 * are idempotent per deterministic id. Implementations must never expose external calendar events
 * as tasks. Production: [TaskDatabaseAgentToolStore]; Harmony:
 * harmony/entry/src/main/ets/agent/AgentToolStore.ets.
 */
interface AgentToolStore {
    suspend fun metadata(): AgentMetadataSnapshot

    suspend fun listTasks(query: AgentTaskQuery): AgentTaskPage

    suspend fun getExternalEvent(id: String): AgentExternalEvent?

    suspend fun getTask(id: String, includeDeleted: Boolean = false): AgentTask?

    suspend fun createTask(task: AgentTask): AgentMutation

    suspend fun updateTask(task: AgentTask, expectedVersion: Long): AgentMutation

    suspend fun deleteTask(taskId: String, expectedVersion: Long): AgentMutation?

    /** Restore a task from the trash. Returns the restored task with a new local version. */
    suspend fun restoreTask(taskId: String, expectedVersion: Long): AgentMutation

    /** Remove a task from the trash permanently (tombstone). */
    suspend fun purgeTask(taskId: String, expectedVersion: Long): AgentMutation

    suspend fun createProject(project: AgentProject): AgentProject

    suspend fun updateProject(project: AgentProject, expectedVersion: Long): AgentProject

    suspend fun createCategory(category: AgentCategory): AgentCategory

    suspend fun updateCategory(category: AgentCategory, expectedVersion: Long): AgentCategory

    suspend fun deleteCategory(categoryId: String, expectedVersion: Long): Long

    suspend fun createTag(tag: AgentTag): AgentTag

    suspend fun updateTag(tag: AgentTag, expectedVersion: Long): AgentTag

    suspend fun deleteTag(tagId: String, expectedVersion: Long): Long

    suspend fun createFilter(filter: AgentFilter): AgentFilter

    suspend fun updateFilter(filter: AgentFilter, expectedVersion: Long): AgentFilter

    suspend fun deleteFilter(filterId: String, expectedVersion: Long): Long

    suspend fun getOperation(operationId: String): AgentOperation?

    suspend fun putOperation(operation: AgentOperation)
}
