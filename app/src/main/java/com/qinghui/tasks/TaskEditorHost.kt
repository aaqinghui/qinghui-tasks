package com.qinghui.tasks

import android.widget.Toast
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.currentStateAsState
import androidx.lifecycle.viewModelScope
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.commands.TaskCommandOutcome
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskWorkspace
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

internal data class EditorRequest(
    val task: Task? = null,
    val preset: QuickAddDraft? = null,
    val date: String = "",
    val time: String = "",
)

/** The write and its unconsumed result belong to the workspace, never to the old Activity. */
internal class TaskSaveSession(private val scope: CoroutineScope) {
    var saving by mutableStateOf(false)
        private set
    private var pending by mutableStateOf<Result<TaskCommandOutcome>?>(null)
    val ready get() = pending != null

    fun submit(write: suspend () -> TaskCommandOutcome) {
        if (saving) return
        saving = true
        scope.launch {
            pending = try {
                Result.success(write())
            } catch (cancelled: CancellationException) {
                saving = false
                throw cancelled
            } catch (error: Exception) {
                Result.failure(error)
            }
        }
    }

    fun take(): Result<TaskCommandOutcome>? {
        val result = pending ?: return null
        pending = null
        saving = false
        return result
    }
}

@Composable
internal fun TaskSaveResult(session: TaskSaveSession, failurePrefix: String, onSaved: (TaskCommandOutcome) -> Unit) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val phase by lifecycle.currentStateAsState()
    // A stopped page may already have saved its open-dialog flag. Leave the result
    // pending until the resumed host can close that dialog and handle follow-up work.
    LaunchedEffect(session, session.ready, phase) {
        if (lifecycle.currentState != Lifecycle.State.RESUMED) return@LaunchedEffect
        session.take()?.fold(onSaved) { error ->
            Toast.makeText(context, "$failurePrefix：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
        }
    }
}

internal class TaskEditorState(scope: CoroutineScope) {
    val save = TaskSaveSession(scope)
    val quickSave = TaskSaveSession(scope)
    var request by mutableStateOf<EditorRequest?>(null)
        private set
    val saving get() = save.saving
    var session by mutableStateOf(0)
        private set

    fun open(task: Task?) = open(EditorRequest(task = task))
    fun openAt(date: String, time: String) = open(EditorRequest(date = date, time = time))
    fun openDraft(draft: QuickAddDraft) = open(EditorRequest(preset = draft))
    fun close() { request = null }

    private fun open(value: EditorRequest) {
        if (saving) return
        request = value
        session++
    }
}

/** Keep the request and its original task revision alive across Activity recreation. */
internal class TaskEditorSessionModel : ViewModel() {
    private var generation = Long.MIN_VALUE
    private lateinit var editor: TaskEditorState

    fun forWorkspace(workspace: Long): TaskEditorState {
        if (!::editor.isInitialized || workspace != generation) {
            editor = TaskEditorState(viewModelScope)
            generation = workspace
        }
        return editor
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
    onSave: (TaskCommandOutcome) -> Unit,
    onDelete: (Task) -> Unit,
) {
    val request = state.request ?: return
    val preset = request.preset
    val existing = request.task
    val stagedTags = preset?.stagedTags.orEmpty()
    val stagedTagIds = stagedTags.mapTo(hashSetOf()) { it.id }
    val editorProjects = if (preset != null && stagedTags.isNotEmpty()) projects.map { project ->
        if (project.id == preset.projectId) project.copy(tags = project.tags + stagedTags) else project
    } else projects
    TaskSaveResult(state.save, "保存失败") {
        state.close()
        onSave(it)
    }
    key(state.session) {
        QhTaskEditor(
            initialTask = existing,
            saving = state.saving,
            initialTitle = preset?.title ?: existing?.title.orEmpty(),
            initialNote = preset?.note ?: existing?.note.orEmpty(),
            categories = categories,
            kanbanStatuses = kanbanStatuses,
            projects = editorProjects,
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
            onProjectTagsChanged = { id, tags -> onProjectTagsChanged(id, tags.filterNot { it.id in stagedTagIds }) },
            onSave = { value ->
                if (state.saving) return@QhTaskEditor
                state.save.submit {
                    val edited = value.editTask(existing, preset?.dueDate ?: request.date)
                    TaskWorkspace.edit(workspaceGeneration) {
                        commands.saveFromEditor(
                            existing, edited, stagedTags.takeIf { preset?.projectId == edited.projectId }.orEmpty(),
                        )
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
