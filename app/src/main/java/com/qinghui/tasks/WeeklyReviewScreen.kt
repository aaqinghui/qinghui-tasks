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
import androidx.compose.foundation.lazy.items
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
import com.qinghui.tasks.design.QhIcons
import com.qinghui.tasks.design.QhIconSize
import java.time.LocalDate
import java.time.ZoneId

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TodayPlanningActions(state: PlanningUiState) {
    FlowRow(
        modifier = Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md, vertical = QhSpacing.xxs),
        horizontalArrangement = Arrangement.spacedBy(QhSpacing.xs),
    ) {
        QhTextButton(onClick = { state.showTodayPlan = true }) {
            QhIcon(QhIcons.Filled.Today, null, size = QhIconSize.sm)
            Spacer(Modifier.width(QhSpacing.xs))
            Text("安排今天")
        }
        QhTextButton(onClick = { state.showWeeklyReview = true }) {
            QhIcon(QhIcons.Filled.CalendarMonth, null, size = QhIconSize.sm)
            Spacer(Modifier.width(QhSpacing.xs))
            Text("每周回顾")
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
        Surface(color = Surface) {
            Column(Modifier.fillMaxWidth().padding(horizontal = QhSpacing.md)) {
                Text("$start 至 $end", color = Ink, style = MaterialTheme.typography.titleMedium)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm)) {
                    QhTextButton(onClick = { monday = start.minusWeeks(1).toString(); message = "" }) { Text("上一周") }
                    QhTextButton(onClick = { monday = start.plusWeeks(1).toString(); message = "" }) { Text("下一周") }
                }
            }
        }
        if (message.isNotBlank()) Text(message, modifier = Modifier.padding(QhSpacing.md), color = MutedStrong)
        LazyColumn(
            modifier = Modifier.weight(1f).testTag("weekly-review-list"),
            contentPadding = PaddingValues(QhSpacing.md),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.xs),
        ) {
            val current = groups
            if (current == null) item { Text("正在读取这周的安排…", color = Muted) }
            else if (current.isEmpty()) item { Text("这周还没有可回顾的任务。", color = Muted) }
            current.orEmpty().sortedBy { projectById[it.projectId]?.sort ?: Int.MAX_VALUE }.forEach { group ->
                item("project:${group.projectId}") {
                    Text(
                        projectById[group.projectId]?.let(::projectDisplayName) ?: "未知清单",
                        modifier = Modifier.padding(top = QhSpacing.sm),
                        color = Ink, style = MaterialTheme.typography.titleLarge,
                    )
                }
                for (slot in order) {
                    if (slot == "done") {
                        if (group.completed.isNotEmpty()) {
                            item("complete-title:${group.projectId}") { ReviewHeading("本周已完成", group.completed.size) }
                            items(group.completed, key = { "complete:${it.id}" }) { task ->
                                ReviewTask(task, "完成于 ${completionDateLabel(task)}")
                            }
                        }
                    } else {
                        if (group.unfinished.isNotEmpty()) {
                            item("pending-title:${group.projectId}") { ReviewHeading("周末未完成", group.unfinished.size) }
                            items(group.unfinished, key = { "pending:${it.id}" }) { task ->
                                val detail = if (task.completed) "随后完成于 ${completionDateLabel(task)}"
                                else task.deadlineDate.takeIf(String::isNotBlank)?.let { "截止 $it" }.orEmpty()
                                ReviewTask(task, detail, if (!task.completed && !saving) ({ replan = task }) else null)
                            }
                        }
                        if (group.nextDeadlines.isNotEmpty()) {
                            item("next-title:${group.projectId}") { ReviewHeading("下周到期", group.nextDeadlines.size) }
                            items(group.nextDeadlines, key = { "next:${it.id}" }) { task ->
                                ReviewTask(task, "截止 ${task.deadlineDate}")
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
                        message = "已安排到 $date"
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

@Composable
private fun ReviewHeading(title: String, count: Int) {
    val style = qhStyle(QhRole.Heading)
    Text("$title · $count 项", modifier = Modifier.padding(top = style.space(QhSpacing.sm)), color = style.accent?.emphasis ?: MutedStrong, style = MaterialTheme.typography.labelLarge)
}

@Composable
private fun ReviewTask(task: Task, detail: String, onReplan: (() -> Unit)? = null) {
    Surface(color = Surface, shape = MaterialTheme.shapes.medium) {
        Column(Modifier.fillMaxWidth().padding(QhSpacing.sm)) {
            Text(task.title, color = Ink, style = MaterialTheme.typography.bodyLarge)
            if (detail.isNotBlank()) Text(detail, color = Muted, style = MaterialTheme.typography.bodySmall)
            if (onReplan != null) QhTextButton(onClick = onReplan) { Text("重新安排") }
        }
    }
}
