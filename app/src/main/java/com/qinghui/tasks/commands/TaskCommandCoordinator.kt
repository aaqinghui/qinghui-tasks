package com.qinghui.tasks.commands

import android.content.Context
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.notifications.NotificationScheduler
import java.time.LocalDate

internal data class TaskCommandOutcome(
    val reminderAccessTasks: List<Task> = emptyList(),
    val undoTask: Task? = null,
    val message: String? = null,
    val applied: Boolean = true,
)

internal class TaskCommandCoordinator(
    context: Context,
    private val repository: TaskRepository,
) {
    private val appContext = context.applicationContext

    suspend fun createTask(task: Task): TaskCommandOutcome {
        repository.save(task)
        task.takeIf { it.hasReminderTimeConfiguration }?.let {
            NotificationScheduler.schedule(appContext, it)
        }
        return TaskCommandOutcome(
            reminderAccessTasks = listOfNotNull(task.takeIf { it.hasReminderTimeConfiguration }),
        )
    }

    suspend fun updateTask(task: Task): TaskCommandOutcome {
        NotificationScheduler.cancel(appContext, task.id)
        repository.save(task)
        val reminderTask = task.takeIf { !it.completed && it.hasReminderTimeConfiguration }
        reminderTask?.let { NotificationScheduler.schedule(appContext, it) }
        return TaskCommandOutcome(reminderAccessTasks = listOfNotNull(reminderTask))
    }

    suspend fun togglePinned(task: Task): Task {
        val updated = task.withPinned(!task.pinned)
        repository.save(updated)
        return updated
    }

    suspend fun toggleCompletion(task: Task, allTasks: List<Task>): TaskCommandOutcome {
        val plan = planTaskCompletion(task, allTasks)
        plan.cancelTaskId?.let { NotificationScheduler.cancel(appContext, it) }
        repository.save(plan.updatedTask)
        plan.reminderTask?.let { NotificationScheduler.schedule(appContext, it) }
        return TaskCommandOutcome(
            reminderAccessTasks = listOfNotNull(plan.reminderTask),
            undoTask = plan.undoTask,
        )
    }

    suspend fun skipRepeatOccurrence(task: Task, allTasks: List<Task>): TaskCommandOutcome {
        val plan = planSkipRepeatOccurrence(task, allTasks)
            ?: return TaskCommandOutcome(applied = false)
        NotificationScheduler.cancel(appContext, plan.cancelTaskId)
        repository.save(plan.updatedSeries)
        plan.reminderTask?.let { NotificationScheduler.schedule(appContext, it) }
        return TaskCommandOutcome(
            reminderAccessTasks = listOfNotNull(plan.reminderTask),
        )
    }

    suspend fun deleteTask(
        task: Task,
        allTasks: List<Task>,
        deleteSeries: Boolean,
        preserveDeleted: Boolean,
    ): TaskCommandOutcome {
        val plan = planTaskDeletion(task, allTasks, deleteSeries, preserveDeleted)
        NotificationScheduler.cancel(appContext, plan.cancelTaskId)
        plan.updatedSeries?.let { repository.save(it) }
        plan.taskToDelete?.let { repository.delete(it, preserveTombstone = preserveDeleted) }
        plan.reminderTask?.let { NotificationScheduler.schedule(appContext, it) }
        return TaskCommandOutcome(
            reminderAccessTasks = listOfNotNull(plan.reminderTask),
            message = plan.message,
        )
    }

    suspend fun moveOverdueTasks(
        overdueTasks: List<Task>,
        allTasks: List<Task>,
        targetDate: LocalDate,
    ): TaskCommandOutcome {
        val plan = planOverdueTaskMoves(overdueTasks, allTasks, targetDate)
        plan.tasksToSave.forEach { updatedTask ->
            NotificationScheduler.cancel(appContext, updatedTask.id)
            repository.save(updatedTask)
            if (updatedTask.hasReminderTimeConfiguration) {
                NotificationScheduler.schedule(appContext, updatedTask)
            }
        }
        return TaskCommandOutcome(reminderAccessTasks = plan.reminderTasks)
    }
}
