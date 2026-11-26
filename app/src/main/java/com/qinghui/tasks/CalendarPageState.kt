package com.qinghui.tasks

import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

internal fun calendarVisibleRange(selectedDate: String, mode: CalendarViewMode): Pair<LocalDate, LocalDate> {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return when (mode) {
        CalendarViewMode.List -> selected to selected.plusDays(6)
        CalendarViewMode.Year, CalendarViewMode.Month, CalendarViewMode.Day -> selected to selected
        CalendarViewMode.ThreeDay -> selected to selected.plusDays(2)
        CalendarViewMode.Week -> {
            val start = selected.minusDays((selected.dayOfWeek.value - 1).toLong())
            start to start.plusDays(6)
        }
    }
}

internal fun calendarSearchRange(
    visibleRange: Pair<LocalDate, LocalDate>,
    mode: CalendarViewMode,
    monthStyle: CalendarMonthStyle,
    dayExpanded: Boolean,
): Pair<LocalDate, LocalDate> {
    val date = visibleRange.first
    return when {
        mode == CalendarViewMode.Year -> date.withDayOfYear(1) to date.withDayOfYear(date.lengthOfYear())
        mode == CalendarViewMode.Month && monthStyle == CalendarMonthStyle.Schedule && !dayExpanded -> {
            val month = YearMonth.from(date)
            month.atDay(1) to month.atEndOfMonth()
        }
        else -> visibleRange
    }
}

internal fun calendarStep(selectedDate: String, mode: CalendarViewMode, direction: Long): String {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return when (mode) {
        CalendarViewMode.Year -> selected.plusYears(direction).toString()
        CalendarViewMode.Month -> shiftMonthPreservingDay(selectedDate, direction.toInt())
        CalendarViewMode.Week -> selected.plusWeeks(direction).toString()
        CalendarViewMode.ThreeDay -> selected.plusDays(direction * 3).toString()
        CalendarViewMode.List, CalendarViewMode.Day -> selected.plusDays(direction).toString()
    }
}

internal fun shiftMonthPreservingDay(selectedDate: String, monthOffset: Int): String {
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    val month = YearMonth.from(selected).plusMonths(monthOffset.toLong())
    return month.atDay(selected.dayOfMonth.coerceAtMost(month.lengthOfMonth())).toString()
}

internal fun dateForCalendarMonthPage(
    baseMonth: YearMonth,
    page: Int,
    centerPage: Int,
    selectedDate: String,
): String {
    val targetMonth = baseMonth.plusMonths((page - centerPage).toLong())
    val selected = runCatching { LocalDate.parse(selectedDate) }.getOrElse { LocalDate.now() }
    return targetMonth.atDay(selected.dayOfMonth.coerceAtMost(targetMonth.lengthOfMonth())).toString()
}

internal fun calendarAgendaDateLabel(date: String, today: LocalDate = LocalDate.now()): String {
    val parsed = runCatching { LocalDate.parse(date) }.getOrNull() ?: return "未安排日期"
    return when (parsed) {
        today -> "今天"
        today.plusDays(1) -> "明天"
        else -> parsed.format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA))
    }
}
