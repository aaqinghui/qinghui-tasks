package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class TaskDayLogicTest {
    @Test
    fun selectedDayContainsOnlyTasksCoveringThatDay() {
        val past = Task(id = "past", title = "12号任务", dueDate = "2026-11-12")
        val today = Task(id = "today", title = "15号任务", dueDate = "2026-11-15")
        val future = Task(id = "future", title = "17号任务", dueDate = "2026-11-17")
        val tasks = listOf(past, today, future)

        assertEquals(listOf(past), selectedDayTaskOccurrences(tasks, "2026-11-12"))
        assertEquals(listOf(today), selectedDayTaskOccurrences(tasks, "2026-11-15"))
        assertEquals(listOf(future), selectedDayTaskOccurrences(tasks, "2026-11-17"))
    }

    @Test
    fun selectedDayIncludesSpanningAndRepeatingOccurrencesOnly() {
        val spanning = Task(
            id = "span",
            title = "跨三天",
            dueDate = "2026-11-14",
            endDate = "2026-11-16",
        )
        val repeating = Task(
            id = "daily",
            title = "每日复盘",
            dueDate = "2026-11-10",
            repeatJson = """{"enabled":true,"type":"daily"}""",
        )

        assertEquals(
            listOf(spanning),
            selectedDayTaskOccurrences(listOf(spanning), "2026-11-15"),
        )
        val occurrences = selectedDayTaskOccurrences(listOf(repeating), "2026-11-15")
        assertEquals(1, occurrences.size)
        assertEquals("daily::2026-11-15", occurrences.single().id)
        assertEquals("2026-11-15", occurrences.single().scheduleDate)
    }

    @Test
    fun todayListAlwaysUsesActualTodayInsteadOfBrowsingDate() {
        val past = Task(id = "past", title = "12号任务", dueDate = "2026-11-12")
        val today = Task(id = "today", title = "15号任务", dueDate = "2026-11-15")
        val future = Task(id = "future", title = "17号任务", dueDate = "2026-11-17")
        val tasks = listOf(past, today, future)

        assertEquals(
            listOf(today),
            todayTaskOccurrences(tasks, LocalDate.of(2026, 11, 15)),
        )
    }

    @Test
    fun overdueIsDerivedFromActualTodayInsteadOfSelectedDay() {
        val yesterday = Task(id = "yesterday", title = "昨天", dueDate = "2026-11-14")
        val today = Task(id = "today", title = "今天", dueDate = "2026-11-15")
        val spanning = Task(id = "spanning", title = "跨今天", dueDate = "2026-11-14", endDate = "2026-11-16")

        assertEquals(
            listOf(yesterday),
            overdueTaskOccurrences(listOf(yesterday, today, spanning), "2026-11-15"),
        )
        assertEquals("今天", taskScheduleLabel(today, "2026-11-15"))
        assertEquals("11月12日", taskScheduleLabel(
            Task(id = "past-label", title = "过去", dueDate = "2026-11-12"),
            "2026-11-15",
        ))
    }

    @Test
    fun overdueRepeatSeriesUsesOnlyItsLatestPendingOccurrence() {
        val repeat = Task(
            id = "daily",
            title = "每日复盘",
            dueDate = "2026-11-10",
            repeatJson = """{"enabled":true,"type":"daily"}""",
        )
        val overdue = overdueTaskOccurrences(listOf(repeat), "2026-11-15")
        assertEquals(1, overdue.size)
        assertEquals("2026-11-14", overdue.single().scheduleDate)
        assertTrue(overdue.single().repeatSeriesId == "daily")
    }

    @Test
    fun overdueWindowFindsSparseYearlyRepeat() {
        val yearly = Task(
            id = "yearly",
            title = "年度复盘",
            dueDate = "2025-08-15",
            repeatJson = """{"enabled":true,"type":"yearly"}""",
        )

        val overdue = overdueTaskOccurrences(listOf(yearly), "2026-11-15")
        assertEquals(1, overdue.size)
        assertEquals("2026-08-15", overdue.single().scheduleDate)
    }
}
