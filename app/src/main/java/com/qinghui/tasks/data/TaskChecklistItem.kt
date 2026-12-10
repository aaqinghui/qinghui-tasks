package com.qinghui.tasks.data

import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

data class TaskChecklistItem(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val completed: Boolean = false,
)

object TaskChecklistItems {
    fun decode(raw: String): List<TaskChecklistItem> = runCatching {
        // Accepts old payloads that used `text`/`isCompleted`/`status` and drops blank titles, so
        // malformed checklists degrade to an empty list instead of failing the task.
        val array = JSONArray(raw)
        buildList {
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val title = item.optString("title", item.optString("text", "")).trim()
                if (title.isBlank()) continue
                val status = item.optString("status", "").lowercase()
                add(
                    TaskChecklistItem(
                    id = item.optString("id", "").ifBlank { "checklist_$index" },
                        title = title,
                        completed = item.optBoolean("completed", item.optBoolean("isCompleted", status == "completed" || status == "done")),
                    ),
                )
            }
        }
    }.getOrDefault(emptyList())

    // Empty lists serialize to "" (the column default) instead of "[]".
    fun encode(items: List<TaskChecklistItem>): String = if (items.isEmpty()) "" else JSONArray().apply {
        items.forEach { item ->
            put(
                JSONObject()
                    .put("id", item.id)
                    .put("title", item.title.trim())
                    .put("completed", item.completed),
            )
        }
    }.toString()
}
