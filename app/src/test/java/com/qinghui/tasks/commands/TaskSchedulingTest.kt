package com.qinghui.tasks.commands

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRowEdit
import com.qinghui.tasks.data.repeatOccurrence
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime

class TaskSchedulingTest {
    @Test
    fun overlapIsHalfOpenAndMovingKeepsCrossDayLength() {
        val task = Task(title = "跨日", dueDate = "2026-11-26", dueTime = "23:45", endDate = "2026-11-27", endTime = "01:30")
        val window = proposedSchedule(task, LocalDateTime.parse("2026-12-01T23:30"))
        assertEquals(105, window.minutes)
        assertEquals(LocalDateTime.parse("2026-12-02T01:15"), window.end)
        assertFalse(window.overlaps(ScheduleWindow(window.end, window.end.plusMinutes(30))))
        assertTrue(window.overlaps(ScheduleWindow(window.end.minusMinutes(1), window.end.plusMinutes(30))))
        assertEquals(30, proposedSchedule(Task(title = "待安排"), window.start).minutes)
        val dateOnly = Task(title = "无时刻跨日", dueDate = "2026-11-23", endDate = "2026-11-24")
        val wednesday = LocalDateTime.parse("2026-11-25T09:00")
        assertEquals(1_470, dateOnly.defaultScheduleMinutes())
        assertEquals(LocalDateTime.parse("2026-11-26T09:30"), proposedSchedule(dateOnly, wednesday).end)
    }

    @Test
    fun applyingAndUndoingScheduleKeepsAllDayInSync() {
        val allDay = Task(id = "all-day", title = "全天任务", dueDate = "2026-11-26")
        assertTrue(allDay.allDay)
        val timed = allDay.applySchedule(
            allDay.selectionId(),
            ScheduleFields.of(proposedSchedule(allDay, LocalDateTime.parse("2026-11-26T09:00"))),
        )
        assertFalse(timed.allDay)
        assertEquals("09:00", timed.dueTime)

        val undone = TaskRowEdit(allDay, timed).undoSchedule(timed.selectionId(), timed)
        assertTrue(undone.allDay)
        assertEquals("", undone.dueTime)

        val cleared = timed.applySchedule(timed.selectionId(), ScheduleFields("2026-11-27", "", "", ""))
        assertTrue(cleared.allDay)
    }

    @Test
    fun undoRevertsOnlyTheOriginalOccurrenceSchedule() {
        val date = LocalDate.parse("2026-11-26")
        val series = Task(
            title = "系列", dueDate = date.toString(), dueTime = "09:00", deadlineDate = "2026-11-27",
            repeatJson = """{"enabled":true,"type":"daily"}""",
        )
        val occurrence = requireNotNull(series.repeatOccurrence(date))
        val key = occurrence.selectionId()
        val scheduled = series.applySchedule(key, ScheduleFields.of(proposedSchedule(occurrence, date.atTime(10, 30))))
        val edited = scheduled.copy(title = "已改标题").withRepeatOverride(date.toString()) { it.put("note", "保留备注") }
        val restored = TaskRowEdit(series, scheduled).undoSchedule(key, edited)
        val restoredOccurrence = requireNotNull(restored.repeatOccurrence(date))
        assertEquals("已改标题", restored.title)
        assertEquals("保留备注", restoredOccurrence.note)
        assertEquals("09:00", restoredOccurrence.dueTime)
        assertEquals("2026-11-27", restoredOccurrence.deadlineDate)
        assertEquals("09:00", restored.repeatOccurrence(date.plusDays(1))?.dueTime)
    }
}
