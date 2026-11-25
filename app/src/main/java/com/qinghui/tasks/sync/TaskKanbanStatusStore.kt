package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.boardColumnOverlay
import com.qinghui.tasks.data.readKanbanStatuses
import org.json.JSONArray
import org.json.JSONObject

class TaskKanbanStatusStore(context: Context) {
    private val appContext = context.applicationContext
    private val preferences = appContext.getSharedPreferences("task_kanban_statuses", Context.MODE_PRIVATE)

    fun all(): List<TaskKanbanStatus> = TaskDatabase(appContext).use { it.organizer().boardColumnOverlay(legacy()) }

    internal fun legacy(): List<TaskKanbanStatus> = runCatching {
        val saved = preferences.getString(KEY_STATUSES, null) ?: return TaskKanbanStatus.defaultStatuses
        JSONArray(saved).readKanbanStatuses().ifEmpty { TaskKanbanStatus.defaultStatuses }
    }.getOrDefault(TaskKanbanStatus.defaultStatuses)

    fun hasSaved(): Boolean = preferences.contains(KEY_STATUSES)

    fun save(statuses: List<TaskKanbanStatus>) {
        val encoded = JSONArray().apply { statuses.forEach { status -> put(status.toJson()) } }
        preferences.edit().putString(KEY_STATUSES, encoded.toString()).apply()
    }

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
