package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.LocalDate

internal data class WeekWidgetDay(
    val date: LocalDate,
    val tasks: List<Task>,
)

internal data class WeekWidgetSnapshot(
    val today: LocalDate,
    val days: List<WeekWidgetDay>,
)

internal fun weekWidgetSnapshot(allTasks: List<Task>, today: LocalDate): WeekWidgetSnapshot =
    WeekWidgetSnapshot(
        today = today,
        days = (0L until QhControlPolicy.widgetWeekDays.toLong()).map { offset ->
            val date = today.plusDays(offset)
            val tasks = allTasks
                .flatMap { taskOccurrencesCoveringDate(it, date) }
                .filter {
                    !it.completed &&
                        !it.deleted &&
                        !it.isAbandoned &&
                        it.scheduleDate.isNotBlank() &&
                        it.scheduleDate <= date.toString() &&
                        it.endDate.ifBlank { it.scheduleDate } >= date.toString()
                }
                .distinctBy { it.id }
                .sortedWith(
                    compareBy<Task> { it.scheduleTime.ifBlank { "00:00" } }
                        .thenBy { it.title },
                )
            WeekWidgetDay(date, tasks)
        },
    )

internal fun weekWidgetDayLabel(date: LocalDate, today: LocalDate): String {
    if (date == today) return "今天"
    return listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")[date.dayOfWeek.value - 1]
}

internal fun weekWidgetDateLabel(date: LocalDate, today: LocalDate): String =
    if (date.year == today.year && date.monthValue == today.monthValue) {
        date.dayOfMonth.toString()
    } else {
        "${date.monthValue}/${date.dayOfMonth}"
    }

internal fun weekWidgetVisibleSlots(taskCount: Int): Int = when {
    taskCount <= 2 -> 2
    taskCount == 3 -> 3
    else -> 4
}

internal fun weekWidgetTimeLabel(
    task: Task,
    date: LocalDate,
    overlapping: Boolean = false,
): String {
    val time = task.scheduleTime.takeIf {
        task.scheduleDate == date.toString() && it.isNotBlank()
    } ?: "全天"
    return if (overlapping && time != "全天") "$time · 重叠" else time
}

internal fun weekWidgetOverlaps(task: Task, dayTasks: List<Task>): Boolean {
    if (task.scheduleTime.isBlank()) return false
    val start = clockMinutes(task.scheduleTime) ?: return false
    val end = clockMinutes(task.endTime)?.takeIf { it > start } ?: (start + 30)
    return dayTasks.any { other ->
        other.id != task.id &&
            other.scheduleDate == task.scheduleDate &&
            other.scheduleTime.isNotBlank() &&
            clockMinutes(other.scheduleTime).let { otherStart ->
                if (otherStart == null) {
                    false
                } else {
                    val otherEnd = clockMinutes(other.endTime)?.takeIf { it > otherStart } ?: (otherStart + 30)
                    start < otherEnd && otherStart < end
                }
            }
    }
}

private fun clockMinutes(value: String): Int? {
    val parts = value.split(':')
    if (parts.size != 2) return null
    val hour = parts[0].toIntOrNull() ?: return null
    val minute = parts[1].toIntOrNull() ?: return null
    if (hour !in 0..23 || minute !in 0..59) return null
    return hour * 60 + minute
}

internal fun weekWidgetMoreLabel(hiddenCount: Int): String = "+$hiddenCount"

internal fun weekWidgetCompactTitle(
    title: String,
    limit: Int = QhControlPolicy.widgetWeekCompactTitle,
): String {
    val count = title.codePointCount(0, title.length)
    if (count <= limit) return title
    val end = title.offsetByCodePoints(0, limit - 1)
    return "${title.substring(0, end)}…"
}
