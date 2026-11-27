package com.qinghui.tasks.design

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.CompletedSectionHeader
import com.qinghui.tasks.CompletedTasksMode
import com.qinghui.tasks.Ink
import com.qinghui.tasks.Line
import com.qinghui.tasks.Muted
import com.qinghui.tasks.Surface as AppSurface
import com.qinghui.tasks.calendarAgendaDate
import com.qinghui.tasks.calendarAgendaDateLabel
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import java.time.LocalDate

@Composable
internal fun QhCalendarListView(
    tasks: List<Task>,
    rangeStart: LocalDate,
    selectedDate: String,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    completedMode: CompletedTasksMode,
    onTaskToggle: (Task) -> Unit,
    onTaskEdit: (Task) -> Unit,
    onTaskQuickActions: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
    modifier: Modifier = Modifier,
) {
    val active = remember(tasks) {
        tasks.filterNot { it.completed }.sortedWith(
            compareBy<Task> { calendarAgendaDate(it, rangeStart) ?: LocalDate.MAX }
                .thenBy { it.scheduleTime }
                .thenBy { if (it.parentId.isNullOrBlank()) 0 else 1 },
        )
    }
    val groups = remember(active, rangeStart) {
        active.groupBy { calendarAgendaDate(it, rangeStart)?.toString().orEmpty() }
            .filterKeys { it.isNotBlank() }
            .toSortedMap()
    }
    val completed = remember(tasks) { tasks.filter { it.completed } }
    var completedExpanded by rememberSaveable(completedMode) {
        mutableStateOf(completedMode == CompletedTasksMode.Show)
    }
    LazyColumn(
        modifier = modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(
            start = 8.dp,
            end = 8.dp,
            top = 4.dp,
            bottom = 96.dp,
        ),
        verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
    ) {
        for ((date, rows) in groups) {
            item("date-$date", contentType = "calendar-date-card") {
                Surface(
                    modifier = Modifier.fillMaxWidth(),
                    color = AppSurface,
                    contentColor = Ink,
                    shape = RoundedCornerShape(QhRadius.lg),
                    border = BorderStroke(0.6.dp, Line),
                    tonalElevation = 0.dp,
                ) {
                    Column {
                        Row(
                            modifier = Modifier.fillMaxWidth().heightIn(min = 40.dp)
                                .padding(horizontal = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                calendarAgendaDateLabel(date),
                                modifier = Modifier.weight(1f),
                                color = Ink,
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.SemiBold,
                            )
                            Text(
                                rows.size.toString(),
                                color = Muted,
                                style = MaterialTheme.typography.labelMedium,
                            )
                        }
                        QhRowDivider()
                        rows.forEachIndexed { index, task ->
                            QhTaskRow(
                                task = task,
                                categories = categories,
                                projects = projects,
                                kanbanStatuses = kanbanStatuses,
                                referenceDate = Task.today(),
                                showDivider = index < rows.lastIndex,
                                groupDate = date,
                                onToggle = { onTaskToggle(task) },
                                onEdit = { onTaskEdit(task) },
                                onSkipInstance = task.repeatInstanceDate?.let {
                                    { onSkipOccurrence(task) }
                                },
                                onQuickActions = { onTaskQuickActions(task) },
                            )
                        }
                    }
                }
            }
        }
        if (completed.isNotEmpty() && completedMode != CompletedTasksMode.Hide) {
            item("completed-header", contentType = "calendar-completed-section") {
                Surface(
                    modifier = Modifier.fillMaxWidth(),
                    color = AppSurface,
                    contentColor = Ink,
                    shape = RoundedCornerShape(QhRadius.lg),
                    border = BorderStroke(0.6.dp, Line),
                    tonalElevation = 0.dp,
                ) {
                    Column {
                        CompletedSectionHeader(
                            count = completed.size,
                            expanded = completedMode == CompletedTasksMode.Show || completedExpanded,
                            collapsible = completedMode == CompletedTasksMode.Collapse,
                            onToggle = { completedExpanded = !completedExpanded },
                        )
                        if (completedMode == CompletedTasksMode.Show || completedExpanded) {
                            completed.forEachIndexed { index, task ->
                                QhTaskRow(
                                    task = task,
                                    categories = categories,
                                    projects = projects,
                                    kanbanStatuses = kanbanStatuses,
                                    referenceDate = Task.today(),
                                    showDivider = index < completed.lastIndex,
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
