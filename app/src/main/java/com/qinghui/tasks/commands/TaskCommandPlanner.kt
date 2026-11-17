package com.qinghui.tasks.commands

import com.qinghui.tasks.calendarTaskStart
import com.qinghui.tasks.data.Task
import java.time.LocalDate
import java.time.temporal.ChronoUnit

internal data class TaskCompletionPlan(
    val updatedTask: Task,
    val cancelTaskId: String?,
    val reminderTask: Task?,
    val undoTask: Task?,
)

internal fun planTaskCompletion(task: Task, allTasks: List<Task>): TaskCompletionPlan {
    val series = task.repeatSeriesId?.let { seriesId -> allTasks.firstOrNull { it.id == seriesId } }
    if (series != null && task.repeatInstanceDate != null) {
        val updated = series.withRepeatInstanceCompletion(task.repeatInstanceDate, !task.completed)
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
        preserveDeleted -> "已删除，将在下次 S3 同步时清除云端副本"
        else -> "任务已删除"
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
        val startDate = calendarTaskStart(overdueTask) ?: return@forEach
        val dayShift = ChronoUnit.DAYS.between(startDate, targetDate)
        val shiftedEndDate = if (overdueTask.endDate.isBlank()) {
            ""
        } else {
            val endDate = runCatching { LocalDate.parse(overdueTask.endDate) }.getOrElse { startDate }
            endDate.plusDays(dayShift).toString()
        }
        val movedOccurrence = overdueTask.copy(
            dueDate = targetDate.toString(),
            endDate = shiftedEndDate,
            updatedAt = System.currentTimeMillis(),
            dirty = true,
        )
        val seriesId = overdueTask.repeatSeriesId
        val instanceDate = overdueTask.repeatInstanceDate
        if (seriesId != null && instanceDate != null) {
            val series = updates[seriesId] ?: allTasks.firstOrNull { it.id == seriesId } ?: return@forEach
            updates[seriesId] = series.withRepeatInstanceEdits(instanceDate, movedOccurrence)
        } else {
            updates[overdueTask.id] = movedOccurrence
        }
    }
    val tasks = updates.values.toList()
    return OverdueTasksPlan(
        tasksToSave = tasks,
        reminderTasks = tasks.filter { it.hasReminderTimeConfiguration },
    )
}
