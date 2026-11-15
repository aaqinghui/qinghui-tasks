package com.qinghui.tasks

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
    fun sixWeekMonthShowsFiveCompactRowsWhenSpaceAllows() {
        assertEquals(
            5,
            monthCellVisibleTaskCount(
                availableHeightPx = 56f,
                barHeightPx = 10f,
                gapPx = 0.75f,
                maximum = 5,
            ),
        )
        assertEquals(
            4,
            monthCellVisibleTaskCount(
                availableHeightPx = 50f,
                barHeightPx = 10f,
                gapPx = 0.75f,
                maximum = 5,
            ),
        )
    }
}
