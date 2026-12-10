package com.qinghui.tasks.data

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/**
 * Lunar calendar conversion and month-view annotations.
 *
 * Conversion supports 1900-01-31 through 2100-12-31. The table and festival data are generated
 * from design/parity/lunar-calendar.json so Android, HarmonyOS and the CLI share one source.
 * All calculations use civil dates; no timezone conversion is involved.
 */
internal data class LunarDate(
    val year: Int,
    val month: Int,
    val day: Int,
    val isLeapMonth: Boolean,
)

internal enum class LunarFestivalCategory { Statutory, Common, Observance }

internal data class LunarFestival(
    val id: String,
    val name: String,
    val category: LunarFestivalCategory,
    val solarMonth: Int = 0,
    val solarDay: Int = 0,
    val lunarMonth: Int = 0,
    val lunarDay: Int = 0,
    val solarTerm: String = "",
    val lunarLastDay: Boolean = false,
    val nthWeekdayMonth: Int = 0,
    val nthWeekdayWeek: Int = 0,
    val nthWeekdayWeekday: Int = 0,
)

internal data class LunarOffRange(val start: LocalDate, val end: LocalDate) {
    operator fun contains(date: LocalDate): Boolean = !date.isBefore(start) && !date.isAfter(end)
}

internal data class LunarYearSchedule(
    val offRanges: List<LunarOffRange>,
    val workdays: Set<LocalDate>,
)

internal data class LunarConversionSample(
    val solar: LocalDate,
    val lunarYear: Int,
    val lunarMonth: Int,
    val lunarDay: Int,
    val isLeapMonth: Boolean,
)

internal data class LunarSolarTermSample(val date: LocalDate, val term: String)

internal data class LunarRecurrenceSample(
    val base: LocalDate,
    val lunarMonth: Int,
    val lunarDay: Int,
    val nextDates: List<LocalDate>,
)

internal enum class LunarDayBadge { Rest, Work }

internal data class LunarDayAnnotation(
    val secondary: String = "",
    val holidayName: String = "",
    val badge: LunarDayBadge? = null,
    val statutoryHoliday: Boolean = false,
)

internal object LunarCalendar {
    private val baseEpochDay = LocalDate.of(1900, 1, 31).toEpochDay()
    private val yearDayCache = IntArray(201)
    private val leapMonthCache = IntArray(201) { LunarCalendarData.lunarInfo[it] and 0x0f }

    private val solarFestivals: Map<Int, List<LunarFestival>> = LunarCalendarData.festivals
        .filter { it.solarMonth > 0 }
        .groupBy { it.solarMonth * 100 + it.solarDay }

    private val lunarFestivals: Map<Int, List<LunarFestival>> = LunarCalendarData.festivals
        .filter { it.lunarMonth > 0 }
        .groupBy { it.lunarMonth * 100 + it.lunarDay }

    private val solarTermFestivals: Map<String, LunarFestival> = LunarCalendarData.festivals
        .filter { it.solarTerm.isNotBlank() }
        .associateBy { it.solarTerm }

    private val lastDayFestivals: List<LunarFestival> = LunarCalendarData.festivals
        .filter { it.lunarLastDay }

    private val nthWeekdayFestivals: List<LunarFestival> = LunarCalendarData.festivals
        .filter { it.nthWeekdayMonth > 0 }

    private val solarCache = java.util.concurrent.ConcurrentHashMap<Long, LunarDate>()

    fun fromSolar(date: LocalDate): LunarDate? {
        // Bounded cache: month grids ask for the same dates repeatedly, but the map must not grow
        // without limit while the app browses far-away months.
        val key = date.toEpochDay()
        solarCache[key]?.let { return it }
        val computed = computeFromSolar(key)
        if (computed != null && solarCache.size < 8192) {
            solarCache.putIfAbsent(key, computed)
        }
        return computed
    }

    private fun computeFromSolar(epochDay: Long): LunarDate? {
        var offset = epochDay - baseEpochDay
        if (offset < 0) return null
        var year = 1900
        while (year <= 2100 && offset >= yearDays(year)) {
            offset -= yearDays(year)
            year++
        }
        if (year > 2100) return null
        val leap = leapMonth(year)
        var days = offset.toInt()
        for (month in 1..12) {
            val length = monthDays(year, month)
            if (days < length) return LunarDate(year, month, days + 1, false)
            days -= length
            if (leap == month) {
                val leapLength = leapDays(year)
                if (days < leapLength) return LunarDate(year, month, days + 1, true)
                days -= leapLength
            }
        }
        return null
    }

