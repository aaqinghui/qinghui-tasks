package com.qinghui.tasks

import org.junit.Assert.assertEquals
import org.junit.Test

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
}
