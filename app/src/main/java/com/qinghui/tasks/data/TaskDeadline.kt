package com.qinghui.tasks.data

import org.json.JSONObject
import java.time.LocalDate

internal fun JSONObject.readDeadlineDate(previous: String = ""): String {
    if (!has("deadlineDate")) return previous
    if (isNull("deadlineDate")) return ""
    return runCatching { LocalDate.parse(getString("deadlineDate")).toString() }.getOrDefault(previous)
}
