package com.qinghui.tasks

import com.qinghui.tasks.interaction.QhInteractionRules
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.YearMonth

class CalendarMonthPagerTest {
    @Test
    fun clampsDayWhenMovingToShorterMonth() {
        assertEquals("2025-02-28", shiftMonthPreservingDay("2025-01-31", 1))
        assertEquals("2025-02-28", shiftMonthPreservingDay("2025-03-31", -1))
    }

    @Test
    fun keepsLeapDayWhenTargetMonthSupportsIt() {
        assertEquals("2024-02-29", shiftMonthPreservingDay("2024-01-31", 1))
        assertEquals("2025-02-28", shiftMonthPreservingDay("2024-02-29", 12))
    }

    @Test
    fun supportsCrossingYearBoundaries() {
        assertEquals("2027-01-15", shiftMonthPreservingDay("2026-12-15", 1))
        assertEquals("2025-12-15", shiftMonthPreservingDay("2026-01-15", -1))
    }

    @Test
    fun consecutivePagerPagesAdvanceExactlyOneMonthEach() {
        val base = YearMonth.of(2026, 11)
        var selected = "2026-11-14"

        selected = dateForCalendarMonthPage(base, 2401, 2400, selected)
        assertEquals("2026-12-14", selected)

        selected = dateForCalendarMonthPage(base, 2402, 2400, selected)
        assertEquals("2027-01-14", selected)

        selected = dateForCalendarMonthPage(base, 2403, 2400, selected)
        assertEquals("2027-02-14", selected)
    }

    @Test
    fun compactRowsShareTheAvailableCellHeight() {
        assertEquals(10.4f, calendarMonthCellSlotHeight(56f, 5, 1f), 0.0001f)
        assertEquals(7.5f, calendarMonthCellSlotHeight(50f, 6, 1f), 0.0001f)
        assertEquals(0f, calendarMonthCellSlotHeight(0f, 5, 1f), 0.0001f)
    }

    @Test
    fun sparseDaysKeepTheSameSlotHeightAsFullDays() {
        val oneTask = calendarMonthCellSlotHeight(
            56f,
            QhInteractionRules.calendarMonthCellSlotCount(1, 6),
            1f,
        )
        val twoTasks = calendarMonthCellSlotHeight(
            56f,
            QhInteractionRules.calendarMonthCellSlotCount(2, 6),
            1f,
        )
        val fullDay = calendarMonthCellSlotHeight(
            56f,
            QhInteractionRules.calendarMonthCellSlotCount(6, 6),
            1f,
        )

        assertEquals(oneTask, twoTasks, 0.0001f)
        assertEquals(oneTask, fullDay, 0.0001f)
        assertEquals(oneTask, (56f - 5f) / 6f, 0.0001f)
    }
}
