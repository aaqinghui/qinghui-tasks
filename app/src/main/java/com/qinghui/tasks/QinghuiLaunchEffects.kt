package com.qinghui.tasks

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.data.supportsRepeatExpansion
import java.time.LocalDate

@Composable
internal fun QinghuiLaunchEffects(
    activity: MainActivity?,
    newTaskDefaultDate: String,
    onCloseSurfaces: () -> Unit,
    onSection: (MainSection) -> Unit,
    onTaskTab: (TaskTab) -> Unit,
    onSelectedDate: (String) -> Unit,
    onCalendarViewMode: (CalendarViewMode) -> Unit,
    onOpenEditorAt: (String) -> Unit,
    onOpenQuickAdd: (String) -> Unit,
) {
    LaunchedEffect(
        activity?.pendingQuickAdd,
        activity?.pendingQuickAddTitle,
        activity?.pendingQuickAddDate,
        activity?.pendingQuickAddToday,
        activity?.pendingQuickAddSource,
    ) {
        if (activity?.pendingQuickAdd == true) {
            onCloseSurfaces()
            when (activity.pendingQuickAddSource) {
                "today" -> {
                    onSection(MainSection.Tasks)
                    onTaskTab(TaskTab.Today)
                    onSelectedDate(Task.today())
                }
                "week" -> {
                    onSection(MainSection.Calendar)
                    onSelectedDate(
                        runCatching { LocalDate.parse(activity.pendingQuickAddDate) }
                            .getOrNull()?.toString() ?: Task.today(),
                    )
                    onCalendarViewMode(CalendarViewMode.Week)
                }
            }
            val sharedTitle = activity.pendingQuickAddTitle
            if (sharedTitle.isBlank()) {
                val requestedDate = if (activity.pendingQuickAddToday) {
                    Task.today()
                } else {
                    activity.pendingQuickAddDate.ifBlank { newTaskDefaultDate }
                }
                onOpenEditorAt(requestedDate)
            } else {
                onOpenQuickAdd(sharedTitle)
            }
            activity.clearPendingQuickAdd()
        }
    }

    LaunchedEffect(activity?.pendingCalendar, activity?.pendingCalendarDate) {
        val activity = activity ?: return@LaunchedEffect
        if (!activity.pendingCalendar && activity.pendingCalendarDate.isBlank()) return@LaunchedEffect
        val requestedDate = activity.pendingCalendarDate.ifBlank { Task.today() }
        val parsed = runCatching { LocalDate.parse(requestedDate) }.getOrNull()
        if (parsed == null) {
            activity.clearPendingCalendarOpen()
            return@LaunchedEffect
        }
        onCloseSurfaces()
        onSection(MainSection.Calendar)
        onSelectedDate(parsed.toString())
        onCalendarViewMode(
            if (activity.pendingCalendarDate.isBlank()) CalendarViewMode.Week else CalendarViewMode.Day,
        )
        activity.clearPendingCalendarOpen()
    }

    LaunchedEffect(activity?.pendingToday) {
        val activity = activity ?: return@LaunchedEffect
        if (!activity.pendingToday) return@LaunchedEffect
        onCloseSurfaces()
        onSection(MainSection.Tasks)
        onTaskTab(TaskTab.Today)
        onSelectedDate(Task.today())
        activity.clearPendingTodayOpen()
    }
}

@Composable
internal fun QinghuiTaskLaunchEffect(
    activity: MainActivity?,
    onCloseSurfaces: () -> Unit,
    onSection: (MainSection) -> Unit,
    onTaskTab: (TaskTab) -> Unit,
    onSelectedDate: (String) -> Unit,
    onCalendarViewMode: (CalendarViewMode) -> Unit,
    onOpenTaskEditor: (Task) -> Unit,
    loadTasks: suspend () -> List<Task>,
) {
    LaunchedEffect(
        activity?.pendingTaskId,
        activity?.pendingOccurrenceDate,
        activity?.pendingTaskSource,
        activity?.pendingTaskDate,
    ) {
        val taskId = activity?.pendingTaskId ?: return@LaunchedEffect
        onCloseSurfaces()
        when (activity.pendingTaskSource) {
            "today" -> {
                onSection(MainSection.Tasks)
                onTaskTab(TaskTab.Today)
                onSelectedDate(Task.today())
            }
            "week" -> {
                val sourceDate = runCatching { LocalDate.parse(activity.pendingTaskDate) }.getOrNull()
                if (sourceDate != null) {
                    onSection(MainSection.Calendar)
                    onSelectedDate(sourceDate.toString())
                    onCalendarViewMode(CalendarViewMode.Week)
                }
            }
        }
        val allTasks = loadTasks()
        val embeddedDate = taskId.substringAfter("::", "")
        val seriesId = taskId.substringBefore("::")
        val occurrenceDate = activity.pendingOccurrenceDate.ifBlank { embeddedDate }
        val series = allTasks.firstOrNull { it.id == seriesId }
        val task = if (series != null && occurrenceDate.isNotBlank() && series.supportsRepeatExpansion()) {
            val date = runCatching { LocalDate.parse(occurrenceDate) }.getOrNull()
            date?.let(series::repeatOccurrence) ?: series
        } else {
            allTasks.firstOrNull { it.id == taskId } ?: series
        }
        if (task != null) {
            if (task.repeatInstanceDate != null) onSelectedDate(task.scheduleDate)
            onOpenTaskEditor(task)
        }
        activity.clearPendingTaskOpen()
    }
}
