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
            if ((state.optJSONArray("reminderTimes")?.length() ?: 0) > 0) return@lazy true
        }
        false
    }
    val scheduleDate: String get() = dueDate.ifBlank { endDate }
    val scheduleTime: String get() = dueTime.ifBlank { endTime }
    val reminderDate: String
        get() = if (dueTime.isBlank() && endTime.isNotBlank()) endDate.ifBlank { scheduleDate } else scheduleDate
    val hasSyncConflict: Boolean get() = conflictRemoteDeleted || conflictRemoteJson.isNotBlank()
    val hasHttpSyncConflict: Boolean get() = httpConflictRemoteDeleted || httpConflictRemoteJson.isNotBlank()
    val hasAnySyncConflict: Boolean get() = hasSyncConflict || hasHttpSyncConflict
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

    fun asSiYuanJson(): JSONObject {
        val json = runCatching { JSONObject(remoteJson) }.getOrElse { JSONObject() }
        json.put("id", id)
        json.put("title", title.trim())
        json.put("date", dueDate)
        json.put("deadlineDate", deadlineDate.ifBlank { JSONObject.NULL })
        json.put("completed", completed)
        if (pinned) json.put("pinned", true) else json.remove("pinned")
        json.put("createdAt", createdAt)
        json.put("priority", priority.wireValue)
        if (kanbanStatus.isBlank()) json.remove("kanbanStatus") else json.put("kanbanStatus", kanbanStatus)
        json.put("categoryId", categoryId)
        json.put("projectId", projectId.ifBlank { "inbox" })
        json.put("sort", sortOrder)
        if (parentId.isNullOrBlank()) json.remove("parentId") else json.put("parentId", parentId)
        if (note.isBlank()) json.remove("note") else json.put("note", note)
        if (dueTime.isBlank()) json.remove("time") else json.put("time", dueTime)
        if (endDate.isBlank()) json.remove("endDate") else json.put("endDate", endDate)
        if (endTime.isBlank()) json.remove("endTime") else json.put("endTime", endTime)
        if (url.isBlank()) json.remove("url") else json.put("url", url.trim())
        val reminderTimes = runCatching { JSONArray(reminderTimesJson) }.getOrNull()
        if (reminderTimes != null && reminderTimes.length() > 0) json.put("reminderTimes", reminderTimes)
        else json.remove("reminderTimes")
        val checklistItems = runCatching { JSONArray(checklistItemsJson) }.getOrNull()
        if (checklistItems != null && checklistItems.length() > 0) json.put("checklistItems", checklistItems)
        else json.remove("checklistItems")
        val tagIds = runCatching { JSONArray(tagIdsJson) }.getOrNull()
        if (tagIds != null && tagIds.length() > 0) json.put("tagIds", tagIds)
        else json.remove("tagIds")
        val repeat = runCatching { JSONObject(repeatJson) }.getOrNull()
        if (repeat != null) json.put("repeat", repeat) else json.remove("repeat")
        if (completed && completedAt != null) json.put("completedTime", completedAt.toTaskInstant())
        if (!completed) json.remove("completedTime")
        return json
    }

    companion object {
        fun fromSiYuan(id: String, json: JSONObject, previous: Task? = null): Task {
            val dateValue = json.optString("date", "")
            return Task(
                id = json.optString("id", id).ifBlank { id },
                title = json.optString("title", "").ifBlank { "未命名任务" },
                note = json.optString("note", ""),
                checklistItemsJson = json.optJSONArray("checklistItems")?.toString().orEmpty(),
                tagIdsJson = json.optJSONArray("tagIds")?.toString().orEmpty(),
                dueDate = dateValue,
                deadlineDate = json.readDeadlineDate(previous?.deadlineDate.orEmpty()),
                dueTime = json.optString("time", ""),
                endDate = json.optString("endDate", "").takeUnless { it == "null" }.orEmpty(),
                endTime = json.optString("endTime", "").takeUnless { it == "null" }.orEmpty(),
                url = json.optString("url", "").takeUnless { it == "null" }.orEmpty(),
                reminderTimesJson = json.optJSONArray("reminderTimes")?.toString().orEmpty(),
                repeatJson = json.keepLegacyInstanceDeadlines(json.optJSONObject("repeat")?.toString().orEmpty(), previous),
                priority = TaskPriority.fromWire(json.optString("priority", "none")),
                kanbanStatus = json.optString("kanbanStatus", "").takeUnless { it == "null" }.orEmpty(),
                categoryId = json.optString("categoryId", "life").ifBlank { "life" },
                projectId = json.optString("projectId", "inbox").ifBlank { "inbox" },
                parentId = if (json.has("parentId") && !json.isNull("parentId")) {
                    json.optString("parentId").takeIf { it.isNotBlank() && it != "null" }
                } else null,
                completed = json.optBoolean("completed", false),
                completedAt = if (json.optBoolean("completed", false)) taskTimestamp(json.opt("completedTime")) else null,
                pinned = json.optBoolean("pinned", false),
                sortOrder = parseTaskSortOrder(json.opt("sort")) ?: 0L,
                createdAt = json.optString("createdAt", java.time.Instant.now().toString()),
                updatedAt = 0L,
                dirty = false,
                remoteJson = json.toString(),
                baselineJson = json.toString(),
            )
        }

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
