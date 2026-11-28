package com.qinghui.tasks.data

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

internal const val maxOrganizerItems = 500

internal data class DayPlanItem(val taskId: String, val occurrenceDate: String? = null) {
    fun resolve(tasks: Map<String, Task>): Task? {
        val task = tasks[taskId]?.takeUnless { it.deleted || it.isAbandoned || isExternalCalendarTask(it) } ?: return null
        if (occurrenceDate == null) return task.takeUnless { it.supportsRepeatExpansion() }
        val original = runCatching { LocalDate.parse(occurrenceDate) }.getOrNull() ?: return null
        return task.repeatOccurrence(original)?.takeUnless { it.isAbandoned }
    }
}

internal fun Task.dayPlanItem(): DayPlanItem = DayPlanItem(repeatSeriesId ?: id, repeatInstanceDate)

internal fun dayPlanJson(items: List<DayPlanItem>): JSONObject {
    require(items.size <= maxOrganizerItems && items.distinct().size == items.size) { "每天最多安排 500 个不同的任务" }
    return JSONObject().put("items", JSONArray().apply {
        items.forEach { item ->
            put(JSONObject().put("taskId", item.taskId).apply {
                item.occurrenceDate?.let { put("occurrenceDate", it) }
            })
        }
    })
}

internal fun JSONObject.dayPlanItems(): List<DayPlanItem> {
    val items = optJSONArray("items") ?: return emptyList()
    return buildList {
        for (index in 0 until minOf(maxOrganizerItems, items.length())) {
            val raw = items.optJSONObject(index) ?: continue
            val id = raw.optString("taskId").takeIf(String::isNotBlank) ?: continue
            add(DayPlanItem(id, raw.optString("occurrenceDate").takeIf(String::isNotBlank)))
        }
    }.distinct()
}
