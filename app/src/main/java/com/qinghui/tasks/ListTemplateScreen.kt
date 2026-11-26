package com.qinghui.tasks

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.templateBaseDate
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.notifications.NotificationScheduler
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.util.UUID

internal class TemplateNavigation {
    var browsing by mutableStateOf(false)
    var sourceProject by mutableStateOf<TaskProject?>(null)
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ListPlanningActions(
    project: TaskProject?,
    onTemplates: () -> Unit,
    onSaveTemplate: (TaskProject) -> Unit,
    extra: @Composable () -> Unit = {},
) {
    FlowRow(Modifier.fillMaxWidth().padding(horizontal = QhSpacing.sm)) {
        extra()
        QhTextButton(onClick = onTemplates) { Text("清单模板") }
        if (project != null && project.id != "inbox") {
            QhTextButton(onClick = { onSaveTemplate(project) }) { Text("保存为模板") }
        }
    }
}

@Composable
internal fun ListTemplateHost(
    route: TemplateNavigation,
    state: PlanningUiState,
    tasks: List<Task>,
    onOpenProject: (String) -> Unit,
    onReminderAccess: (List<Task>) -> Unit,
    onSync: () -> Unit,
) {
    val context = LocalContext.current
    if (route.browsing) {
        var applyingId by rememberSaveable { mutableStateOf<String?>(null) }
        val close = { if (!state.saving) { route.browsing = false; state.clearError() } }
        BackHandler(onBack = close)
        Column(Modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas).navigationBarsPadding()) {
            PlanningTopBar("清单模板", close)
            LazyColumn(
                modifier = Modifier.weight(1f),
                contentPadding = PaddingValues(QhSpacing.md),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                val rows = state.overview?.templates.orEmpty()
                if (rows.isEmpty()) item {
                    Text("在普通清单中点「保存为模板」，即可在这里套用。", color = Muted)
                }
                items(rows, key = { it.key.id }) { row ->
                    Surface(color = Surface, shape = MaterialTheme.shapes.medium) {
                        Column(Modifier.fillMaxWidth().padding(QhSpacing.sm)) {
                            Text(row.label, color = Ink, style = MaterialTheme.typography.titleMedium)
                            Text("${row.data.optJSONArray("items")?.length() ?: 0} 项任务", color = Muted)
                            OrganizerEditStatus(row, { state.resolve(row.key, it) }, showName = false, onSync = onSync)
                            QhTextButton(onClick = { applyingId = row.key.id }) { Text("套用模板") }
                        }
                    }
                }
            }
        }
        val applying = state.overview?.templates?.firstOrNull { it.key.id == applyingId }
        if (applying != null) {
            val projectId = rememberSaveable(applyingId) { UUID.randomUUID().toString() }
            TemplateNameAndDateDialog(
                "套用模板", "新清单名称", applying.label, state.today, state.saving, state.error,
                onDismiss = { applyingId = null; state.clearError() },
            ) { name, date ->
                state.save(onSaved = {
                    applyingId = null
                    route.browsing = false
                    onOpenProject(projectId)
                }) {
                    val created = applyTemplate(state.generation, applying.key.id, projectId, name, date)
                    val reminders = created.filter { it.hasReminderTimeConfiguration }
                    withContext(Dispatchers.IO) {
                        reminders.forEach { task -> runCatching { NotificationScheduler.schedule(context, task) } }
                    }
                    onReminderAccess(reminders)
                }
            }
        }
    }
    route.sourceProject?.let { project ->
        val initialDate = remember(tasks, project.id) {
            templateBaseDate(tasks.filter { it.projectId == project.id }, state.today)
        }
        val id = rememberSaveable(project.id) { UUID.randomUUID().toString() }
        TemplateNameAndDateDialog(
            "保存为模板", "模板名称", project.name, initialDate, state.saving, state.error,
            onDismiss = { route.sourceProject = null; state.clearError() },
        ) { name, date ->
            state.save(onSaved = { route.sourceProject = null; route.browsing = true }) {
                saveTemplate(state.generation, project.id, id, name, date)
            }
        }
    }
}

@Composable
private fun TemplateNameAndDateDialog(
    title: String,
    label: String,
    initialName: String,
    initialDate: LocalDate,
    saving: Boolean,
    error: String,
    onDismiss: () -> Unit,
    onSave: (String, LocalDate) -> Unit,
) {
    var name by rememberSaveable { mutableStateOf(initialName) }
    var date by rememberSaveable { mutableStateOf(initialDate.toString()) }
    var showDate by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
                QhOutlinedTextField(
                    value = name, onValueChange = { name = it.take(120) },
                    label = { Text(label) }, singleLine = true,
                    modifier = Modifier.fillMaxWidth().testTag("template-name"),
                )
                QhTextButton(onClick = { showDate = true }, modifier = Modifier.fillMaxWidth()) { Text("基准日 $date") }
                if (error.isNotBlank()) Text(error, color = HighRed)
            }
        },
        confirmButton = {
            QhTextButton(onClick = { onSave(name.trim(), LocalDate.parse(date)) }, enabled = name.isNotBlank() && !saving) {
                Text(if (saving) "保存中…" else "确认")
            }
        },
        dismissButton = { QhTextButton(onClick = onDismiss, enabled = !saving) { Text("取消") } },
    )
    if (showDate) QhDatePickerDialog(
        initialDate = LocalDate.parse(date), title = "选择基准日",
        onSelect = { date = it.toString(); showDate = false }, onDismiss = { showDate = false },
    )
}
