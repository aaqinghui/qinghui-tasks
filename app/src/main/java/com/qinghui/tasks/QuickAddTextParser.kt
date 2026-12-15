package com.qinghui.tasks

import com.qinghui.tasks.data.TaskPriority
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter

internal data class ParsedQuickAddText(
    val title: String,
    val dueDate: String? = null,
    val dueTime: String? = null,
    val reminderTime: String? = null,
    val priority: TaskPriority? = null,
    val tagNames: List<String> = emptyList(),
    val projectName: String? = null,
    val advanceIgnored: Boolean = false,
)

internal object QuickAddTextParser {
    private val isoDate = Regex("""(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)""")
    private val chineseDate = Regex("""(?:(\d{4})年)?(\d{1,2})月(\d{1,2})[日号]?""")
    private val nextMonthDate = Regex("""下个?月\s*(\d{1,2})[日号]?""")
    private val monthEnd = Regex("""下个?月底|这个月底|本月底|月底""")
    private val relativeDate = Regex("""大后天|后天|明天|明早|今晚|今天""")
    private val relativeDays = Regex("""(?<!\d)(\d{1,3})\s*天后""")
    private val relativeWeeks = Regex("""(?<!\d)(\d{1,2})\s*周后""")
    private val weekdayDate = Regex("""(下下|下|本|这)?(?:周|星期)([一二三四五六日天])""")
    private val weekendDate = Regex("""(下|本|这)?周末""")
    private val priorityToken = Regex(
        """(?<![A-Za-z0-9_])!(高|中|低|p[123])(?![A-Za-z0-9_])""",
        RegexOption.IGNORE_CASE,
    )
    private val tagToken = Regex("""(?<![A-Za-z0-9_])#([\p{L}\p{N}_-]{1,32})""")
    private val projectToken = Regex("""(?<![A-Za-z0-9_])@([\p{L}\p{N}_-]{1,60})""")
    private val advanceReminder = Regex(
        """提前\s*(半小时|半(?:个)?小时|(\d{1,3})\s*分钟|(\d{1,2})\s*(?:个)?小时)""",
    )
    private val clockTime = Regex(
        """(?:(上午|下午|晚上|中午|早上|早晨|凌晨)\s*)?(?<!\d)(\d{1,2})\s*[:：]\s*(\d{2})(?!\d)(?:\s*(AM|PM))?""",
        RegexOption.IGNORE_CASE,
    )
    private val chineseTime = Regex(
        """(?:(上午|下午|晚上|中午|早上|早晨|凌晨)\s*)?(\d{1,2}|[一二两三四五六七八九十]+)\s*(?:点|时)(?:(半)|(\d{1,2})\s*分?)?(?:\s*(AM|PM))?""",
        RegexOption.IGNORE_CASE,
    )

    fun parse(input: String, today: LocalDate = LocalDate.now()): ParsedQuickAddText {
        val trimmed = input.trim()
        if (Regex("""^https?://\S+$""", RegexOption.IGNORE_CASE).matches(trimmed)) {
            return ParsedQuickAddText(title = trimmed)
        }
        val metadata = extractMetadata(input)
        val withoutMetadata = input.removeRanges(metadata.ranges)
        val date = findDate(withoutMetadata, today)
        val withoutDate = date?.let { withoutMetadata.removeRange(it.range) } ?: withoutMetadata
        val timeMatch = findTime(withoutDate)
        val parsedTime = timeMatch?.let {
            parseTime(it.match, it.periodHint ?: date?.periodHint, it.isClock)
        }
        val withoutTime = if (timeMatch != null) withoutDate.removeRange(timeMatch.match.range) else withoutDate
        val advance = if (parsedTime != null) findAdvanceReminder(withoutTime) else null
        val advanceCrossesMidnight = advance != null && parsedTime != null && advance.minutes > clockMinutes(parsedTime)
        val effectiveAdvance = advance.takeUnless { advanceCrossesMidnight }
        val withoutAdvance = advance?.let { withoutTime.removeRange(it.range) } ?: withoutTime
        val title = withoutAdvance
            .replace(Regex("""^[\s,，、;；:：]+|[\s,，、;；:：]+$"""), "")
            .replace(Regex("""\s{2,}"""), " ")
            .trim()
        val reminderTime = parsedTime?.let { time ->
            val offset = effectiveAdvance?.minutes ?: 0
            if (offset <= 0) time else shiftTime(time, -offset)
        }
        return ParsedQuickAddText(
            title = title,
            dueDate = date?.value?.toString(),
            dueTime = parsedTime,
            reminderTime = reminderTime,
            priority = metadata.priority,
            tagNames = metadata.tagNames,
            projectName = metadata.projectName,
            advanceIgnored = advanceCrossesMidnight,
        )
    }

