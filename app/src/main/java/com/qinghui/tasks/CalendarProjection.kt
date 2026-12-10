package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.interaction.QhInteractionRules
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit

/**
 * Calendar grid projection: month cells, per-day buckets and repeat/span expansion.
 *
 * Expansion is capped by shared control-policy limits so a monthly grid can never expand an
 * unbounded repeat rule; multi-day tasks occupy every intersected day. Harmony implements the same
 * rules in harmony/entry/src/main/ets/data/CalendarMatrixLogic.ets; QhCalendarMonthGrid only renders them.
 */
internal fun monthGridDates(month: YearMonth): List<LocalDate> {
    val first = month.atDay(1)
    // Weeks start on Monday; leading/trailing days keep the grid in complete rows.
    val offset = first.dayOfWeek.value - 1
    val cellCount = ((offset + month.lengthOfMonth() + 6) / 7) * 7
    val start = first.minusDays(offset.toLong())
    return List(cellCount) { start.plusDays(it.toLong()) }
}

/** Parse each task's dates once, then index only days intersecting the grid. */
internal fun projectMonthTasks(
    month: YearMonth,
    tasks: List<Task>,
    hideCompleted: Boolean,
): Map<LocalDate, List<Task>> {
    val dates = monthGridDates(month)
    val start = dates.first()
    val end = dates.last()
    val buckets = dates.associateWith { mutableListOf<Task>() }
    tasks.forEach { task ->
        val occurrences = if (task.supportsRepeatExpansion()) {
            calendarRepeatOccurrences(task, start, end)
        } else {
            listOf(task)
        }
        occurrences.forEach occurrenceLoop@ { occurrence ->
            if (occurrence.deleted || occurrence.isAbandoned || (hideCompleted && occurrence.completed)) return@occurrenceLoop
            val first = calendarTaskStart(occurrence) ?: return@occurrenceLoop
            val last = calendarTaskEnd(occurrence, first)
            var day = maxOf(first, start)
            val lastVisible = minOf(last, end)
            while (day <= lastVisible) {
                buckets[day]?.add(occurrence)
                day = day.plusDays(1)
            }
        }
    }
    return buckets.mapValues { (_, value) ->
        value.sortedBy {
            QhInteractionRules.calendarMonthEntrySortKey(it.completed, it.scheduleTime, it.title)
        }
    }
}

internal fun calendarTaskStart(task: Task): LocalDate? =
    runCatching { LocalDate.parse(task.scheduleDate) }.getOrNull()

/** Invalid or reversed end dates collapse to the start day instead of dropping the task. */
internal fun calendarTaskEnd(task: Task, start: LocalDate): LocalDate =
    runCatching { LocalDate.parse(task.endDate.ifBlank { task.scheduleDate }) }
        .getOrNull()
        ?.takeIf { !it.isBefore(start) }
        ?: start

internal fun calendarTaskSpanDays(task: Task): Long {
    val start = calendarTaskStart(task) ?: return 0
    return ChronoUnit.DAYS.between(start, calendarTaskEnd(task, start)).coerceAtLeast(0)
}

internal fun calendarRepeatOccurrences(task: Task, start: LocalDate, end: LocalDate): List<Task> {
    // Start expansion earlier by the task span so an occurrence beginning before the window is
    // still visible inside it; the scan is bounded by the shared control-policy limits.
    val expansionStart = start.minusDays(
        calendarTaskSpanDays(task).coerceAtMost(QhControlPolicy.repeatMaxScannedDays.toLong()),
    )
    val expansionLimit = ChronoUnit.DAYS.between(expansionStart, end).plus(1).coerceIn(1L, QhControlPolicy.repeatCalendarLimit.toLong()).toInt()
    return task.repeatOccurrences(expansionStart, end, maxInstances = expansionLimit)
}

internal fun calendarTaskCoversDate(task: Task, date: LocalDate): Boolean {
    val start = calendarTaskStart(task) ?: return false
    val end = calendarTaskEnd(task, start)
    return !date.isBefore(start) && !date.isAfter(end)
}

internal fun calendarTaskOverlaps(task: Task, start: LocalDate, end: LocalDate): Boolean {
    val taskStart = calendarTaskStart(task) ?: return false
    val taskEnd = calendarTaskEnd(task, taskStart)
    return !taskStart.isAfter(end) && !taskEnd.isBefore(start)
}
