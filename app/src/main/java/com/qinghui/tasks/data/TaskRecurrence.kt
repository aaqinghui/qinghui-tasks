// Repeat-rule expansion for calendar projections, filters, reminders and the Agent.
// The rule lives in Task.repeatJson; per-instance edits, completions and exclusions are keyed by
// the ORIGINAL occurrence date under repeat.instances, and generated tasks get the synthetic id
// `<seriesId>::<originalDate>` while carrying repeatSeriesId/repeatInstanceDate back to the series.
// Date math is civil-date only (no timezone conversion); weekdays use the legacy Sunday=0 encoding.
// Shared contract: design/parity/control-policy.json and behavior-vectors.json;
// Harmony counterpart: harmony/entry/src/main/ets/data/RepeatProjection.ets.
package com.qinghui.tasks.data

import org.json.JSONArray
import org.json.JSONObject
import com.qinghui.tasks.interaction.QhControlPolicy
import java.time.LocalDate
import java.time.temporal.ChronoUnit

private val supportedRepeatTypes = QhControlPolicy.repeatTypes

fun Task.supportsRepeatExpansion(): Boolean {
    val repeat = repeatConfiguration ?: return false
    return repeat.optBoolean("enabled", false) && repeat.optString("type") in supportedRepeatTypes && dueDate.isNotBlank()
}

fun Task.repeatOccurrences(
    startDate: LocalDate,
    endDate: LocalDate,
    maxInstances: Int = QhControlPolicy.repeatMaxInstances,
    matrixNextAfter: LocalDate? = null,
): List<Task> {
    val config = repeatConfiguration ?: return emptyList()
    if (!config.optBoolean("enabled", false) || config.optString("type") !in supportedRepeatTypes) return emptyList()
    val baseDate = runCatching { LocalDate.parse(dueDate) }.getOrNull() ?: return emptyList()

    val endType = config.optString("endType", "never")
    val repeatEndDate = if (endType == "date") runCatching { LocalDate.parse(config.optString("endDate")) }.getOrNull() else null
    val endCount = if (endType == "count") config.optInt("endCount", 0) else 0
    val interval = config.optInt("interval", 1).coerceAtLeast(1)
    val excludeDates = config.stringArray("excludeDates").toSet()
    val instances = config.optJSONObject("instances") ?: JSONObject()
    val results = mutableListOf<Task>()
    var generatedCount = 0
    // A count-limited series must count from the series start; a date-window scan can start at the
    // window because the ordinal does not matter for rendering.
    val scansFromSeriesStart = endCount > 0
    var cursor = if (scansFromSeriesStart || !baseDate.isBefore(startDate)) baseDate else startDate
    var scannedDays = 0
    val maxScannedDays = when {
        scansFromSeriesStart -> QhControlPolicy.repeatCountMaxScannedDays
        matrixNextAfter != null -> QhControlPolicy.repeatMatrixNextMaxScannedDays
        else -> QhControlPolicy.repeatMaxScannedDays
    }
    val scannedOriginalDates = mutableSetOf<String>()

    while (!cursor.isAfter(endDate) && scannedDays < maxScannedDays && results.size < maxInstances) {
        if (repeatEndDate != null && cursor.isAfter(repeatEndDate)) break
        val originalDate = cursor.toString()
        scannedOriginalDates += originalDate
        if (originalDate !in excludeDates && matchesRepeatDate(cursor, baseDate, config, interval)) {
            val state = instances.optJSONObject(originalDate) ?: JSONObject()
            // A null `date` override means the occurrence date was cleared; treat it as deleted
            // because the sparse pass cannot resolve a date for it either.
            val deleted = state.optBoolean("deleted", false) || (state.has("date") && state.isNull("date"))
            if (!deleted) {
                generatedCount++
                if (endCount <= 0 || generatedCount <= endCount) {
                    val occurrenceDate = state.stringOverride("date", originalDate)
                    val resolvedDate = runCatching { LocalDate.parse(occurrenceDate) }.getOrNull()
                    if (resolvedDate != null && !resolvedDate.isBefore(startDate) && !resolvedDate.isAfter(endDate)) {
                        val item = copyAsOccurrence(originalDate, resolvedDate.toString(), state)
                        results += item
                        // A postponed occurrence can be overtaken. Stop only once the cursor
                        // reaches an active future date, then still check sparse moves below.
                        if (matrixNextAfter != null && cursor.isAfter(matrixNextAfter) &&
                            resolvedDate.isAfter(matrixNextAfter) && !resolvedDate.isAfter(cursor) &&
                            !item.completed && !item.isAbandoned
                        ) break
                    }
                }
                if (endCount > 0 && generatedCount >= endCount) break
            }
        }
        cursor = cursor.plusDays(1)
        scannedDays++
    }

    // An edited instance can move into the queried range from an original date outside it.
    // Scan the sparse overrides separately so month/day projections do not lose those instances.
    val instanceOriginalDates = instances.keys().asSequence().toList()
    for (originalDate in instanceOriginalDates) {
        if (results.size >= maxInstances) break
        if (originalDate in scannedOriginalDates) continue
        val original = runCatching { LocalDate.parse(originalDate) }.getOrNull() ?: continue
        if (original.isBefore(baseDate) || (repeatEndDate != null && original.isAfter(repeatEndDate))) continue
        if (originalDate in excludeDates || !matchesRepeatDate(original, baseDate, config, interval)) continue
        val state = instances.optJSONObject(originalDate) ?: continue
        val deleted = state.optBoolean("deleted", false) || (state.has("date") && state.isNull("date"))
        if (deleted) continue
        if (endCount > 0 && !isWithinRepeatCount(original, baseDate, config, interval, excludeDates, instances, endCount)) continue
        val occurrenceDate = state.stringOverride("date", originalDate)
        val resolvedDate = runCatching { LocalDate.parse(occurrenceDate) }.getOrNull() ?: continue
        if (!resolvedDate.isBefore(startDate) && !resolvedDate.isAfter(endDate)) {
            results += copyAsOccurrence(originalDate, resolvedDate.toString(), state)
        }
    }
    return results
}

