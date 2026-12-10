package com.qinghui.tasks.data

internal data class TaskEditBatch(
    val count: Int,
    val edits: List<TaskRowEdit>,
)

internal data class TaskRowEdit(val before: Task, val after: Task) {
    /** Reverts only the organization fields this batch changed, refusing if the task moved meanwhile. */
    fun restore(current: Task): Task {
        check(!current.deleted && current.id == after.id &&
            current.organizationFields() == after.organizationFields()
        ) { "任务的安排已变化，无法撤销本次操作" }

        return current.copy(
            dueDate = if (before.dueDate != after.dueDate) before.dueDate else current.dueDate,
            endDate = if (before.endDate != after.endDate) before.endDate else current.endDate,
            projectId = if (before.projectId != after.projectId) before.projectId else current.projectId,
            tagIdsJson = if (before.tagIdsJson != after.tagIdsJson) before.tagIdsJson else current.tagIdsJson,
            kanbanStatus = if (before.kanbanStatus != after.kanbanStatus) before.kanbanStatus else current.kanbanStatus,
            repeatJson = if (before.repeatJson != after.repeatJson) before.repeatJson else current.repeatJson,
            sortOrder = if (before.sortOrder != after.sortOrder) before.sortOrder else current.sortOrder,
        )
    }
}

private data class OrganizationFields(
    // The undo guard compares exactly these fields: if the user changed the schedule, list, tags,
    // board column, repeat rule or rank after the batch, restoring the old snapshot would silently
    // clobber that newer change.
    val dueDate: String,
    val dueTime: String,
    val endDate: String,
    val endTime: String,
    val projectId: String,
    val tags: Set<String>,
    val kanbanStatus: String,
    val repeatJson: String,
    val sortOrder: Long,
    val group: TaskManualGroup,
)

private fun Task.organizationFields() = OrganizationFields(
    dueDate, dueTime, endDate, endTime, projectId, tagIds.toSet(), kanbanStatus, repeatJson, sortOrder, manualGroup(),
)
