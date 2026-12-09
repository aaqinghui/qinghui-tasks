package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.design.timedTaskWindow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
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
        assertEquals(8, normalizeCalendarTitleChars(1))
        assertEquals(8, normalizeCalendarTitleChars(8))
        assertEquals(8, normalizeCalendarTitleChars(10))
        assertEquals(8, normalizeCalendarTitleChars(16))
        assertEquals(8, normalizeCalendarTitleChars(30))
    }

    @Test
    fun longCalendarTitleUsesHardTruncation() {
        assertEquals("完成周报并同", calendarTaskDisplayTitle("完成周报并同步项目进度", 6))
        assertEquals("短标题", calendarTaskDisplayTitle("短标题", 6))
        assertEquals("完成周报", calendarTaskDisplayTitle("完成周报同步", 4))
    }

    @Test
    fun lunarAndHolidaySwitchesDefaultOffAndFlowIntoCalendarDisplay() {
        val defaults = AppSettings()
        assertFalse(defaults.calendarShowLunar)
        assertFalse(defaults.calendarShowHolidays)
        assertFalse(defaults.calendarShowObservances)
        assertFalse(defaults.calendarDisplay.showLunar)
        assertFalse(defaults.calendarDisplay.showHolidays)
        assertFalse(defaults.calendarDisplay.showObservances)

        val enabled = defaults.copy(
            calendarShowLunar = true,
            calendarShowHolidays = true,
            calendarShowObservances = true,
        )
        assertTrue(enabled.calendarDisplay.showLunar)
        assertTrue(enabled.calendarDisplay.showHolidays)
        assertTrue(enabled.calendarDisplay.showObservances)
    }

    @Test
    fun timedTimelineTaskKeepsItsStartAndDuration() {
        val task = Task(
            title = "专注",
            dueDate = "2026-11-27",
            dueTime = "09:00",
            endTime = "10:30",
        )

        val window = timedTaskWindow(task, 8, 18)

        assertEquals(60, window?.startWithinRange)
        assertEquals(90, window?.duration)
    }

    @Test
    fun timedTimelineTaskClipsToVisibleHours() {
        val task = Task(
            title = "早会",
            dueDate = "2026-11-27",
            dueTime = "08:30",
            endTime = "09:15",
        )

        val window = timedTaskWindow(task, 9, 18)

        assertEquals(0, window?.startWithinRange)
        assertEquals(15, window?.duration)
    }
}
