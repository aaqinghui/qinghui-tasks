package com.qinghui.tasks

import com.qinghui.tasks.appearance.QhLayout
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhLayout
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.heightIn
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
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
import com.qinghui.tasks.design.QhControl
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTopAppBar

@Composable
internal fun PlanningTopBar(
    title: String,
    onBack: () -> Unit,
    backIcon: ImageVector = Icons.AutoMirrored.Filled.ArrowBack,
    backDescription: String = "返回",
    actions: @Composable RowScope.() -> Unit = {},
) {
    QhTopAppBar(
        title = { Text(title, color = Ink, style = MaterialTheme.typography.titleLarge) },
        navigationIcon = {
            QhIconButton(onClick = onBack) {
                QhIcon(backIcon, contentDescription = backDescription)
            }
        },
        actions = actions,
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
    val candidatesByProject = remember(candidates) { candidates.groupBy { it.projectId } }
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
    PageBackHandler(predictive = !state.saving, onBack = close)
    Column(Modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas).navigationBarsPadding().imePadding()) {
        PlanningTopBar("安排今天", close)
        if (top) save()
        LazyColumn(
            Modifier.weight(1f),
            contentPadding = PaddingValues(QhSpacing.md),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
        ) {
            item {
                Text(todayDisplay(state.today.toString()), color = Ink, style = MaterialTheme.typography.titleLarge)
                saved?.let { pending -> OrganizerEditStatus(pending, { state.resolve(pending.key, it) }, showName = false) }
            }
            for (slot in order) {
                if (slot == "planned") {
                    if (selected.isNotEmpty()) {
                        item("planned-title") {
                            Text("已安排 · " + selected.size, modifier = Modifier.padding(top = QhSpacing.sm), color = Ink, style = MaterialTheme.typography.titleMedium)
                        }
                    }
                    itemsIndexed(selected, key = { _, item -> "picked:${item.taskId}:${item.occurrenceDate}" }) { index, item ->
                        val task = item.resolve(byId)
                        val name = task?.title ?: "任务不可用"
                        Surface(color = card.accent?.soft ?: Surface, shape = card.shape(QhRadius.md)) {
                            PlanSelectedRow(
                                index = index, count = selected.size, name = name,
                                originalDate = item.occurrenceDate,
                                up = { move(index, index - 1) }, down = { move(index, index + 1) },
                                remove = { selected = selected - item },
                            )
                        }
                    }
                } else {
                    item {
                        Text("挑选任务", modifier = Modifier.padding(top = QhSpacing.sm, bottom = QhSpacing.xs), color = Ink, style = MaterialTheme.typography.titleMedium)
                        QhOutlinedTextField(
                            value = query, onValueChange = { query = it.take(200) },
                            placeholder = { Text("搜索任务或清单") },
                            leadingIcon = { QhIcon(Icons.Filled.Search, null, tint = Muted) },
                            singleLine = true, modifier = Modifier.fillMaxWidth(),
                        )
                        if (selectionError.isNotBlank()) Text(selectionError, color = HighRed)
                        if (candidates.isEmpty()) Text("没有可加入的任务", color = Muted)
                    }
                    candidatesByProject.forEach { (projectId, group) ->
                        item("plan-project:$projectId") {
                            Text(validProjects[projectId]?.let(::projectDisplayName).orEmpty(),
                                modifier = Modifier.padding(top = QhSpacing.xs), color = MutedStrong,
                                style = MaterialTheme.typography.labelLarge)
                        }
                        items(group, key = { "candidate:${it.id}" }) { task ->
                            val repeats = task.supportsRepeatExpansion()
                            Surface(color = card.accent?.soft ?: Surface, shape = card.shape(QhRadius.md)) {
                                Row(
                                    Modifier.fillMaxWidth().testTag("day-plan-pick-${task.id}")
                                        .clickable(role = Role.Button, onClickLabel = if (repeats) "选择重复日期" else "加入今天") {
                                            if (repeats) occurrenceTask = task else add(DayPlanItem(task.id))
                                        }
                                        .heightIn(min = QhControl.minTouch).padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
                                ) {
                                    Text(task.title, Modifier.weight(1f), color = Ink, style = MaterialTheme.typography.bodyLarge)
                                    QhIcon(if (repeats) Icons.Filled.Repeat else Icons.Filled.Add, null, tint = Blue)
                                }
                            }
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


@Composable
private fun PlanSelectedRow(
    index: Int, count: Int, name: String, originalDate: String?,
    up: () -> Unit, down: () -> Unit, remove: () -> Unit,
) {
    Row(Modifier.fillMaxWidth().padding(start = QhSpacing.sm, end = QhSpacing.xxs),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
        Text((index + 1).toString(), color = MutedStrong, style = MaterialTheme.typography.labelLarge)
        Column(Modifier.weight(1f)) {
            Text(name, color = Ink, style = MaterialTheme.typography.bodyLarge)
            originalDate?.let { Text(it, color = MutedStrong, style = MaterialTheme.typography.labelMedium) }
        }
        QhIconButton(onClick = up, enabled = index > 0) {
            QhIcon(Icons.Filled.KeyboardArrowUp, "上移$name", tint = if (index > 0) Ink else Muted)
        }
        QhIconButton(onClick = down, enabled = index < count - 1) {
            QhIcon(Icons.Filled.KeyboardArrowDown, "下移$name", tint = if (index < count - 1) Ink else Muted)
        }
        QhIconButton(onClick = remove) { QhIcon(Icons.Filled.Close, "移出$name", tint = MutedStrong) }
    }
}