    fun toSolar(lunarYear: Int, lunarMonth: Int, lunarDay: Int, isLeapMonth: Boolean = false): LocalDate? {
        if (lunarYear !in 1900..2100 || lunarMonth !in 1..12 || lunarDay !in 1..30) return null
        val leap = leapMonth(lunarYear)
        if (isLeapMonth && leap != lunarMonth) return null
        var offset = 0L
        for (year in 1900 until lunarYear) offset += yearDays(year)
        for (month in 1 until lunarMonth) {
            offset += monthDays(lunarYear, month)
            if (leap == month) offset += leapDays(lunarYear)
        }
        if (isLeapMonth) offset += monthDays(lunarYear, lunarMonth)
        val length = if (isLeapMonth) leapDays(lunarYear) else monthDays(lunarYear, lunarMonth)
        if (lunarDay > length) return null
        offset += lunarDay - 1
        return LocalDate.ofEpochDay(baseEpochDay + offset)
    }

    fun hasLeapMonth(lunarYear: Int, month: Int): Boolean =
        lunarYear in 1900..2100 && leapMonth(lunarYear) == month

    fun lastDayOfLunarMonth(lunarYear: Int, month: Int): Int =
        if (month in 1..12 && lunarYear in 1900..2100) monthDays(lunarYear, month) else 0

    fun solarTerm(date: LocalDate): String? {
        if (date.year !in 1900..2100) return null
        val first = (date.monthValue - 1) * 2
        for (index in first..first + 1) {
            if (solarTermDate(date.year, index) == date) return LunarCalendarData.solarTermNames[index]
        }
        return null
    }

    fun monthName(month: Int, isLeapMonth: Boolean = false): String {
        val name = when (month) {
            1 -> "正月"
            2 -> "二月"
            3 -> "三月"
            4 -> "四月"
            5 -> "五月"
            6 -> "六月"
            7 -> "七月"
            8 -> "八月"
            9 -> "九月"
            10 -> "十月"
            11 -> "冬月"
            12 -> "腊月"
            else -> ""
        }
        return if (isLeapMonth && name.isNotEmpty()) "闰$name" else name
    }

    fun monthNumberName(month: Int): String = when (month) {
        1 -> "正"
        2 -> "二"
        3 -> "三"
        4 -> "四"
        5 -> "五"
        6 -> "六"
        7 -> "七"
        8 -> "八"
        9 -> "九"
        10 -> "十"
        11 -> "十一"
        12 -> "十二"
        else -> ""
    }

    fun dayName(day: Int): String {
        val digits = listOf("一", "二", "三", "四", "五", "六", "七", "八", "九", "十")
        return when {
            day in 1..10 -> "初" + digits[day - 1]
            day in 11..19 -> "十" + digits[day - 11]
            day == 20 -> "二十"
            day in 21..29 -> "廿" + digits[day - 21]
            day == 30 -> "三十"
            else -> ""
        }
    }

    fun repeatLabel(lunarMonth: Int, lunarDay: Int, isLeapMonth: Boolean = false): String {
        if (lunarMonth !in 1..12 || lunarDay !in 1..30) return "农历"
        val leap = if (isLeapMonth) "闰" else ""
        return "农历$leap${monthNumberName(lunarMonth)}月${dayName(lunarDay)}"
    }

    fun lunarDayLabel(lunar: LunarDate): String =
        if (lunar.day == 1) monthName(lunar.month, lunar.isLeapMonth) else dayName(lunar.day)

    /** Festivals matching [date], honoring the observance switch. */
    fun festivalsOn(date: LocalDate, includeObservances: Boolean): List<LunarFestival> {
        val lunar = fromSolar(date)
        val matches = mutableListOf<LunarFestival>()
        solarFestivals[date.monthValue * 100 + date.dayOfMonth]?.let(matches::addAll)
        if (lunar != null && !lunar.isLeapMonth) {
            // Lunar festivals are keyed by month/day; a leap month repeats the number but must not
            // duplicate the festival, so leap dates are excluded here.
            lunarFestivals[lunar.month * 100 + lunar.day]?.let(matches::addAll)
            if (lastDayFestivals.isNotEmpty() &&
                lunar.month == 12 &&
                lunar.day == lastDayOfLunarMonth(lunar.year, 12)
            ) {
                matches += lastDayFestivals
            }
        }
        solarTerm(date)?.let { term -> solarTermFestivals[term]?.let(matches::add) }
        nthWeekdayFestivals.forEach { festival ->
            if (nthWeekdayMatches(date, festival)) matches += festival
        }
        return matches
            .filter { includeObservances || it.category != LunarFestivalCategory.Observance }
            .distinctBy { it.id }
            .sortedBy { it.category.ordinal }
    }