    private fun extractMetadata(input: String): MetadataMatch {
        val ranges = mutableListOf<IntRange>()
        val priorityMatches = priorityToken.findAll(input).toList()
        val priority = priorityMatches.firstOrNull()?.let { match ->
            when (match.groupValues[1].lowercase()) {
                "高", "p1" -> TaskPriority.HIGH
                "中", "p2" -> TaskPriority.MEDIUM
                "低", "p3" -> TaskPriority.LOW
                else -> null
            }
        }
        priorityMatches.forEach { ranges += it.range }
        val tagNames = tagToken.findAll(input).map { match ->
            ranges += match.range
            match.groupValues[1].trim()
        }.filter(String::isNotBlank).distinctBy { it.lowercase() }.toList()
        val projectMatches = projectToken.findAll(input).toList()
        val projectName = projectMatches.firstOrNull()?.groupValues?.get(1)?.trim()
            ?.takeIf(String::isNotBlank)
        projectMatches.forEach { ranges += it.range }
        return MetadataMatch(priority, tagNames, projectName, ranges)
    }

    private fun findDate(input: String, today: LocalDate): DateMatch? {
        val matches = mutableListOf<DateMatch>()

        isoDate.find(input)?.let { match ->
            runCatching {
                LocalDate.of(
                    match.groupValues[1].toInt(),
                    match.groupValues[2].toInt(),
                    match.groupValues[3].toInt(),
                )
            }.getOrNull()?.let { matches += DateMatch(match.range, it) }
        }
        chineseDate.find(input)?.let { match ->
            val explicitYear = match.groupValues[1].toIntOrNull()
            val month = match.groupValues[2].toIntOrNull()
            val day = match.groupValues[3].toIntOrNull()
            if (month != null && day != null) {
                var date = runCatching { LocalDate.of(explicitYear ?: today.year, month, day) }.getOrNull()
                if (explicitYear == null && date != null && date.isBefore(today.minusDays(31))) {
                    date = date.plusYears(1)
                }
                date?.let { matches += DateMatch(match.range, it) }
            }
        }
        nextMonthDate.find(input)?.let { match ->
            val day = match.groupValues[1].toIntOrNull() ?: return@let
            val targetMonth = today.plusMonths(1)
            val date = runCatching {
                LocalDate.of(targetMonth.year, targetMonth.monthValue, day.coerceAtMost(targetMonth.lengthOfMonth()))
            }.getOrNull()
            date?.let { matches += DateMatch(match.range, it) }
        }
        monthEnd.find(input)?.let { match ->
            val base = if (match.value.startsWith("下")) today.plusMonths(1) else today
            matches += DateMatch(match.range, base.withDayOfMonth(base.lengthOfMonth()))
        }
        relativeDate.find(input)?.let { match ->
            val offset = when (match.value) {
                "今天", "今晚" -> 0L
                "明天", "明早" -> 1L
                "后天" -> 2L
                else -> 3L
            }
            val periodHint = when (match.value) {
                "今晚" -> "晚上"
                "明早" -> "早上"
                else -> null
            }
            matches += DateMatch(match.range, today.plusDays(offset), periodHint)
        }
        relativeDays.find(input)?.let { match ->
            val days = match.groupValues[1].toIntOrNull() ?: return@let
            matches += DateMatch(match.range, today.plusDays(days.toLong()))
        }
        relativeWeeks.find(input)?.let { match ->
            val weeks = match.groupValues[1].toIntOrNull() ?: return@let
            matches += DateMatch(match.range, today.plusWeeks(weeks.toLong()))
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
                "下下" -> thisWeek.plusWeeks(2)
                "本", "这" -> thisWeek
                else -> if (thisWeek.isBefore(today)) thisWeek.plusWeeks(1) else thisWeek
            }
            matches += DateMatch(match.range, date)
        }
        weekendDate.find(input)?.let { match ->
            val daysUntilSunday = (7 - today.dayOfWeek.value) % 7
            var date = today.plusDays(daysUntilSunday.toLong())
            if (match.groupValues[1] == "下") date = date.plusWeeks(1)
            matches += DateMatch(match.range, date)
        }

