package com.qinghui.tasks.data

/** One inclusive date range whose external events are known to be cached. */
data class ExternalCalendarCoverage(
    val from: String,
    val to: String,
)

/**
 * Merges overlapping or adjacent ISO date ranges. Adjacent ranges (for example
 * 2026-12-01..2026-12-10 and 2026-12-11..2026-12-20) cover every date in between, so they are one range.
 */
fun mergeExternalCalendarCoverage(
    intervals: List<ExternalCalendarCoverage>,
): List<ExternalCalendarCoverage> {
    if (intervals.isEmpty()) return emptyList()
    // ISO yyyy-MM-dd strings compare lexicographically in date order; invalid or reversed ranges
    // are dropped rather than widening coverage.
    val sorted = intervals
        .filter { it.from.isNotBlank() && it.to.isNotBlank() && it.from <= it.to }
        .sortedBy { it.from }
    if (sorted.isEmpty()) return emptyList()
    val merged = mutableListOf<ExternalCalendarCoverage>()
    for (interval in sorted) {
        val last = merged.lastOrNull()
        if (last != null && interval.from <= nextIsoDay(last.to)) {
            merged[merged.lastIndex] = last.copy(to = maxOf(last.to, interval.to))
        } else {
            merged += interval
        }
    }
    return merged
}

/** True when one merged range fully contains [from]..[to]. */
fun isExternalCalendarWindowCovered(
    intervals: List<ExternalCalendarCoverage>,
    from: String,
    to: String,
): Boolean = intervals.any { it.from <= from && it.to >= to }

/** Next calendar day for an ISO yyyy-MM-dd string; used only to join adjacent ranges. */
private fun nextIsoDay(value: String): String {
    val date = runCatching { java.time.LocalDate.parse(value) }.getOrNull() ?: return value
    return date.plusDays(1).toString()
}
