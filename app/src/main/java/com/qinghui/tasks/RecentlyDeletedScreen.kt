package com.qinghui.tasks

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

@Composable
internal fun RecentlyDeletedScreen(
    state: PlanningUiState,
    repository: TaskRepository,
    projects: List<TaskProject>,
    organizerRefresh: Int,
    commands: TaskCommandCoordinator,
    onChanged: suspend (List<Task>) -> Unit,
) {
    var refresh by remember { mutableStateOf(0) }
    val deleted by produceState<List<Task>?>(null, refresh, organizerRefresh) { value = repository.recentlyDeleted() }
    val validProjects = remember(projects) { projects.filterNot { it.archived } }
    val projectById = remember(projects) { projects.associateBy { it.id } }
    val scope = rememberCoroutineScope()
    var choosing by remember { mutableStateOf<Task?>(null) }
    var inFlight by remember { mutableStateOf<String?>(null) }
    var message by remember { mutableStateOf("") }
    val leave = drawerPageBack(DrawerPage.Trash) { state.showRecentlyDeleted = false }
    val close = {
        if (inFlight == null) {
            if (choosing != null) choosing = null else leave()
        }
    }
    val rows = deleted
    val order = qhOrder("trash", listOf("items", "dest"))
    val listState = rememberLazyListState()
    val card = qhStyle(QhRole.Card)
    LaunchedEffect(choosing?.id) {
        if (choosing != null) listState.animateScrollToItem(if (order.first() == "dest") 0 else rows.orEmpty().size)
    }

    fun restore(task: Task, target: TaskProject) {
        if (inFlight != null) return
        inFlight = task.id
        choosing = null
        message = ""
        scope.launch {
            try {
                val result = commands.restoreTask(state.generation, task.id, target.id)
                refresh++
                onChanged(result.reminderAccessTasks)
                message = "已恢复「${task.title}」"
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                message = error.message ?: "恢复失败，请重试"
            } finally {
                inFlight = null
            }
        }
    }

    BackHandler(onBack = close)
    Column(Modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas).navigationBarsPadding()) {
        PlanningTopBar("最近删除", close)
        if (message.isNotBlank()) Text(message, color = MutedStrong, modifier = Modifier.padding(QhSpacing.md))
        LazyColumn(
            modifier = Modifier.weight(1f).testTag("recently-deleted-list"),
            contentPadding = PaddingValues(QhSpacing.md),
            verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
        ) {
            for (slot in order) {
                if (slot == "items") {
                    if (rows == null) item { Text("正在读取删除记录…", color = Muted) }
                    else if (rows.isEmpty()) item { Text("没有最近删除的任务。", color = Muted) }
                    items(rows.orEmpty(), key = { it.id }) { task ->
                        Surface(color = card.accent?.soft ?: Surface, shape = card.shape(QhRadius.lg)) {
                            Column(Modifier.fillMaxWidth().padding(QhSpacing.sm)) {
                                Text(task.title, color = Ink, style = MaterialTheme.typography.titleMedium)
                                val original = projectById[task.projectId]
                                val label = original?.let(::projectDisplayName) ?: "原清单已移除"
                                val date = task.deletedAt?.let(::formatDeletionDate)
                                Text(listOfNotNull(label, date).joinToString(" · "), color = Muted, style = MaterialTheme.typography.bodySmall)
                                if (task.note.isNotBlank()) Text(task.note, color = Muted, maxLines = 3)
                                if (task.checklistItems.isNotEmpty()) Text("${task.checklistItems.size} 项检查项", color = Muted)
                                QhTextButton(
                                    onClick = {
                                        if (original == null || original.archived) choosing = task else restore(task, original)
                                    },
                                    enabled = inFlight == null && task.title.isNotBlank(),
                                    modifier = Modifier.testTag("restore-task-${task.id}"),
                                ) { Text(if (inFlight == task.id) "恢复中…" else "恢复") }
                            }
                        }
                    }
                } else {
                    choosing?.let { task ->
                        item("dest:${task.id}") {
                            Surface(color = card.accent?.soft ?: Surface, shape = card.shape(QhRadius.lg)) {
                                Column(Modifier.fillMaxWidth().padding(card.space(QhSpacing.sm))) {
                                    Text("选择恢复到的清单", color = Ink, style = MaterialTheme.typography.titleMedium)
                                    Text(task.title, color = MutedStrong)
                                    validProjects.forEach { project ->
                                        QhTextButton(onClick = { restore(task, project) }, modifier = Modifier.fillMaxWidth()) {
                                            Text(projectDisplayName(project))
                                        }
                                    }
                                    QhTextButton(onClick = { choosing = null }) { Text("取消") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun formatDeletionDate(timestamp: Long): String =
    Instant.ofEpochMilli(timestamp).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))