        return matches.minByOrNull { it.range.first }
    }

    private fun findTime(input: String): TimeMatch? {
        clockTime.find(input)?.let { match ->
            return TimeMatch(match, match.groupValues[1].takeIf(String::isNotBlank), isClock = true)
        }
        chineseTime.find(input)?.let { match ->
            return TimeMatch(match, match.groupValues[1].takeIf(String::isNotBlank), isClock = false)
        }
        return null
    }

    private fun parseTime(match: MatchResult, periodHint: String?, isClock: Boolean): String? {
        val rawHour = match.groupValues[2].toIntOrNull()
            ?: parseChineseNumber(match.groupValues[2])
            ?: return null
        val minute = if (isClock) {
            match.groupValues[3].toIntOrNull() ?: return null
        } else {
            when {
                match.groupValues[3].isNotBlank() -> 30
                match.groupValues[4].isNotBlank() -> match.groupValues[4].toIntOrNull() ?: return null
                else -> 0
            }
        }
        if (minute !in 0..59) return null
        val period = periodHint
            ?: match.groupValues[1].takeIf(String::isNotBlank)
            ?: if (isClock) {
                match.groupValues[4].takeIf(String::isNotBlank)
            } else {
                match.groupValues[5].takeIf(String::isNotBlank)
            }.orEmpty()
        var hour = rawHour
        if (hour !in 0..23) return null
        if (period in setOf("下午", "晚上", "PM") && hour in 1..11) hour += 12
        if (period in setOf("上午", "早上", "早晨", "凌晨", "AM") && hour == 12) hour = 0
        if (period == "中午" && hour in 1..10) hour += 12
        return "%02d:%02d".format(hour, minute)
    }

    private fun findAdvanceReminder(input: String): AdvanceReminder? {
        val match = advanceReminder.find(input) ?: return null
        val minutes = when {
            match.groupValues[2].isNotBlank() -> match.groupValues[2].toIntOrNull()
            match.groupValues[3].isNotBlank() -> match.groupValues[3].toIntOrNull()?.times(60)
            else -> 30
        } ?: return null
        return AdvanceReminder(match.range, minutes)
    }

    private fun clockMinutes(time: String): Int {
        val parsed = runCatching { LocalTime.parse(time) }.getOrNull() ?: return 0
        return parsed.hour * 60 + parsed.minute
    }

    private fun shiftTime(time: String, minutes: Int): String {
        val parsed = runCatching { LocalTime.parse(time) }.getOrNull() ?: return time
        return parsed.plusMinutes(minutes.toLong()).format(DateTimeFormatter.ofPattern("HH:mm"))
    }

    private fun parseChineseNumber(value: String): Int? {
        val digits = mapOf(
            '一' to 1,
            '二' to 2,
            '两' to 2,
            '三' to 3,
            '四' to 4,
            '五' to 5,
            '六' to 6,
            '七' to 7,
            '八' to 8,
            '九' to 9,
            '十' to 10,
        )
        if ('十' in value) {
            val (tensText, onesText) = value.split("十", limit = 2)
            val tens = if (tensText.isBlank()) 1 else digits[tensText.singleOrNull()] ?: return null
            val ones = if (onesText.isBlank()) 0 else digits[onesText.singleOrNull()] ?: return null
            return tens * 10 + ones
        }
        if (value.length == 1) return digits[value[0]]
        return null
    }

    private fun String.removeRanges(ranges: List<IntRange>): String = ranges
        .filter { it.first >= 0 && it.last < length }
        .sortedByDescending { it.first }
        .fold(this) { text, range -> text.removeRange(range) }

    private data class MetadataMatch(
        val priority: TaskPriority?,
        val tagNames: List<String>,
        val projectName: String?,
        val ranges: List<IntRange>,
    )

    private data class DateMatch(
        val range: IntRange,
        val value: LocalDate,
        val periodHint: String? = null,
    )

    private data class TimeMatch(
        val match: MatchResult,
        val periodHint: String?,
        val isClock: Boolean,
    )

    private data class AdvanceReminder(
        val range: IntRange,
        val minutes: Int,
    )
}
