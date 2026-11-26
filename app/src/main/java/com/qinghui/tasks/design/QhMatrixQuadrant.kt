package com.qinghui.tasks.design

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.Ink
import com.qinghui.tasks.MutedStrong
import com.qinghui.tasks.Surface as QinghuiSurface
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.taskScheduleLabel

internal data class QhMatrixSection(
    val title: String,
    val subtitle: String,
    val color: Color,
    val background: Color,
)

@Composable
internal fun QhMatrixQuadrant(
    section: QhMatrixSection,
    tasks: List<Task>,
    contentKey: String,
    onTaskClick: (Task) -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    var previousKey by rememberSaveable { mutableStateOf(contentKey) }
    val style = qhStyle(QhRole.Quadrant)
    val cardBorder = BorderStroke(QhBorder.hairline, qhControlOutline(QinghuiSurface, section.background))
    LaunchedEffect(contentKey) {
        if (previousKey != contentKey) {
            listState.scrollToItem(0)
            previousKey = contentKey
        }
    }
    Surface(
        modifier = modifier,
        color = section.background,
        shape = style.shape(QhRadius.xl),
        border = BorderStroke(QhBorder.hairline, section.color.copy(alpha = 0.18f)),
    ) {
        Column(Modifier.fillMaxSize()) {
            QhMatrixSectionHeading(section, tasks.size)
            if (tasks.isEmpty()) {
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                    Text(
                        "暂无任务",
                        color = qhReadableContentColor(MutedStrong, section.background),
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
            } else {
                LazyColumn(
                    state = listState,
                    modifier = Modifier.weight(1f).fillMaxWidth().testTag("matrix-quadrant-${section.title}"),
                    contentPadding = PaddingValues(
                        start = QhSpacing.xs,
                        end = QhSpacing.xs,
                        bottom = 84.dp,
                    ),
                    verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
                ) {
                    items(tasks, key = { it.id }, contentType = { "matrix-task" }) { task ->
                        QhMatrixTaskCard(task, section.color, cardBorder, onTaskClick)
                    }
                }
            }
        }
    }
}

@Composable
internal fun QhMatrixSectionHeading(section: QhMatrixSection, count: Int) {
    val style = qhStyle(QhRole.Quadrant)
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    Row(
        Modifier.fillMaxWidth().padding(horizontal = QhSpacing.sm, vertical = style.space(QhSpacing.sm)),
        verticalAlignment = Alignment.Top,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                section.title,
                color = style.accent?.emphasis ?: Ink,
                style = MaterialTheme.typography.titleSmall,
                maxLines = if (largeFont) 4 else 2,
                overflow = TextOverflow.Clip,
            )
            Text(
                section.subtitle,
                color = qhReadableContentColor(section.color, section.background),
                style = MaterialTheme.typography.labelSmall,
                maxLines = if (largeFont) 3 else 2,
                overflow = TextOverflow.Clip,
            )
        }
        Spacer(Modifier.width(QhSpacing.xxs))
        Surface(color = QinghuiSurface, shape = CircleShape) {
            Text(
                count.toString(),
                modifier = Modifier.padding(horizontal = 7.dp, vertical = 3.dp),
                color = qhReadableContentColor(section.color, QinghuiSurface),
                style = MaterialTheme.typography.labelMedium,
            )
        }
    }
}
@Composable
internal fun QhMatrixTaskCard(
    task: Task,
    color: Color,
    border: BorderStroke,
    onTaskClick: (Task) -> Unit,
) {
    val largeFont = LocalDensity.current.fontScale >= 1.5f
    val style = qhStyle(QhRole.Card)
    Surface(
        onClick = { onTaskClick(task) },
        modifier = Modifier.fillMaxWidth().testTag("matrix-task-${task.id}"),
        color = style.accent?.soft ?: QinghuiSurface,
        contentColor = Ink,
        shape = style.shape(QhRadius.md),
        border = border,
        shadowElevation = QhElevation.card,
    ) {
        Row(Modifier.heightIn(min = 64.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.padding(start = QhSpacing.xs).width(3.dp).height(30.dp)
                    .clip(RoundedCornerShape(2.dp)).background(color),
            )
            Column(
                modifier = Modifier.weight(1f).padding(
                    start = QhSpacing.xs,
                    end = 10.dp,
                    top = 10.dp,
                    bottom = 10.dp,
                ),
                horizontalAlignment = Alignment.Start,
                verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
            ) {
                Text(
                    task.title,
                    modifier = Modifier.fillMaxWidth(),
                    color = Ink,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.SemiBold,
                    textAlign = TextAlign.Start,
                    maxLines = if (largeFont) 6 else 2,
                    overflow = TextOverflow.Clip,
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
                        color = qhReadableContentColor(MutedStrong, QinghuiSurface),
                        style = MaterialTheme.typography.labelSmall,
                        textAlign = TextAlign.Start,
                        maxLines = if (largeFont) 4 else 2,
                        overflow = TextOverflow.Clip,
                    )
                }
            }
        }
    }
}
