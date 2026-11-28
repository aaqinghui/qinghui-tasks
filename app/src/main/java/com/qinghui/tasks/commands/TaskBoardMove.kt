package com.qinghui.tasks.commands

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRowEdit
import org.json.JSONObject

internal const val completedBoardColumn = "completed"

internal fun Task.boardColumn(): String = when {
    completed -> completedBoardColumn
    kanbanStatus == completedBoardColumn -> ""
    else -> kanbanStatus
}

internal fun Task.moveToBoardColumn(key: TaskSelectionId, column: String): Task {
    val current = resolveSchedulingTarget(key) ?: error("任务已不可用")
    val completed = column == completedBoardColumn
    if (current.kanbanStatus == column && current.completed == completed) return this
    val originalDate = key.occurrenceDate
    if (originalDate == null) {
        val moved = copy(kanbanStatus = column)
        return if (moved.completed == completed) moved else moved.withCompletion(completed)
    }
    val moved = withRepeatOverride(originalDate) { it.put("kanbanStatus", column.ifBlank { JSONObject.NULL }) }
    return if (current.completed == completed) moved else moved.withRepeatInstanceCompletion(originalDate, completed)
}

internal fun TaskRowEdit.undoBoardMove(key: TaskSelectionId, current: Task): Task {
    val latest = current.resolveSchedulingTarget(key) ?: error("任务已不可用")
    val expected = checkNotNull(after.resolveSchedulingTarget(key))
    check(latest.completed == expected.completed && latest.kanbanStatus == expected.kanbanStatus) {
        "卡片已再次移动，无法撤销"
    }
    val original = key.occurrenceDate ?: return current.copy(
        completed = before.completed, completedAt = before.completedAt, kanbanStatus = before.kanbanStatus,
    )
    val old = before.repeatConfiguration?.optJSONObject("instances")?.optJSONObject(original)
    return current.withRepeatOverride(original) { state ->
        for (field in listOf("kanbanStatus", "completed", "completedTime")) {
            if (old?.has(field) == true) state.put(field, old.get(field)) else state.remove(field)
        }
    }
}
