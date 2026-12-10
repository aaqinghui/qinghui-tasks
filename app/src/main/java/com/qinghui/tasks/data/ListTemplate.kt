package com.qinghui.tasks.data

import com.qinghui.tasks.reminderTimeLabels
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalTime
import java.time.temporal.ChronoUnit

/**
 * A captured list as date offsets rather than absolute dates. Offsets are relative to the template
 * base date, so applying the template on any day reproduces the same relative schedule.
 */
internal data class TemplateItem(
    val key: String,
    val parentKey: String?,
    val title: String,
    val note: String,
    val priority: TaskPriority,
    val startOffsetDays: Long?,
    val endOffsetDays: Long?,
    val deadlineOffsetDays: Long?,
    val time: String,
    val endTime: String,
    val reminderTimes: List<String>,
    val checklist: List<String>,
) {
    fun toJson(): JSONObject = JSONObject().put("key", key).put("title", title).apply {
        parentKey?.let { put("parentKey", it) }
        if (note.isNotBlank()) put("note", note)
        if (priority != TaskPriority.NONE) put("priority", priority.wireValue)
        startOffsetDays?.let { put("startOffsetDays", it) }
        endOffsetDays?.let { put("endOffsetDays", it) }
        deadlineOffsetDays?.let { put("deadlineOffsetDays", it) }
        if (time.isNotBlank()) put("time", time)
        if (endTime.isNotBlank()) put("endTime", endTime)
        if (reminderTimes.isNotEmpty()) put("reminderTimes", JSONArray(reminderTimes))
        if (checklist.isNotEmpty()) put("checklist", JSONArray(checklist))
    }
}

internal data class ListTemplate(val name: String, val items: List<TemplateItem>) {
    fun toJson(): JSONObject = JSONObject().put("name", name).put("items", JSONArray().apply {
        items.forEach { put(it.toJson()) }
    })

    fun instantiate(projectId: String, base: LocalDate): List<Task> {
        val taskIds = mutableMapOf<String, String>()
        return items.mapIndexed { index, item ->
            val taskId = Task.newTaskId()
            val parentId = item.parentKey?.let(taskIds::getValue)
            check(taskIds.put(item.key, taskId) == null) { "模板有重复的任务编号" }
            fun date(offset: Long?): String = offset?.let {
                val selected = base.plusDays(it)
                require(selected.year in 1..9999) { "套用后的日期超出支持范围" }
                selected.toString()
            }.orEmpty()
            Task(
                id = taskId, parentId = parentId, projectId = projectId, title = item.title, note = item.note,
                priority = item.priority, dueDate = date(item.startOffsetDays), endDate = date(item.endOffsetDays),
                deadlineDate = date(item.deadlineOffsetDays), dueTime = item.time, endTime = item.endTime,
                reminderTimesJson = if (item.reminderTimes.isEmpty()) "" else JSONArray(item.reminderTimes).toString(),
                checklistItemsJson = TaskChecklistItems.encode(item.checklist.map { TaskChecklistItem(title = it) }),
                sortOrder = (index + 1L) * 1_024L,
            )
        }
    }
}

internal fun templateBaseDate(tasks: List<Task>, default: LocalDate): LocalDate =
    tasks.asSequence().mapNotNull { runCatching { LocalDate.parse(it.scheduleDate) }.getOrNull() }.minOrNull() ?: default

internal fun captureListTemplate(name: String, tasks: List<Task>, base: LocalDate): ListTemplate {
    require(name.isNotBlank() && name.codePointCount(0, name.length) <= 120) { "请输入 1 到 120 字的模板名称" }
    // The 500-item cap matches the organizer entity limit shared with Harmony.
    require(tasks.size <= maxOrganizerItems) { "每个模板最多保存 500 项任务" }
    val ordered = tasksInParentOrder(tasks)
    require(ordered.size == tasks.size) { "清单任务的父子关系存在循环" }
    val keys = ordered.mapIndexed { index, task -> task.id to "item-${index + 1}" }.toMap()
    fun offset(value: String): Long? = if (value.isBlank()) null else ChronoUnit.DAYS.between(base, LocalDate.parse(value))
    fun clock(value: String): String = if (value.isBlank()) "" else LocalTime.parse(value).toString().take(5)

    return ListTemplate(name.trim(), ordered.map { task ->
        TemplateItem(
            key = keys.getValue(task.id), parentKey = keys[task.parentId], title = task.title, note = task.note,
            priority = task.priority, startOffsetDays = offset(task.dueDate), endOffsetDays = offset(task.endDate),
            deadlineOffsetDays = offset(task.deadlineDate), time = clock(task.dueTime), endTime = clock(task.endTime),
            reminderTimes = reminderTimeLabels(task.reminderTimesJson).map(::clock).filter(String::isNotBlank),
            checklist = task.checklistItems.map { it.title },
        )
    })
}

internal fun JSONObject.toListTemplate(): ListTemplate {
    val rawItems = getJSONArray("items")
    require(rawItems.length() <= maxOrganizerItems)
    // Parent pointers are resolved while reading, so a parent must already be known: this rejects
    // forward references and cycles that would otherwise produce orphaned tasks.
    val known = mutableSetOf<String>()
    return ListTemplate(getString("name"), buildList {
        for (index in 0 until rawItems.length()) {
            val item = rawItems.getJSONObject(index)
            val key = item.getString("key")
            val parent = item.optString("parentKey").takeIf(String::isNotBlank)
            require(parent == null || parent in known) { "模板中的父任务必须位于子任务之前" }
            require(known.add(key)) { "模板有重复的任务编号" }
            fun offset(field: String): Long? = if (item.isNull(field)) null else item.getLong(field)
            fun strings(field: String): List<String> {
                val values = item.optJSONArray(field) ?: return emptyList()
                return (0 until values.length()).map(values::getString)
            }
            add(TemplateItem(
                key, parent, item.getString("title"), item.optString("note"),
                TaskPriority.fromWire(item.optString("priority")),
                offset("startOffsetDays"), offset("endOffsetDays"), offset("deadlineOffsetDays"),
                item.optString("time"), item.optString("endTime"), strings("reminderTimes"), strings("checklist"),
            ))
        }
    })
}

internal fun tasksInParentOrder(tasks: List<Task>): List<Task> {
    // Depth-first parent-before-child order. Tasks only reachable through a cycle are intentionally
    // omitted; callers that need every task compare sizes (capture rejects cyclic lists).
    val ids = tasks.mapTo(hashSetOf()) { it.id }
    val children = tasks.groupBy { task -> task.parentId?.takeIf { it in ids } }
    val pending = ArrayDeque<Task>(tasks.size)
    for (root in children[null].orEmpty().asReversed()) pending.addLast(root)
    return buildList {
        while (pending.isNotEmpty()) {
            val task = pending.removeLast()
            add(task)
            for (child in children[task.id].orEmpty().asReversed()) pending.addLast(child)
        }
    }
}
