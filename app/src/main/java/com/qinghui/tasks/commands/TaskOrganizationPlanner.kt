package com.qinghui.tasks.commands

import com.qinghui.tasks.calendarTaskEnd
import com.qinghui.tasks.calendarTaskStart
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskEditBatch
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRowEdit
import com.qinghui.tasks.data.TaskTagIds
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.statusesForProject
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit

internal data class TaskSelectionId(val taskId: String, val occurrenceDate: String? = null)

internal fun Task.selectionId() = TaskSelectionId(repeatSeriesId ?: id, repeatInstanceDate)

internal sealed interface TaskOrganizationAction {
    data class Reschedule(val date: LocalDate) : TaskOrganizationAction
    data class Move(val projectId: String) : TaskOrganizationAction
}

internal fun planTaskOrganization(
    selected: Set<TaskSelectionId>,
    currentTasks: List<Task>,
    action: TaskOrganizationAction,
    destination: TaskProject?,
    statuses: List<TaskKanbanStatus>,
    includeSeries: Boolean,
): TaskEditBatch {
    val changes = mutableListOf<TaskRowEdit>()
    val currentById = currentTasks.associateBy { it.id }
    val destinationTags = destination?.tags.orEmpty().mapTo(hashSetOf()) { it.id }
    val destinationStatuses = destination?.let {
        statusesForProject(statuses, it.id).mapTo(hashSetOf()) { status -> status.id }
    }.orEmpty()
    var changedCount = 0
    for ((id, selections) in selected.groupBy { it.taskId }) {
        val original = currentById[id]?.takeUnless { it.deleted || isExternalCalendarTask(it) }
            ?: error("所选任务已不存在，请重新选择")
        val wholeTask = selections.any { it.occurrenceDate == null }
        check(!wholeTask || selections.size == 1) { "请分别操作重复系列和本次任务" }
        var updated = original
        for (selection in selections) {
            val occurrenceDate = selection.occurrenceDate
            val task = if (occurrenceDate == null) original else {
                original.repeatOccurrence(LocalDate.parse(occurrenceDate))
                    ?: error("所选重复事项已变化，请重新选择")
            }
            val edited = when (action) {
                is TaskOrganizationAction.Reschedule -> task.rescheduledTo(action.date)
                is TaskOrganizationAction.Move -> {
                    check(destination?.id == action.projectId) { "目标清单已不可用" }
                    task.movedToProject(action.projectId, destinationTags, destinationStatuses)
                }
            }
            if (edited == task) continue
            updated = if (occurrenceDate == null) {
                check(!original.isRepeating || includeSeries) { "请先确认要修改的重复系列" }
                edited
            } else {
                updated.withRepeatOverride(occurrenceDate) { state ->
                    when (action) {
                        is TaskOrganizationAction.Reschedule -> {
                            state.put("date", edited.dueDate)
                            state.put("endDate", edited.endDate.ifBlank { JSONObject.NULL })
                        }
                        is TaskOrganizationAction.Move -> {
                            state.put("projectId", edited.projectId)
                            state.put("tagIds", JSONArray(edited.tagIds))
                            state.put("kanbanStatus", edited.kanbanStatus.ifBlank { JSONObject.NULL })
                        }
                    }
                }
            }
            changedCount++
        }
        if (updated != original) changes += TaskRowEdit(original, updated)
    }
    return TaskEditBatch(changedCount, changes)
}

internal fun Task.rescheduledTo(date: LocalDate): Task {
    val start = calendarTaskStart(this)
    if (start == date) return this
    if (start == null) return copy(dueDate = date.toString())
    val shift = ChronoUnit.DAYS.between(start, date)
    return copy(
        dueDate = if (dueDate.isBlank()) "" else date.toString(),
        endDate = if (endDate.isBlank()) "" else calendarTaskEnd(this, start).plusDays(shift).toString(),
    )
}

internal fun taskTagsForProject(tagIds: List<String>, project: TaskProject): List<String> =
    tagIds.filter(project.tags.mapTo(hashSetOf()) { it.id }::contains)

internal fun taskKanbanForProject(status: String, statuses: List<TaskKanbanStatus>, projectId: String): String =
    status.takeIf { current -> statusesForProject(statuses, projectId).any { it.id == current } }.orEmpty()

private fun Task.movedToProject(
    destinationId: String,
    allowedTags: Set<String>,
    allowedStatuses: Set<String>,
): Task {
    if (projectId == destinationId) return this
    val repeat = if (repeatSeriesId == null && isRepeating) sanitizedInheritedProjectOverrides(
        allowedTags,
        allowedStatuses,
    ) else repeatJson
    return copy(
        projectId = destinationId,
        sortOrder = 0L,
        tagIdsJson = TaskTagIds.encode(tagIds.filter(allowedTags::contains)),
        kanbanStatus = kanbanStatus.takeIf(allowedStatuses::contains).orEmpty(),
        repeatJson = repeat,
    )
}

private fun Task.sanitizedInheritedProjectOverrides(
    allowedTags: Set<String>,
    allowedStatuses: Set<String>,
): String {
    val repeat = JSONObject(repeatJson)
    val instances = repeat.optJSONObject("instances") ?: return repeatJson
    for (date in instances.keys()) {
        val state = instances.optJSONObject(date) ?: continue
        if (state.has("projectId")) continue
        state.optJSONArray("tagIds")?.let {
            state.put("tagIds", JSONArray(TaskTagIds.decode(it.toString()).filter(allowedTags::contains)))
        }
        val status = state.optString("kanbanStatus", "")
        if (!state.isNull("kanbanStatus") && status !in allowedStatuses) {
            state.put("kanbanStatus", JSONObject.NULL)
        }
    }
    return repeat.toString()
}

internal fun planUndoTaskOrganization(batch: TaskEditBatch, currentTasks: List<Task>): TaskEditBatch {
    val currentById = currentTasks.associateBy { it.id }
    val restored = batch.edits.map { edit ->
        val current = currentById[edit.after.id] ?: error("所选任务已不存在，无法撤销本次操作")
        TaskRowEdit(current, edit.restore(current))
    }
    return TaskEditBatch(batch.count, restored)
}
