// Completed-task archive split into "本周" and "更早" using the same week boundary as the weekly
// review (reviewWeekStart), so both surfaces agree on what counts as this week.
// Rows keep shared QhTaskRow behavior: un-completing removes the row, and repeating instances can
// still be skipped. Section order comes from the "archive" appearance scene.
// Harmony counterpart: pages/CompletedArchivePage.ets.
package com.qinghui.tasks

import com.qinghui.tasks.appearance.qhOrder
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import com.qinghui.tasks.design.QhIcons as Icons
import androidx.compose.material3.ExperimentalMaterial3Api
import com.qinghui.tasks.design.QhIcon as Icon
import com.qinghui.tasks.design.QhIconButton as IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import com.qinghui.tasks.design.QhTopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskKanbanStatus
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.QhTaskRow
import com.qinghui.tasks.interaction.QhInteractionRules

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun CompletedTasksArchiveScreen(
    tasks: List<Task>,
    categories: List<TaskCategory>,
    projects: List<TaskProject>,
    kanbanStatuses: List<TaskKanbanStatus>,
    onBack: () -> Unit,
    onToggle: (Task) -> Unit,
    onEdit: (Task) -> Unit,
    onTaskQuickActions: (Task) -> Unit,
    onSkipOccurrence: (Task) -> Unit,
) {
    val order = qhOrder("archive", listOf("current", "previous"))
    // The week boundary is shared with weekly review; partition once per task-list change.
    val (thisWeek, earlier) = androidx.compose.runtime.remember(tasks) {
        val first = reviewWeekStart(java.time.LocalDate.now())
            .atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        tasks.partition {
            QhInteractionRules.completedInCurrentWeek(it.completedAt ?: it.updatedAt, first)
        }
    }
    PageBackHandler(onBack = onBack)
    Scaffold(
        modifier = Modifier.fillMaxSize(),
        containerColor = Canvas,
        topBar = {
            QhTopAppBar(
                title = { Text("已完成", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
            )
        },
    ) { padding ->
        if (tasks.isEmpty()) {
            Box(
                Modifier.fillMaxSize().padding(padding),
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("还没有已完成任务", color = Ink, style = MaterialTheme.typography.titleMedium)
                    Text(
                        "完成任务后会自动收纳到这里",
                        modifier = Modifier.padding(top = 6.dp),
                        color = MutedStrong,
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }
        } else {
            // The archive is read-only except un-completing, which is undoable from the list.
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(padding).background(Surface),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(
                    start = 14.dp,
                    end = 14.dp,
                    top = 8.dp,
                    bottom = 32.dp,
                ),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                // Slot order is configurable; rows stay chronological inside each group.
                for (slot in order) {
                    val rows = if (slot == "current") thisWeek else earlier
                    if (rows.isNotEmpty()) item("$slot-title") {
                        SectionHeading(if (slot == "current") "本周" else "更早", rows.size, Green)
                    }
                    items(rows, key = { it.id }) { task ->
                        QhTaskRow(
                            task = task,
                            categories = categories,
                            projects = projects,
                            kanbanStatuses = kanbanStatuses,
                            referenceDate = Task.today(),
                            onToggle = { onToggle(task) },
                            onEdit = { onEdit(task) },
                            onSkipInstance = task.repeatInstanceDate?.let { { onSkipOccurrence(task) } },
                            onQuickActions = { onTaskQuickActions(task) },
                            modifier = Modifier.animateItem(),
                        )
                    }
                }
            }
        }
    }
}
