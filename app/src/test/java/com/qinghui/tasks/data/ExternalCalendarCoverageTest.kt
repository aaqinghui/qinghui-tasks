package com.qinghui.tasks.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ExternalCalendarCoverageTest {
    @Test
    fun mergesOverlappingAndAdjacentRanges() {
        val merged = mergeExternalCalendarCoverage(
            listOf(
                ExternalCalendarCoverage("2026-12-10", "2026-12-20"),
                ExternalCalendarCoverage("2026-12-01", "2026-12-10"),
                ExternalCalendarCoverage("2026-12-21", "2026-12-31"),
                ExternalCalendarCoverage("2027-03-01", "2027-03-02"),
            ),
        )
        assertEquals(
            listOf(
                ExternalCalendarCoverage("2026-12-01", "2026-12-31"),
                ExternalCalendarCoverage("2027-03-01", "2027-03-02"),
            ),
            merged,
        )
    }

    @Test
    fun skipsBlankAndInvertedRanges() {
        val merged = mergeExternalCalendarCoverage(
            listOf(
                ExternalCalendarCoverage("", "2026-12-10"),
                ExternalCalendarCoverage("2026-12-20", "2026-12-01"),
                ExternalCalendarCoverage("2026-12-05", "2026-12-06"),
            ),
        )
        assertEquals(listOf(ExternalCalendarCoverage("2026-12-05", "2026-12-06")), merged)
    }

    @Test
    fun reportsWindowCoveredOnlyWhenOneRangeContainsIt() {
        val coverage = listOf(
            ExternalCalendarCoverage("2026-01-01", "2026-06-30"),
            ExternalCalendarCoverage("2026-09-01", "2026-12-31"),
        )
        assertTrue(isExternalCalendarWindowCovered(coverage, "2026-02-01", "2026-03-01"))
        assertTrue(isExternalCalendarWindowCovered(coverage, "2026-01-01", "2026-06-30"))
        assertFalse(isExternalCalendarWindowCovered(coverage, "2026-06-01", "2026-09-02"))
        assertFalse(isExternalCalendarWindowCovered(coverage, "2025-12-01", "2026-01-02"))
        assertFalse(isExternalCalendarWindowCovered(emptyList(), "2026-02-01", "2026-03-01"))
    }
}
