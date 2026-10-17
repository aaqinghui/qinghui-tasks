package com.qinghui.tasks

import java.time.LocalDate

internal data class ParsedQuickAddText(
    val title: String,
    val dueDate: String? = null,
    val reminderTime: String? = null,
)

internal object QuickAddTextParser {
    private val isoDate = Regex("""\b(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\b""")
    private val chineseDate = Regex("(?<!\\d)(\\d{1,2})月(\\d{1,2})日?")
    private val relativeDate = Regex("大后天|后天|明天|明早|今晚|今天")
    private val weekdayDate = Regex("(下|本|这)?(?:周|星期)([一二三四五六日天])")
    private val time = Regex(
        "(?:(上午|下午|晚上|中午|早上|早晨)\\s*)?(\\d{1,2}|[一二两三四五六七八九十]+)(?:[:：](\\d{2})|点(?:(\\d{1,2})分?|半)?|时(?:(\\d{1,2})分?)?)(?:\\s*(AM|PM))?",
        RegexOption.IGNORE_CASE,
    )

    fun parse(input: String, today: LocalDate = LocalDate.now()): ParsedQuickAddText {
        val date = findDate(input, today)
        val withoutDate = date?.let { input.removeRange(it.range) } ?: input
        val detectedTime = time.find(withoutDate)?.let(::parseTime)
        val withoutTime = detectedTime?.let { parsed ->
            val match = time.find(withoutDate)
            if (match == null) withoutDate else withoutDate.removeRange(match.range)
        } ?: withoutDate
        val title = withoutTime
            .replace(Regex("^[\\s,，、:：]+|[\\s,，、:：]+$"), "")
            .replace(Regex("\\s{2,}"), " ")
            .trim()
        return ParsedQuickAddText(title, date?.value?.toString(), detectedTime)
    }

    private fun findDate(input: String, today: LocalDate): DateMatch? {
        isoDate.find(input)?.let { match ->
            val date = runCatching {
                LocalDate.of(match.groupValues[1].toInt(), match.groupValues[2].toInt(), match.groupValues[3].toInt())
            }.getOrNull()
            if (date != null) return DateMatch(match.range, date)
        }
        chineseDate.find(input)?.let { match ->
            val date = runCatching {
                LocalDate.of(today.year, match.groupValues[1].toInt(), match.groupValues[2].toInt())
            }.getOrNull()
            if (date != null) return DateMatch(match.range, date)
        }
        relativeDate.find(input)?.let { match ->
            val offset = when (match.value) {
                "今天", "今晚" -> 0L
                "明天", "明早" -> 1L
                "后天" -> 2L
                else -> 3L
            }
            return DateMatch(match.range, today.plusDays(offset))
        }
        weekdayDate.find(input)?.let { match ->
            val weekday = when (match.groupValues[2]) {
                "一" -> 1L
                "二" -> 2L
                "三" -> 3L
                "四" -> 4L
                "五" -> 5L
                "六" -> 6L
                else -> 7L
            }
            val thisWeek = today.minusDays((today.dayOfWeek.value - 1).toLong()).plusDays(weekday - 1)
            val date = when (match.groupValues[1]) {
                "下" -> thisWeek.plusWeeks(1)
                "本", "这" -> thisWeek
                else -> if (thisWeek.isBefore(today)) thisWeek.plusWeeks(1) else thisWeek
            }
            return DateMatch(match.range, date)
        }
        return null
    }

    private fun parseTime(match: MatchResult): String? {
        val rawHour = match.groupValues[2].toIntOrNull() ?: parseChineseNumber(match.groupValues[2]) ?: return null
        val minute = when {
            match.groupValues[3].isNotBlank() -> match.groupValues[3].toIntOrNull() ?: return null
            match.value.endsWith("半") -> 30
            match.groupValues[4].isNotBlank() -> match.groupValues[4].toIntOrNull() ?: return null
            else -> match.groupValues[5].toIntOrNull() ?: 0
        }
        if (minute !in 0..59) return null
        val period = match.groupValues[1].ifBlank { match.groupValues[6] }.uppercase()
        var hour = rawHour
        if (hour !in 0..23) return null
        if (period in setOf("下午", "晚上", "PM") && hour in 1..11) hour += 12
        if (period in setOf("上午", "早上", "早晨", "AM") && hour == 12) hour = 0
        if (period == "中午" && hour in 1..10) hour += 12
        return "%02d:%02d".format(hour, minute)
    }

    private fun parseChineseNumber(value: String): Int? {
        val digits = mapOf('一' to 1, '二' to 2, '两' to 2, '三' to 3, '四' to 4, '五' to 5, '六' to 6, '七' to 7, '八' to 8, '九' to 9, '十' to 10)
        if ('十' in value) {
            val (tensText, onesText) = value.split("十", limit = 2)
            val tens = if (tensText.isBlank()) 1 else digits[tensText.singleOrNull()] ?: return null
            val ones = if (onesText.isBlank()) 0 else digits[onesText.singleOrNull()] ?: return null
            return tens * 10 + ones
        }
        if (value.length == 1) return digits[value[0]]
        return null
    }

    private data class DateMatch(val range: IntRange, val value: LocalDate)
}
