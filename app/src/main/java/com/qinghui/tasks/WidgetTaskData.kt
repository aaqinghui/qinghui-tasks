package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

internal data class WidgetTaskSnapshot(
    val tasks: List<Task>,
    val isUpcoming: Boolean,
)

internal fun widgetTaskSnapshot(allTasks: List<Task>, today: LocalDate): WidgetTaskSnapshot {
    val todayTasks = (todayTaskOccurrences(allTasks, today) + overdueTaskOccurrences(allTasks, today.toString()))
        .filter {
            !it.completed && !it.deleted && !it.isAbandoned && it.scheduleDate.isNotBlank()
        }
        .distinctBy { it.id }
        .sortedWith(widgetTaskOrder())
    val upcomingEnd = today.plusDays(QhControlPolicy.widgetUpcomingDays.toLong())
    val upcoming = allTasks.flatMap { task ->
        if (task.supportsRepeatExpansion()) {
            task.repeatOccurrences(today.plusDays(1), upcomingEnd)
        } else {
            listOf(task)
        }
    }.filter {
        !it.completed && !it.deleted && !it.isAbandoned && it.scheduleDate.isNotBlank() &&
            runCatching { LocalDate.parse(it.scheduleDate) in today.plusDays(1)..upcomingEnd }.getOrDefault(false)
    }.distinctBy { it.id }.sortedWith(widgetTaskOrder())
    return widgetTaskSnapshotForParts(todayTasks, upcoming)
}

internal fun widgetTaskSnapshotForParts(
    todayTasks: List<Task>,
    upcoming: List<Task>,
): WidgetTaskSnapshot = WidgetTaskSnapshot(
    tasks = todayTasks.ifEmpty { upcoming },
    isUpcoming = todayTasks.isEmpty() && upcoming.isNotEmpty(),
)

private fun widgetTaskOrder(): Comparator<Task> =
    compareBy<Task> { it.scheduleDate }.thenBy { it.scheduleTime }.thenBy { it.title }

internal fun widgetTaskMeta(task: Task, today: LocalDate): String {
    val time = task.scheduleTime.takeIf(String::isNotBlank)?.let { " $it" }.orEmpty()
    val date = runCatching { LocalDate.parse(task.scheduleDate) }.getOrNull() ?: return time
    val end = runCatching { LocalDate.parse(task.endDate) }.getOrNull()?.takeIf { !it.isBefore(date) } ?: date
    return when {
        end < today -> "逾期 · ${date.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))}$time"
        date < today -> "进行中 · 至 ${end.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))}$time"
        date == today -> "今天$time"
        else -> "${date.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))}$time"
    }
}