fun Task.repeatOccurrence(originalDate: LocalDate): Task? {
    val config = repeatConfiguration ?: return null
    if (!config.optBoolean("enabled", false) || config.optString("type") !in supportedRepeatTypes) return null
    val baseDate = runCatching { LocalDate.parse(dueDate) }.getOrNull() ?: return null
    if (originalDate.isBefore(baseDate)) return null

    val endType = config.optString("endType", "never")
    if (endType == "date") {
        val repeatEndDate = runCatching { LocalDate.parse(config.optString("endDate")) }.getOrNull() ?: return null
        if (originalDate.isAfter(repeatEndDate)) return null
    }
    val interval = config.optInt("interval", 1).coerceAtLeast(1)
    val originalDateString = originalDate.toString()
    val excludeDates = config.stringArray("excludeDates").toSet()
    if (originalDateString in excludeDates || !matchesRepeatDate(originalDate, baseDate, config, interval)) return null
    val instances = config.optJSONObject("instances") ?: JSONObject()
    val state = instances.optJSONObject(originalDateString) ?: JSONObject()
    val deleted = state.optBoolean("deleted", false) || (state.has("date") && state.isNull("date"))
    if (deleted) return null
    val endCount = if (endType == "count") config.optInt("endCount", 0) else 0
    if (endCount > 0 && !isWithinRepeatCount(originalDate, baseDate, config, interval, excludeDates, instances, endCount)) {
        return null
    }
    val occurrenceDate = state.stringOverride("date", originalDateString)
    val resolvedDate = runCatching { LocalDate.parse(occurrenceDate) }.getOrNull() ?: return null
    return copyAsOccurrence(originalDateString, resolvedDate.toString(), state)
}

private fun isWithinRepeatCount(
    targetDate: LocalDate,
    baseDate: LocalDate,
    config: JSONObject,
    interval: Int,
    excludeDates: Set<String>,
    instances: JSONObject,
    endCount: Int,
): Boolean {
    var cursor = baseDate
    var generatedCount = 0
    var scannedDays = 0
    while (!cursor.isAfter(targetDate) && scannedDays < QhControlPolicy.repeatCountMaxScannedDays) {
        val date = cursor.toString()
        if (date !in excludeDates && matchesRepeatDate(cursor, baseDate, config, interval)) {
            val state = instances.optJSONObject(date) ?: JSONObject()
            val deleted = state.optBoolean("deleted", false) || (state.has("date") && state.isNull("date"))
            if (!deleted) {
                generatedCount++
                if (cursor == targetDate) return generatedCount <= endCount
                if (generatedCount >= endCount) return false
            }
        }
        cursor = cursor.plusDays(1)
        scannedDays++
    }
    return false
}

