package com.qinghui.tasks

import com.qinghui.tasks.data.LunarCalendar
import com.qinghui.tasks.data.LunarCalendarData
import com.qinghui.tasks.data.LunarDayBadge
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate

class LunarCalendarTest {
    @Test
    fun `generated conversion samples match`() {
        LunarCalendarData.conversionSamples.forEach { sample ->
            val lunar = LunarCalendar.fromSolar(sample.solar)
            assertEquals("solar ${sample.solar}", sample.lunarYear, lunar?.year)
            assertEquals("solar ${sample.solar}", sample.lunarMonth, lunar?.month)
            assertEquals("solar ${sample.solar}", sample.lunarDay, lunar?.day)
            assertEquals("solar ${sample.solar}", sample.isLeapMonth, lunar?.isLeapMonth)
        }
    }

    @Test
    fun `generated solar term samples match`() {
        LunarCalendarData.solarTermSamples.forEach { sample ->
            assertEquals("date ${sample.date}", sample.term, LunarCalendar.solarTerm(sample.date))
        }
        assertNull(LunarCalendar.solarTerm(LocalDate.of(2026, 12, 8)))
    }

    @Test
    fun `corrected solar terms match astronomical dates`() {
        assertEquals("处暑", LunarCalendar.solarTerm(LocalDate.of(2024, 8, 22)))
        assertNull(LunarCalendar.solarTerm(LocalDate.of(2024, 8, 23)))
        assertEquals("芒种", LunarCalendar.solarTerm(LocalDate.of(2026, 6, 5)))
        assertEquals("冬至", LunarCalendar.solarTerm(LocalDate.of(2026, 12, 22)))
    }

    @Test
    fun `supports the table boundary`() {
        val lunar = LunarCalendar.fromSolar(LocalDate.of(2100, 12, 31))
        assertEquals(2100, lunar?.year)
        assertEquals(LocalDate.of(2100, 12, 1), LunarCalendar.toSolar(2100, 11, 1))
    }

    @Test
    fun `lunar dates round trip`() {
        LunarCalendarData.conversionSamples.forEach { sample ->
            val solar = LunarCalendar.toSolar(
                sample.lunarYear,
                sample.lunarMonth,
                sample.lunarDay,
                sample.isLeapMonth,
            )
            assertEquals("lunar ${sample.lunarYear}-${sample.lunarMonth}-${sample.lunarDay}", sample.solar, solar)
        }
    }

    @Test
    fun `lunar labels follow calendar convention`() {
        assertEquals("冬月", LunarCalendar.lunarDayLabel(LunarCalendar.fromSolar(LocalDate.of(2026, 12, 9))!!))
        assertEquals("初二", LunarCalendar.lunarDayLabel(LunarCalendar.fromSolar(LocalDate.of(2026, 12, 10))!!))
        assertEquals("十三", LunarCalendar.lunarDayLabel(LunarCalendar.fromSolar(LocalDate.of(2026, 12, 21))!!))
        assertEquals("廿九", LunarCalendar.lunarDayLabel(LunarCalendar.fromSolar(LocalDate.of(2026, 2, 16))!!))
        assertEquals("三十", LunarCalendar.dayName(30))
        assertEquals("二十", LunarCalendar.dayName(20))
        assertEquals("农历十一月初五", LunarCalendar.repeatLabel(11, 5))
        assertEquals("农历闰六月初一", LunarCalendar.repeatLabel(6, 1, isLeapMonth = true))
    }

    @Test
    fun `annotations are empty when both switches are off`() {
        val dates = listOf(LocalDate.of(2026, 12, 9), LocalDate.of(2026, 12, 25))
        assertEquals(emptyMap<LocalDate, Any>(), LunarCalendar.annotations(dates, false, false, false))
    }

    @Test
    fun `lunar label and solar term render when holidays are off`() {
        val dates = listOf(
            LocalDate.of(2026, 12, 7),
            LocalDate.of(2026, 12, 9),
            LocalDate.of(2026, 12, 25),
        )
        val annotations = LunarCalendar.annotations(dates, showLunar = true, showHolidays = false, showObservances = false)
        assertEquals("大雪", annotations.getValue(LocalDate.of(2026, 12, 7)).secondary)
        assertEquals("冬月", annotations.getValue(LocalDate.of(2026, 12, 9)).secondary)
        assertEquals("十七", annotations.getValue(LocalDate.of(2026, 12, 25)).secondary)
        assertEquals("", annotations.getValue(LocalDate.of(2026, 12, 25)).holidayName)
        assertNull(annotations.getValue(LocalDate.of(2026, 12, 25)).badge)
    }

