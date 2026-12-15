package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskPriority
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalDate

class MatrixPriorityTest {
    private val today = LocalDate.of(2026, 11, 15)

    private fun task(priority: TaskPriority, dueDate: String = ""): Task =
        Task(id = priority.name + dueDate, title = "矩阵任务", priority = priority, dueDate = dueDate)

    @Test
    fun highAndMediumPrioritiesAreImportant() {
        assertEquals(
            MatrixQuadrant.ImportantUrgent,
            matrixQuadrant(task(TaskPriority.HIGH, "2026-11-16"), today),
        )
        assertEquals(
            MatrixQuadrant.ImportantNotUrgent,
            matrixQuadrant(task(TaskPriority.HIGH, "2026-11-30"), today),
        )
        assertEquals(
            MatrixQuadrant.ImportantUrgent,
            matrixQuadrant(task(TaskPriority.MEDIUM, "2026-11-15"), today),
        )
        assertEquals(
            MatrixQuadrant.ImportantNotUrgent,
            matrixQuadrant(task(TaskPriority.MEDIUM), today),
        )
    }

    @Test
    fun lowAndNoPriorityAreNotImportant() {
        assertEquals(
            MatrixQuadrant.NotImportantUrgent,
            matrixQuadrant(task(TaskPriority.LOW, "2026-11-14"), today),
        )
        assertEquals(
            MatrixQuadrant.NotImportantNotUrgent,
            matrixQuadrant(task(TaskPriority.NONE, "2026-11-30"), today),
        )
        assertEquals(
            MatrixQuadrant.NotImportantNotUrgent,
            matrixQuadrant(task(TaskPriority.NONE), today),
        )
    }

    @Test
    fun threeDayWindowControlsUrgency() {
        assertEquals(
            MatrixQuadrant.NotImportantUrgent,
            matrixQuadrant(task(TaskPriority.LOW, "2026-11-18"), today),
        )
        assertEquals(
            MatrixQuadrant.NotImportantNotUrgent,
            matrixQuadrant(task(TaskPriority.LOW, "2026-11-19"), today),
        )
    }

    @Test
    fun completedMonthlyOccurrenceDoesNotLeaveItsTemplateInUrgent() {
        val series = task(TaskPriority.HIGH, "2026-10-01")
            .copy(repeatJson = """{"enabled":true,"type":"monthly"}""")
        val before = requireNotNull(matrixDisplayTask(series, today))
        assertEquals("2026-11-01", before.repeatInstanceDate)
        assertEquals(MatrixQuadrant.ImportantUrgent, matrixQuadrant(before, today))

        val updated = series.withRepeatInstanceCompletion("2026-11-01", true)
        val next = requireNotNull(matrixDisplayTask(updated, today))
        assertEquals("2026-12-01", next.repeatInstanceDate)
        assertEquals(MatrixQuadrant.ImportantNotUrgent, matrixQuadrant(next, today))
    }

    @Test
    fun countLimitedSeriesBeyondTheNormalWindowShowsItsActualMovedOccurrence() {
        val series = task(TaskPriority.HIGH, "2028-02-14").copy(repeatJson = """
            {"enabled":true,"type":"yearly","endType":"count","endCount":1,
             "instances":{"2028-02-14":{"date":"2028-02-17","title":"更新标题"}}}
        """.trimIndent())

        val result = requireNotNull(matrixDisplayTask(series, today))
        assertEquals("2028-02-14", result.repeatInstanceDate)
        assertEquals("2028-02-17", result.scheduleDate)
        assertEquals("更新标题", result.title)
        assertEquals(MatrixQuadrant.ImportantNotUrgent, matrixQuadrant(result, today))
        assertEquals(null, matrixDisplayTask(series.withRepeatInstanceCompletion("2028-02-14", true), today))
    }

    @Test
    fun completedLongIntervalSeriesStillShowsNextOccurrence() {
        for (years in listOf(2, 12, 99)) {
            val series = task(TaskPriority.HIGH, today.toString()).copy(
                repeatJson = """{"enabled":true,"type":"yearly","interval":$years}""",
            ).withRepeatInstanceCompletion(today.toString(), true)
            assertEquals(today.plusYears(years.toLong()).toString(), matrixDisplayTask(series, today)?.scheduleDate)
        }
    }
}
