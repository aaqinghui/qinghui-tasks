package com.qinghui.tasks

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import com.qinghui.tasks.design.QhAlertDialog as AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.commands.boardColumn
import com.qinghui.tasks.commands.completedBoardColumn
import com.qinghui.tasks.commands.selectionId
import com.qinghui.tasks.data.OrganizerKind
import com.qinghui.tasks.data.OrganizerRow
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.repeatOccurrence
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.data.tasksInManualOrder
import com.qinghui.tasks.design.QhChip
import com.qinghui.tasks.design.QhChipVariant
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhBorder
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTaskRow
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.qhControlOutline
import com.qinghui.tasks.design.qhReadableContentColor
import com.qinghui.tasks.design.qhStructuralLine
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import java.time.LocalDate

internal data class ProjectBoardColumn(val id: String, val name: String, val available: Boolean = true)

internal fun projectBoardColumns(
    projectId: String,
    statuses: List<TaskKanbanStatus>,
    tasks: List<Task>,
): List<ProjectBoardColumn> {
    val configured = statusesForProject(statuses, projectId)
    val completed = TaskKanbanStatus.defaultStatuses.first { it.id == completedBoardColumn }
    val known = (configured + completed).distinctBy { it.id }.sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })
    val ids = known.mapTo(hashSetOf("")) { it.id }
    val unknown = tasks.map { it.boardColumn() }.filterNot(ids::contains).distinct()
    return listOf(ProjectBoardColumn("", "待办")) +
        known.map { ProjectBoardColumn(it.id, it.name) } +
        unknown.map { ProjectBoardColumn(it, kanbanStatusLabel(it, statuses, projectId), available = false) }
}

@Composable
internal fun ProjectModeControl(board: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.selectableGroup(), horizontalArrangement = Arrangement.spacedBy(QhSpacing.xxs)) {
        QhChip("列表", !board, { onChange(false) }, variant = QhChipVariant.SingleChoice, adjacent = Canvas)
        QhChip("看板", board, { onChange(true) }, variant = QhChipVariant.SingleChoice, adjacent = Canvas)
    }
}

