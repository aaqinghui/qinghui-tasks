package com.qinghui.tasks.agent

interface AgentToolStore {
    suspend fun metadata(): AgentMetadataSnapshot

    suspend fun listTasks(query: AgentTaskQuery): AgentTaskPage

    suspend fun getTask(id: String, includeDeleted: Boolean = false): AgentTask?

    suspend fun createTask(task: AgentTask): AgentMutation

    suspend fun updateTask(task: AgentTask, expectedVersion: Long): AgentMutation

    suspend fun deleteTask(taskId: String, expectedVersion: Long): AgentMutation?

    suspend fun getOperation(operationId: String): AgentOperation?

    suspend fun putOperation(operation: AgentOperation)
}