private fun Task.copyAsOccurrence(originalDate: String, occurrenceDate: String, state: JSONObject): Task = copy(
    // The id embeds the original date so two moved instances of one series stay distinguishable.
    id = "$id::$originalDate",
    title = state.stringOverride("title", title),
    note = state.stringOverride("note", note),
    checklistItemsJson = state.optJSONArray("checklistItems")?.toString() ?: checklistItemsJson,
    tagIdsJson = state.optJSONArray("tagIds")?.toString() ?: tagIdsJson,
    dueDate = occurrenceDate,
    deadlineDate = state.readDeadlineDate(projectedDeadlineDate(originalDate)),
    dueTime = state.stringOverride("time", dueTime),
    endDate = state.stringOverride("endDate", defaultOccurrenceEndDate(occurrenceDate)),
    endTime = state.stringOverride("endTime", endTime),
    url = state.stringOverride("url", url),
    reminderTimesJson = state.optJSONArray("reminderTimes")?.toString() ?: reminderTimesJson,
    priority = if (state.has("priority")) TaskPriority.fromWire(state.optString("priority")) else priority,
    kanbanStatus = state.stringOverride("kanbanStatus", kanbanStatus),
    categoryId = state.stringOverride("categoryId", categoryId),
    projectId = state.stringOverride("projectId", projectId),
    completed = state.optBoolean("completed", false),
    completedAt = if (state.optBoolean("completed", false)) taskTimestamp(state.opt("completedTime")) else null,
    repeatSeriesId = this.id,
    repeatInstanceDate = originalDate,
)

private fun Task.projectedDeadlineDate(originalDate: String): String {
    // Keep the due-to-deadline offset of the series on every occurrence instead of copying the
    // series deadline date verbatim.
    if (deadlineDate.isBlank()) return ""
    return runCatching {
        val offset = ChronoUnit.DAYS.between(LocalDate.parse(dueDate), LocalDate.parse(deadlineDate))
        LocalDate.parse(originalDate).plusDays(offset).toString()
    }.getOrDefault("")
}

private fun Task.defaultOccurrenceEndDate(occurrenceDate: String): String {
    // Preserve the series duration; a multi-day occurrence must stay multi-day after expansion.
    if (endDate.isBlank()) return ""
    val duration = runCatching { ChronoUnit.DAYS.between(LocalDate.parse(dueDate), LocalDate.parse(endDate)) }
        .getOrNull()
        ?.coerceAtLeast(0)
        ?: return endDate
    return runCatching { LocalDate.parse(occurrenceDate).plusDays(duration).toString() }.getOrDefault(endDate)
}

private fun matchesRepeatDate(date: LocalDate, base: LocalDate, config: JSONObject, interval: Int): Boolean {
    val days = ChronoUnit.DAYS.between(base, date).toInt()
    if (days < 0) return false
    val weekday = date.dayOfWeek.value % 7 // Legacy repeat JSON uses Sunday=0.
    val weekDays = config.intArray("weekDays")
    val monthDays = config.intArray("monthDays")
    val months = config.intArray("months")

    return when (config.optString("type")) {
        "daily" -> days % interval == 0
        "weekly" -> {
            val weeks = days / 7
            // A weekly rule without selected days repeats on the anchor weekday.
            val selectedDays = weekDays.ifEmpty { listOf(base.dayOfWeek.value % 7) }
            weeks % interval == 0 && weekday in selectedDays
        }
        "monthly" -> {
            val monthsDiff = (date.year - base.year) * 12 + date.monthValue - base.monthValue
            if (monthsDiff < 0 || monthsDiff % interval != 0) false
            else {
                if (config.optString("monthlyRepeatMode") == "weekday") {
                    matchesMonthlyWeekdayRule(date, config)
                } else if (monthDays.isNotEmpty()) {
                    // Clamp 29/30/31 to the month length so a monthly rule keeps firing in
                    // shorter months instead of skipping them.
                    monthDays.map { it.coerceIn(1, date.lengthOfMonth()) }.contains(date.dayOfMonth)
                } else date.dayOfMonth == base.dayOfMonth
            }
        }
        "yearly" -> {
            val years = date.year - base.year
            if (months.isNotEmpty() && monthDays.isNotEmpty()) {
                years >= 0 &&
                    years % interval == 0 &&
                    date.monthValue in months &&
                    date.dayOfMonth in monthDays
            } else {
                years >= 0 && years % interval == 0 && date.monthValue == base.monthValue && date.dayOfMonth == base.dayOfMonth
            }
        }
        "yearly_lunar" -> matchesLunarYearlyRule(date, base, config, interval)
        "custom" -> {
            (weekDays.isEmpty() || weekday in weekDays) &&
                (monthDays.isEmpty() || date.dayOfMonth in monthDays) &&
                (months.isEmpty() || date.monthValue in months)
        }
        "ebbinghaus" -> {
            val pattern = config.intArray("ebbinghausPattern").ifEmpty { QhControlPolicy.repeatEbbinghausPattern.toList() }
            days == 0 || days in pattern || (days > (pattern.maxOrNull() ?: QhControlPolicy.repeatEbbinghausIntervalDays) && (days - (pattern.maxOrNull() ?: QhControlPolicy.repeatEbbinghausIntervalDays)) % QhControlPolicy.repeatEbbinghausIntervalDays == 0)
        }
        else -> false
    }
}

