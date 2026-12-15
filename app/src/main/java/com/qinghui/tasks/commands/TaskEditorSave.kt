package com.qinghui.tasks.commands

import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskEditBatch
import com.qinghui.tasks.data.TaskRowEdit
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.notifications.NotificationScheduler
import java.time.LocalDate

/** Plans an editor save against the row read inside the write transaction, not the displayed list. */
internal fun planTaskEditorSave(opened: Task, draft: Task, rows: List<Task>): TaskEditBatch {
    val id = opened.repeatSeriesId ?: opened.id
    val current = rows.singleOrNull()?.takeIf { it.id == id && !it.deleted }
        ?: error("任务已移除，当前修改尚未保存")
    val originalDate = opened.repeatInstanceDate
    val updated = if (opened.repeatSeriesId != null && originalDate != null) {
        val occurrence = current.repeatOccurrence(LocalDate.parse(originalDate))
            ?: error("这次重复任务已不可用，当前修改尚未保存")
        val merged = mergeTaskEditorChanges(opened, draft, occurrence)
        val details = if (merged.copy(completed = occurrence.completed, completedAt = occurrence.completedAt) == occurrence) {
            current
        } else {
            current.withRepeatInstanceEdits(originalDate, merged)
        }
        if (merged.completed == occurrence.completed) details
        else details.withRepeatInstanceCompletion(originalDate, merged.completed)
    } else {
        mergeTaskEditorChanges(opened, draft, current)
    }
    return if (updated == current) TaskEditBatch(0, emptyList())
    else TaskEditBatch(1, listOf(TaskRowEdit(current, updated)))
}

private fun mergeTaskEditorChanges(opened: Task, draft: Task, current: Task): Task {
    fun <T> choose(original: T, edited: T, latest: T, field: String): T = when {
        edited == original -> latest
        latest == original || edited == latest -> edited
        else -> error("${field}已在别处更新，当前修改尚未保存")
    }
    val (schedule, allDay) = choose(
        ScheduleFields.of(opened) to opened.allDay,
        ScheduleFields.of(draft) to draft.allDay,
        ScheduleFields.of(current) to current.allDay,
        "日程时间",
    )
    val project = choose(opened.projectId, draft.projectId, current.projectId, "所属清单")
    // Tags and board columns are scoped to a project. A move on one side invalidates
    // edits to either field made in the other project, even if the original was empty.
    fun Task.changedProjectFields() = tagIds != opened.tagIds || kanbanStatus != opened.kanbanStatus
    if (draft.projectId != current.projectId &&
        ((project != draft.projectId && draft.changedProjectFields()) ||
            (project != current.projectId && current.changedProjectFields()))
    ) error("所属清单已变更，当前修改尚未保存")
    val completed = choose(opened.completed, draft.completed, current.completed, "完成状态")
    val updated = current.copy(
        title = choose(opened.title, draft.title, current.title, "标题"),
        note = choose(opened.note, draft.note, current.note, "描述"),
        checklistItemsJson = if (opened.checklistItems == draft.checklistItems) current.checklistItemsJson else
            choose(opened.checklistItemsJson, draft.checklistItemsJson, current.checklistItemsJson, "检查项"),
        tagIdsJson = if (opened.tagIds == draft.tagIds) current.tagIdsJson else
            choose(opened.tagIdsJson, draft.tagIdsJson, current.tagIdsJson, "标签"),
        dueDate = schedule.date, dueTime = schedule.time, endDate = schedule.endDate,
        endTime = schedule.endTime, allDay = allDay,
        deadlineDate = choose(opened.deadlineDate, draft.deadlineDate, current.deadlineDate, "截止日期"),
        url = choose(opened.url, draft.url, current.url, "链接"),
        reminderTimesJson = if (reminderTimes(opened) == reminderTimes(draft)) current.reminderTimesJson else
            choose(opened.reminderTimesJson, draft.reminderTimesJson, current.reminderTimesJson, "提醒"),
        repeatJson = choose(opened.repeatJson, draft.repeatJson, current.repeatJson, "重复规则"),
        priority = choose(opened.priority, draft.priority, current.priority, "优先级"),
        kanbanStatus = choose(opened.kanbanStatus, draft.kanbanStatus, current.kanbanStatus, "看板状态"),
        categoryId = choose(opened.categoryId, draft.categoryId, current.categoryId, "分类"),
        projectId = project, sortOrder = if (project == current.projectId) current.sortOrder else 0,
        parentId = choose(opened.parentId, draft.parentId, current.parentId, "上级任务"),
    )
    return if (completed == current.completed) updated else updated.withCompletion(completed)
}

private fun reminderTimes(task: Task) =
    NotificationScheduler.normalizedReminderTimes("", task.reminderTimesJson)

/** An editor's note-only save must not cancel a pending snooze. */
internal fun editorChangesReminderPlan(before: Task, after: Task, originalDate: String?): Boolean {
    fun differs(a: Task, b: Task) = a.reminderDate != b.reminderDate ||
        a.scheduleTime != b.scheduleTime || reminderTimes(a) != reminderTimes(b) ||
        a.completed != b.completed || a.isAbandoned != b.isAbandoned
    if (originalDate == null) {
        return differs(before, after) || before.repeatJson != after.repeatJson
    }
    val date = LocalDate.parse(originalDate)
    val oldOccurrence = before.repeatOccurrence(date)
    val newOccurrence = after.repeatOccurrence(date)
    return oldOccurrence == null || newOccurrence == null || differs(oldOccurrence, newOccurrence)
}
