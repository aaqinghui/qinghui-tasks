package com.qinghui.tasks

import com.qinghui.tasks.interaction.QhInteractionRules

internal data class CalendarDisplaySettings(
    val maxTasksPerDay: Int = QhInteractionRules.calendarTaskLimitDefault,
    val maxTitleChars: Int = QhInteractionRules.calendarTitleCharsLong,
    val showLunar: Boolean = false,
    val showHolidays: Boolean = false,
    val showObservances: Boolean = false,
)

internal val calendarTaskLimitRange =
    QhInteractionRules.calendarTaskLimitMin..QhInteractionRules.calendarTaskLimitMax
internal val calendarTitleCharsOptions = listOf(
    QhInteractionRules.calendarTitleCharsShort,
    QhInteractionRules.calendarTitleCharsMedium,
    QhInteractionRules.calendarTitleCharsLong,
)

internal fun normalizeCalendarTaskLimit(value: Int): Int =
    QhInteractionRules.calendarMonthTaskLimit(value)

internal fun normalizeCalendarTitleChars(value: Int): Int =
    QhInteractionRules.calendarMonthTitleChars(value)

internal fun calendarTaskDisplayTitle(title: String, maxChars: Int): String {
    val normalized = title.trim()
    val limit = normalizeCalendarTitleChars(maxChars)
    return if (normalized.length <= limit) normalized else normalized.take(limit).trimEnd()
}
