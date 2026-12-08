package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.ZoneId
import java.time.ZonedDateTime

class AgentTimeFormatTest {
    private val zone = ZoneId.of("Asia/Shanghai")

    private fun time(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int,
        second: Int = 0,
    ): Long = ZonedDateTime.of(year, month, day, hour, minute, second, 0, zone)
        .toInstant()
        .toEpochMilli()

    @Test
    fun missingTimestampIsUnknown() {
        val now = time(2026, 12, 9, 12, 0)
        assertEquals("未知时间", AgentTimeFormat.relative(0L, now, zone))
        assertEquals("未知时间", AgentTimeFormat.relative(-1L, now, zone))
    }

    @Test
    fun withinOneMinuteIsJustNow() {
        val now = time(2026, 12, 9, 12, 0)
        assertEquals("刚刚", AgentTimeFormat.relative(now, now, zone))
        assertEquals("刚刚", AgentTimeFormat.relative(now - 30_000L, now, zone))
        assertEquals("刚刚", AgentTimeFormat.relative(now - 60_000L, now, zone))
    }

    @Test
    fun futureTimestampIsJustNow() {
        val now = time(2026, 12, 9, 12, 0)
        assertEquals("刚刚", AgentTimeFormat.relative(now + 30_000L, now, zone))
    }

    @Test
    fun firstHourUsesMinutes() {
        val now = time(2026, 12, 9, 12, 0)
        assertEquals("1 分钟前", AgentTimeFormat.relative(now - 61_000L, now, zone))
        assertEquals("25 分钟前", AgentTimeFormat.relative(now - 25 * 60_000L, now, zone))
        assertEquals("59 分钟前", AgentTimeFormat.relative(now - 59 * 60_000L - 59_000L, now, zone))
    }

    @Test
    fun oneHourOrMoreUsesCalendarDate() {
        val now = time(2026, 12, 9, 12, 0)
        assertEquals("2026年12月9日", AgentTimeFormat.relative(now - 60 * 60_000L, now, zone))
        assertEquals("2026年12月9日", AgentTimeFormat.relative(now - 90 * 60_000L, now, zone))
    }

    @Test
    fun crossHourUsesOriginalCalendarDate() {
        val now = time(2026, 12, 9, 12, 30)
        val updated = time(2026, 12, 9, 11, 0)
        assertEquals("2026年12月9日", AgentTimeFormat.relative(updated, now, zone))
    }

    @Test
    fun crossYearUsesOriginalCalendarDate() {
        val now = time(2027, 1, 1, 0, 30)
        val updated = time(2026, 12, 31, 23, 0)
        assertEquals("2026年12月31日", AgentTimeFormat.relative(updated, now, zone))
    }
}
