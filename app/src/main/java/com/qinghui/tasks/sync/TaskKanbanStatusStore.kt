package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.TaskKanbanStatus
import org.json.JSONArray
import org.json.JSONObject

class TaskKanbanStatusStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("task_kanban_statuses", Context.MODE_PRIVATE)

    fun all(): List<TaskKanbanStatus> = runCatching {
        val saved = preferences.getString(KEY_STATUSES, null) ?: return TaskKanbanStatus.defaultStatuses
        parse(JSONArray(saved)).ifEmpty { TaskKanbanStatus.defaultStatuses }
    }.getOrDefault(TaskKanbanStatus.defaultStatuses)

    fun hasSaved(): Boolean = preferences.contains(KEY_STATUSES)

    fun save(statuses: List<TaskKanbanStatus>) {
        val encoded = JSONArray().apply { statuses.forEach { status -> put(status.toJson()) } }
        preferences.edit().putString(KEY_STATUSES, encoded.toString()).apply()
    }

    private fun parse(array: JSONArray): List<TaskKanbanStatus> = buildList {
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").takeUnless { it == "null" }.orEmpty()
            if (id.isBlank()) continue
            add(
                TaskKanbanStatus(
                    id = id,
                    name = raw.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id },
                    color = raw.optString("color", "#5479D4").takeUnless { it == "null" }.orEmpty().ifBlank { "#5479D4" },
                    icon = raw.optString("icon", "").takeUnless { it == "null" }.orEmpty(),
                    isFixed = raw.optBoolean("isFixed", false),
                    sort = raw.optInt("sort", index * 10),
                    projectId = raw.optString("projectId", "").takeUnless { it == "null" }.orEmpty(),
                ),
            )
        }
    }.sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })

    private fun TaskKanbanStatus.toJson() = JSONObject()
        .put("id", id)
        .put("name", name)
        .put("color", color)
        .put("icon", icon)
        .put("isFixed", isFixed)
        .put("sort", sort)
        .put("projectId", projectId)

    private companion object {
        const val KEY_STATUSES = "kanban_statuses_json"
    }
}
