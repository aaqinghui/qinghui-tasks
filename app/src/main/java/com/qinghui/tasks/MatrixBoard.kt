package com.qinghui.tasks

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskPriority
import java.time.LocalDate

internal enum class MatrixQuadrant {
    ImportantUrgent,
    ImportantNotUrgent,
    NotImportantUrgent,
    NotImportantNotUrgent,
}

internal fun matrixQuadrant(task: Task, referenceDate: LocalDate): MatrixQuadrant {
    val important = task.priority == TaskPriority.HIGH || task.priority == TaskPriority.MEDIUM
    val due = runCatching { LocalDate.parse(task.scheduleDate) }.getOrNull()
    val urgent = due != null && !due.isAfter(referenceDate.plusDays(3))
    return when {
        important && urgent -> MatrixQuadrant.ImportantUrgent
        important -> MatrixQuadrant.ImportantNotUrgent
        urgent -> MatrixQuadrant.NotImportantUrgent
        else -> MatrixQuadrant.NotImportantNotUrgent
    }
}

@Composable
internal fun MatrixBoard(
    tasks: List<Task>,
    contentKey: String,
    onTaskClick: (Task) -> Unit,
    modifier: Modifier = Modifier,
) {
    val today = LocalDate.now()
    val groups = remember(tasks, today) {
        val buckets = List(4) { mutableListOf<Task>() }
        tasks.forEach { task ->
            buckets[matrixQuadrant(task, today).ordinal] += task
        }
        buckets
    }
    val sections = listOf(
        MatrixSection("重要且紧急", "立即处理", HighRed, RedSoft),
        MatrixSection("重要不紧急", "安排时间", Blue, BlueSoft),
        MatrixSection("不重要但紧急", "尽快清理", Amber, AmberSoft),
        MatrixSection("不重要不紧急", "稍后再看", Green, GreenSoft),
    )
    Column(
        modifier.fillMaxSize().padding(horizontal = 14.dp, vertical = 12.dp).testTag("matrix-board"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        repeat(2) { row ->
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                repeat(2) { column ->
                    val index = row * 2 + column
                    MatrixQuadrant(
                        section = sections[index],
                        tasks = groups[index],
                        contentKey = contentKey,
                        onTaskClick = onTaskClick,
                        modifier = Modifier.weight(1f).fillMaxHeight(),
                    )
                }
            }
        }
    }
}

@Composable
private fun MatrixQuadrant(
    section: MatrixSection,
    tasks: List<Task>,
    contentKey: String,
    onTaskClick: (Task) -> Unit,
    modifier: Modifier,
) {
    val listState = rememberLazyListState()
    var previousKey by rememberSaveable { mutableStateOf(contentKey) }
    LaunchedEffect(contentKey) {
        if (previousKey != contentKey) {
            listState.scrollToItem(0)
            previousKey = contentKey
        }
    }
    Surface(
        modifier = modifier,
        color = section.background,
        shape = RoundedCornerShape(20.dp),
        border = BorderStroke(1.dp, section.color.copy(alpha = 0.18f)),
    ) {
        Column(Modifier.fillMaxSize()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 12.dp),
                verticalAlignment = Alignment.Top,
            ) {
                Column(Modifier.weight(1f)) {
                    Text(
                        section.title,
                        color = Ink,
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 2,
                    )
                    Text(section.subtitle, color = section.color, style = MaterialTheme.typography.labelSmall)
                }
                Spacer(Modifier.width(4.dp))
                Surface(color = Surface, shape = CircleShape) {
                    Text(
                        tasks.size.toString(),
                        modifier = Modifier.padding(horizontal = 7.dp, vertical = 3.dp),
                        color = section.color,
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
            }
            if (tasks.isEmpty()) {
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                    Text("暂无任务", color = MutedStrong, style = MaterialTheme.typography.labelMedium)
                }
            } else {
                LazyColumn(
                    state = listState,
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                    contentPadding = PaddingValues(start = 8.dp, end = 8.dp, bottom = 84.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    items(tasks, key = { it.id }, contentType = { "matrix-task" }) { task ->
                        MatrixTaskCard(task, section.color, onTaskClick)
                    }
                }
            }
        }
    }
}

@Composable
internal fun MatrixTaskCard(task: Task, color: Color, onTaskClick: (Task) -> Unit) {
    // The whole card opens details. Matrix deliberately has no completion action.
    Surface(
        onClick = { onTaskClick(task) },
        modifier = Modifier.fillMaxWidth().testTag("matrix-task-${task.id}"),
        color = Surface,
        contentColor = Ink,
        shape = RoundedCornerShape(12.dp),
        border = BorderStroke(1.dp, color.copy(alpha = 0.26f)),
        shadowElevation = 1.dp,
    ) {
        Row(Modifier.heightIn(min = 64.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.padding(start = 8.dp).width(3.dp).height(30.dp)
                    .clip(RoundedCornerShape(2.dp)).background(color),
            )
            Column(
                modifier = Modifier.weight(1f).padding(start = 8.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
                horizontalAlignment = Alignment.Start,
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(
                    task.title,
                    modifier = Modifier.fillMaxWidth(),
                    color = Ink,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.SemiBold,
                    textAlign = TextAlign.Start,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                val metadata = remember(task) {
                    buildList {
                        if (task.scheduleDate.isNotBlank()) add(taskScheduleLabel(task, Task.today()))
                        if (task.priority != TaskPriority.NONE) add("${task.priority.label}优先级")
                    }.joinToString(" · ")
                }
                if (metadata.isNotBlank()) {
                    Text(
                        metadata,
                        modifier = Modifier.fillMaxWidth(),
                        color = MutedStrong,
                        style = MaterialTheme.typography.labelSmall,
                        textAlign = TextAlign.Start,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

private data class MatrixSection(val title: String, val subtitle: String, val color: Color, val background: Color)
