package com.qinghui.tasks

import com.qinghui.tasks.data.ExternalEventOccurrence
import com.qinghui.tasks.data.asCalendarTask
import com.qinghui.tasks.data.eventForTaskId
import com.qinghui.tasks.data.isExternalCalendarTask
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ExternalCalendarTest {
    @Test
    fun externalEventBecomesReadOnlyCalendarTaskWithoutChangingStoredEvents() {
        val event = ExternalEventOccurrence(
            id = "event-1",
            subscriptionId = "sub-1",
            calendarId = "calendar-1",
            calendarName = "团队日历",
            calendarColor = "#336699",
            uid = "uid-1",
            recurrenceId = "2026-11-16T01:00:00Z",
            title = "项目评审",
            description = "评审新版本",
            location = "会议室 A",
            startDate = "2026-11-16",
            endDate = "2026-11-16",
            startTime = "09:00",
            endTime = "10:00",
            allDay = false,
            timezone = "Asia/Shanghai",
            status = "confirmed",
            url = "https://example.com/event",
            sourceName = "团队日历",
            recurring = true,
        )

        val task = event.asCalendarTask()

        assertTrue(isExternalCalendarTask(task))
        assertEquals("项目评审", task.title)
        assertEquals("2026-11-16", task.scheduleDate)
        assertEquals("09:00", task.scheduleTime)
        assertEquals("external", task.projectId)
        assertFalse(task.completed)
        assertFalse(task.dirty)
        assertTrue(task.note.contains("会议室 A"))
        assertEquals(event, listOf(event).eventForTaskId("external::event-1"))
        assertNull(listOf(event).eventForTaskId("external::missing"))
    }
}
