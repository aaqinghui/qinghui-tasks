package com.qinghui.tasks.commands

import com.qinghui.tasks.calendarTaskStart
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskEditBatch
import com.qinghui.tasks.data.TaskRowEdit
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.interaction.QhInteractionRules
import java.time.LocalDate

/**
 * Builds completion from the row read inside the database transaction. The page snapshot only
 * supplies the target id and the requested direction; titles, notes and every other field come
 * from the current row, so a sync echo can never be replaced by stale page data.
 */
internal fun planTaskCompletion(task: Task, rows: List<Task>): TaskEditBatch {
    val target = QhInteractionRules.completionTarget(
        task.id,
        task.repeatSeriesId.orEmpty(),
        task.repeatInstanceDate.orEmpty(),
    )
    val root = rows.singleOrNull()?.takeUnless { it.deleted } ?: return TaskEditBatch(0, emptyList())
    if (root.id != target.id) return TaskEditBatch(0, emptyList())
    val desiredCompleted = !task.completed
    val updated = if (target.occurrenceDate.isNotEmpty()) {
        val date = runCatching { LocalDate.parse(target.occurrenceDate) }.getOrNull()
            ?: return TaskEditBatch(0, emptyList())
        val occurrence = root.repeatOccurrence(date) ?: return TaskEditBatch(0, emptyList())
        if (occurrence.completed == desiredCompleted) return TaskEditBatch(0, emptyList())
        root.withRepeatInstanceCompletion(target.occurrenceDate, desiredCompleted)
    } else {
        if (root.completed == desiredCompleted) return TaskEditBatch(0, emptyList())
        root.withCompletion(desiredCompleted)
    }
    return TaskEditBatch(1, listOf(TaskRowEdit(root, updated)))
}

/**
 * Builds the undo edit from the row read inside the database transaction. The receipt's
 * [Task.localVersion] must still match, and every other field comes from the current row,
 * so a concurrent local edit or sync echo is never replaced by the old snackbar snapshot.
 */
internal fun planCompletionUndo(completedTask: Task, rows: List<Task>): TaskEditBatch {
    val target = QhInteractionRules.completionTarget(
        completedTask.id,
        completedTask.repeatSeriesId.orEmpty(),
        completedTask.repeatInstanceDate.orEmpty(),
    )
    val root = rows.singleOrNull()?.takeUnless { it.deleted } ?: return TaskEditBatch(0, emptyList())
    if (root.id != target.id || root.localVersion != completedTask.localVersion) {
        return TaskEditBatch(0, emptyList())
    }
    val updated = if (target.occurrenceDate.isNotEmpty()) {
        val date = runCatching { LocalDate.parse(target.occurrenceDate) }.getOrNull()
            ?: return TaskEditBatch(0, emptyList())
        val occurrence = root.repeatOccurrence(date) ?: return TaskEditBatch(0, emptyList())
        if (!occurrence.completed) return TaskEditBatch(0, emptyList())
        root.withRepeatInstanceCompletion(target.occurrenceDate, false)
    } else {
        if (!root.completed) return TaskEditBatch(0, emptyList())
        root.withCompletion(false)
    }
    return TaskEditBatch(1, listOf(TaskRowEdit(root, updated)))
}

/** Only the occurrence identity comes from the visible row. Validate it on the latest series. */
internal fun planSkipRepeatOccurrence(task: Task, rows: List<Task>): TaskEditBatch {
    val series = rows.singleOrNull()?.takeIf { it.id == task.repeatSeriesId && !it.deleted }
        ?: return TaskEditBatch(0, emptyList())
    val date = task.repeatInstanceDate?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
        ?: return TaskEditBatch(0, emptyList())
    if (series.repeatOccurrence(date) == null) return TaskEditBatch(0, emptyList())
    return TaskEditBatch(1, listOf(TaskRowEdit(series, series.withRepeatInstanceSkipped(date.toString()))))
}

internal fun taskDeletionMessage(current: Task, preserveDeleted: Boolean): String = when {
    current.baselineJson.isNotBlank() -> "已标记删除，下次同步时会从云端清单移除"
    preserveDeleted -> "已移到最近删除，下次同步时也会备份删除记录"
    else -> "已移到最近删除"
}

internal data class OverdueTasksPlan(
    val tasksToSave: List<Task>,
    val reminderTasks: List<Task>,
)

internal fun planOverdueTaskMoves(
    overdueTasks: List<Task>,
    allTasks: List<Task>,
    targetDate: LocalDate,
): OverdueTasksPlan {
    val updates = linkedMapOf<String, Task>()
    overdueTasks.forEach { overdueTask ->
        if (calendarTaskStart(overdueTask) == null) return@forEach
        val movedOccurrence = overdueTask.rescheduledTo(targetDate)
        if (movedOccurrence == overdueTask) return@forEach
        val seriesId = overdueTask.repeatSeriesId
        val instanceDate = overdueTask.repeatInstanceDate
        if (seriesId != null && instanceDate != null) {
            val series = updates[seriesId] ?: allTasks.firstOrNull { it.id == seriesId } ?: return@forEach
            updates[seriesId] = series.withRepeatInstanceEdits(instanceDate, movedOccurrence)
        } else {
            updates[overdueTask.id] = movedOccurrence.copy(updatedAt = System.currentTimeMillis(), dirty = true)
        }
    }
    val tasks = updates.values.toList()
    return OverdueTasksPlan(
        tasksToSave = tasks,
        reminderTasks = tasks.filter { it.hasReminderTimeConfiguration },
    )
}
