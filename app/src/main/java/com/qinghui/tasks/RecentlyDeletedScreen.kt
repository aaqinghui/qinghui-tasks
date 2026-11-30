package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.SnackbarHostState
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhSnackbarHost
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.formatTrashDeletedAt
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTextButtonVariant
import com.qinghui.tasks.design.showQhSnackbar
import com.qinghui.tasks.interaction.QhInteractionRules
import androidx.compose.material3.SnackbarResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

@Composable
internal fun RecentlyDeletedScreen(
    state: PlanningUiState,
    repository: TaskRepository,
    projects: List<TaskProject>,
    organizerRefresh: Int,
    trashRetentionDays: Int,
    commands: TaskCommandCoordinator,
    onChanged: suspend (List<Task>) -> Unit,
) {
    var refresh by remember { mutableStateOf(0) }
    val deleted by produceState<List<Task>?>(null, refresh, organizerRefresh, trashRetentionDays) {
        value = repository.recentlyDeleted(trashRetentionDays)
    }
    LaunchedEffect(trashRetentionDays, organizerRefresh, state.generation) {
        if (repository.purgeExpiredTrash(trashRetentionDays) > 0) {
            onChanged(emptyList())
        }
    }
    val validProjects = remember(projects) { projects.filterNot { it.archived } }
    val projectById = remember(projects) { projects.associateBy { it.id } }
    val scope = rememberCoroutineScope()
    var choosing by remember { mutableStateOf<Task?>(null) }
    var deleteCandidate by remember { mutableStateOf<Task?>(null) }
    var restoringId by remember { mutableStateOf<String?>(null) }
    var purgingId by remember { mutableStateOf<String?>(null) }
    val busy = restoringId != null || purgingId != null
    val snackbar = remember { SnackbarHostState() }
    val close = {
        if (!busy) {
            if (deleteCandidate != null) deleteCandidate = null
            else if (choosing != null) choosing = null
            else state.showRecentlyDeleted = false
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
        if (busy) return
        restoringId = task.id
        choosing = null
        scope.launch {
            val result = try {
                commands.restoreTask(state.generation, task.id, target.id)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                restoringId = null
                snackbar.showQhSnackbar(
                    message = QhInteractionRules.trashRestoreFailure,
                    durationMillis = QhInteractionRules.shortFeedbackMillis,
                )
                return@launch
            } finally {
                restoringId = null
            }
            refresh++
            onChanged(result.reminderAccessTasks)
            snackbar.showQhSnackbar(
                message = QhInteractionRules.trashRestoreSuccess(task.title, projectDisplayName(target)),
                durationMillis = QhInteractionRules.shortFeedbackMillis,
            )
        }
    }

    fun purge(task: Task) {
        if (busy) return
        purgingId = task.id
        deleteCandidate = null
        scope.launch {
            try {
                commands.purgeFromTrash(state.generation, task.id)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                purgingId = null
                snackbar.showQhSnackbar(
                    message = QhInteractionRules.trashDeleteFailure,
                    durationMillis = QhInteractionRules.shortFeedbackMillis,
                )
                return@launch
            } finally {
                purgingId = null
            }
            refresh++
            onChanged(emptyList())
            val result = snackbar.showQhSnackbar(
                message = QhInteractionRules.trashDeletedMessageTemplate.replace("%s", task.title),
                actionLabel = QhInteractionRules.trashUndoAction,
                durationMillis = QhInteractionRules.shortFeedbackMillis,
            )
            if (result == SnackbarResult.ActionPerformed) {
                try {
                    commands.clearTrashPurge(state.generation, task.id)
                    refresh++
                    onChanged(emptyList())
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (error: Exception) {
                    snackbar.showQhSnackbar(
                        message = QhInteractionRules.trashUndoFailed,
                        durationMillis = QhInteractionRules.shortFeedbackMillis,
                    )
                }
            }
        }
    }

    deleteCandidate?.let { task ->
        QhConfirmDialog(
            title = QhInteractionRules.trashDeleteTitle,
            message = QhInteractionRules.trashDeleteBodyTemplate.replace("%s", task.title),
            confirmLabel = QhInteractionRules.trashDeleteAction,
            destructive = true,
            onDismiss = { deleteCandidate = null },
            onConfirm = { purge(task) },
        )
    }

    PageBackHandler(predictive = choosing == null && deleteCandidate == null && !busy, onBack = close)
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas).navigationBarsPadding()) {
            PlanningTopBar("最近删除", close)
            LazyColumn(
                modifier = Modifier.weight(1f).testTag("recently-deleted-list"),
                contentPadding = PaddingValues(QhSpacing.md),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                for (slot in order) {
                    if (slot == "items") {
                        if (rows == null) item { Text(QhInteractionRules.trashLoadingText, color = Muted) }
                        else if (rows.isEmpty()) item { Text(QhInteractionRules.trashEmptyText, color = Muted) }
                        items(rows.orEmpty(), key = { it.id }) { task ->
                            Surface(color = card.accent?.soft ?: Surface, shape = card.shape(QhRadius.lg)) {
                                Column(Modifier.fillMaxWidth().padding(QhSpacing.sm)) {
                                    Text(task.title, color = Ink, style = MaterialTheme.typography.titleMedium)
                                    val original = projectById[task.projectId]
                                    val label = original?.let(::projectDisplayName) ?: QhInteractionRules.trashOriginalMissing
                                    val date = task.deletedAt?.let(::formatTrashDeletedAt)
                                    Text(
                                        listOfNotNull(label, date).joinToString(" · "),
                                        color = Muted,
                                        style = MaterialTheme.typography.bodySmall,
                                    )
                                    if (task.note.isNotBlank()) Text(task.note, color = Muted, maxLines = 3)
                                    if (task.checklistItems.isNotEmpty()) {
                                        Text("${task.checklistItems.size} 项检查项", color = Muted)
                                    }
                                    Row(
                                        Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        QhTextButton(
                                            onClick = {
                                                if (original == null || original.archived) choosing = task
                                                else restore(task, original)
                                            },
                                            enabled = !busy && task.title.isNotBlank(),
                                            modifier = Modifier.testTag("restore-task-${task.id}"),
                                        ) {
                                            Text(if (restoringId == task.id) QhInteractionRules.trashRestoringLabel else "恢复")
                                        }
                                        QhTextButton(
                                            onClick = { deleteCandidate = task },
                                            enabled = !busy,
                                            variant = QhTextButtonVariant.Danger,
                                            modifier = Modifier.testTag("delete-task-${task.id}"),
                                        ) {
                                            Text(
                                                if (purgingId == task.id) QhInteractionRules.trashDeletingLabel
                                                else QhInteractionRules.trashDeleteAction,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        choosing?.let { task ->
                            item("dest:${task.id}") {
                                Surface(color = card.accent?.soft ?: Surface, shape = card.shape(QhRadius.lg)) {
                                    Column(Modifier.fillMaxWidth().padding(card.space(QhSpacing.sm))) {
                                        Text(
                                            QhInteractionRules.trashRestorePickerTitle,
                                            color = Ink,
                                            style = MaterialTheme.typography.titleMedium,
                                        )
                                        Text(task.title, color = MutedStrong)
                                        validProjects.forEach { project ->
                                            QhTextButton(
                                                onClick = { restore(task, project) },
                                                modifier = Modifier.fillMaxWidth(),
                                            ) {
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
        QhSnackbarHost(
            snackbar,
            Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(vertical = QhSpacing.md),
        )
    }
}
