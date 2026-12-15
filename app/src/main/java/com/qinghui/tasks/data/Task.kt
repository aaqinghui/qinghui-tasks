package com.qinghui.tasks.data

import org.json.JSONObject
import org.json.JSONArray
import java.time.LocalDate
import java.util.UUID

enum class TaskPriority(val wireValue: String, val label: String) {
    NONE("none", "无"), LOW("low", "低"), MEDIUM("medium", "中"), HIGH("high", "高");

    companion object {
        fun fromWire(value: String?): TaskPriority = entries.firstOrNull { it.wireValue == value } ?: NONE
    }
}

data class Task(
    val id: String = newTaskId(),
    val title: String,
    val note: String = "",
    val checklistItemsJson: String = "",
    val tagIdsJson: String = "",
    val dueDate: String = "",
    val dueTime: String = "",
    val endDate: String = "",
    val endTime: String = "",
    /** IANA zone captured when the task was created; blank means legacy/unknown and falls back to the device zone. */
    val timezone: String = java.time.ZoneId.systemDefault().id,
    /** Whether the task is scheduled without a clock time. Defaults follow the initial schedule. */
    val allDay: Boolean = dueTime.isBlank() && endTime.isBlank(),
    val url: String = "",
    val reminderTimesJson: String = "",
    val repeatJson: String = "",
    val priority: TaskPriority = TaskPriority.NONE,
    val kanbanStatus: String = "",
    val categoryId: String = "life",
    val projectId: String = "inbox",
    val parentId: String? = null,
    val completed: Boolean = false,
    val pinned: Boolean = false,
    val sortOrder: Long = 0L,
    val createdAt: String = java.time.Instant.now().toString(),
    val updatedAt: Long = System.currentTimeMillis(),
    val dirty: Boolean = true,
    val deleted: Boolean = false,
    val conflictRemoteJson: String = "",
    val conflictRemoteDeleted: Boolean = false,
    val remoteJson: String = "",
    val baselineJson: String = "",
    val serverVersion: Long = 0L,
    val serverRevision: Long = 0L,
    /** Device that produced the last server-side write; used to recognize our own echo. */
    val updatedBy: String = "",
    /** Monotonic local edit counter, compared with the server version when acknowledging echoes. */
    val localVersion: Long = 0L,
    val httpRemoteJson: String = "",
    val httpConflictRemoteJson: String = "",
    val httpConflictRemoteDeleted: Boolean = false,
    val repeatSeriesId: String? = null,
    val repeatInstanceDate: String? = null,
    val deadlineDate: String = "",
    val completedAt: Long? = null,
    val deletedAt: Long? = null,
    val purgedAt: Long? = null,
    val restorePending: Boolean = false,
    /** Runtime-only presentation value for read-only calendar events; never persisted as task data. */
    val externalCalendarColor: String = "",
) {
    private val decodedChecklistItems by lazy(LazyThreadSafetyMode.PUBLICATION) {
        TaskChecklistItems.decode(checklistItemsJson)
    }
    private val decodedTagIds by lazy(LazyThreadSafetyMode.PUBLICATION) {
        TaskTagIds.decode(tagIdsJson)
    }
    private val decodedRepeatConfig by lazy(LazyThreadSafetyMode.PUBLICATION) {
        if (repeatJson.isBlank()) null else runCatching { JSONObject(repeatJson) }.getOrNull()
    }
    internal val repeatConfiguration: JSONObject? get() = decodedRepeatConfig
    private val reminderConfiguration by lazy(LazyThreadSafetyMode.PUBLICATION) {
        if (dueTime.isNotBlank() || endTime.isNotBlank() || reminderTimesJson.hasReminderTime()) {
            return@lazy true
        }
        val instances = decodedRepeatConfig?.optJSONObject("instances") ?: return@lazy false
        val keys = instances.keys()
        while (keys.hasNext()) {
            val state = instances.optJSONObject(keys.next()) ?: continue
            if (state.has("time") && !state.isNull("time") && state.optString("time").isNotBlank()) return@lazy true
            if (state.has("endTime") && !state.isNull("endTime") && state.optString("endTime").isNotBlank()) return@lazy true
            if ((state.optJSONArray("reminderTimes")?.length() ?: 0) > 0) return@lazy true
        }
        false
    }
    val scheduleDate: String get() = dueDate.ifBlank { endDate }
    val scheduleTime: String get() = dueTime.ifBlank { endTime }
    /**
     * Date a reminder is anchored to. When only an end time is set the reminder belongs to the end
     * date; otherwise it follows the schedule date.
     */
    val reminderDate: String
        get() = if (dueTime.isBlank() && endTime.isNotBlank()) endDate.ifBlank { scheduleDate } else scheduleDate
    val hasHttpSyncConflict: Boolean get() = httpConflictRemoteDeleted || httpConflictRemoteJson.isNotBlank()
    /** True when any stored payload proves this task has a server or S3 copy; purely local rows return false. */
    val hasRemoteCopy: Boolean
        get() = baselineJson.isNotBlank() ||
            remoteJson.isNotBlank() ||
            httpRemoteJson.isNotBlank() ||
            serverVersion > 0L
    val checklistItems: List<TaskChecklistItem> get() = decodedChecklistItems
    val tagIds: List<String> get() = decodedTagIds
    val isAbandoned: Boolean get() = kanbanStatus == "abandoned"
    val isRepeating: Boolean get() = decodedRepeatConfig?.optBoolean("enabled", false) == true
    val hasReminderTimeConfiguration: Boolean get() = reminderConfiguration

    fun withCompletion(value: Boolean, now: Long = System.currentTimeMillis()): Task = copy(
        completed = value,
        completedAt = if (value) completedAt ?: now.takeUnless { completed } else null,
        updatedAt = now,
        dirty = true,
    )

    fun withPinned(value: Boolean): Task = copy(
        pinned = value,
        updatedAt = System.currentTimeMillis(),
        dirty = true,
    )

    fun withRepeatInstanceCompletion(date: String, value: Boolean): Task {
        // Per-instance completion lives inside repeatJson, not on the series row, so the series
        // stays one sync entity and every device projects the same occurrence state.
        val repeat = runCatching { JSONObject(repeatJson) }.getOrElse { JSONObject() }
        val instances = repeat.optJSONObject("instances") ?: JSONObject()
        val state = instances.optJSONObject(date) ?: JSONObject()
        state.put("completed", value)
        if (value) {
            if (taskTimestamp(state.opt("completedTime")) == null) state.put("completedTime", java.time.Instant.now().toString())
        } else {
            state.remove("completedTime")
        }
        state.put("modifiedAt", LocalDate.now().toString())
        instances.put(date, state)
        repeat.put("instances", instances)
        return copy(repeatJson = repeat.toString(), updatedAt = System.currentTimeMillis(), dirty = true)
    }

    fun withRepeatInstanceSkipped(date: String): Task {
        // Skipping adds the original date to excludeDates, which removes it from projections on
        // every device without deleting the series rule.
        val repeat = runCatching { JSONObject(repeatJson) }.getOrElse { JSONObject() }
        val excluded = repeat.optJSONArray("excludeDates") ?: JSONArray()
        val existing = (0 until excluded.length()).map { excluded.optString(it) }
        if (date !in existing) excluded.put(date)
        repeat.put("excludeDates", excluded)
        repeat.optJSONObject("instances")?.remove(date)
        return copy(repeatJson = repeat.toString(), updatedAt = System.currentTimeMillis(), dirty = true)
    }

    fun withRepeatInstanceEdits(date: String, occurrence: Task): Task = withRepeatOverride(date) { state ->
        val original = LocalDate.parse(date)
        if (repeatOccurrence(original)?.deadlineDate != occurrence.deadlineDate) {
            state.put("deadlineDate", occurrence.deadlineDate.ifBlank { JSONObject.NULL })
        }
        state.put("title", occurrence.title.trim())
        state.put("note", occurrence.note)
        if (occurrence.dueDate.isNotBlank()) state.put("date", occurrence.dueDate)
        if (occurrence.dueTime.isBlank()) state.put("time", JSONObject.NULL) else state.put("time", occurrence.dueTime)
        if (occurrence.endDate.isBlank()) state.put("endDate", JSONObject.NULL) else state.put("endDate", occurrence.endDate)
        if (occurrence.endTime.isBlank()) state.put("endTime", JSONObject.NULL) else state.put("endTime", occurrence.endTime)
        if (occurrence.url.isBlank()) state.put("url", JSONObject.NULL) else state.put("url", occurrence.url.trim())
        state.put("reminderTimes", runCatching { JSONArray(occurrence.reminderTimesJson) }.getOrElse { JSONArray() })
        state.put("checklistItems", runCatching { JSONArray(occurrence.checklistItemsJson) }.getOrElse { JSONArray() })
        state.put("tagIds", runCatching { JSONArray(occurrence.tagIdsJson) }.getOrElse { JSONArray() })
        state.put("priority", occurrence.priority.wireValue)
        if (occurrence.kanbanStatus.isBlank()) state.put("kanbanStatus", JSONObject.NULL) else state.put("kanbanStatus", occurrence.kanbanStatus)
        state.put("categoryId", occurrence.categoryId)
        state.put("projectId", occurrence.projectId)
    }

    internal fun withRepeatOverride(date: String, edit: (JSONObject) -> Unit): Task {
        val repeat = runCatching { JSONObject(repeatJson) }.getOrElse { JSONObject() }
        val instances = repeat.optJSONObject("instances") ?: JSONObject()
        val state = instances.optJSONObject(date) ?: JSONObject()
        edit(state)
        state.put("modifiedAt", LocalDate.now().toString())
        instances.put(date, state)
        repeat.put("instances", instances)
        return copy(repeatJson = repeat.toString(), updatedAt = System.currentTimeMillis(), dirty = true)
    }

    companion object {
        /** Unique id for a newly created local task; ids are opaque to the server and other clients. */
        fun newTaskId(): String {
            val suffix = UUID.randomUUID().toString().replace("-", "").take(7)
            return "reminder_${System.currentTimeMillis()}_$suffix"
        }

        fun today(): String = LocalDate.now().toString()
    }
}

private fun String.hasReminderTime(): Boolean = runCatching {
    val reminders = JSONArray(this)
    (0 until reminders.length()).any { index ->
        when (val item = reminders.opt(index)) {
            is String -> item.isNotBlank()
            is JSONObject -> item.optString("time", "").isNotBlank()
            else -> false
        }
    }
}.getOrDefault(false)
