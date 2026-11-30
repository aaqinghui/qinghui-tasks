package com.qinghui.tasks

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.design.projectYear
import com.qinghui.tasks.data.supportsRepeatExpansion
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate
import java.time.YearMonth

class CalendarProjectionTest {
    @Test
    fun yearProjectionKeepsExternalSourceColorOnCoveredDays() {
        val event = Task(
            id = "external::event-color",
            title = "外部项目会",
            dueDate = "2026-11-18",
            endDate = "2026-11-19",
            projectId = "external",
            categoryId = "external",
            externalCalendarColor = "#336699",
        )

        val projection = projectYear(2026, listOf(event))

        assertEquals("#336699", projection.dayTaskColors[LocalDate.of(2026, 11, 18)])
        assertEquals("#336699", projection.dayTaskColors[LocalDate.of(2026, 11, 19)])
        assertEquals(2, projection.dayTaskCounts.values.sum())
    }

    @Test
    fun yearProjectionKeepsTheFirstSourceColorWhenEventsShareADay() {
        val first = Task(
            id = "external::first",
            title = "第一来源",
            dueDate = "2026-11-18",
            projectId = "external",
            categoryId = "external",
            externalCalendarColor = "#336699",
        )
        val second = first.copy(
            id = "external::second",
            title = "第二来源",
            externalCalendarColor = "#E26966",
        )

        val projection = projectYear(2026, listOf(first, second))

        assertEquals("#336699", projection.dayTaskColors[LocalDate.of(2026, 11, 18)])
        assertEquals(2, projection.dayTaskCounts[LocalDate.of(2026, 11, 18)])
    }

    private val month = YearMonth.of(2026, 11)

    @Test
    fun calendarSearchUsesTheDisplayedPeriodOrExpandedDay() {
        val date = LocalDate.of(2026, 11, 26)
        val day = date to date
        assertEquals(
            LocalDate.of(2026, 1, 1) to LocalDate.of(2026, 12, 31),
            calendarSearchRange(day, CalendarViewMode.Year, CalendarMonthStyle.Schedule, dayExpanded = false),
        )
        assertEquals(
            month.atDay(1) to month.atEndOfMonth(),
            calendarSearchRange(day, CalendarViewMode.Month, CalendarMonthStyle.Schedule, dayExpanded = false),
        )
        assertEquals(day, calendarSearchRange(day, CalendarViewMode.Month, CalendarMonthStyle.Schedule, dayExpanded = true))
        val week = calendarVisibleRange(date.toString(), CalendarViewMode.Week)
        assertEquals(week, calendarSearchRange(week, CalendarViewMode.Week, CalendarMonthStyle.Schedule, dayExpanded = false))
    }

    @Test
    fun sixWeekMonthIncludesLeadingAndTrailingDates() {
        val dates = monthGridDates(month)
        assertEquals(42, dates.size)
        assertEquals(LocalDate.of(2026, 10, 26), dates.first())
        assertEquals(LocalDate.of(2026, 12, 6), dates.last())
        val fourWeeks = monthGridDates(YearMonth.of(2027, 2))
        assertEquals(28, fourWeeks.size)
        assertEquals(LocalDate.of(2027, 2, 1), fourWeeks.first())
        assertEquals(LocalDate.of(2027, 2, 28), fourWeeks.last())
    }

    @Test
    fun crossMonthSpansAreIndexedOnlyInsideTheVisibleGrid() {
        val task = Task(id = "span", title = "跨月安排", dueDate = "2026-10-25", endDate = "2026-11-02")
        val result = projectMonthTasks(month, listOf(task), false)
        assertEquals(8, result.values.count { it.isNotEmpty() })
        assertEquals(listOf(task), result[LocalDate.of(2026, 10, 26)])
        assertTrue(result[LocalDate.of(2026, 11, 3)].orEmpty().isEmpty())
        assertFalse(result.containsKey(LocalDate.of(2026, 10, 25)))
    }

    @Test
    fun hidingCompletedFiltersIndividualRepeatInstances() {
        val task = Task(
            id = "repeat", title = "每天复盘", dueDate = "2026-11-01",
            repeatJson = """{"enabled":true,"type":"daily","instances":{"2026-11-14":{"completed":true}}}""",
        )
        val hidden = projectMonthTasks(month, listOf(task), true)
        assertTrue(hidden[LocalDate.of(2026, 11, 14)].orEmpty().isEmpty())
        assertEquals(1, hidden[LocalDate.of(2026, 11, 15)]?.size)
        assertEquals("repeat::2026-11-15", hidden[LocalDate.of(2026, 11, 15)]?.single()?.id)
        val shown = projectMonthTasks(month, listOf(task), false)
        assertTrue(shown[LocalDate.of(2026, 11, 14)]?.single()?.completed == true)
    }

    @Test
    fun invalidDeletedAndAbandonedTasksDoNotEnterCalendar() {
        val task = Task(title = "有效任务", dueDate = "2026-11-14")
        val result = projectMonthTasks(month, listOf(
            task, task.copy(id = "deleted", deleted = true),
            task.copy(id = "abandoned", kanbanStatus = "abandoned"),
            task.copy(id = "invalid", dueDate = "not-a-date"),
        ), false)
        assertEquals(listOf(task), result[LocalDate.of(2026, 11, 14)])
    }

    @Test
    fun externalEventsSortWithTasksByTime() {
        val task = Task(
            id = "later-task",
            title = "B 任务",
            dueDate = "2026-11-18",
            dueTime = "10:00",
        )
        val external = Task(
            id = "external::earlier-event",
            title = "A 日程",
            dueDate = "2026-11-18",
            dueTime = "09:00",
            projectId = "external",
            categoryId = "external",
        )

        val result = projectMonthTasks(month, listOf(task, external), false)

        assertEquals(listOf(external, task), result[LocalDate.of(2026, 11, 18)])
    }

    @Test
    fun changingRepeatJsonInACopyCannotReuseTheOldCache() {
        val task = Task(title = "重复", dueDate = "2026-11-14", repeatJson = """{"enabled":true,"type":"daily"}""")
        assertTrue(task.supportsRepeatExpansion())
        assertFalse(task.copy(repeatJson = "").supportsRepeatExpansion())
        assertTrue(task.supportsRepeatExpansion())
    }
}
