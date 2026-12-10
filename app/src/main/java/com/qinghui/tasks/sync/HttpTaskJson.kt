// Wire DTO between local Task rows and the HTTP API (docs/API.md). Blank optional values become
// JSON null, status is derived from completed/abandoned, and tags are expanded with names for
// servers that do not resolve project tags. Reading is tolerant: missing fields fall back to
// previous local values and remote rows are stored with dirty=false so they are not echoed back.
// Harmony counterpart: harmony/entry/src/main/ets/data/TaskHttpMapper.ets.
package com.qinghui.tasks.sync

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.keepLegacyInstanceDeadlines
import com.qinghui.tasks.data.parseTaskSortOrder
import com.qinghui.tasks.data.readDeadlineDate
import com.qinghui.tasks.data.taskTimestamp
import com.qinghui.tasks.data.toTaskInstant
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant

internal fun Task.toHttpJson(project: TaskProject?): JSONObject = JSONObject().apply {
    put("id", id)
    put("parentId", parentId ?: JSONObject.NULL)
    put("projectId", projectId)
    put("projectName", project?.name ?: if (projectId == "inbox") "收集箱" else projectId)
    put("categoryId", categoryId)
    put("kanbanColumnId", if (kanbanStatus.isBlank()) JSONObject.NULL else kanbanStatus)
    put("title", title)
    put("note", note)
    if (url.isBlank()) put("url", JSONObject.NULL) else put("url", url)
    put("priority", priority.wireValue)
    put("status", when {
        completed -> "completed"
        isAbandoned -> "cancelled"
        else -> "open"
    })
    put("completed", completed)
    put("completedAt", completedAt?.toTaskInstant() ?: JSONObject.NULL)
    put("pinned", pinned)
    put("dueDate", dueDate.takeIf(String::isNotBlank) ?: JSONObject.NULL)
    put("deadlineDate", deadlineDate.ifBlank { JSONObject.NULL })
    put("dueTime", dueTime.takeIf(String::isNotBlank) ?: JSONObject.NULL)
    put("endDate", endDate.takeIf(String::isNotBlank) ?: JSONObject.NULL)
    put("endTime", endTime.takeIf(String::isNotBlank) ?: JSONObject.NULL)
    put("timezone", timezone.ifBlank { java.time.ZoneId.systemDefault().id })
    put("allDay", allDay)
    put("sortOrder", sortOrder)
    put("sortOrderExplicit", true)
    put("version", serverVersion)
    put("createdAt", createdAt)
    put("updatedAt", Instant.ofEpochMilli(updatedAt).toString())
    put("purgedAt", purgedAt?.toTaskInstant() ?: JSONObject.NULL)
    put("checklistItems", JSONArray().apply {
        checklistItems.forEach { item ->
            put(
                JSONObject()
                    .put("id", item.id)
                    .put("title", item.title)
                    .put("completed", item.completed),
            )
        }
    })
    put("reminderTimes", JSONArray().apply {
        reminderTimeStrings().forEach(::put)
    })
    put("tagIds", JSONArray().apply { tagIds.forEach(::put) })
    val taskTags = project?.tags.orEmpty().filter { it.id in tagIds }
    // tagNames/tags are denormalized copies for servers that do not resolve project tags; the
    // authoritative membership is still tagIds.
    put("tagNames", JSONArray().apply { taskTags.forEach { put(it.name) } })
    put("tags", JSONArray().apply {
        taskTags.forEach { tag ->
            put(JSONObject().put("id", tag.id).put("name", tag.name).put("color", tag.color))
        }
    })
    if (repeatJson.isBlank()) put("repeat", JSONObject.NULL)
    else runCatching { put("repeat", JSONObject(repeatJson)) }
}

private fun Task.reminderTimeStrings(): List<String> = runCatching {
    val array = JSONArray(reminderTimesJson)
    buildList {
        for (index in 0 until array.length()) {
            when (val value = array.opt(index)) {
                is String -> if (value.isNotBlank()) add(value)
                is JSONObject -> value.optString("time", "").takeIf(String::isNotBlank)?.let(::add)
            }
        }
    }.distinct()
}.getOrDefault(emptyList())

