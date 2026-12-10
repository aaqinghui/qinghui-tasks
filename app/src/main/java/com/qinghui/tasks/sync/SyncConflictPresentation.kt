package com.qinghui.tasks.sync

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.interaction.QhControlPolicy
import org.json.JSONArray
import org.json.JSONObject

internal data class SyncConflictRow(
    val label: String,
    val local: String,
    val remote: String,
)

internal fun syncConflictRows(task: Task, projects: List<TaskProject>): List<SyncConflictRow> {
    if (task.httpConflictRemoteDeleted) {
        return listOf(SyncConflictRow("任务状态", "手机保留", "服务器已删除"))
    }
    val remoteJson = runCatching { JSONObject(task.httpConflictRemoteJson) }.getOrNull() ?: return emptyList()
    val remote = runCatching { taskFromHttp(remoteJson, task.serverRevision, task) }.getOrNull() ?: return emptyList()
    val tagNames = projects.flatMap { it.tags }.associate { it.id to it.name }
    fun tagLabel(ids: List<String>): String =
        ids.mapNotNull { tagNames[it] ?: it.takeIf(String::isNotBlank) }.joinToString("、").ifBlank { "无" }
    fun checklistLabel(raw: String): String {
        val items = runCatching { JSONArray(raw) }.getOrNull() ?: return "无"
        if (items.length() == 0) return "无"
        var completed = 0
        for (index in 0 until items.length()) {
            val item = items.optJSONObject(index) ?: continue
            if (item.optBoolean("completed", false)) completed++
        }
        return "$completed/${items.length()} 已完成"
    }
    fun reminderLabel(raw: String): String {
        val items = runCatching { JSONArray(raw) }.getOrNull() ?: return "无"
        val times = buildList {
            for (index in 0 until items.length()) {
                when (val value = items.opt(index)) {
                    is String -> if (value.isNotBlank()) add(value)
                    is JSONObject -> value.optString("time", "").takeIf(String::isNotBlank)?.let(::add)
                }
            }
        }
        return times.joinToString("、").ifBlank { "无" }
    }
    fun dueLabel(value: Task): String = when {
        value.scheduleDate.isBlank() -> "未设置"
        value.scheduleTime.isBlank() -> value.scheduleDate
        else -> "${value.scheduleDate} ${value.scheduleTime}"
    }
    return QhControlPolicy.syncConflictFields.mapNotNull { field ->
        // The field list is shared policy: both platforms compare the same fields in the same order
        // so users see identical conflict rows. Equal values are omitted.
        val (label, local, remoteValue) = when (field) {
            "title" -> Triple("标题", task.title, remote.title)
            "note" -> Triple("备注", task.note.ifBlank { "无" }, remote.note.ifBlank { "无" })
            "dueDate" -> Triple("日期", dueLabel(task), dueLabel(remote))
            "deadlineDate" -> Triple(
                "截止日",
                task.deadlineDate.ifBlank { "未设置" },
                remote.deadlineDate.ifBlank { "未设置" },
            )
            "priority" -> Triple("优先级", task.priority.label, remote.priority.label)
            "sortOrder" -> {
                if (!remoteJson.has("sortOrder")) return@mapNotNull null
                Triple("手动顺序", task.sortOrder.toString(), remote.sortOrder.toString())
            }
            "completed" -> Triple(
                "完成状态",
                if (task.completed) "已完成" else "未完成",
                if (remote.completed) "已完成" else "未完成",
            )
            "checklist" -> Triple(
                "检查项",
                checklistLabel(task.checklistItemsJson),
                checklistLabel(remote.checklistItemsJson),
            )
            "reminders" -> Triple(
                "提醒",
                reminderLabel(task.reminderTimesJson),
                reminderLabel(remote.reminderTimesJson),
            )
            "tags" -> Triple("标签", tagLabel(task.tagIds), tagLabel(remote.tagIds))
            else -> return@mapNotNull null
        }
        SyncConflictRow(label, local, remoteValue).takeIf { local != remoteValue }
    }
}
