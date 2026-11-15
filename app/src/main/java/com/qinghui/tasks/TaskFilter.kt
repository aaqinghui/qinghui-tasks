package com.qinghui.tasks

import android.content.Context
import com.qinghui.tasks.data.Task
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.util.UUID

internal enum class TaskFilterDateScope(val title: String) {
    All("全部日期"),
    Today("今天"),
    Overdue("已过期"),
    Next7Days("未来 7 天"),
    NoDate("无日期"),
}

internal data class TaskFilterCriteria(
    val projectId: String = "全部",
    val categoryId: String = "全部",
    val tagId: String = "全部",
    val priority: String = "全部",
    val dateScope: TaskFilterDateScope = TaskFilterDateScope.All,
    val includeCompleted: Boolean = false,
) {
    fun matches(task: Task, today: LocalDate): Boolean {
        if (task.deleted || task.isAbandoned) return false
        if (!includeCompleted && task.completed) return false
        if (projectId != "全部" && task.projectId != projectId) return false
        if (categoryId != "全部" && task.categoryId != categoryId) return false
        if (tagId != "全部" && tagId !in task.tagIds) return false
        if (priority != "全部" && task.priority.wireValue != priority) return false
        return dateScope.matches(task, today)
    }
}

internal fun TaskFilterDateScope.matches(task: Task, today: LocalDate): Boolean = when (this) {
    TaskFilterDateScope.All -> true
    TaskFilterDateScope.Today -> task.scheduleDate == today.toString()
    TaskFilterDateScope.Overdue -> {
        val date = runCatching { LocalDate.parse(task.scheduleDate) }.getOrNull()
        date != null && date.isBefore(today)
    }
    TaskFilterDateScope.Next7Days -> calendarTaskOverlaps(task, today, today.plusDays(6))
    TaskFilterDateScope.NoDate -> task.scheduleDate.isBlank()
}

internal data class SavedTaskFilter(
    val id: String = "filter_${UUID.randomUUID()}",
    val name: String,
    val criteria: TaskFilterCriteria = TaskFilterCriteria(),
)

internal class TaskFilterStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("task_filters", Context.MODE_PRIVATE)

    fun all(): List<SavedTaskFilter> = runCatching {
        val raw = preferences.getString(KEY_FILTERS, null) ?: return emptyList()
        val array = JSONArray(raw)
        buildList {
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val name = item.optString("name", "").trim()
                if (name.isBlank()) continue
                val criteria = item.optJSONObject("criteria") ?: JSONObject()
                add(
                    SavedTaskFilter(
                        id = item.optString("id", "").ifBlank { "filter_$index" },
                        name = name,
                        criteria = TaskFilterCriteria(
                            projectId = criteria.optString("projectId", "全部"),
                            categoryId = criteria.optString("categoryId", "全部"),
                            tagId = criteria.optString("tagId", "全部"),
                            priority = criteria.optString("priority", "全部"),
                            dateScope = TaskFilterDateScope.entries.firstOrNull {
                                it.name == criteria.optString("dateScope", "")
                            } ?: TaskFilterDateScope.All,
                            includeCompleted = criteria.optBoolean("includeCompleted", false),
                        ),
                    ),
                )
            }
        }
    }.getOrDefault(emptyList())

    fun save(filters: List<SavedTaskFilter>) {
        val array = JSONArray().apply {
            filters.forEach { filter ->
                put(
                    JSONObject()
                        .put("id", filter.id)
                        .put("name", filter.name.trim())
                        .put(
                            "criteria",
                            JSONObject()
                                .put("projectId", filter.criteria.projectId)
                                .put("categoryId", filter.criteria.categoryId)
                                .put("tagId", filter.criteria.tagId)
                                .put("priority", filter.criteria.priority)
                                .put("dateScope", filter.criteria.dateScope.name)
                                .put("includeCompleted", filter.criteria.includeCompleted),
                        ),
                )
            }
        }
        preferences.edit().putString(KEY_FILTERS, array.toString()).apply()
    }

    private companion object {
        const val KEY_FILTERS = "saved_filters_json"
    }
}