    @Test
    fun `holiday name replaces lunar text and statutory days carry badges`() {
        val dates = listOf(
            LocalDate.of(2026, 1, 1),
            LocalDate.of(2026, 1, 4),
            LocalDate.of(2026, 2, 17),
            LocalDate.of(2026, 12, 24),
            LocalDate.of(2026, 12, 25),
        )
        val annotations = LunarCalendar.annotations(dates, showLunar = true, showHolidays = true, showObservances = false)
        assertEquals("元旦", annotations.getValue(LocalDate.of(2026, 1, 1)).secondary)
        assertEquals(true, annotations.getValue(LocalDate.of(2026, 1, 1)).statutoryHoliday)
        assertEquals(LunarDayBadge.Rest, annotations.getValue(LocalDate.of(2026, 1, 1)).badge)
        assertEquals(LunarDayBadge.Work, annotations.getValue(LocalDate.of(2026, 1, 4)).badge)
        assertEquals("春节", annotations.getValue(LocalDate.of(2026, 2, 17)).secondary)
        assertEquals(LunarDayBadge.Rest, annotations.getValue(LocalDate.of(2026, 2, 17)).badge)
        assertEquals("平安夜", annotations.getValue(LocalDate.of(2026, 12, 24)).secondary)
        assertEquals("圣诞节", annotations.getValue(LocalDate.of(2026, 12, 25)).secondary)
        assertEquals(false, annotations.getValue(LocalDate.of(2026, 12, 25)).statutoryHoliday)
        assertNull(annotations.getValue(LocalDate.of(2026, 12, 25)).badge)
    }

    @Test
    fun `published 2027 schedule marks rest and makeup workdays`() {
        val dates = listOf(
            LocalDate.of(2027, 1, 2),
            LocalDate.of(2027, 1, 31),
            LocalDate.of(2027, 2, 6),
        )
        val annotations = LunarCalendar.annotations(dates, showLunar = true, showHolidays = true, showObservances = false)
        assertEquals(LunarDayBadge.Rest, annotations.getValue(LocalDate.of(2027, 1, 2)).badge)
        assertEquals(LunarDayBadge.Work, annotations.getValue(LocalDate.of(2027, 1, 31)).badge)
        assertEquals("春节", annotations.getValue(LocalDate.of(2027, 2, 6)).secondary)
        assertEquals(LunarDayBadge.Rest, annotations.getValue(LocalDate.of(2027, 2, 6)).badge)
    }

    @Test
    fun `observances only appear when enabled`() {
        val dates = listOf(LocalDate.of(2026, 12, 13), LocalDate.of(2026, 12, 20))
        val without = LunarCalendar.annotations(dates, showLunar = true, showHolidays = true, showObservances = false)
        assertEquals("初五", without.getValue(LocalDate.of(2026, 12, 13)).secondary)
        assertEquals("十二", without.getValue(LocalDate.of(2026, 12, 20)).secondary)
        val with = LunarCalendar.annotations(dates, showLunar = true, showHolidays = true, showObservances = true)
        assertEquals("国家公祭日", with.getValue(LocalDate.of(2026, 12, 13)).secondary)
        assertEquals("澳门回归", with.getValue(LocalDate.of(2026, 12, 20)).secondary)
    }

    @Test
    fun `holidays can render without lunar text`() {
        val dates = listOf(LocalDate.of(2026, 12, 25), LocalDate.of(2026, 12, 9))
        val annotations = LunarCalendar.annotations(dates, showLunar = false, showHolidays = true, showObservances = false)
        assertEquals("圣诞节", annotations.getValue(LocalDate.of(2026, 12, 25)).secondary)
        assertEquals("", annotations.getValue(LocalDate.of(2026, 12, 9)).secondary)
    }

    @Test
    fun `recurrence samples resolve to the same solar dates`() {
        LunarCalendarData.recurrenceSamples.forEach { sample ->
            assertEquals(
                "base ${sample.base} lunar ${sample.lunarMonth}-${sample.lunarDay}",
                sample.lunarMonth,
                LunarCalendar.fromSolar(sample.base)?.month,
            )
            assertEquals(sample.lunarDay, LunarCalendar.fromSolar(sample.base)?.day)
            sample.nextDates.forEach { next ->
                val lunar = LunarCalendar.fromSolar(next)
                assertEquals("next $next", sample.lunarMonth, lunar?.month)
                assertEquals("next $next", sample.lunarDay, lunar?.day)
                assertEquals("next $next", false, lunar?.isLeapMonth)
            }
        }
    }
}
