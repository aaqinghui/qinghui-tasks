package com.qinghui.tasks

import android.widget.Toast
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.commands.TaskCommandOutcome
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskWorkspace
import com.qinghui.tasks.data.repeatOccurrence
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

internal data class EditorRequest(
    val task: Task? = null,
    val preset: QuickAddDraft? = null,
    val date: String = "",
    val time: String = "",
)

internal class TaskEditorState {
    var request by mutableStateOf<EditorRequest?>(null)
        private set
    var saving by mutableStateOf(false)
    var session by mutableStateOf(0)
        private set

    fun open(task: Task?) = open(EditorRequest(task = task))
    fun openAt(date: String, time: String) = open(EditorRequest(date = date, time = time))
    fun openDraft(draft: QuickAddDraft) = open(EditorRequest(preset = draft))
    fun close() { request = null }

    private fun open(value: EditorRequest) {
        request = value
        saving = false
        session++
    }
}

@Composable
internal fun TaskEditorHost(
    state: TaskEditorState,
    workspaceGeneration: Long,
    fallbackDate: String,
    fallbackProjectId: String,
    fallbackCategoryId: String,
    fallbackTags: String,
    tasks: List<Task>,
    projects: List<TaskProject>,
    categories: List<TaskCategory>,
    kanbanStatuses: List<TaskKanbanStatus>,
    commands: TaskCommandCoordinator,
    onProjectTagsChanged: (String, List<ProjectTag>) -> Unit,
    onSave: suspend (TaskCommandOutcome) -> Unit,
    onDelete: (Task) -> Unit,
) {
    val request = state.request ?: return
    val preset = request.preset
    val existing = request.task
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    key(state.session) {
        QhTaskEditor(
            initialTask = existing,
            saving = state.saving,
            initialTitle = preset?.title ?: existing?.title.orEmpty(),
            initialNote = preset?.note ?: existing?.note.orEmpty(),
            categories = categories,
            kanbanStatuses = kanbanStatuses,
            projects = projects,
            taskOptions = tasks,
            defaultProjectId = preset?.projectId?.ifBlank { fallbackProjectId } ?: fallbackProjectId,
            defaultCategoryId = preset?.categoryId?.ifBlank { fallbackCategoryId } ?: fallbackCategoryId,
            defaultTagIdsJson = preset?.tagIdsJson?.ifBlank { "[]" } ?: fallbackTags,
            defaultPriority = preset?.priority ?: TaskPriority.NONE,
            defaultDueDate = (preset?.dueDate ?: request.date).ifBlank { fallbackDate },
            defaultDueTime = preset?.dueTime ?: request.time,
            defaultEndDate = preset?.endDate.orEmpty(),
            defaultEndTime = preset?.endTime.orEmpty(),
            defaultRepeatJson = preset?.repeatJson.orEmpty(),
            defaultChecklistItemsJson = preset?.checklistItemsJson.orEmpty(),
            defaultReminderTimesJson = preset?.reminderTime?.takeIf(String::isNotBlank)?.let { JSONArray().put(it).toString() }.orEmpty(),
            hasUnsavedDraft = preset != null,
            onDismiss = { if (!state.saving) state.close() },
            onProjectTagsChanged = onProjectTagsChanged,
            onSave = { value ->
                if (state.saving) return@QhTaskEditor
                state.saving = true
                scope.launch {
                    try {
                        val edited = value.editTask(existing, preset?.dueDate ?: request.date)
                        val operation = TaskWorkspace.edit(workspaceGeneration) {
                            val task = if (existing?.repeatSeriesId != null && existing.repeatInstanceDate != null) {
                                val series = tasks.firstOrNull { it.id == existing.repeatSeriesId }
                                    ?: error("找不到重复任务系列，请重新打开任务")
                                val date = existing.repeatInstanceDate
                                val latest = series.repeatOccurrence(LocalDate.parse(date))
                                    ?: error("重复实例已不可用")
                                val deadline = if (value.deadlineDate == existing.deadlineDate) latest.deadlineDate else value.deadlineDate
                                val updated = series.withRepeatInstanceEdits(date, edited.copy(deadlineDate = deadline))
                                if (value.completed != existing.completed) updated.withRepeatInstanceCompletion(date, value.completed) else updated
                            } else edited
                            commands.updateTask(task)
                        }
                        onSave(operation)
                        state.close()
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Exception) {
                        Toast.makeText(context, "保存失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
                    } finally {
                        state.saving = false
                    }
                }
            },
            onDelete = { if (!state.saving) onDelete(it) },
        )
    }
}

private fun QhTaskEditorResult.editTask(existing: Task?, defaultDate: String): Task {
    val hasReminder = time.isNotBlank() || endTime.isNotBlank() || reminderTimeLabels(reminderTimesJson).isNotEmpty()
    val hasRepeat = runCatching { JSONObject(repeatJson).optBoolean("enabled", false) }.getOrDefault(false)
    val taskDate = date.ifBlank { if (hasReminder || hasRepeat) defaultDate.ifBlank { Task.today() } else "" }
    val now = System.currentTimeMillis()
    val task = existing ?: Task(title = title.trim())
    val scheduleChanged = existing == null || time != existing.dueTime || endTime != existing.endTime
    return task.copy(
        title = title.trim(), note = note.trim(), checklistItemsJson = checklistItemsJson, tagIdsJson = tagIdsJson,
        dueDate = taskDate, deadlineDate = deadlineDate, dueTime = time, endDate = endDate, endTime = endTime,
        allDay = if (scheduleChanged) time.isBlank() && endTime.isBlank() else existing?.allDay ?: false,
        url = url.trim(), reminderTimesJson = reminderTimesJson, repeatJson = repeatJson, priority = priority,
        kanbanStatus = kanbanStatus, categoryId = categoryId, projectId = projectId,
        sortOrder = if (projectId == existing?.projectId) task.sortOrder else 0,
        parentId = parentId.takeIf(String::isNotBlank),
        completed = completed, completedAt = if (completed) task.completedAt ?: now.takeUnless { task.completed } else null,
        updatedAt = now, dirty = true,
    )
}
