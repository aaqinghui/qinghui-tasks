package com.qinghui.tasks.commands

import android.content.Context
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskEditBatch
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.TaskReorder
import com.qinghui.tasks.data.TaskRowEdit
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.statusesForProject
import com.qinghui.tasks.notifications.NotificationScheduler
import com.qinghui.tasks.sync.TaskKanbanStatusStore
import com.qinghui.tasks.sync.TaskProjectStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate

internal data class TaskCommandOutcome(
    val reminderAccessTasks: List<Task> = emptyList(),
    val undoTask: Task? = null,
    val message: String? = null,
    val applied: Boolean = true,
)

internal data class TrashPurgeReceipt(val generation: Long, val rows: List<Task>)

internal data class TaskOrganizationOutcome(
    val batch: TaskEditBatch,
    val reminderAccessTasks: List<Task> = emptyList(),
    val reminderUpdateFailed: Boolean = false,
)

internal class TaskCommandCoordinator(
    context: Context,
    private val repository: TaskRepository,
) {
    private val appContext = context.applicationContext

    suspend fun organizeTasks(
        workspaceGeneration: Long,
        selected: Set<TaskSelectionId>,
        action: TaskOrganizationAction,
        includeSeries: Boolean,
    ): TaskOrganizationOutcome = TaskWorkspace.edit(workspaceGeneration) {
        withContext(Dispatchers.IO) {
            val destination = (action as? TaskOrganizationAction.Move)?.let { move ->
                TaskProjectStore(appContext).all().firstOrNull { it.id == move.projectId && !it.archived }
                    ?: error("目标清单已不可用")
            }
            val statuses = destination?.let { TaskKanbanStatusStore(appContext).all() }.orEmpty()
            val batch = repository.editTaskRows(selected.mapTo(hashSetOf()) { it.taskId }) { rows ->
                planTaskOrganization(selected, rows, action, destination, statuses, includeSeries)
            }
            updateOrganizationReminders(batch)
        }
    }

    suspend fun reorderTasks(workspaceGeneration: Long, request: TaskReorder): TaskOrganizationOutcome =
        TaskWorkspace.edit(workspaceGeneration) {
            TaskOrganizationOutcome(repository.reorderTasks(request))
        }

    suspend fun undoOrganization(workspaceGeneration: Long, batch: TaskEditBatch): TaskOrganizationOutcome =
        TaskWorkspace.edit(workspaceGeneration) {
            withContext(Dispatchers.IO) {
                val restored = repository.editTaskRows(batch.edits.mapTo(hashSetOf()) { it.after.id }) { rows ->
                    planUndoTaskOrganization(batch, rows)
                }
                updateOrganizationReminders(restored)
            }
        }

    private fun updateOrganizationReminders(batch: TaskEditBatch): TaskOrganizationOutcome {
        val reminderTasks = mutableListOf<Task>()
        var failed = false
        for ((before, task) in batch.edits) {
            if (ScheduleFields.of(before) == ScheduleFields.of(task) && before.completed == task.completed &&
                before.repeatJson == task.repeatJson && before.isAbandoned == task.isAbandoned
            ) continue
            if (!before.hasReminderTimeConfiguration && !task.hasReminderTimeConfiguration) continue
            runCatching {
                NotificationScheduler.cancel(appContext, task.id)
                if (!task.completed && task.hasReminderTimeConfiguration) {
                    NotificationScheduler.schedule(appContext, task)
                    reminderTasks += task
                }
            }.onFailure { failed = true }
        }
        return TaskOrganizationOutcome(batch, reminderTasks, failed)
    }

    suspend fun changeSchedule(
        generation: Long,
        key: TaskSelectionId,
        window: ScheduleWindow? = null,
        date: LocalDate? = null,
        undo: TaskRowEdit? = null,
    ): TaskOrganizationOutcome = TaskWorkspace.edit(generation) {
        withContext(Dispatchers.IO) {
            val batch = repository.editTaskRows(setOf(key.taskId)) { rows ->
                val root = rows.singleOrNull() ?: error("任务已不可用")
                val selected = root.resolveSchedulingTarget(key) ?: error("任务已不可用")
                val updated = when {
                    undo != null -> undo.undoSchedule(key, root)
                    window != null -> root.applySchedule(key, ScheduleFields.of(window))
                    date != null -> root.applySchedule(key, ScheduleFields.of(selected.rescheduledTo(date)))
                    else -> error("请选择排期")
                }
                if (updated == root) TaskEditBatch(0, emptyList())
                else TaskEditBatch(1, listOf(TaskRowEdit(root, updated)))
            }
            updateOrganizationReminders(batch)
        }
    }

    suspend fun moveBoardCard(
        generation: Long,
        key: TaskSelectionId,
        projectId: String,
        column: String,
        undo: TaskRowEdit? = null,
    ): TaskOrganizationOutcome = TaskWorkspace.edit(generation) {
        withContext(Dispatchers.IO) {
            val statuses = TaskKanbanStatusStore(appContext).all()
            val batch = repository.editTaskRows(setOf(key.taskId)) { rows ->
                val root = rows.singleOrNull() ?: error("任务已不可用")
                check(root.resolveSchedulingTarget(key)?.projectId == projectId) { "任务已移出清单" }
                require(undo != null || column in setOf("", completedBoardColumn) ||
                    statusesForProject(statuses, projectId).any { it.id == column }) { "看板列已不可用" }
                val updated = undo?.undoBoardMove(key, root) ?: root.moveToBoardColumn(key, column)
                if (updated == root) TaskEditBatch(0, emptyList())
                else TaskEditBatch(1, listOf(TaskRowEdit(root, updated)))
            }
            updateOrganizationReminders(batch)
        }
    }

    suspend fun createTask(task: Task, stagedTags: List<ProjectTag> = emptyList()): TaskCommandOutcome {
        if (stagedTags.isEmpty()) repository.save(task) else repository.insertWithDraftTags(task, stagedTags)
        val reminderTask = task.takeIf { it.hasReminderTimeConfiguration }
        // The row is already committed. A failed alarm is not a failed create.
        val reminderUpdate = runCatching {
            reminderTask?.let { NotificationScheduler.schedule(appContext, it) }
        }
        return TaskCommandOutcome(
            reminderAccessTasks = listOfNotNull(reminderTask),
            message = "任务已保存，但提醒更新失败".takeIf { reminderUpdate.isFailure },
        )
    }

    suspend fun saveFromEditor(opened: Task?, draft: Task, stagedTags: List<ProjectTag> = emptyList()): TaskCommandOutcome {
        if (opened == null) return createTask(draft, stagedTags)
        val batch = repository.editTaskRows(setOf(opened.repeatSeriesId ?: opened.id)) { rows ->
            planTaskEditorSave(opened, draft, rows)
        }
        val edit = batch.edits.singleOrNull() ?: return TaskCommandOutcome()
        val (before, saved) = edit
        val planChanged = editorChangesReminderPlan(before, saved, opened.repeatInstanceDate)
        val active = !saved.completed && !saved.isAbandoned && saved.hasReminderTimeConfiguration
        val reminderTask = saved.takeIf { active && planChanged }
        val reminderUpdate = runCatching {
            // Change alarms only after committing. A renamed task can refresh future alarms
            // without cancelling an existing snooze.
            if (planChanged) NotificationScheduler.cancel(appContext, saved.id)
            if (active && (planChanged || opened.title != draft.title)) {
                NotificationScheduler.schedule(appContext, saved)
            }
        }
        return TaskCommandOutcome(
            reminderAccessTasks = listOfNotNull(reminderTask),
            message = "任务已保存，但提醒更新失败".takeIf { reminderUpdate.isFailure },
        )
    }

    suspend fun togglePinned(task: Task): Task {
        val updated = task.withPinned(!task.pinned)
        repository.save(updated)
        return updated
    }

    /**
     * Completion reads the current row inside the same workspace-guarded transaction as the
     * write. The page snapshot only decides the requested direction: if the row already reached
     * that completion state (for example after a sync echo), the command is a no-op instead of
     * flipping it back or writing stale title/note fields.
     */
    suspend fun toggleCompletion(task: Task, generation: Long): TaskCommandOutcome =
        TaskWorkspace.edit(generation) {
            val target = QhInteractionRules.completionTarget(
                task.id,
                task.repeatSeriesId.orEmpty(),
                task.repeatInstanceDate.orEmpty(),
            )
            val batch = repository.editTaskRows(setOf(target.id)) { rows ->
                planTaskCompletion(task, rows)
            }
            val saved = batch.edits.singleOrNull()?.after
                ?: return@edit TaskCommandOutcome(applied = false)
            val repeating = target.occurrenceDate.isNotEmpty()
            val savedOccurrence = if (repeating) {
                runCatching { java.time.LocalDate.parse(target.occurrenceDate) }.getOrNull()
                    ?.let { saved.repeatOccurrence(it) }
            } else {
                saved
            }
            val completedNow = !task.completed
            if (!repeating && completedNow) NotificationScheduler.cancel(appContext, saved.id)
            val reminderTask = saved.takeIf {
                if (repeating) it.hasReminderTimeConfiguration
                else !completedNow && it.hasReminderTimeConfiguration
            }
            reminderTask?.let { NotificationScheduler.schedule(appContext, it) }
            val undoTask = if (completedNow) {
                (savedOccurrence ?: task).copy(
                    completed = true,
                    updatedAt = saved.updatedAt,
                    localVersion = saved.localVersion,
                )
            } else {
                null
            }
            TaskCommandOutcome(
                reminderAccessTasks = listOfNotNull(reminderTask),
                undoTask = undoTask,
            )
        }

    /**
     * Undo runs as one workspace-guarded database transaction: the receipt version is checked
     * against the row the transaction just read, and only the completion field changes. A stale
     * snackbar cannot overwrite a newer edit, sync echo or another workspace.
     */
    suspend fun undoCompletion(completedTask: Task, generation: Long): TaskCommandOutcome =
        TaskWorkspace.edit(generation) {
            val target = QhInteractionRules.completionTarget(
                completedTask.id,
                completedTask.repeatSeriesId.orEmpty(),
                completedTask.repeatInstanceDate.orEmpty(),
            )
            val batch = repository.editTaskRows(setOf(target.id)) { rows ->
                planCompletionUndo(completedTask, rows)
            }
            val updated = batch.edits.singleOrNull()?.after
                ?: return@edit TaskCommandOutcome(applied = false)
            val reminderTask = updated.takeIf { !it.completed && it.hasReminderTimeConfiguration }
            reminderTask?.let { NotificationScheduler.schedule(appContext, it) }
            TaskCommandOutcome(reminderAccessTasks = listOfNotNull(reminderTask))
        }

    suspend fun skipRepeatOccurrence(task: Task, generation: Long): TaskCommandOutcome =
        TaskWorkspace.edit(generation) { changeSingleOccurrence(task) }

    private suspend fun changeSingleOccurrence(task: Task): TaskCommandOutcome = withContext(Dispatchers.IO) {
        val seriesId = task.repeatSeriesId
        val batch = if (seriesId == null) TaskEditBatch(0, emptyList()) else {
            repository.editTaskRows(setOf(seriesId)) { rows -> planSkipRepeatOccurrence(task, rows) }
        }
        if (batch.edits.isEmpty()) {
            return@withContext TaskCommandOutcome(applied = false, message = "本次重复任务已变更，请重新选择")
        }
        val reminders = updateOrganizationReminders(batch)
        TaskCommandOutcome(
            reminderAccessTasks = reminders.reminderAccessTasks,
            message = if (reminders.reminderUpdateFailed) "已跳过本次，提醒更新失败" else "已跳过本次重复任务",
        )
    }

    suspend fun deleteTask(
        task: Task,
        deleteSeries: Boolean,
        preserveDeleted: Boolean,
        generation: Long,
    ): TaskCommandOutcome = TaskWorkspace.edit(generation) {
        if (!deleteSeries && (task.repeatSeriesId != null || task.repeatInstanceDate != null)) {
            return@edit changeSingleOccurrence(task)
        }
        val targetId = task.repeatSeriesId?.takeIf { deleteSeries } ?: task.id
        val current = repository.byId(targetId)?.takeUnless { it.deleted }
            ?: return@edit TaskCommandOutcome(applied = false, message = "任务已变更，请重新选择")
        repository.delete(current, preserveTombstone = preserveDeleted)
        val alarmUpdated = withContext(Dispatchers.IO) {
            runCatching { NotificationScheduler.cancel(appContext, current.id) }.isSuccess
        }
        val message = taskDeletionMessage(current, preserveDeleted)
        TaskCommandOutcome(message = if (alarmUpdated) message else "$message，提醒更新失败")
    }

    suspend fun restoreTask(generation: Long, id: String, destination: String): TaskCommandOutcome =
        TaskWorkspace.edit(generation) {
            withContext(Dispatchers.IO) {
                val project = TaskProjectStore(appContext).all().firstOrNull { it.id == destination && !it.archived }
                    ?: error("请选择可用的清单")
                val restored = repository.restore(id, project)
                val reminders = listOfNotNull(restored.takeIf { !it.completed && it.hasReminderTimeConfiguration })
                reminders.forEach { runCatching { NotificationScheduler.schedule(appContext, it) } }
                TaskCommandOutcome(reminderAccessTasks = reminders)
            }
        }

    suspend fun purgeFromTrash(generation: Long, ids: List<String>): TrashPurgeReceipt =
        TaskWorkspace.edit(generation) {
            val purged = repository.purgeFromTrash(ids)
            if (purged.isEmpty()) error("任务已从最近删除中移除")
            TrashPurgeReceipt(generation, purged)
        }

    suspend fun clearTrashPurge(receipt: TrashPurgeReceipt): Int =
        TaskWorkspace.edit(receipt.generation) {
            repository.clearTrashPurge(receipt.rows).size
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
