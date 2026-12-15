// Four-quadrant matrix. Urgency is scheduleDate <= referenceDate + 3 days, importance is high or
// medium priority, and completed tasks keep their quadrant; design/parity/behavior-vectors.json
// locks these boundaries for both platforms.
// Renders as a 2x2 grid or one scrolling section list when the appearance layout or a large font
// asks for it; contentKey changes reset the section scroll.
// Harmony counterpart: components/MatrixView.ets (logic in data/CalendarMatrixLogic.ets).
package com.qinghui.tasks

import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhMatrixUsesSections
import com.qinghui.tasks.appearance.qhStyle
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Surface as QhSurface
import androidx.compose.material3.Text
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import com.qinghui.tasks.design.QhMatrixSectionHeading
import com.qinghui.tasks.design.QhMatrixTaskCard
import com.qinghui.tasks.design.QhRadius
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.repeatOccurrences
import com.qinghui.tasks.data.supportsRepeatExpansion
import com.qinghui.tasks.interaction.QhControlPolicy
import com.qinghui.tasks.design.QhMatrixQuadrant
import com.qinghui.tasks.design.QhMatrixSection
import com.qinghui.tasks.design.QhSpacing
import java.time.LocalDate

internal enum class MatrixQuadrant {
    ImportantUrgent,
    ImportantNotUrgent,
    NotImportantUrgent,
    NotImportantNotUrgent,
}

// Completed tasks keep their quadrant; urgency includes the boundary day (reference + 3).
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

/** A series contributes one current actionable occurrence, not its stale template date. */
internal fun matrixDisplayTask(task: Task, today: LocalDate): Task? {
    if (task.deleted || task.completed || task.isAbandoned) return null
    if (!task.supportsRepeatExpansion()) return task
    val horizon = QhControlPolicy.filterOverdueLookbackDays.toLong()
    val schedule = compareBy<Task> { it.scheduleDate }.thenBy { it.scheduleTime }.thenBy { it.id }
    val previous = task.repeatOccurrences(today.minusDays(QhControlPolicy.filterOverdueRecentDays.toLong()), today)
        .maxWithOrNull(schedule)
        ?: task.repeatOccurrences(today.minusDays(horizon), today).maxWithOrNull(schedule)
    // Once the latest due occurrence is completed, don't resurrect an older missed one in the matrix.
    if (previous != null && !previous.completed && !previous.isAbandoned) return previous
    val nextDay = today.plusDays(1)
    val until = today.plusDays(horizon)
    fun next(limit: Int) = task.repeatOccurrences(nextDay, until, maxInstances = limit)
        .filter { !it.completed && !it.isAbandoned }.minWithOrNull(schedule)
    return next(QhControlPolicy.filterOverdueRecentMaxInstances) ?: next(QhControlPolicy.filterOverdueMaxInstances)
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
    // Quadrant colors keep fixed business meanings; appearance may reorder but not re-map them.
    val sections = listOf(
        QhMatrixSection("重要且紧急", HighRed, RedSoft),
        QhMatrixSection("重要不紧急", Blue, BlueSoft),
        QhMatrixSection("不重要但紧急", Amber, AmberSoft),
        QhMatrixSection("不重要不紧急", Green, GreenSoft),
    )
    if (qhMatrixUsesSections()) {
        val listState = rememberLazyListState()
        var previous by rememberSaveable { mutableStateOf(contentKey) }
        // A new content key means a different page/task set; reset the section scroll.
        LaunchedEffect(contentKey) {
            if (previous != contentKey) {
                listState.scrollToItem(0)
                previous = contentKey
            }
        }
        val radius = qhStyle(QhRole.Quadrant).corner(QhRadius.md)
        val topShape = RoundedCornerShape(topStart = radius, topEnd = radius)
        val bottomShape = RoundedCornerShape(bottomStart = radius, bottomEnd = radius)
        LazyColumn(
            state = listState,
            modifier = modifier.fillMaxSize().testTag("matrix-board-sections"),
            contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = QhSpacing.sm, bottom = 84.dp),
        ) {
            sections.forEachIndexed { index, section ->
                val rows = groups[index]
                item("section-$index") {
                    QhSurface(shape = topShape, color = section.background) {
                        QhMatrixSectionHeading(section, rows.size)
                    }
                }
                if (rows.isEmpty()) item("empty-$index") {
                    QhSurface(shape = bottomShape, color = section.background) {
                        Spacer(Modifier.fillMaxWidth().height(QhSpacing.xs))
                    }
                }
                itemsIndexed(rows, key = { _, task -> "task-$index-${task.id}" }, contentType = { _, _ -> "matrix-task" }) { position, task ->
                    QhSurface(
                        shape = if (position == rows.lastIndex) bottomShape else RectangleShape,
                        color = section.background,
                    ) {
                        Box(Modifier.fillMaxWidth().padding(horizontal = QhSpacing.xs, vertical = QhSpacing.xxs)) {
                            QhMatrixTaskCard(task, section.color, onTaskClick)
                        }
                    }
                }
                item("space-$index") { androidx.compose.foundation.layout.Spacer(Modifier.padding(bottom = QhSpacing.sm)) }
            }
        }
        return
    }
    Column(
        modifier.fillMaxSize().padding(horizontal = 14.dp, vertical = QhSpacing.sm).testTag("matrix-board"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        repeat(2) { row ->
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                repeat(2) { column ->
                    val index = row * 2 + column
                    QhMatrixQuadrant(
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