internal class BoardMoveState(
    private val commands: TaskCommandCoordinator,
    private val scope: CoroutineScope,
    private val generation: Long,
    private val snackbar: SnackbarHostState,
    private val onChanged: State<suspend (List<Task>) -> Unit>,
) {
    var busy by mutableStateOf(false)
        private set

    fun message(text: String) {
        scope.launch { snackbar.showSnackbar(text) }
    }

    fun move(task: Task, projectId: String, column: ProjectBoardColumn) {
        if (busy) return
        busy = true
        scope.launch {
            val key = task.selectionId()
            val edit = try {
                val result = commands.moveBoardCard(generation, key, projectId, column.id)
                onChanged.value(result.reminderAccessTasks)
                result.batch.edits.singleOrNull()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                snackbar.showSnackbar(failure.message ?: "卡片移动失败")
                null
            } finally {
                busy = false
            }
            if (edit == null) return@launch
            snackbar.currentSnackbarData?.dismiss()
            if (snackbar.showSnackbar(
                    "已移到「${column.name}」", actionLabel = "撤销", duration = SnackbarDuration.Long,
                ) == SnackbarResult.ActionPerformed
            ) {
                try {
                    val result = commands.moveBoardCard(generation, key, projectId, column.id, undo = edit)
                    onChanged.value(result.reminderAccessTasks)
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (failure: Exception) {
                    snackbar.showSnackbar(failure.message ?: "撤销失败")
                }
            }
        }
    }
}

@Composable
internal fun rememberBoardMove(
    commands: TaskCommandCoordinator,
    generation: Long,
    snackbar: SnackbarHostState,
    onChanged: suspend (List<Task>) -> Unit,
): BoardMoveState {
    val updated = rememberUpdatedState(onChanged)
    val scope = rememberCoroutineScope()
    return remember(commands, generation, snackbar) { BoardMoveState(commands, scope, generation, snackbar, updated) }
}

@Composable
internal fun ProjectBoard(
    project: TaskProject,
    tasks: List<Task>,
    statuses: List<TaskKanbanStatus>,
    categories: List<TaskCategory>,
    state: BoardMoveState,
    onTaskEdit: (Task) -> Unit,
    modifier: Modifier = Modifier,
    pendingColumns: OrganizerRow? = null,
    onResolveColumns: (Boolean) -> Unit = {},
) {
    val columns = remember(project.id, tasks, statuses) { projectBoardColumns(project.id, statuses, tasks) }
    val byColumn = remember(tasks) { tasksInManualOrder(tasks).groupBy { it.boardColumn() } }
    val drag = remember(project.id) { PlanningDrag() }
    val targets = remember(project.id, columns) { mutableMapOf<String, Rect>() }
    var choosing by remember(project.id) { mutableStateOf<Task?>(null) }
    var repeating by remember(project.id) { mutableStateOf<Pair<Task, ProjectBoardColumn>?>(null) }
    var occurrenceDate by remember(project.id) { mutableStateOf<Pair<Task, ProjectBoardColumn>?>(null) }

    fun move(task: Task, column: ProjectBoardColumn) {
        if (!column.available || column.id == task.boardColumn() || state.busy) return
        if (task.repeatInstanceDate == null && task.supportsRepeatExpansion()) repeating = task to column
        else state.move(task, project.id, column)
    }

    Column(modifier.fillMaxWidth()) {
        if (pendingColumns?.key?.kind == OrganizerKind.BoardColumns &&
            (pendingColumns.failure.isNotBlank() || pendingColumns.conflict != null)
        ) {
            OrganizerEditStatus(pendingColumns, onResolveColumns, showName = false)
        }
        LazyRow(
            modifier = Modifier.weight(1f).fillMaxWidth().testTag("project-board"),
            contentPadding = PaddingValues(QhSpacing.sm),
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            items(columns, key = { it.id }) { column ->
                DisposableEffect(column.id, targets) { onDispose { targets.remove(column.id) } }
                val cards = byColumn[column.id].orEmpty()
                val highlighted by remember(column, drag, targets) {
                    derivedStateOf { column.available && drag.point?.let { targets[column.id]?.contains(it) } == true }
                }
                val laneBackground = if (highlighted) BlueSoft else Surface
                val laneShape = MaterialTheme.shapes.medium
                val cardBorder = BorderStroke(QhBorder.hairline, qhControlOutline(Surface, laneBackground))
                Column(
                    Modifier.width(224.dp).fillMaxHeight()
                        .onGloballyPositioned { targets[column.id] = it.boundsInRoot() }
                        .background(laneBackground, laneShape)
                        .border(QhBorder.hairline, qhStructuralLine(), laneShape)
                        .padding(QhSpacing.sm)
                        .testTag("board-column-${column.id}"),
                ) {
                    Text(column.name, color = Ink, style = MaterialTheme.typography.titleMedium)
                    Text(
                        "${cards.size} 项",
                        color = qhReadableContentColor(MutedStrong, laneBackground),
                        style = MaterialTheme.typography.bodySmall,
                    )
                    LazyColumn(
                        Modifier.weight(1f),
                        horizontalAlignment = androidx.compose.ui.Alignment.Start,
                        contentPadding = PaddingValues(top = QhSpacing.sm, bottom = QhSpacing.xl),
                        verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
                    ) {
                        items(cards, key = { it.id }) { card ->
                            Surface(
                                modifier = Modifier.testTag("board-card-${card.id}").planningDrag(card, drag) { task, point ->
                                    columns.firstOrNull { targets[it.id]?.contains(point) == true }?.let { move(task, it) }
                                },
                                shape = laneShape,
                                color = Surface,
                                border = cardBorder,
                            ) {
                                Column {
                                    QhTaskRow(
                                        task = card, categories = categories, projects = listOf(project), kanbanStatuses = statuses,
                                        referenceDate = Task.today(), onToggle = {
                                            val target = if (card.completed) "" else completedBoardColumn
                                            columns.firstOrNull { it.id == target }?.let { move(card, it) }
                                        },
                                        onEdit = { onTaskEdit(card) }, onSkipInstance = null, showDivider = false,
                                    )
                                    QhTextButton(onClick = { choosing = card }, enabled = !state.busy) { Text("移到…") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    choosing?.let { card ->
        AlertDialog(
            onDismissRequest = { choosing = null },
            title = { Text("移动「${card.title}」") },
            text = {
                Column(Modifier.heightIn(max = 330.dp).verticalScroll(rememberScrollState())) {
                    columns.filter { it.available && it.id != card.boardColumn() }.forEach { column ->
                        QhTextButton(
                            onClick = { choosing = null; move(card, column) },
                            modifier = Modifier.fillMaxWidth().testTag("move-to-column-${column.id}"),
                        ) {
                            Text(column.name)
                        }
                    }
                }
            },
            confirmButton = { QhTextButton(onClick = { choosing = null }) { Text("取消") } },
        )
    }
    repeating?.let { (series, column) ->
        AlertDialog(
            onDismissRequest = { repeating = null },
            title = { Text("移动重复任务") },
            text = {
                Column {
                    QhTextButton(onClick = { repeating = null; occurrenceDate = series to column }) { Text("选择本次实例") }
                    QhTextButton(onClick = { repeating = null; state.move(series, project.id, column) }) { Text("整个系列") }
                }
            },
            confirmButton = { QhTextButton(onClick = { repeating = null }) { Text("取消") } },
        )
    }
    occurrenceDate?.let { (series, column) ->
        QhDatePickerDialog(
            initialDate = LocalDate.now(), title = "选择重复实例的原日期",
            onSelect = {
                occurrenceDate = null
                val occurrence = series.repeatOccurrence(it)
                if (occurrence == null || occurrence.projectId != project.id) state.message("这一天没有可移动的重复实例")
                else state.move(occurrence, project.id, column)
            },
            onDismiss = { occurrenceDate = null },
        )
    }
}
