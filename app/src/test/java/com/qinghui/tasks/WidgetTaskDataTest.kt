package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class WidgetTaskDataTest {
    private val today = LocalDate.of(2026, 11, 15)

    @Test
    fun widgetKeepsAllTodayAndOverdueTasksForScrollableList() {
        val overdue = Task(id = "overdue", title = "逾期", dueDate = "2026-11-14")
        val todayTasks = List(10) { index ->
            Task(id = "today-$index", title = "今天 $index", dueDate = "2026-11-15")
        }
        val snapshot = widgetTaskSnapshot(listOf(overdue) + todayTasks, today)

        assertFalse(snapshot.isUpcoming)
        assertEquals(11, snapshot.tasks.size)
        assertEquals("overdue", snapshot.tasks.first().id)
    }

    @Test
    fun widgetFallsBackToUpcomingWhenTodayIsEmpty() {
        val snapshot = widgetTaskSnapshot(
            listOf(Task(id = "future", title = "明天", dueDate = "2026-11-16")),
            today,
        )

        assertTrue(snapshot.isUpcoming)
        assertEquals(listOf("future"), snapshot.tasks.map { it.id })
    }

    @Test
    fun widgetUpcomingFallbackStopsAfterSevenDays() {
        val snapshot = widgetTaskSnapshot(
            listOf(
                Task(id = "day-seven", title = "第七天", dueDate = "2026-11-22"),
                Task(id = "day-eight", title = "第八天", dueDate = "2026-11-23"),
            ),
            today,
        )

        assertTrue(snapshot.isUpcoming)
        assertEquals(listOf("day-seven"), snapshot.tasks.map { it.id })
    }

    @Test
    fun completedAndUndatedTasksDoNotEnterTheWidget() {
        val snapshot = widgetTaskSnapshot(
            listOf(
                Task(id = "done", title = "完成", dueDate = "2026-11-15", completed = true),
                Task(id = "undated", title = "无日期"),
            ),
            today,
        )

        assertTrue(snapshot.tasks.isEmpty())
    }

    @Test
    fun repeatedSeriesShowsTodayAndCurrentOverdueOccurrence() {
        val daily = Task(
            id = "daily",
            title = "每日阅读",
            dueDate = "2026-11-10",
            repeatJson = """{"enabled":true,"type":"daily","interval":1}""",
        )

        val snapshot = widgetTaskSnapshot(listOf(daily), today)

        assertFalse(snapshot.isUpcoming)
        assertTrue(snapshot.tasks.any { it.id == "daily::2026-11-14" })
        assertTrue(snapshot.tasks.any { it.id == "daily::2026-11-15" })
    }

    @Test
    fun crossDayTaskIsInProgressRatherThanOverdue() {
        val task = Task(
            id = "cross",
            title = "跨日任务",
            dueDate = "2026-11-14",
            endDate = "2026-11-16",
        )

        assertEquals("进行中 · 至 11月16日", widgetTaskMeta(task, today))
    }
}
