package com.qinghui.tasks

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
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
        QhMatrixSection("重要且紧急", "立即处理", HighRed, RedSoft),
        QhMatrixSection("重要不紧急", "安排时间", Blue, BlueSoft),
        QhMatrixSection("不重要但紧急", "尽快清理", Amber, AmberSoft),
        QhMatrixSection("不重要不紧急", "稍后再看", Green, GreenSoft),
    )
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
