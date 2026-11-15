package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

internal data class WidgetTaskSnapshot(
    val tasks: List<Task>,
    val isUpcoming: Boolean,
)

internal fun widgetTaskSnapshot(allTasks: List<Task>, today: LocalDate): WidgetTaskSnapshot {
    val active = allTasks.filter {
        !it.completed && !it.deleted && !it.isAbandoned && it.scheduleDate.isNotBlank()
    }
    val todayTasks = active.filter {
        runCatching { LocalDate.parse(it.scheduleDate) <= today }.getOrDefault(false)
    }.sortedWith(widgetTaskOrder())
    val upcoming = active.filter {
        runCatching { LocalDate.parse(it.scheduleDate) > today }.getOrDefault(false)
    }.sortedWith(widgetTaskOrder())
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
    return when {
        date < today -> "逾期 · ${date.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))}$time"
        date == today -> "今天$time"
        else -> "${date.format(DateTimeFormatter.ofPattern("M月d日", Locale.CHINA))}$time"
    }
}
