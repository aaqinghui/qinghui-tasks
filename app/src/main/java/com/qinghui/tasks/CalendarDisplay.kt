package com.qinghui.tasks

internal enum class CalendarTaskTextSize(val title: String, val sp: Float) {
    Small("小", 8f),
    Standard("标准", 9f),
    Large("大", 10f),
    ExtraLarge("特大", 11f),
}

internal data class CalendarDisplaySettings(
    val maxTasksPerDay: Int = 5,
    val maxTitleChars: Int = 8,
    val taskTextSize: CalendarTaskTextSize = CalendarTaskTextSize.Standard,
)

internal val calendarTaskLimitRange = 3..6
internal val calendarTitleCharsRange = 4..16

internal fun normalizeCalendarTaskLimit(value: Int): Int =
    value.coerceIn(calendarTaskLimitRange.first, calendarTaskLimitRange.last)

internal fun normalizeCalendarTitleChars(value: Int): Int =
    value.coerceIn(calendarTitleCharsRange.first, calendarTitleCharsRange.last)

internal fun calendarTaskDisplayTitle(title: String, maxChars: Int): String {
    val normalized = title.trim()
    val limit = normalizeCalendarTitleChars(maxChars)
    return if (normalized.length <= limit) normalized else normalized.take(limit).trimEnd() + "…"
}
