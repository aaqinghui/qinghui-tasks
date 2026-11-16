package com.qinghui.tasks

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import com.qinghui.tasks.design.QhIcon as Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhHorizontalDivider as HorizontalDivider
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.*
import com.qinghui.tasks.design.QhTaskRow
import java.time.LocalDate

@Composable
internal fun MonthDayTaskPanel(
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
    Surface(
        modifier = Modifier.fillMaxSize().testTag("month-day-panel"),
        color = themeTintedSurface(0.58f),
        shape = RoundedCornerShape(16.dp),
        border = BorderStroke(0.8.dp, Line),
    ) {
        Column(Modifier.fillMaxSize()) {
            Row(
                modifier = Modifier.fillMaxWidth().padding(start = 14.dp, end = 6.dp, top = 8.dp, bottom = 6.dp),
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
                        color = Muted,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
                IconButton(onClick = onAdd, modifier = Modifier.size(36.dp)) {
                    Icon(Icons.Filled.Add, contentDescription = "在当天添加任务", tint = Blue, modifier = Modifier.size(20.dp))
                }
                IconButton(onClick = onClose, modifier = Modifier.size(36.dp)) {
                    Icon(Icons.Filled.Close, contentDescription = "收起当天日程", tint = Muted, modifier = Modifier.size(18.dp))
                }
            }
            HorizontalDivider(color = Line)
            if (tasks.isEmpty()) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text("当天没有安排", color = Muted, style = MaterialTheme.typography.bodyMedium)
                }
            } else {
                LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(
                        start = 8.dp,
                        end = 8.dp,
                        top = 4.dp,
                        bottom = 8.dp,
                    ),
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
                        val collapsed = completedMode == CompletedTasksMode.Collapse
                        item {
                            CompletedSectionHeader(
                                count = completed.size,
                                expanded = completedExpanded,
                                collapsible = collapsed,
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