private fun matchesLunarYearlyRule(date: LocalDate, base: LocalDate, config: JSONObject, interval: Int): Boolean {
    val lunarMonth = config.optInt("lunarMonth", 0)
    val lunarDay = config.optInt("lunarDay", 0)
    if (lunarMonth !in 1..12 || lunarDay !in 1..30) return false
    val anchor = LunarCalendar.fromSolar(base) ?: return false
    val candidate = LunarCalendar.fromSolar(date) ?: return false
    val yearDiff = candidate.year - anchor.year
    if (yearDiff < 0 || yearDiff % interval != 0) return false
    if (candidate.month != lunarMonth || candidate.day != lunarDay) return false
    if (!config.optBoolean("lunarLeap", false)) return !candidate.isLeapMonth
    // A leap-month anchor keeps matching the leap month in years that have it and falls back to
    // the regular month of the same number otherwise, so one lunar year never yields two instances.
    return if (LunarCalendar.hasLeapMonth(candidate.year, lunarMonth)) candidate.isLeapMonth else !candidate.isLeapMonth
}

private fun matchesMonthlyWeekdayRule(date: LocalDate, config: JSONObject): Boolean {
    val rules = mutableListOf<Pair<Int, Int>>()
    val storedRules = config.optJSONArray("monthlyWeekRules")
    if (storedRules != null) {
        for (index in 0 until storedRules.length()) {
            val rule = storedRules.optJSONObject(index) ?: continue
            rules += rule.optInt("order") to rule.optInt("weekday")
        }
    }
    if (rules.isEmpty() && config.has("monthlyWeekOrder") && config.has("monthlyWeekday")) {
        rules += config.optInt("monthlyWeekOrder") to config.optInt("monthlyWeekday")
    }
    return rules.any { (order, weekday) ->
        monthlyWeekdayDate(date.year, date.monthValue, order, weekday) == date.dayOfMonth
    }
}

private fun monthlyWeekdayDate(year: Int, month: Int, order: Int, weekday: Int): Int? {
    // order == -1 means "last <weekday> of the month"; 1..5 means the nth occurrence.
    if (weekday !in 0..6 || (order != -1 && order !in 1..5)) return null
    val first = LocalDate.of(year, month, 1)
    val lastDay = first.lengthOfMonth()
    return if (order == -1) {
        val last = LocalDate.of(year, month, lastDay)
        lastDay - ((last.dayOfWeek.value % 7 - weekday + 7) % 7)
    } else {
        val offset = (weekday - first.dayOfWeek.value % 7 + 7) % 7
        (1 + offset + (order - 1) * 7).takeIf { it <= lastDay }
    }
}

private fun JSONObject.stringOverride(key: String, fallback: String): String =
    if (!has(key)) fallback else if (isNull(key)) "" else optString(key, fallback)

private fun JSONObject.stringArray(key: String): List<String> {
    val array = optJSONArray(key) ?: return emptyList()
    return (0 until array.length()).mapNotNull { index -> array.optString(index).takeIf { it.isNotBlank() && it != "null" } }
}

private fun JSONObject.intArray(key: String): List<Int> {
    val array: JSONArray = optJSONArray(key) ?: return emptyList()
    return (0 until array.length()).map { array.optInt(it) }
}
