package com.qinghui.tasks.data

import org.json.JSONObject
import java.time.LocalDate

internal fun JSONObject.readDeadlineDate(previous: String = ""): String {
    if (!has("deadlineDate")) return previous
    if (isNull("deadlineDate")) return ""
    return runCatching { LocalDate.parse(getString("deadlineDate")).toString() }.getOrDefault(previous)
}

internal fun JSONObject.keepLegacyInstanceDeadlines(incoming: String, previous: Task?): String {
    if (has("deadlineDate") || incoming.isBlank() || previous == null) return incoming
    val known = previous.repeatConfiguration?.optJSONObject("instances") ?: return incoming
    val rule = runCatching { JSONObject(incoming) }.getOrNull() ?: return incoming
    val instances = rule.optJSONObject("instances") ?: JSONObject()
    var changed = false
    known.keys().forEach { day ->
        val old = known.optJSONObject(day) ?: return@forEach
        if (!old.has("deadlineDate")) return@forEach
        val newest = instances.optJSONObject(day) ?: JSONObject()
        if (!newest.has("deadlineDate")) {
            newest.put("deadlineDate", old.get("deadlineDate"))
            instances.put(day, newest)
            changed = true
        }
    }
    return if (changed) rule.put("instances", instances).toString() else incoming
}
