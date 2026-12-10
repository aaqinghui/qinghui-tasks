package com.qinghui.tasks.data

import org.json.JSONObject
import com.qinghui.tasks.calendarTaskOverlaps
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.calendarTaskCoversDate
import com.qinghui.tasks.calendarTaskEnd
import com.qinghui.tasks.calendarTaskStart
import java.time.LocalDate
import java.util.UUID

enum class TaskFilterDateScope(val title: String) {
    All("全部日期"),
    Today("今天"),
    Overdue(QhControlPolicy.filterOverdueLabel),
    Next7Days("未来 7 天"),
    NoDate("无日期"),
}

/**
 * Saved-filter criteria. The all-sentinel comes from the shared control policy so Android and
 * Harmony serialize the same "no restriction" value; blank or unknown values normalize to it.
 */
data class TaskFilterCriteria(
    val projectId: String = QhControlPolicy.filterAllSentinel,
    val categoryId: String = QhControlPolicy.filterAllSentinel,
    val tagId: String = QhControlPolicy.filterAllSentinel,
    val priority: String = QhControlPolicy.filterAllSentinel,
    val dateScope: TaskFilterDateScope = TaskFilterDateScope.All,
    val includeCompleted: Boolean = false,
) {
    fun matches(task: Task, today: LocalDate): Boolean {
        // Deleted and abandoned tasks never match a saved filter; completed tasks match only when
        // the filter explicitly includes them.
        if (task.deleted || (QhControlPolicy.filterExcludeAbandoned && task.isAbandoned)) return false
        if (!includeCompleted && task.completed) return false
        return matchesPageFields(task, today)
    }

    /**
     * Main task pages must keep completed and abandoned rows so the completed
     * group and board columns can render them. Completion visibility is decided
     * by the app-level CompletedTasksMode; list rows still hide abandoned tasks separately.
     */
    fun matchesTaskPage(task: Task, today: LocalDate): Boolean {
        if (task.deleted) return false
        return matchesPageFields(task, today)
    }

    private fun matchesPageFields(task: Task, today: LocalDate): Boolean {
        if (projectId != QhControlPolicy.filterAllSentinel && task.projectId != projectId) return false
        if (categoryId != QhControlPolicy.filterAllSentinel && task.categoryId != categoryId) return false
        if (tagId != QhControlPolicy.filterAllSentinel && tagId !in task.tagIds) return false
        if (priority != QhControlPolicy.filterAllSentinel && task.priority.wireValue != priority) return false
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
    // Project repeating tasks into the window selected by the date scope. "Overdue" looks back a
    // bounded number of days and may keep only the latest occurrence, per the shared policy.
    val range = when (dateScope) {
        TaskFilterDateScope.All, TaskFilterDateScope.NoDate -> return listOf(task)
        TaskFilterDateScope.Today -> today to today
        TaskFilterDateScope.Overdue ->
            today.minusDays(QhControlPolicy.filterOverdueLookbackDays.toLong()) to today.minusDays(1)
        TaskFilterDateScope.Next7Days -> today to today.plusDays(6)
    }
    val occurrences = task.repeatOccurrences(
        range.first,
        range.second,
        maxInstances = QhControlPolicy.filterOverdueMaxInstances,
    )
    return if (dateScope == TaskFilterDateScope.Overdue &&
        QhControlPolicy.filterOverdueSelection == "latest"
    ) {
        occurrences.lastOrNull()?.let(::listOf) ?: emptyList()
    } else {
        occurrences
    }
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

fun parseTaskFilterCriteria(raw: JSONObject): TaskFilterCriteria = TaskFilterCriteria(
    projectId = QhControlPolicy.normalizeFilterSelection(
        raw.optString("projectId", QhControlPolicy.filterAllSentinel),
    ),
    categoryId = QhControlPolicy.normalizeFilterSelection(
        raw.optString("categoryId", QhControlPolicy.filterAllSentinel),
    ),
    tagId = QhControlPolicy.normalizeFilterSelection(
        raw.optString("tagId", QhControlPolicy.filterAllSentinel),
    ),
    priority = QhControlPolicy.normalizeFilterSelection(
        raw.optString("priority", QhControlPolicy.filterAllSentinel),
    ),
    dateScope = TaskFilterDateScope.entries.firstOrNull {
        it.name == raw.optString("dateScope", "")
    } ?: TaskFilterDateScope.All,
    includeCompleted = raw.optBoolean("includeCompleted", false),
)

fun parseSavedTaskFilter(raw: JSONObject): SavedTaskFilter? {
    val name = raw.optString("name", "").trim()
    if (name.isBlank()) return null
    val criteria = raw.optJSONObject("criteria") ?: JSONObject()
    return SavedTaskFilter(
        id = raw.optString("id", "").ifBlank { "filter_${UUID.randomUUID()}" },
        name = name,
        criteria = parseTaskFilterCriteria(criteria),
        updatedAt = raw.optLong("updatedAt", System.currentTimeMillis()),
        version = raw.optLong("version", 1L),
        deleted = raw.optBoolean("deleted", false),
    )
}

/** Returns the tombstone written when a saved filter is deleted. */
internal fun SavedTaskFilter.tombstone(now: Long = System.currentTimeMillis()): SavedTaskFilter =
    copy(
        updatedAt = maxOf(now, updatedAt + 1),
        version = version + 1,
        deleted = true,
    )

/**
 * Builds the row to persist when a saved filter is created or edited. Returns null when the
 * caller is editing a stale copy or a filter that no longer exists.
 */
internal fun defineSavedFilter(
    rows: List<SavedTaskFilter>,
    original: SavedTaskFilter?,
    name: String,
    criteria: TaskFilterCriteria,
    now: Long = System.currentTimeMillis(),
    id: String? = null,
): SavedTaskFilter? {
    if (original == null) {
        return SavedTaskFilter(
            id = id?.takeIf(String::isNotBlank) ?: "filter_${UUID.randomUUID()}",
            name = name.trim(),
            criteria = criteria,
        )
    }
    val current = rows.find { it.id == original.id && !it.deleted } ?: return null
    if (current != original) return null
    return current.copy(
        name = name.trim(),
        criteria = criteria,
        version = current.version + 1,
        updatedAt = maxOf(now, current.updatedAt + 1),
    )
}

fun mergeSavedFilters(
    local: List<SavedTaskFilter>,
    remote: List<SavedTaskFilter>,
): List<SavedTaskFilter> = (local + remote)
    // Newest updatedAt wins; version breaks ties so a tombstone still beats the row it deletes.
    .groupBy { it.id }
    .values
    .mapNotNull { versions ->
        versions.maxWithOrNull(
            compareBy<SavedTaskFilter> { it.updatedAt }.thenBy { it.version },
        )
    }
    .sortedWith(compareBy<SavedTaskFilter> { it.name.lowercase() }.thenBy { it.id })
