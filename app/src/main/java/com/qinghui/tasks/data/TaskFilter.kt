package com.qinghui.tasks.data

import org.json.JSONObject
import com.qinghui.tasks.calendarTaskOverlaps
import com.qinghui.tasks.calendarTaskCoversDate
import com.qinghui.tasks.calendarTaskEnd
import com.qinghui.tasks.calendarTaskStart
import java.time.LocalDate
import java.util.UUID

enum class TaskFilterDateScope(val title: String) {
    All("全部日期"),
    Today("今天"),
    Overdue("已过期"),
    Next7Days("未来 7 天"),
    NoDate("无日期"),
}

data class TaskFilterCriteria(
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

fun TaskFilterDateScope.matches(task: Task, today: LocalDate): Boolean = when (this) {
    TaskFilterDateScope.All -> true
    TaskFilterDateScope.Today -> calendarTaskCoversDate(task, today)
    TaskFilterDateScope.Overdue -> {
        val start = calendarTaskStart(task) ?: return false
        calendarTaskEnd(task, start).isBefore(today)
    }
    TaskFilterDateScope.Next7Days -> calendarTaskOverlaps(task, today, today.plusDays(6))
    TaskFilterDateScope.NoDate -> task.scheduleDate.isBlank()
}

fun TaskFilterCriteria.occurrencesFor(task: Task, today: LocalDate): List<Task> {
    if (!task.supportsRepeatExpansion()) return listOf(task)
    val range = when (dateScope) {
        TaskFilterDateScope.All, TaskFilterDateScope.NoDate -> return listOf(task)
        TaskFilterDateScope.Today -> today to today
        TaskFilterDateScope.Overdue -> today.minusDays(400) to today.minusDays(1)
        TaskFilterDateScope.Next7Days -> today to today.plusDays(6)
    }
    return task.repeatOccurrences(range.first, range.second, maxInstances = 500)
}

data class SavedTaskFilter(
    val id: String = "filter_${UUID.randomUUID()}",
    val name: String,
    val criteria: TaskFilterCriteria = TaskFilterCriteria(),
    val updatedAt: Long = System.currentTimeMillis(),
    val version: Long = 1L,
    val deleted: Boolean = false,
)

fun SavedTaskFilter.toFilterJson(): JSONObject = JSONObject()
    .put("id", id)
    .put("name", name)
    .put("criteria", criteria.toFilterJson())
    .put("updatedAt", updatedAt)
    .put("version", version)
    .put("deleted", deleted)

fun TaskFilterCriteria.toFilterJson(): JSONObject = JSONObject()
    .put("projectId", projectId)
    .put("categoryId", categoryId)
    .put("tagId", tagId)
    .put("priority", priority)
    .put("dateScope", dateScope.name)
    .put("includeCompleted", includeCompleted)

fun parseSavedTaskFilter(raw: JSONObject): SavedTaskFilter? {
    val name = raw.optString("name", "").trim()
    if (name.isBlank()) return null
    val criteria = raw.optJSONObject("criteria") ?: JSONObject()
    return SavedTaskFilter(
        id = raw.optString("id", "").ifBlank { "filter_${UUID.randomUUID()}" },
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
        updatedAt = raw.optLong("updatedAt", System.currentTimeMillis()),
        version = raw.optLong("version", 1L),
        deleted = raw.optBoolean("deleted", false),
    )
}

fun mergeSavedFilters(
    local: List<SavedTaskFilter>,
    remote: List<SavedTaskFilter>,
): List<SavedTaskFilter> = (local + remote)
    .groupBy { it.id }
    .values
    .mapNotNull { versions ->
        versions.maxWithOrNull(
            compareBy<SavedTaskFilter> { it.updatedAt }.thenBy { it.version },
        )
    }
    .sortedWith(compareBy<SavedTaskFilter> { it.name.lowercase() }.thenBy { it.id })
