package com.qinghui.tasks

import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.commands.TaskOrganizationAction
import com.qinghui.tasks.commands.TaskOrganizationOutcome
import com.qinghui.tasks.commands.TaskSelectionId
import com.qinghui.tasks.commands.selectionId
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskReorder
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.isExternalCalendarTask
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

internal sealed interface TaskOrganizationDialog {
    data object Date : TaskOrganizationDialog
    data object Project : TaskOrganizationDialog
    data class ConfirmSeries(val action: TaskOrganizationAction, val count: Int) : TaskOrganizationDialog
}

@Composable
internal fun rememberTaskOrganizationState(
    commands: TaskCommandCoordinator,
    snackbar: SnackbarHostState,
    workspaceGeneration: Long,
    onCommitted: suspend (List<Task>) -> Unit,
): TaskOrganizationState {
    val scope = rememberCoroutineScope()
    val currentOnCommitted by rememberUpdatedState(onCommitted)
    return remember(workspaceGeneration, commands, snackbar) {
        TaskOrganizationState(workspaceGeneration, commands, snackbar, scope) { currentOnCommitted(it) }
    }
}

@Stable
internal class TaskOrganizationState(
    private val workspaceGeneration: Long,
    private val commands: TaskCommandCoordinator,
    private val snackbar: SnackbarHostState,
    private val scope: CoroutineScope,
    private val onCommitted: suspend (List<Task>) -> Unit,
) {
    var selecting by mutableStateOf(false)
        private set
    var selected by mutableStateOf<Set<TaskSelectionId>>(emptySet())
        private set
    var dialog by mutableStateOf<TaskOrganizationDialog?>(null)
    var saving by mutableStateOf(false)
        private set

    fun start() {
        if (!saving) selecting = true
    }

    fun exit() {
        dialog = null
        selecting = false
        selected = emptySet()
    }

    fun toggle(task: Task) {
        if (!selecting || saving || isExternalCalendarTask(task)) return
        val id = task.selectionId()
        selected = if (id in selected) selected - id else selected + id
    }

    fun propose(action: TaskOrganizationAction, tasks: List<Task>) {
        val seriesCount = tasks.count {
            it.selectionId() in selected && it.repeatSeriesId == null && it.isRepeating
        }
        if (seriesCount == 0) submit(action, includeSeries = false)
        else dialog = TaskOrganizationDialog.ConfirmSeries(action, seriesCount)
    }

    fun submit(action: TaskOrganizationAction, includeSeries: Boolean) {
        if (!selecting || selected.isEmpty() || saving) return
        dialog = null
        val ids = selected
        runEdit("操作失败", { commands.organizeTasks(workspaceGeneration, ids, action, includeSeries) }) { outcome ->
            val count = outcome.batch.count
            if (count == 0) {
                feedback("所选任务无需更改")
                return@runEdit
            }
            exit()
            val message = when (action) {
                is TaskOrganizationAction.Move -> "已移动 $count 项任务"
                is TaskOrganizationAction.Reschedule -> "已改期 $count 项任务"
            }
            offerUndo(message, outcome)
        }
    }

    fun reorder(request: TaskReorder) {
        if (selecting || saving) return
        runEdit("排序失败", { commands.reorderTasks(workspaceGeneration, request) }) { outcome ->
            if (outcome.batch.edits.isNotEmpty()) offerUndo("已调整顺序", outcome)
        }
    }

    private suspend fun offerUndo(message: String, outcome: TaskOrganizationOutcome) {
        if (feedback(message.withReminderResult(outcome), actionLabel = "撤销") == SnackbarResult.ActionPerformed) {
            runEdit("撤销失败", { commands.undoOrganization(workspaceGeneration, outcome.batch) }) {
                feedback("已撤销本次操作".withReminderResult(it))
            }
        }
    }

    private fun runEdit(
        errorLabel: String,
        command: suspend () -> TaskOrganizationOutcome,
        onResult: suspend (TaskOrganizationOutcome) -> Unit,
    ) {
        if (saving) return
        saving = true
        scope.launch {
            val result = try {
                command().also { if (it.batch.edits.isNotEmpty()) onCommitted(it.reminderAccessTasks) }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                saving = false
                feedback("$errorLabel：${error.message ?: "请稍后重试"}")
                return@launch
            } finally {
                saving = false
            }
            if (TaskWorkspace.generation.value == workspaceGeneration) onResult(result)
        }
    }

    private suspend fun feedback(message: String, actionLabel: String? = null): SnackbarResult {
        snackbar.currentSnackbarData?.dismiss()
        return snackbar.showSnackbar(
            message = message,
            actionLabel = actionLabel,
            withDismissAction = true,
            duration = if (actionLabel == null) SnackbarDuration.Short else SnackbarDuration.Long,
        )
    }

    private fun String.withReminderResult(outcome: TaskOrganizationOutcome): String =
        if (outcome.reminderUpdateFailed) "$this，部分提醒更新失败" else this
}