internal fun taskFromHttp(json: JSONObject, fallbackRevision: Long, previous: Task? = null): Task {
    val id = json.optString("id", "").ifBlank { error("服务器任务缺少 ID") }
    val checklist = buildList {
        val array = json.optJSONArray("checklistItems") ?: JSONArray()
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val title = item.optString("title", "").trim()
            if (title.isBlank()) continue
            add(
                TaskChecklistItem(
                    id = item.optString("id", "check_$index"),
                    title = title,
                    completed = item.optBoolean("completed", false),
                ),
            )
        }
    }
    val reminderTimes = buildList {
        val array = json.optJSONArray("reminderTimes") ?: JSONArray()
        for (index in 0 until array.length()) {
            array.optString(index, "").takeIf(String::isNotBlank)?.let(::add)
        }
    }
    val tags = buildList {
        val array = json.optJSONArray("tagIds") ?: JSONArray()
        for (index in 0 until array.length()) {
            array.optString(index, "").takeIf(String::isNotBlank)?.let(::add)
        }
    }
    val status = json.optString("status", "open")
    val completed = json.optBoolean("completed", status == "completed")
    val cancelled = status == "cancelled" && !completed
    val updatedAt = taskTimestamp(json.opt("updatedAt")) ?: System.currentTimeMillis()
    // Purge only applies to deleted rows; a stray purgedAt on a live task is ignored.
    val deletedAt = taskTimestamp(json.opt("deletedAt"))
    val purgedAt = if (deletedAt != null) taskTimestamp(json.opt("purgedAt")) else null
    val projectId = json.optString("projectId", "inbox").takeUnless { it.isBlank() || it == "null" } ?: "inbox"
    val columnRaw = json.optString("kanbanColumnId", "").takeUnless { it == "null" }.orEmpty()
    // Some servers namespace board columns as `<projectId>__<columnId>`; local rows store only the
    // column id and resolve it within the task's project.
    val columnId = columnRaw.removePrefix("${projectId}__")
    val dueTime = json.optString("dueTime", "").takeUnless { it == "null" }.orEmpty()
    val endTime = json.optString("endTime", "").takeUnless { it == "null" }.orEmpty()
    return Task(
        id = id,
        title = json.optString("title", "未命名任务"),
        note = json.optString("note", "").takeUnless { it == "null" }.orEmpty(),
        checklistItemsJson = TaskChecklistItems.encode(checklist),
        tagIdsJson = TaskTagIds.encode(tags),
        dueDate = json.optString("dueDate", "").takeUnless { it == "null" }.orEmpty(),
        deadlineDate = json.readDeadlineDate(previous?.deadlineDate.orEmpty()),
        dueTime = dueTime,
        endDate = json.optString("endDate", "").takeUnless { it == "null" }.orEmpty(),
        endTime = endTime,
        timezone = json.optString("timezone", "").takeUnless { it == "null" }.orEmpty()
            .ifBlank { previous?.timezone.orEmpty() },
        allDay = if (json.has("allDay") && !json.isNull("allDay")) json.optBoolean("allDay")
        else dueTime.isBlank() && endTime.isBlank(),
        url = json.optString("url", "").takeUnless { it == "null" }.orEmpty(),
        reminderTimesJson = if (reminderTimes.isEmpty()) "" else JSONArray(reminderTimes).toString(),
        repeatJson = json.keepLegacyInstanceDeadlines(json.optJSONObject("repeat")?.toString().orEmpty(), previous),
        priority = TaskPriority.fromWire(json.optString("priority", "none")),
        kanbanStatus = if (cancelled) "abandoned" else columnId,
        categoryId = json.optString("categoryId", "life").takeUnless { it == "null" }.orEmpty().ifBlank { "life" },
        projectId = projectId,
        parentId = json.optString("parentId", "").takeUnless { it == "null" || it.isBlank() },
        completed = completed,
        completedAt = if (completed) taskTimestamp(json.opt("completedAt")) ?: previous?.completedAt else null,
        pinned = json.optBoolean("pinned", false),
        sortOrder = parseTaskSortOrder(json.opt("sortOrder")) ?: 0L,
        createdAt = json.optString("createdAt", Instant.now().toString()),
        updatedAt = updatedAt,
        dirty = false,
        deleted = deletedAt != null,
        deletedAt = deletedAt,
        purgedAt = purgedAt,
        serverVersion = json.optLong("version", 0L),
        serverRevision = fallbackRevision,
        updatedBy = json.optString("updatedBy", "").takeUnless { it == "null" }.orEmpty(),
        // Keep the local edit counter at least the server version so the next echo cannot look
        // older than what this device has already seen.
        localVersion = maxOf(json.optLong("version", 0L), previous?.localVersion ?: 0L),
        httpRemoteJson = json.toString(),
    )
}
