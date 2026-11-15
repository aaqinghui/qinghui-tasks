package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.data.supportsRepeatExpansion
import java.time.LocalDate
import java.time.temporal.ChronoUnit

internal fun taskOccurrencesCoveringDate(task: Task, date: LocalDate): List<Task> {
    if (task.deleted || task.isAbandoned) return emptyList()
    if (!task.supportsRepeatExpansion()) {
        return listOf(task).filter { calendarTaskCoversDate(it, date) }
    }
    val span = calendarTaskSpanDays(task).coerceAtMost(3_650)
    val start = date.minusDays(span + 1)
    val maxInstances = (ChronoUnit.DAYS.between(start, date) + 1).coerceAtLeast(1).toInt()
    return task.repeatOccurrences(start, date, maxInstances = maxInstances)
        .filter { calendarTaskCoversDate(it, date) }
}

internal fun selectedDayTaskOccurrences(tasks: List<Task>, selectedDate: String): List<Task> {
    val date = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return tasks.flatMap { taskOccurrencesCoveringDate(it, date) }
}

internal fun todayTaskOccurrences(tasks: List<Task>, today: LocalDate): List<Task> =
    tasks.flatMap { taskOccurrencesCoveringDate(it, today) }

internal fun overdueTaskOccurrences(tasks: List<Task>, today: String): List<Task> {
    val todayDate = runCatching { LocalDate.parse(today) }.getOrElse { LocalDate.now() }
    val rangeEnd = todayDate.minusDays(1)
    val candidates = tasks.flatMap { task ->
        if (task.supportsRepeatExpansion()) {
            val recent = task.repeatOccurrences(
                todayDate.minusDays(60),
                rangeEnd,
                maxInstances = 120,
            )
            if (recent.any { it.isOverdueOn(todayDate) }) {
                recent
            } else {
                // Sparse yearly/custom repeats may have no recent instance.
                task.repeatOccurrences(
                    todayDate.minusDays(400),
                    rangeEnd,
                    maxInstances = 500,
                )
            }
        } else {
            listOf(task)
        }
    }.filter { it.isOverdueOn(todayDate) }
    return candidates
        .groupBy { it.repeatSeriesId ?: it.id }
        .values
        .mapNotNull { instances ->
            instances.maxWithOrNull(
                compareBy<Task> { it.scheduleDate }.thenBy { it.scheduleTime },
            )
        }
        .sortedWith(compareBy<Task> { it.scheduleDate }.thenBy { it.scheduleTime }.thenBy { it.title })
}

private fun Task.isOverdueOn(today: LocalDate): Boolean {
    if (deleted || completed || isAbandoned || scheduleDate.isBlank()) return false
    val start = runCatching { LocalDate.parse(scheduleDate) }.getOrNull() ?: return false
    return calendarTaskEnd(this, start).isBefore(today)
}
