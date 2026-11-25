package com.qinghui.tasks.data

internal data class TaskEditBatch(
    val count: Int,
    val edits: List<TaskRowEdit>,
)

internal data class TaskRowEdit(val before: Task, val after: Task) {
    fun restore(current: Task): Task {
        check(!current.deleted && current.createdAt == after.createdAt &&
            current.organizationFields() == after.organizationFields()
        ) { "任务的安排已变化，无法撤销本次操作" }

        return current.copy(
            dueDate = before.dueDate,
            endDate = before.endDate,
            projectId = before.projectId,
            tagIdsJson = before.tagIdsJson,
            kanbanStatus = before.kanbanStatus,
            repeatJson = before.repeatJson,
        )
    }
}

private data class OrganizationFields(
    val dueDate: String,
    val dueTime: String,
    val endDate: String,
    val endTime: String,
    val projectId: String,
    val tags: Set<String>,
    val kanbanStatus: String,
    val repeatJson: String,
)

private fun Task.organizationFields() = OrganizationFields(
    dueDate, dueTime, endDate, endTime, projectId, tagIds.toSet(), kanbanStatus, repeatJson,
)
