package com.qinghui.tasks

import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.Spacer
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhStyle
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.design.QhControl
import com.qinghui.tasks.design.QhIconButton
import com.qinghui.tasks.design.QhRadius
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.commands.selectionId
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.design.QhDatePickerDialog
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import com.qinghui.tasks.design.QhIcon
import com.qinghui.tasks.design.qhReadableColor
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhIconSize
import java.time.LocalDate
import java.time.ZoneId

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TodayPlanningSummary(date: String, pendingCount: Int, onPlan: (() -> Unit)?) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(start = QhSpacing.lg, end = QhSpacing.sm),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        FlowRow(
            modifier = Modifier.weight(1f).padding(vertical = QhSpacing.xs),
            horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.xxs),
        ) {
            Text(date, color = MutedStrong, style = MaterialTheme.typography.labelLarge)
            Text("$pendingCount 项待完成", color = Muted, style = MaterialTheme.typography.labelMedium)
        }
        if (onPlan != null) {
            QhTextButton(onClick = onPlan) {
                Text("安排今天", color = qhReadableColor(Blue, Surface, qhReadableColor(BluePressed, Surface, Ink)))
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun WeeklyReviewScreen(
    state: PlanningUiState,
    tasks: List<Task>,
    projects: List<TaskProject>,
    organizerRefresh: Int,
    commands: TaskCommandCoordinator,
    onChanged: suspend (List<Task>) -> Unit,
) {
    var monday by rememberSaveable { mutableStateOf(reviewWeekStart(state.today).toString()) }
    val start = LocalDate.parse(monday)
    val end = start.plusDays(6)
    var replan by remember { mutableStateOf<Task?>(null) }
    var saving by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    val groups by produceState<List<WeeklyReviewGroup>?>(null, start, tasks, organizerRefresh) {
        value = null
        val plan = state.repository.dayPlans(start, 7)
        value = withContext(Dispatchers.Default) { projectWeeklyReview(tasks, plan, start, ZoneId.systemDefault()) }
    }
    val projectById = remember(projects) { projects.associateBy { it.id } }
    val close = { state.showWeeklyReview = false }
    val order = qhOrder("review", listOf("follow", "done"))
    BackHandler(onBack = close)
    Column(Modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas).navigationBarsPadding()) {
        PlanningTopBar("每周回顾", close)
        Row(
            Modifier.fillMaxWidth().background(Surface).padding(horizontal = QhSpacing.xs),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            QhIconButton(onClick = { monday = start.minusWeeks(1).toString(); message = "" }) {
                QhIcon(QhIcons.Filled.ChevronLeft, "上一周", tint = MutedStrong)
            }
            Text(
                reviewWeekLabel(start, end, state.today), modifier = Modifier.weight(1f),
                color = Ink, style = MaterialTheme.typography.titleLarge, textAlign = TextAlign.Center,
            )
            QhIconButton(onClick = { monday = start.plusWeeks(1).toString(); message = "" }) {
                QhIcon(QhIcons.Filled.ChevronRight, "下一周", tint = MutedStrong)
            }
        }
        if (message.isNotBlank()) Text(message, modifier = Modifier.padding(QhSpacing.md), color = MutedStrong)
        LazyColumn(
            modifier = Modifier.weight(1f).testTag("weekly-review-list"),
            contentPadding = PaddingValues(QhSpacing.md),
        ) {
            val current = groups
            if (current == null) item { Text("正在读取这周的安排…", color = Muted) }
            else if (current.isEmpty()) item { Text("这周还没有可回顾的任务。", color = Muted) }
            current.orEmpty().sortedBy { projectById[it.projectId]?.sort ?: Int.MAX_VALUE }.forEach { group ->
                item("project:${group.projectId}") {
                    Text(
                        projectById[group.projectId]?.let(::projectDisplayName) ?: "未知清单",
                        modifier = Modifier.padding(top = QhSpacing.md, bottom = QhSpacing.xxs),
                        color = Ink, style = MaterialTheme.typography.titleLarge,
                    )
                }
                for (slot in order) {
                    if (slot == "done") {
                        if (group.completed.isNotEmpty()) {
                            item("complete-title:${group.projectId}") { ReviewHeading("本周已完成", group.completed.size) }
                            itemsIndexed(group.completed, key = { _, task -> "complete:${task.id}" }) { index, task ->
                                ReviewTask(task, "完成于 ${reviewDate(completionDateLabel(task), start.year)}", index, group.completed.size)
                            }
                        }
                    } else {
                        if (group.unfinished.isNotEmpty()) {
                            item("pending-title:${group.projectId}") { ReviewHeading(if (state.today > end) "周末未完成" else "待跟进", group.unfinished.size) }
                            itemsIndexed(group.unfinished, key = { _, task -> "pending:${task.id}" }) { index, task ->
                                val detail = if (task.completed) "随后完成于 ${reviewDate(completionDateLabel(task), start.year)}"
                                else task.deadlineDate.takeIf(String::isNotBlank)?.let { "截止 ${reviewDate(it, start.year)}" }.orEmpty()
                                ReviewTask(task, detail, index, group.unfinished.size, if (!task.completed && !saving) ({ replan = task }) else null)
                            }
                        }
                        if (group.nextDeadlines.isNotEmpty()) {
                            item("next-title:${group.projectId}") { ReviewHeading("下周到期", group.nextDeadlines.size) }
                            itemsIndexed(group.nextDeadlines, key = { _, task -> "next:${task.id}" }) { index, task ->
                                ReviewTask(task, "截止 ${reviewDate(task.deadlineDate, start.year)}", index, group.nextDeadlines.size)
                            }
                        }
                    }
                }
            }
        }
    }

    replan?.let { task ->
        QhDatePickerDialog(
            initialDate = state.today, title = "安排遗留任务",
            onSelect = { date ->
                replan = null
                saving = true
                scope.launch {
                    try {
                        val result = commands.changeSchedule(state.generation, task.selectionId(), date = date)
                        onChanged(result.reminderAccessTasks)
                        message = "已安排到 ${reviewDate(date.toString(), state.today.year)}"
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (error: Exception) {
                        message = error.message ?: "改期失败，请重试"
                    } finally {
                        saving = false
                    }
                }
            },
            onDismiss = { replan = null },
        )
    }
}

internal fun reviewWeekLabel(start: LocalDate, end: LocalDate, today: LocalDate): String {
    val first = reviewDate(start.toString(), today.year)
    val last = when {
        start.year != end.year -> "${end.year}年${end.monthValue}月${end.dayOfMonth}日"
        start.month != end.month -> "${end.monthValue}月${end.dayOfMonth}日"
        else -> "${end.dayOfMonth}日"
    }
    return "$first – $last"
}

private fun reviewDate(value: String, referenceYear: Int): String {
    val date = runCatching { LocalDate.parse(value) }.getOrNull() ?: return value
    val year = if (date.year == referenceYear) "" else "${date.year}年"
    return "$year${date.monthValue}月${date.dayOfMonth}日"
}

@Composable
private fun ReviewHeading(title: String, count: Int) {
    val style = qhStyle(QhRole.Heading)
    Row(
        Modifier.fillMaxWidth().padding(start = QhSpacing.xs, end = QhSpacing.xs,
            top = style.space(QhSpacing.sm), bottom = QhSpacing.xs),
        horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs), verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, color = style.accent?.emphasis ?: MutedStrong, style = MaterialTheme.typography.titleSmall)
        Text(count.toString(), color = Muted, style = MaterialTheme.typography.labelMedium)
    }
}

@Composable
private fun ReviewTask(task: Task, detail: String, index: Int, count: Int, onReplan: (() -> Unit)? = null) {
    val style = qhStyle(QhRole.Card)
    val radius = style.radius ?: QhRadius.md
    val top = if (index == 0) radius else 0.dp
    val bottom = if (index == count - 1) radius else 0.dp
    Surface(color = Surface, shape = RoundedCornerShape(topStart = top, topEnd = top, bottomStart = bottom, bottomEnd = bottom)) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = QhControl.taskRowMinHeight)
                .then(if (onReplan != null) Modifier.testTag("review-reschedule-${task.id}")
                    .clickable(role = Role.Button, onClickLabel = "重新安排", onClick = onReplan) else Modifier)
                .padding(horizontal = style.space(QhSpacing.md), vertical = style.space(QhSpacing.xs)),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            Column(Modifier.weight(1f)) {
                Text(task.title, color = Ink, style = MaterialTheme.typography.bodyLarge)
                if (detail.isNotBlank()) Text(detail, color = MutedStrong, style = MaterialTheme.typography.bodySmall)
            }
            if (onReplan != null) QhIcon(QhIcons.Filled.CalendarMonth, null, tint = Blue, size = QhIconSize.md)
        }
    }
}
