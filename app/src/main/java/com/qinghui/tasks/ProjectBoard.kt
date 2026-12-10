// Kanban board for one project. Lanes are the fixed todo column, configured statuses, completed,
// then any status found on tasks but missing from configuration; unknown lanes stay visible but
// are not drop targets, so stale statuses never hide cards.
// Drops hit-test the last measured lane bounds. Moving an unexpanded repeating series asks for
// occurrence vs. whole series, and undo reuses the command edit so it cannot overwrite a newer
// change. Large fonts switch the horizontal lanes to a vertical stack.
// Harmony counterpart: components/TaskBoardView.ets.
package com.qinghui.tasks

import androidx.compose.ui.graphics.Color
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.appearance.qhBoardUsesSections
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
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
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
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
import com.qinghui.tasks.design.QhSegmented
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhControl
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTaskRow
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.qhReadableContentColor
import com.qinghui.tasks.interaction.QhControlPolicy
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import java.time.LocalDate

internal data class ProjectBoardColumn(val id: String, val name: String, val available: Boolean = true)

// Build visible lanes: fixed todo, configured statuses, completed, then unknown statuses found
// on tasks (shown but not droppable).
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
    Box(Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md, vertical = QhSpacing.xs)) {
        QhSegmented(
            labels = listOf("列表", "看板"),
            selectedIndex = if (board) 1 else 0,
            onSelect = { onChange(it == 1) },
        )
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
            // Only one move snackbar at a time: dismiss the previous one before offering undo.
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
    // Large fonts stack lanes vertically; the same cards and actions are reused.
    val sections = qhBoardUsesSections() || LocalDensity.current.fontScale >= QhControlPolicy.largeFontScale
    // Lane hit-testing uses the last measured root bounds; a drop picks the first containing lane.
    val targets = remember(project.id, columns, sections) { mutableMapOf<Pair<String, String?>, Rect>() }
    val columnStyle = qhStyle(QhRole.Column)
    val cardStyle = qhStyle(QhRole.Card)
    val heading = qhStyle(QhRole.Heading)
    val shape = columnStyle.shape(QhRadius.lg)
    val cardShape = cardStyle.shape(QhRadius.lg)
    val laneColor = columnStyle.accent?.soft ?: Line
    var choosing by remember(project.id) { mutableStateOf<Task?>(null) }
    var repeating by remember(project.id) { mutableStateOf<Pair<Task, ProjectBoardColumn>?>(null) }
    var occurrenceDate by remember(project.id) { mutableStateOf<Pair<Task, ProjectBoardColumn>?>(null) }

    // An unexpanded repeating series asks for scope before moving; other cards move directly.
    fun move(task: Task, column: ProjectBoardColumn) {
        if (!column.available || column.id == task.boardColumn() || state.busy) return
        if (task.repeatInstanceDate == null && task.supportsRepeatExpansion()) repeating = task to column
        else state.move(task, project.id, column)
    }

    val card: @Composable (Task) -> Unit = { task ->
        val background = cardStyle.accent?.soft ?: Surface
        Surface(
            modifier = Modifier.testTag("board-card-${task.id}")
                .alpha(if (drag.activeTaskId == task.id) 0.5f else 1f)
                .planningDrag(task, drag) { dragged, point ->
                    val occupied = targets.entries.firstOrNull { it.value.contains(point) }?.key?.first
                    columns.firstOrNull { it.id == occupied }?.let { move(dragged, it) }
                },
            shape = cardShape,
            color = background,
        ) {
            Column(Modifier.fillMaxWidth().padding(horizontal = QhSpacing.sm, vertical = QhSpacing.xs)) {
                QhTaskRow(
                    task = task, categories = categories, projects = listOf(project), kanbanStatuses = statuses,
                    referenceDate = Task.today(), onToggle = {
                        val target = if (task.completed) "" else completedBoardColumn
                        columns.firstOrNull { it.id == target }?.let { move(task, it) }
                    },
                    onEdit = { onTaskEdit(task) }, onSkipInstance = null, showDivider = false,
                    contentPadding = PaddingValues(0.dp), showCategory = false,
                )
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    QhTextButton(onClick = { choosing = task }, enabled = !state.busy) { Text("移到…") }
                }
            }
        }
    }
    val columnTitle: @Composable (ProjectBoardColumn, Color) -> Unit = { column, background ->
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                column.name,
                modifier = Modifier.weight(1f),
                color = heading.accent?.emphasis ?: Ink,
                style = MaterialTheme.typography.titleMedium,
                maxLines = 2,
            )
            Text(
                "${byColumn[column.id].orEmpty().size} 项",
                color = qhReadableContentColor(MutedStrong, background),
                style = MaterialTheme.typography.labelLarge,
            )
        }
    }

    Column(modifier.fillMaxWidth()) {
        if (pendingColumns?.key?.kind == OrganizerKind.BoardColumns &&
            (pendingColumns.failure.isNotBlank() || pendingColumns.conflict != null)
        ) {
            OrganizerEditStatus(pendingColumns, onResolveColumns, showName = false)
        }
        if (sections) {
            LazyColumn(
                modifier = Modifier.weight(1f).fillMaxWidth().testTag("project-board"),
                contentPadding = PaddingValues(QhSpacing.sm),
                verticalArrangement = Arrangement.spacedBy(columnStyle.gap),
            ) {
                columns.forEach { column ->
                    val cards = byColumn[column.id].orEmpty()
                    item("column:${column.id}") {
                        val target = column.id to null
                        DisposableEffect(target) { onDispose { targets.remove(target) } }
                        val highlighted by remember(column, drag, targets) {
                            derivedStateOf {
                                column.available && drag.point?.let { targets[target]?.contains(it) } == true
                            }
                        }
                        val laneBackground = if (highlighted) columnStyle.accent?.soft ?: BlueSoft else laneColor
                        Column(
                            Modifier.fillMaxWidth().onGloballyPositioned { targets[target] = it.boundsInRoot() }
                                .background(laneBackground, shape).padding(QhSpacing.xs)
                                .testTag("board-column-${column.id}"),
                        ) {
                            columnTitle(column, laneBackground)
                            if (cards.isEmpty()) {
                                Text(
                                    "暂无任务",
                                    color = qhReadableContentColor(MutedStrong, laneBackground),
                                    style = MaterialTheme.typography.bodySmall,
                                    modifier = Modifier.padding(QhSpacing.xs),
                                )
                            }
                            Column(
                                Modifier.fillMaxWidth().padding(top = QhSpacing.xs),
                                verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                            ) {
                                cards.forEach { task ->
                                    key(task.id) {
                                        val cardTarget = column.id to task.id
                                        DisposableEffect(cardTarget) { onDispose { targets.remove(cardTarget) } }
                                        Box(
                                            Modifier.fillMaxWidth()
                                                .onGloballyPositioned { targets[cardTarget] = it.boundsInRoot() },
                                        ) {
                                            card(task)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        } else {
            LazyRow(
                modifier = Modifier.weight(1f).fillMaxWidth().testTag("project-board"),
                contentPadding = PaddingValues(QhSpacing.sm),
                horizontalArrangement = Arrangement.spacedBy(columnStyle.gap),
            ) {
                items(columns, key = { it.id }) { column ->
                    val target = column.id to null
                    DisposableEffect(target, targets) { onDispose { targets.remove(target) } }
                    val highlighted by remember(column, drag, targets) {
                        derivedStateOf { column.available && drag.point?.let { targets[target]?.contains(it) } == true }
                    }
                    val laneBackground = if (highlighted) columnStyle.accent?.soft ?: BlueSoft else laneColor
                    Column(
                        Modifier.width(QhControl.boardColumnWidth).fillMaxHeight()
                            .onGloballyPositioned { targets[target] = it.boundsInRoot() }
                            .background(laneBackground, shape)
                            .padding(QhSpacing.xs)
                            .testTag("board-column-${column.id}"),
                    ) {
                        columnTitle(column, laneBackground)
                        if (byColumn[column.id].orEmpty().isEmpty()) {
                            Text(
                                "暂无任务",
                                color = qhReadableContentColor(MutedStrong, laneBackground),
                                style = MaterialTheme.typography.bodySmall,
                                modifier = Modifier.padding(QhSpacing.xs),
                            )
                        }
                        LazyColumn(
                            Modifier.weight(1f),
                            contentPadding = PaddingValues(top = QhSpacing.xs, bottom = QhSpacing.xl),
                            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                        ) {
                            items(byColumn[column.id].orEmpty(), key = { it.id }) { task ->
                                card(task)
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
