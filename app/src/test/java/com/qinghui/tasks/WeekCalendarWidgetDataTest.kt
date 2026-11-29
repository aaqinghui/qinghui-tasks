package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class WeekCalendarWidgetDataTest {
    private val today = LocalDate.of(2026, 11, 29)

    @Test
    fun weekStartsTodayAndShowsFiveConsecutiveDays() {
        val snapshot = weekWidgetSnapshot(emptyList(), today)

        assertEquals(listOf(
            "2026-11-29",
            "2026-11-30",
            "2026-12-01",
            "2026-12-02",
            "2026-12-03",
        ), snapshot.days.map { it.date.toString() })
        assertEquals("今天", weekWidgetDayLabel(today, today))
        assertEquals("周日", weekWidgetDayLabel(today, today.plusDays(1)))
        assertEquals("29", weekWidgetDateLabel(today, today))
        assertEquals("12/1", weekWidgetDateLabel(today.plusDays(2), today))
    }

    @Test
    fun tasksAppearInEachCoveredDayAndSortByTimeThenTitle() {
        val crossDay = Task(
            id = "cross",
            title = "跨日任务",
            dueDate = "2026-11-29",
            endDate = "2026-12-01",
        )
        val late = Task(
            id = "late",
            title = "晚间任务",
            dueDate = "2026-12-01",
            dueTime = "20:00",
        )
        val early = Task(
            id = "early",
            title = "早间任务",
            dueDate = "2026-12-01",
            dueTime = "08:00",
        )
        val snapshot = weekWidgetSnapshot(listOf(crossDay, late, early), today)

        assertEquals(listOf("cross"), snapshot.days[0].tasks.map { it.id })
        assertEquals(listOf("cross"), snapshot.days[1].tasks.map { it.id })
        assertEquals(listOf("cross", "early", "late"), snapshot.days[2].tasks.map { it.id })
        assertEquals("全天", weekWidgetTimeLabel(crossDay, today.plusDays(2)))
        assertEquals("20:00", weekWidgetTimeLabel(late, today.plusDays(2)))
    }

    @Test
    fun taskRepeatsAndExcludedStatesStayOutOfTheWeek() {
        val daily = Task(
            id = "daily",
            title = "每日阅读",
            dueDate = "2026-11-27",
            dueTime = "09:00",
            repeatJson = """{"enabled":true,"type":"daily","interval":1}""",
        )
        val completed = Task(
            id = "completed",
            title = "已完成",
            dueDate = "2026-11-30",
            completed = true,
        )
        val deleted = Task(
            id = "deleted",
            title = "已删除",
            dueDate = "2026-11-30",
            deleted = true,
        )
        val abandoned = Task(
            id = "abandoned",
            title = "已放弃",
            dueDate = "2026-11-30",
            kanbanStatus = "abandoned",
        )
        val snapshot = weekWidgetSnapshot(
            listOf(daily, completed, deleted, abandoned),
            today,
        )

        assertTrue(snapshot.days.all { day ->
            day.tasks.isNotEmpty() &&
                day.tasks.all { it.id.startsWith("daily::") } &&
                day.tasks.none { it.completed || it.deleted || it.isAbandoned }
        })
        assertEquals(5, snapshot.days.sumOf { it.tasks.size })
    }

    @Test
    fun overflowKeepsVisibleCardsAndReportsHiddenCount() {
        val tasks = listOf(
            Task(id = "a", title = "第一项", dueDate = "2026-11-29", dueTime = "08:00"),
            Task(id = "b", title = "第二项", dueDate = "2026-11-29", dueTime = "09:00"),
            Task(id = "c", title = "第三项", dueDate = "2026-11-29", dueTime = "10:00"),
            Task(id = "d", title = "第四项", dueDate = "2026-11-29", dueTime = "11:00"),
            Task(id = "e", title = "第五项", dueDate = "2026-11-29", dueTime = "12:00"),
        )
        val day = weekWidgetSnapshot(tasks, today).days.first()
        val visible = day.tasks.take(4)
        val hidden = (day.tasks.size - 4).coerceAtLeast(0)

        assertEquals(4, visible.size)
        assertEquals(1, hidden)
        assertEquals("+1", weekWidgetMoreLabel(hidden))
    }

    @Test
    fun visibleSlotsExpandForThreeAndFourTasks() {
        assertEquals(2, weekWidgetVisibleSlots(0))
        assertEquals(2, weekWidgetVisibleSlots(1))
        assertEquals(2, weekWidgetVisibleSlots(2))
        assertEquals(3, weekWidgetVisibleSlots(3))
        assertEquals(4, weekWidgetVisibleSlots(4))
    }

    @Test
    fun overlappingTimedTasksAreMarked() {
        val first = Task(
            id = "first",
            title = "设计评审",
            dueDate = "2026-11-29",
            dueTime = "10:00",
            endTime = "11:00",
        )
        val second = Task(
            id = "second",
            title = "周会",
            dueDate = "2026-11-29",
            dueTime = "10:30",
            endTime = "11:30",
        )
        val separate = Task(
            id = "separate",
            title = "午餐",
            dueDate = "2026-11-29",
            dueTime = "12:00",
        )

        assertTrue(weekWidgetOverlaps(first, listOf(first, second, separate)))
        assertTrue(weekWidgetOverlaps(second, listOf(first, second, separate)))
        assertFalse(weekWidgetOverlaps(separate, listOf(first, second, separate)))
        assertEquals(
            "10:00 · 重叠",
            weekWidgetTimeLabel(first, today, overlapping = true),
        )
    }

    @Test
    fun compactTitlePreservesCodePoints() {
        assertEquals("设计评审", weekWidgetCompactTitle("设计评审", 4))
        assertEquals("超长…", weekWidgetCompactTitle("超长标题测试", 3))
        assertEquals("😀😀…", weekWidgetCompactTitle("😀😀😀😀", 3))
    }
}