    /**
     * Secondary label and 休/班 badge for every visible month-grid date.
     * Holiday names replace solar terms; solar terms replace the lunar day.
     */
    fun annotations(
        dates: List<LocalDate>,
        showLunar: Boolean,
        showHolidays: Boolean,
        showObservances: Boolean,
    ): Map<LocalDate, LunarDayAnnotation> {
        if (!showLunar && !showHolidays) return emptyMap()
        return dates.associateWith { date ->
            val lunar = fromSolar(date)
            val festivals = if (showHolidays) festivalsOn(date, showObservances) else emptyList()
            val holiday = festivals.firstOrNull()
            val term = if (showLunar) solarTerm(date) else null
            val lunarLabel = if (showLunar && lunar != null) lunarDayLabel(lunar) else null
            val secondary = holiday?.name ?: term ?: lunarLabel.orEmpty()
            val badge = if (showHolidays) badgeFor(date, holiday) else null
            LunarDayAnnotation(
                secondary = secondary,
                holidayName = holiday?.name.orEmpty(),
                badge = badge,
                statutoryHoliday = holiday?.category == LunarFestivalCategory.Statutory,
            )
        }
    }

    private fun badgeFor(date: LocalDate, holiday: LunarFestival?): LunarDayBadge? {
        val schedule = LunarCalendarData.annualSchedules[date.year]
        if (schedule != null) {
            if (date in schedule.workdays) return LunarDayBadge.Work
            if (schedule.offRanges.any { date in it }) return LunarDayBadge.Rest
            return null
        }
        // Years without an official schedule still mark the statutory festival day as a rest day.
        return if (holiday?.category == LunarFestivalCategory.Statutory) LunarDayBadge.Rest else null
    }

    private fun nthWeekdayMatches(date: LocalDate, festival: LunarFestival): Boolean {
        if (date.monthValue != festival.nthWeekdayMonth) return false
        if (date.dayOfWeek.value != festival.nthWeekdayWeekday) return false
        return if (festival.nthWeekdayWeek == -1) {
            date.plusWeeks(1).monthValue != date.monthValue
        } else {
            ((date.dayOfMonth - 1) / 7) + 1 == festival.nthWeekdayWeek
        }
    }

    private fun solarTermDate(year: Int, index: Int): LocalDate {
        // Correction dates win; otherwise the mean-solar formula uses solarTermInfo from
        // design/parity/lunar-calendar.json. The math is UTC-based because solar terms are not
        // local wall-clock events in this dataset.
        LunarCalendarData.solarTermCorrections[year * 100 + index]?.let { return it }
        val millis = (31556925974.7 * (year - 1900)).toLong() +
            LunarCalendarData.solarTermInfo[index] * 60_000L
        return Instant.ofEpochMilli(millis + SOLAR_TERM_EPOCH_MILLIS)
            .atZone(ZoneOffset.UTC)
            .toLocalDate()
    }

    private fun leapMonth(year: Int): Int =
        if (year in 1900..2100) leapMonthCache[year - 1900] else 0

    private fun leapDays(year: Int): Int {
        if (leapMonth(year) == 0) return 0
        return if (LunarCalendarData.lunarInfo[year - 1900] and 0x10000 != 0) 30 else 29
    }

    private fun monthDays(year: Int, month: Int): Int =
        if (LunarCalendarData.lunarInfo[year - 1900] and (0x10000 shr month) != 0) 30 else 29

    private fun yearDays(year: Int): Int {
        val index = year - 1900
        if (index !in 0..200) return 0
        val cached = yearDayCache[index]
        if (cached != 0) return cached
        var days = 0
        for (month in 1..12) days += monthDays(year, month)
        days += leapDays(year)
        yearDayCache[index] = days
        return days
    }

    private val SOLAR_TERM_EPOCH_MILLIS: Long =
        LocalDate.of(1900, 1, 6).atTime(2, 5).toInstant(ZoneOffset.UTC).toEpochMilli()
}
