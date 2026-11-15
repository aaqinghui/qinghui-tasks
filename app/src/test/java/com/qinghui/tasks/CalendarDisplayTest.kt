package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Test

class CalendarDisplayTest {
    @Test
    fun taskLimitIsClampedToSupportedRange() {
        assertEquals(3, normalizeCalendarTaskLimit(1))
        assertEquals(4, normalizeCalendarTaskLimit(4))
        assertEquals(6, normalizeCalendarTaskLimit(12))
    }

    @Test
    fun titleCharacterLimitIsClampedToSupportedRange() {
        assertEquals(4, normalizeCalendarTitleChars(1))
        assertEquals(8, normalizeCalendarTitleChars(8))
        assertEquals(16, normalizeCalendarTitleChars(30))
    }

    @Test
    fun longCalendarTitleUsesSingleEllipsis() {
        assertEquals("完成周报并同…", calendarTaskDisplayTitle("完成周报并同步项目进度", 6))
        assertEquals("短标题", calendarTaskDisplayTitle("短标题", 6))
        assertEquals("完成周报…", calendarTaskDisplayTitle("完成周报同步", 4))
    }
}
