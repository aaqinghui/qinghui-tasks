package com.qinghui.tasks

import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import com.qinghui.tasks.design.QhIcons as Icons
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
import androidx.compose.ui.platform.testTag
import com.qinghui.tasks.data.DayPlanItem
import com.qinghui.tasks.data.OrganizerRow
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.dayPlanItems
import com.qinghui.tasks.data.isExternalCalendarTask
import com.qinghui.tasks.data.maxOrganizerItems
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhOutlinedTextField
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

@Composable
internal fun PlanningTopBar(title: String, onBack: () -> Unit) {
    QhTopAppBar(
        title = { Text(title, color = Ink, style = MaterialTheme.typography.titleLarge) },
        navigationIcon = {
            QhIconButton(onClick = onBack) {
                QhIcon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
            }
        },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun OrganizerEditStatus(
    row: OrganizerRow,
    onResolve: (Boolean) -> Unit,
    showName: Boolean = true,
    onSync: (() -> Unit)? = null,
) {
    if (!row.dirty) return
    Column(Modifier.fillMaxWidth().padding(vertical = QhSpacing.xs)) {
        val serverLabel = row.conflict?.let { org.json.JSONObject(it.data).optString("name") }.orEmpty()
        val prefix = if (showName) "${row.label} · " else ""
        val status = when {
            row.conflict != null -> "有同步冲突" + if (serverLabel.isBlank()) "" else "（服务器为「$serverLabel」）"
            row.failure.isNotBlank() -> row.failure
            else -> "等待同步"
        }
        Text(prefix + status, color = if (row.conflict != null || row.failure.isNotBlank()) HighRed else Muted)
        FlowRow {
            when {
                row.conflict != null -> {
                    QhTextButton(onClick = { onResolve(false) }) { Text("保留本机") }
                    QhTextButton(onClick = { onResolve(true) }) { Text("使用服务器") }
                }
                row.failure.isNotBlank() -> QhTextButton(onClick = { onResolve(false) }) { Text("重试") }
                onSync != null -> QhTextButton(onClick = onSync) { Text("立即同步") }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun DayPlanScreen(state: PlanningUiState, tasks: List<Task>, projects: List<TaskProject>) {
    val saved = state.overview?.dayPlan
    val savedItems = remember(saved?.snapshot?.data) { saved?.data?.dayPlanItems().orEmpty() }
    var selected by remember(savedItems) { mutableStateOf(savedItems) }
    var query by rememberSaveable { mutableStateOf("") }
    var occurrenceTask by remember { mutableStateOf<Task?>(null) }
    var selectionError by remember { mutableStateOf("") }
    val byId = remember(tasks) { tasks.associateBy { it.id } }
    val validProjects = remember(projects) { projects.filterNot { it.archived }.associateBy { it.id } }
    val candidates = remember(tasks, validProjects, query, selected) {
        val selectedOrdinaryIds = selected.filter { it.occurrenceDate == null }.mapTo(hashSetOf()) { it.taskId }
        tasks.filter {
            it.projectId in validProjects && !it.deleted && !it.completed && !it.isAbandoned &&
                !isExternalCalendarTask(it) && it.id !in selectedOrdinaryIds &&
                (it.title.contains(query, ignoreCase = true) ||
                    validProjects[it.projectId]?.name?.contains(query, ignoreCase = true) == true)
        }
    }
    val close = { if (!state.saving) { state.showTodayPlan = false; state.clearError() } }
    fun add(item: DayPlanItem) {
        selectionError = when {
            item in selected -> "这项任务已经在今天的安排里"
            selected.size >= maxOrganizerItems -> "每天最多安排 500 项"
            else -> {
                selected = selected + item
                ""
            }
        }
    }
    fun move(index: Int, destination: Int) {
        selected = selected.toMutableList().apply { add(destination, removeAt(index)) }
    }
    val order = qhOrder("plan", listOf("planned", "candidates"))
    val top = qhLayout(QhLayout.Actions) == "top"
    val card = qhStyle(QhRole.Card)
    val save: @Composable () -> Unit = {
        QhButton(
            onClick = { state.save(onSaved = { state.showTodayPlan = false }) { saveDayPlan(state.generation, state.today, selected) } },
            modifier = Modifier.fillMaxWidth().padding(QhSpacing.md).testTag("day-plan-save"),
            enabled = state.overview != null && !state.saving,
        ) { Text("保存安排") }
    }
    BackHandler(onBack = close)
    Column(Modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas).navigationBarsPadding().imePadding()) {
        PlanningTopBar("安排今天", close)
        if (top) save()
        LazyColumn(
            Modifier.weight(1f),
            contentPadding = PaddingValues(QhSpacing.md),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            item {
                Text(state.today.toString(), color = Muted, style = MaterialTheme.typography.bodyMedium)
                saved?.let { pending -> OrganizerEditStatus(pending, { state.resolve(pending.key, it) }, showName = false) }
            }
            for (slot in order) {
                if (slot == "planned") {
                    item("planned-title") {
                        Text("已安排", color = Ink, style = MaterialTheme.typography.titleMedium)
                        if (selected.isEmpty()) Text("请选择要加入今天的任务。", color = Muted)
                    }
                    itemsIndexed(selected, key = { _, item -> "picked:${item.taskId}:${item.occurrenceDate}" }) { index, item ->
                        val task = item.resolve(byId)
                        Surface(color = card.accent?.soft ?: Surface, shape = card.shape(com.qinghui.tasks.design.QhRadius.lg)) {
                            Column(Modifier.fillMaxWidth().padding(QhSpacing.sm)) {
                                Text(task?.title ?: "任务不可用", color = Ink, style = MaterialTheme.typography.bodyLarge)
                                item.occurrenceDate?.let { Text("原实例 $it", color = Muted) }
                                FlowRow(horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs)) {
                                    QhTextButton(onClick = { move(index, index - 1) }, enabled = index > 0) { Text("上移") }
                                    QhTextButton(onClick = { move(index, index + 1) }, enabled = index < selected.lastIndex) { Text("下移") }
                                    QhTextButton(onClick = { selected = selected - item }) { Text("移出") }
                                }
                            }
                        }
                    }
                } else {
                    item {
                        Text("挑选任务", color = Ink, style = MaterialTheme.typography.titleMedium)
                        QhOutlinedTextField(
                            value = query, onValueChange = { query = it.take(200) },
                            label = { Text("搜索任务或清单") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                        )
                        if (selectionError.isNotBlank()) Text(selectionError, color = HighRed)
                        if (candidates.isEmpty()) Text("没有可加入的任务", color = Muted)
                    }
                    items(candidates, key = { "candidate:${it.id}" }) { task ->
                        QhTextButton(
                            modifier = Modifier.fillMaxWidth().testTag("day-plan-pick-${task.id}"),
                            onClick = {
                                if (task.supportsRepeatExpansion()) occurrenceTask = task
                                else add(DayPlanItem(task.id))
                            },
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(task.title)
                                Text(validProjects[task.projectId]?.name.orEmpty(), color = Muted, style = MaterialTheme.typography.bodySmall)
                            }
                            Text(if (task.supportsRepeatExpansion()) "选实例" else "加入")
                        }
                    }
                }
            }
        }
        if (state.error.isNotBlank()) Text(state.error, color = HighRed, modifier = Modifier.padding(horizontal = QhSpacing.md))
        if (!top) save()
    }

    occurrenceTask?.let { task ->
        QhDatePickerDialog(
            initialDate = state.today,
            title = "选择重复实例的原日期",
            onSelect = { original ->
                val occurrence = task.repeatOccurrence(original)
                if (occurrence == null || occurrence.completed || occurrence.isAbandoned || occurrence.projectId !in validProjects) {
                    selectionError = "这一天没有可安排的重复实例"
                } else {
                    add(DayPlanItem(task.id, original.toString()))
                }
                occurrenceTask = null
            },
            onDismiss = { occurrenceTask = null },
        )
    }
}
