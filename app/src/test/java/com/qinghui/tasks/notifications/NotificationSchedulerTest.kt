package com.qinghui.tasks.notifications

import org.junit.Assert.assertEquals
import org.junit.Test

class NotificationSchedulerTest {
    @Test
    fun normalizesAndDeduplicatesReminderTimes() {
        assertEquals(
            listOf("09:30", "10:00"),
            NotificationScheduler.normalizedReminderTimes(
                scheduleTime = "9:30",
                reminderTimesJson = """["09:30","10:00","9:30"]""",
            ),
        )
    }

    @Test
    fun dropsInvalidReminderTimes() {
        assertEquals(
            listOf("08:00"),
            NotificationScheduler.normalizedReminderTimes(
                scheduleTime = "",
                reminderTimesJson = """["24:00","8:00","9:60"]""",
            ),
        )
    }
}
