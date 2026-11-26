package com.qinghui.tasks.design

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.ControlSurface
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Blue
import com.qinghui.tasks.CompletedTasksMode
import com.qinghui.tasks.Green
import com.qinghui.tasks.Ink
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.calendarAgendaDateLabel
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.Surface as QinghuiSurface
import java.time.LocalDate

@Composable
internal fun QhCalendarSelectedDayTasks(
    date: LocalDate,
    tasks: List<Task>,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    completedMode: CompletedTasksMode,
    onAdd: () -> Unit,
    onClose: () -> Unit,
    onTaskToggle: (Task) -> Unit,
    onTaskEdit: (Task) -> Unit,
    onTaskQuickActions: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
) {
    val active = remember(tasks) { tasks.filterNot { it.completed } }
    val completed = remember(tasks) { tasks.filter { it.completed } }
    var completedExpanded by rememberSaveable(date, completedMode) {
        mutableStateOf(completedMode == CompletedTasksMode.Show)
    }
    LaunchedEffect(completedMode) {
        completedExpanded = completedMode == CompletedTasksMode.Show
    }
    val card = qhStyle(QhRole.Card)
    Surface(
        modifier = Modifier.fillMaxSize().testTag("month-day-panel"),
        color = card.accent?.soft ?: ControlSurface,
        shape = card.shape(QhRadius.lg),
    ) {
        Column(Modifier.fillMaxSize()) {
            Row(
                modifier = Modifier.fillMaxWidth()
                    .padding(start = 14.dp, end = 6.dp, top = 8.dp, bottom = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f)) {
                    Text(
                        calendarAgendaDateLabel(date.toString()),
                        color = Ink,
                        style = MaterialTheme.typography.titleSmall,
                    )
                    Text(
                        "${active.size} 项待完成",
                        color = MutedStrong,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
                QhIconButton(onClick = onAdd, modifier = Modifier.size(QhControl.minTouch)) {
                    QhIcon(
                        QhIcons.Filled.Add,
                        contentDescription = "在当天添加任务",
                        tint = Blue,
                        modifier = Modifier.size(20.dp),
                    )
                }
                QhIconButton(onClick = onClose, modifier = Modifier.size(QhControl.minTouch)) {
                    QhIcon(
                        QhIcons.Filled.Close,
                        contentDescription = "收起当天日程",
                        tint = MutedStrong,
                        modifier = Modifier.size(18.dp),
                    )
                }
            }
            QhHorizontalDivider()
            if (tasks.isEmpty()) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text("当天没有安排", color = MutedStrong, style = MaterialTheme.typography.bodyMedium)
                }
            } else {
                LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(start = 8.dp, end = 8.dp, top = 4.dp, bottom = 8.dp),
                ) {
                    items(active, key = { it.id }) { task ->
                        QhTaskRow(
                            task = task,
                            categories = categories,
                            projects = projects,
                            kanbanStatuses = kanbanStatuses,
                            referenceDate = Task.today(),
                            onToggle = { onTaskToggle(task) },
                            onEdit = { onTaskEdit(task) },
                            onSkipInstance = task.repeatInstanceDate?.let { { onSkipOccurrence(task) } },
                            onQuickActions = { onTaskQuickActions(task) },
                        )
                    }
                    if (completed.isNotEmpty() && completedMode != CompletedTasksMode.Hide) {
                        val collapsible = completedMode == CompletedTasksMode.Collapse
                        item {
                            SelectedDayCompletedHeader(
                                count = completed.size,
                                expanded = completedExpanded,
                                collapsible = collapsible,
                                onToggle = { completedExpanded = !completedExpanded },
                            )
                        }
                        if (completedExpanded || completedMode == CompletedTasksMode.Show) {
                            items(completed, key = { it.id }) { task ->
                                QhTaskRow(
                                    task = task,
                                    categories = categories,
                                    projects = projects,
                                    kanbanStatuses = kanbanStatuses,
                                    referenceDate = Task.today(),
                                    onToggle = { onTaskToggle(task) },
                                    onEdit = { onTaskEdit(task) },
                                    onSkipInstance = null,
                                    onQuickActions = { onTaskQuickActions(task) },
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SelectedDayCompletedHeader(
    count: Int,
    expanded: Boolean,
    collapsible: Boolean,
    onToggle: () -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable(enabled = collapsible, onClick = onToggle)
            .padding(start = 7.dp, top = 20.dp, bottom = 7.dp, end = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(7.dp).clip(CircleShape).background(Green))
        Spacer(Modifier.width(8.dp))
        Text("已完成", color = Ink, style = MaterialTheme.typography.titleSmall)
        Spacer(Modifier.width(6.dp))
        Text(count.toString(), color = MutedStrong, style = MaterialTheme.typography.labelMedium)
        Spacer(Modifier.weight(1f))
        if (collapsible) {
            Text(
                if (expanded) "收起" else "展开",
                color = MutedStrong,
                style = MaterialTheme.typography.labelMedium,
            )
            QhIcon(
                if (expanded) QhIcons.Filled.KeyboardArrowUp else QhIcons.Filled.KeyboardArrowDown,
                contentDescription = if (expanded) "收起已完成任务" else "展开已完成任务",
                tint = MutedStrong,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}
