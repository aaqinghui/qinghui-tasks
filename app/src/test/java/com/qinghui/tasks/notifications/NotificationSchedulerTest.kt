package com.qinghui.tasks.notifications

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrences
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

class NotificationSchedulerTest {
    @Test
    fun picksTheEarliestFutureTriggerForMovedRepeatInstances() {
        val task = Task(
            id = "weekly-moved",
            title = "周会",
            dueDate = "2026-11-02",
            dueTime = "09:00",
            repeatJson = """
                {"enabled":true,"type":"weekly","interval":1,
                 "instances":{"2026-11-02":{"date":"2026-11-03","title":"本周周会改期"}}}
            """.trimIndent(),
            createdAt = "2026-10-01T00:00:00Z",
        )
        val occurrences = task.repeatOccurrences(
            LocalDate.of(2026, 11, 2),
            LocalDate.of(2026, 12, 14),
        )
        val now = LocalDateTime.of(2026, 11, 2, 10, 0)
            .atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

        val next = NotificationScheduler.nextRepeatReminder(occurrences, slot = 0, nowMillis = now)

        assertEquals(
            LocalDateTime.of(2026, 11, 3, 9, 0)
                .atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(),
            next?.triggerAt,
        )
        assertEquals("本周周会改期", next?.title)
    }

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
