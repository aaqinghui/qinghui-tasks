package com.qinghui.tasks

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.commands.ScheduleWindow
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.commands.defaultScheduleMinutes
import com.qinghui.tasks.commands.findScheduleConflicts
import com.qinghui.tasks.commands.proposedSchedule
import com.qinghui.tasks.commands.scheduleClock
import com.qinghui.tasks.commands.selectionId
import com.qinghui.tasks.commands.timedWindow
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTimePickerDialog
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime

internal data class CalendarSchedulePick(val task: Task, val initialStart: LocalDateTime)
internal data class CalendarScheduleProposal(
    val task: Task,
    val window: ScheduleWindow,
    val conflicts: List<Pair<Task, ScheduleWindow>>,
)

internal class CalendarSchedulingState(
    private val commands: TaskCommandCoordinator,
    private val scope: CoroutineScope,
    private val generation: Long,
    private val snackbar: SnackbarHostState,
    private val tasks: State<List<Task>>,
    private val subscriptions: State<List<Task>>,
    private val onChanged: State<suspend (List<Task>) -> Unit>,
) {
    var pick by mutableStateOf<CalendarSchedulePick?>(null)
    var warning by mutableStateOf<CalendarScheduleProposal?>(null)
    var busy by mutableStateOf(false)
        private set

    fun choose(task: Task, selectedDate: LocalDate) {
        if (busy || isExternalCalendarTask(task)) return
        pick = CalendarSchedulePick(task, task.timedWindow()?.start ?: selectedDate.atTime(9, 0))
    }

    fun propose(task: Task, start: LocalDateTime, minutes: Long? = null) {
        if (busy || isExternalCalendarTask(task)) return
        pick = null
        busy = true
        scope.launch {
            val proposal = try {
                val window = proposedSchedule(task, start, minutes)
                val current = tasks.value + subscriptions.value
                val conflicts = withContext(Dispatchers.Default) { findScheduleConflicts(current, task, window) }
                CalendarScheduleProposal(task, window, conflicts)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                snackbar.showSnackbar(error.message ?: "无法检查时段")
                null
            } finally {
                busy = false
            }
            if (proposal != null) {
                if (proposal.conflicts.isEmpty()) commit(proposal) else warning = proposal
            }
        }
    }

    fun commit(proposal: CalendarScheduleProposal) {
        if (busy) return
        warning = null
        busy = true
        scope.launch {
            val key = proposal.task.selectionId()
            val edit = try {
                val outcome = commands.changeSchedule(generation, key, window = proposal.window)
                onChanged.value(outcome.reminderAccessTasks)
                outcome.batch.edits.singleOrNull()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                snackbar.showSnackbar(error.message ?: "排期保存失败")
                null
            } finally {
                busy = false
            }
            if (edit == null) return@launch
            snackbar.currentSnackbarData?.dismiss()
            val response = snackbar.showSnackbar(
                message = "已安排「${proposal.task.title}」",
                actionLabel = "撤销",
                duration = SnackbarDuration.Long,
            )
            if (response == SnackbarResult.ActionPerformed) {
                try {
                    val outcome = commands.changeSchedule(generation, key, undo = edit)
                    onChanged.value(outcome.reminderAccessTasks)
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (error: Exception) {
                    snackbar.showSnackbar(error.message ?: "撤销失败")
                }
            }
        }
    }
}

@Composable
internal fun rememberCalendarScheduling(
    commands: TaskCommandCoordinator,
    generation: Long,
    snackbar: SnackbarHostState,
    tasks: List<Task>,
    subscriptions: List<Task>,
    onChanged: suspend (List<Task>) -> Unit,
): CalendarSchedulingState {
    val scope = rememberCoroutineScope()
    val currentTasks = rememberUpdatedState(tasks)
    val currentSubscriptions = rememberUpdatedState(subscriptions)
    val currentOnChanged = rememberUpdatedState(onChanged)
    return remember(commands, generation, snackbar) {
        CalendarSchedulingState(commands, scope, generation, snackbar, currentTasks, currentSubscriptions, currentOnChanged)
    }
}

@Composable
internal fun CalendarSchedulingDialogs(state: CalendarSchedulingState) {
    state.pick?.let { pick ->
        CalendarSchedulePicker(pick, onDismiss = { state.pick = null }) { start, minutes ->
            state.propose(pick.task, start, minutes)
        }
    }
    state.warning?.let { pending ->
        AlertDialog(
            onDismissRequest = { state.warning = null },
            title = { Text("时段重叠") },
            text = {
                Column(
                    Modifier.heightIn(max = 300.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
                ) {
                    Text(pending.window.timeLabel(), color = Ink)
                    pending.conflicts.forEach { (task, window) ->
                        Text("${task.title} · ${window.timeLabel()}", color = Muted)
                    }
                }
            },
            confirmButton = { QhTextButton(onClick = { state.commit(pending) }) { Text("继续安排") } },
            dismissButton = { QhTextButton(onClick = { state.warning = null }) { Text("取消") } },
        )
    }
}

@Composable
private fun CalendarSchedulePicker(
    pick: CalendarSchedulePick,
    onDismiss: () -> Unit,
    onSelect: (LocalDateTime, Long) -> Unit,
) {
    var date by remember(pick) { mutableStateOf(pick.initialStart.toLocalDate()) }
    var time by remember(pick) { mutableStateOf(pick.initialStart.toLocalTime()) }
    var minutes by remember(pick) { mutableStateOf(pick.task.defaultScheduleMinutes().toString()) }
    var showDate by remember { mutableStateOf(false) }
    var showTime by remember { mutableStateOf(false) }
    val duration = minutes.toLongOrNull()?.takeIf { duration ->
        duration > 0 && runCatching { date.atTime(time).plusMinutes(duration).year in 1..9999 }.getOrDefault(false)
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("选择排期时段") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                Text(pick.task.title, style = MaterialTheme.typography.bodyLarge, color = Ink)
                if (pick.task.repeatInstanceDate != null) Text("仅安排本次重复任务", color = Muted)
                QhTextButton(onClick = { showDate = true }) { Text("日期 $date") }
                QhTextButton(onClick = { showTime = true }) { Text("开始 ${time.format(scheduleClock)}") }
                QhOutlinedTextField(
                    value = minutes, onValueChange = { minutes = it.filter(Char::isDigit).take(10) },
                    label = { Text("时长（分钟）") }, singleLine = true, isError = duration == null,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth().testTag("schedule-duration"),
                )
            }
        },
        confirmButton = {
            QhTextButton(onClick = { duration?.let { onSelect(date.atTime(time), it) } }, enabled = duration != null) {
                Text("保存排期")
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss) { Text("取消") } },
    )
    if (showDate) QhDatePickerDialog(
        initialDate = date, title = "选择排期日期",
        onSelect = { date = it; showDate = false }, onDismiss = { showDate = false },
    )
    if (showTime) QhTimePickerDialog(
        initialHour = time.hour, initialMinute = time.minute, title = "选择开始时间",
        onSelect = { hour, minute -> time = LocalTime.of(hour, minute); showTime = false },
        onDismiss = { showTime = false },
    )
}
