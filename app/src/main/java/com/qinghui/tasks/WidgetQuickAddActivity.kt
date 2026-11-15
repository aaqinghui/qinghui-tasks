package com.qinghui.tasks

import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.notifications.NotificationScheduler
import com.qinghui.tasks.sync.SyncWorkScheduler
import com.qinghui.tasks.sync.TaskCategoryStore
import com.qinghui.tasks.sync.TaskProjectStore
import kotlinx.coroutines.launch
import org.json.JSONArray

class WidgetQuickAddActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val preferences = AppPreferences(applicationContext)
        setContent {
            val settings by preferences.settings.collectAsStateWithLifecycle(initialValue = AppSettings())
            QinghuiTheme(
                themeMode = settings.themeMode,
                palette = settings.themePalette,
                textSize = settings.textSize,
                dynamicColor = settings.dynamicColor,
            ) {
                WidgetQuickAddContent(onFinish = ::finish)
            }
        }
    }
}

@androidx.compose.runtime.Composable
private fun WidgetQuickAddContent(onFinish: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val scope = rememberCoroutineScope()
    val repository = remember { TaskRepository(context) }
    val projectStore = remember { TaskProjectStore(context) }
    val categoryStore = remember { TaskCategoryStore(context) }
    var title by rememberSaveable { mutableStateOf("") }
    var saving by remember { mutableStateOf(false) }
    var projects by remember { mutableStateOf(projectStore.all().filterNot { it.archived }) }
    val categories = remember { categoryStore.active() }

    fun save(draft: QuickAddDraft) {
        if (saving || draft.title.isBlank()) return
        saving = true
        val task = Task(
            title = draft.title.trim(),
            note = draft.note.trim(),
            dueDate = draft.dueDate,
            reminderTimesJson = draft.reminderTime.takeIf { it.isNotBlank() }
                ?.let { JSONArray().put(it).toString() }
                .orEmpty(),
            categoryId = draft.categoryId,
            tagIdsJson = draft.tagIdsJson,
            priority = draft.priority,
            projectId = draft.projectId,
        )
        scope.launch {
            try {
                repository.save(task)
                if (task.hasReminderTimeConfiguration) NotificationScheduler.schedule(context, task)
                SyncWorkScheduler.requestImmediateSync(context)
                onFinish()
            } catch (error: Exception) {
                saving = false
                Toast.makeText(context, "添加失败：${error.message ?: "请稍后重试"}", Toast.LENGTH_LONG).show()
            }
        }
    }

    QuickAddDialog(
        title = title,
        saving = saving,
        defaultDate = Task.today(),
        projects = projects,
        categories = categories,
        defaultProjectId = "inbox",
        defaultCategoryId = "life",
        defaultTagIdsJson = "",
        onTitleChange = { title = it },
        onDismiss = { if (!saving) onFinish() },
        onProjectTagsChanged = { changedProjectId, tags ->
            projects = projects.map { project ->
                if (project.id == changedProjectId) project.copy(tags = tags) else project
            }
            projectStore.save(projects)
        },
        onQuickAdd = ::save,
        onMore = ::save,
    )
}
