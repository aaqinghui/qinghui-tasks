package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.data.repeatOccurrences
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class TaskRecurrenceTest {
    @Test
    fun `weekly rule projects selected weekdays without generating rows`() {
        val task = Task(
            id = "weekly",
            title = "健身",
            dueDate = "2026-11-16",
            repeatJson = """{"enabled":true,"type":"weekly","interval":1,"weekDays":[1,3,5]}""",
        )

        val occurrences = task.repeatOccurrences(
            LocalDate.parse("2026-11-16"),
            LocalDate.parse("2026-11-22"),
        )

        assertEquals(
            listOf("2026-11-16", "2026-11-18", "2026-11-20"),
            occurrences.map { it.repeatInstanceDate },
        )
        assertTrue(occurrences.all { it.repeatSeriesId == task.id })
    }

    @Test
    fun `monthly rule keeps one series and honors completion count`() {
        val task = Task(
            id = "monthly",
            title = "月度复盘",
            dueDate = "2026-01-31",
            repeatJson = """{"enabled":true,"type":"monthly","interval":1,"monthDays":[31],"endType":"count","endCount":3}""",
        )

        val occurrences = task.repeatOccurrences(
            LocalDate.parse("2026-01-01"),
            LocalDate.parse("2026-06-30"),
        )

        assertEquals(
            listOf("2026-01-31", "2026-02-28", "2026-03-31"),
            occurrences.map { it.repeatInstanceDate },
        )
    }

    @Test
    fun `skip removes only one occurrence and completion stays per date`() {
        val task = Task(
            id = "daily",
            title = "阅读",
            dueDate = "2026-11-15",
            repeatJson = """{"enabled":true,"type":"daily","interval":1}""",
        )
        val completed = task.withRepeatInstanceCompletion("2026-11-16", true)
        val skipped = completed.withRepeatInstanceSkipped("2026-11-17")
        val occurrences = skipped.repeatOccurrences(
            LocalDate.parse("2026-11-15"),
            LocalDate.parse("2026-11-18"),
        )

        assertEquals(listOf("2026-11-15", "2026-11-16", "2026-11-18"), occurrences.map { it.repeatInstanceDate })
        assertFalse(occurrences.first { it.repeatInstanceDate == "2026-11-15" }.completed)
        assertTrue(occurrences.first { it.repeatInstanceDate == "2026-11-16" }.completed)
    }

    @Test
    fun `yearly interval honors the configured number of years`() {
        val task = Task(
            id = "yearly",
            title = "年度复盘",
            dueDate = "2026-01-02",
            repeatJson = """{"enabled":true,"type":"yearly","interval":2,"months":[1],"monthDays":[2],"endType":"never"}""",
        )

        val occurrences = task.repeatOccurrences(
            LocalDate.parse("2026-01-01"),
            LocalDate.parse("2032-12-31"),
        )

        assertEquals(
            listOf("2026-01-02", "2028-01-02", "2030-01-02", "2032-01-02"),
            occurrences.map { it.repeatInstanceDate },
        )
    }

    @Test
    fun `an edited instance moved from outside the range is still projected`() {
        val task = Task(
            id = "moved",
            title = "调整到今天的实例",
            dueDate = "2026-11-01",
            repeatJson = """
                {"enabled":true,"type":"daily","interval":1,
                 "instances":{"2026-11-01":{"date":"2026-11-20","title":"已调整"}}}
            """.trimIndent(),
        )

        val moved = task.repeatOccurrences(
            LocalDate.parse("2026-11-20"),
            LocalDate.parse("2026-11-20"),
        )
        val originalSlot = task.repeatOccurrences(
            LocalDate.parse("2026-11-01"),
            LocalDate.parse("2026-11-01"),
        )

        val edited = moved.single { it.repeatInstanceDate == "2026-11-01" }
        assertEquals("2026-11-20", edited.scheduleDate)
        assertEquals("已调整", edited.title)
        assertTrue(moved.any { it.repeatInstanceDate == "2026-11-20" })
        assertTrue(originalSlot.isEmpty())
        assertEquals(
            edited,
            task.repeatOccurrence(LocalDate.parse("2026-11-01")),
        )
    }
}
