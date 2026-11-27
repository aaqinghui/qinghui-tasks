package com.qinghui.tasks.commands

import com.qinghui.tasks.calendarTaskStart
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.interaction.QhInteractionRules
import java.time.LocalDate

internal data class TaskCompletionPlan(
    val updatedTask: Task,
    val cancelTaskId: String?,
    val reminderTask: Task?,
    val undoTask: Task?,
)

internal fun planTaskCompletion(task: Task, allTasks: List<Task>): TaskCompletionPlan {
    val target = QhInteractionRules.completionTarget(task.id, task.repeatSeriesId.orEmpty(), task.repeatInstanceDate.orEmpty())
    val series = allTasks.firstOrNull { target.occurrenceDate.isNotEmpty() && it.id == target.id }
    if (series != null) {
        val updated = series.withRepeatInstanceCompletion(target.occurrenceDate, !task.completed)
        return TaskCompletionPlan(
            updatedTask = updated,
            cancelTaskId = null,
            reminderTask = updated.takeIf { it.hasReminderTimeConfiguration },
            undoTask = task.copy(completed = true).takeIf { !task.completed },
        )
    }

    val updated = task.withCompletion(!task.completed)
    return TaskCompletionPlan(
        updatedTask = updated,
        cancelTaskId = task.id.takeIf { updated.completed },
        reminderTask = updated.takeIf { !updated.completed && it.hasReminderTimeConfiguration },
        undoTask = updated.takeIf { it.completed },
    )
}

internal data class TaskSkipRepeatPlan(
    val updatedSeries: Task,
    val cancelTaskId: String,
    val reminderTask: Task?,
)

internal fun planSkipRepeatOccurrence(task: Task, allTasks: List<Task>): TaskSkipRepeatPlan? {
    val instanceDate = task.repeatInstanceDate ?: return null
    val series = task.repeatSeriesId?.let { seriesId -> allTasks.firstOrNull { it.id == seriesId } } ?: return null
    val updated = series.withRepeatInstanceSkipped(instanceDate)
    return TaskSkipRepeatPlan(
        updatedSeries = updated,
        cancelTaskId = series.id,
        reminderTask = updated.takeIf { it.hasReminderTimeConfiguration },
    )
}

internal data class TaskDeletePlan(
    val updatedSeries: Task?,
    val taskToDelete: Task?,
    val cancelTaskId: String,
    val reminderTask: Task?,
    val message: String,
)

internal fun planTaskDeletion(
    task: Task,
    allTasks: List<Task>,
    deleteSeries: Boolean,
    preserveDeleted: Boolean,
): TaskDeletePlan {
    val series = task.repeatSeriesId?.let { seriesId -> allTasks.firstOrNull { it.id == seriesId } }
    val instanceDate = task.repeatInstanceDate
    if (series != null && instanceDate != null && !deleteSeries) {
        val updated = series.withRepeatInstanceSkipped(instanceDate)
        return TaskDeletePlan(
            updatedSeries = updated,
            taskToDelete = null,
            cancelTaskId = series.id,
            reminderTask = updated.takeIf { it.hasReminderTimeConfiguration },
            message = "已跳过本次重复任务",
        )
    }

    val target = if (deleteSeries && series != null) series else task
    val message = when {
        target.baselineJson.isNotBlank() -> "已标记删除，下次同步时会从云端清单移除"
        preserveDeleted -> "已移到最近删除，下次同步时也会备份删除记录"
        else -> "已移到最近删除"
    }
    return TaskDeletePlan(
        updatedSeries = null,
        taskToDelete = target,
        cancelTaskId = target.id,
        reminderTask = null,
        message = message,
    )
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
