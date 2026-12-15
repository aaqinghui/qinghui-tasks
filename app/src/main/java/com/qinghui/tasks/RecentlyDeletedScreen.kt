// Trash archive. Reads rows inside the retention window, purges expired rows on entry or
// generation change, and restores to the original list or a picked list when it is gone.
// Restore/purge are serialized by busy; Back first closes the target picker, confirmation or
// selection. A successful purge shows an undo snackbar that clears the purge marker and revives
// the rows while it is visible.
// Harmony counterpart: pages/RecentlyDeletedPage.ets.
package com.qinghui.tasks

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.qinghui.tasks.appearance.QhRole
import com.qinghui.tasks.appearance.qhOrder
import com.qinghui.tasks.appearance.qhStyle
import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.data.formatTrashDeletedAt
import com.qinghui.tasks.design.QhButton
import com.qinghui.tasks.design.QhButtonVariant
import com.qinghui.tasks.design.QhCheckbox
import com.qinghui.tasks.design.QhConfirmDialog
import com.qinghui.tasks.design.QhHorizontalDivider
import com.qinghui.tasks.design.QhIcons as Icons
import com.qinghui.tasks.design.QhRadius
import com.qinghui.tasks.design.QhSnackbarHost
import com.qinghui.tasks.design.QhSpacing
import com.qinghui.tasks.design.QhTextButton
import com.qinghui.tasks.design.QhTextButtonVariant
import com.qinghui.tasks.design.showQhSnackbar
import com.qinghui.tasks.interaction.QhInteractionRules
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
    onSync: () -> Unit,
) {
    var refresh by remember { mutableStateOf(0) }
    var readError by remember { mutableStateOf(false) }
    // Read failures stay on the page with a retry; cancellation is rethrown rather than shown as
    // an error.
    val deleted by produceState<List<Task>?>(null, refresh, organizerRefresh, trashRetentionDays) {
        readError = false
        value = try {
            repository.recentlyDeleted(trashRetentionDays)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            readError = true
            null
        }
    }
    // Expired rows are purged on entry/generation changes; a non-zero purge refreshes the tasks.
    LaunchedEffect(trashRetentionDays, organizerRefresh, state.generation) {
        if (repository.purgeExpiredTrash(trashRetentionDays) > 0) {
            onChanged(emptyList())
        }
    }
    val validProjects = remember(projects) { projects.filterNot { it.archived } }
    val projectById = remember(projects) { projects.associateBy { it.id } }
    val scope = rememberCoroutineScope()
    var choosing by remember { mutableStateOf<Task?>(null) }
    var selection by remember { mutableStateOf(RecentlyDeletedSelection()) }
    var deleteCandidates by remember { mutableStateOf<List<Task>>(emptyList()) }
    var restoringId by remember { mutableStateOf<String?>(null) }
    var purgingIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    var visibleLimit by remember { mutableStateOf(50) }
    val busy = restoringId != null || purgingIds.isNotEmpty()
    val snackbar = remember { SnackbarHostState() }
    val rows = deleted
    val availableIds = rows.orEmpty().map { it.id }
    val selectedTasks = rows.orEmpty().filter { it.id in selection.ids }
    val selectedCount = selectedTasks.size
    val selecting = selection.active
    // Back unwinds overlays first: confirmation → selection → target picker → page.
    val close = {
        if (!busy) {
            when {
                deleteCandidates.isNotEmpty() -> deleteCandidates = emptyList()
                selection.active -> selection = selection.exit()
                choosing != null -> choosing = null
                else -> state.showRecentlyDeleted = false
            }
        }
    }
    val order = qhOrder("trash", listOf("items", "dest"))
    val listState = rememberLazyListState()
    val card = qhStyle(QhRole.Card)
    // Bring the target picker into view when it is rendered after the list.
    LaunchedEffect(choosing?.id) {
        if (choosing != null) listState.animateScrollToItem(if (order.first() == "dest") 0 else rows.orEmpty().size)
    }
    // Selection is pruned to rows that still exist; an empty list exits selection.
    LaunchedEffect(rows) {
        val loaded = rows ?: return@LaunchedEffect
        if (!selection.active) return@LaunchedEffect
        val loadedIds = loaded.mapTo(hashSetOf()) { it.id }
        val pruned = selection.ids intersect loadedIds
        if (pruned != selection.ids) {
            selection = if (loaded.isEmpty()) selection.exit() else selection.copy(ids = pruned)
        }
    }

    // Restoring to the original list requires it to exist and be unarchived; otherwise the target
    // picker is shown.
    fun restore(task: Task, target: TaskProject) {
        if (busy || selection.active) return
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

    // Purge/restore share busy; the undo snackbar clears the purge marker, reviving the rows.
    fun purge(tasks: List<Task>) {
        if (busy || tasks.isEmpty()) return
        val ids = tasks.map { it.id }
        purgingIds = ids.toSet()
        deleteCandidates = emptyList()
        scope.launch {
            val receipt = try {
                commands.purgeFromTrash(state.generation, ids)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                purgingIds = emptySet()
                snackbar.showQhSnackbar(
                    message = QhInteractionRules.trashDeleteFailure,
                    durationMillis = QhInteractionRules.shortFeedbackMillis,
                )
                return@launch
            } finally {
                purgingIds = emptySet()
            }
            refresh++
            onChanged(emptyList())
            selection = selection.exit()
            val affected = receipt.rows.size
            val message = if (tasks.size == 1) {
                QhInteractionRules.trashDeletedMessageTemplate.replace("%s", receipt.rows.single().title)
            } else {
                QhInteractionRules.trashBatchDeletedMessageTemplate.replace("%d", affected.toString())
            }
            val result = snackbar.showQhSnackbar(
                message = message,
                actionLabel = QhInteractionRules.trashUndoAction,
                durationMillis = QhInteractionRules.shortFeedbackMillis,
            )
            if (result == SnackbarResult.ActionPerformed) {
                try {
                    val restored = commands.clearTrashPurge(receipt)
                    refresh++
                    onChanged(emptyList())
                    if (restored < affected) {
                        snackbar.showQhSnackbar(
                            message = if (restored == 0) QhInteractionRules.trashUndoFailed
                            else "已撤销 $restored 项，另有 ${affected - restored} 项已变更，无法撤销。",
                            durationMillis = QhInteractionRules.shortFeedbackMillis,
                        )
                    }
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

    deleteCandidates.takeIf { it.isNotEmpty() }?.let { candidates ->
        val single = candidates.singleOrNull()
        QhConfirmDialog(
            title = if (single == null) {
                QhInteractionRules.trashBatchDeleteTitleTemplate.replace("%d", candidates.size.toString())
            } else {
                QhInteractionRules.trashDeleteTitle
            },
            message = if (single == null) {
                QhInteractionRules.trashBatchDeleteBody
            } else {
                QhInteractionRules.trashDeleteBodyTemplate.replace("%s", single.title)
            },
            confirmLabel = QhInteractionRules.trashDeleteAction,
            destructive = true,
            onDismiss = { deleteCandidates = emptyList() },
            onConfirm = { purge(candidates) },
        )
    }

    // Predictive back is off while a dialog, selection or busy operation owns Back.
    PageBackHandler(predictive = choosing == null && deleteCandidates.isEmpty() && !busy && !selecting, onBack = close)
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().blockPlanningPageBackground().background(Canvas).navigationBarsPadding()) {
            if (selecting) {
                PlanningTopBar(
                    title = QhInteractionRules.trashSelectedCountTemplate.replace("%d", selectedCount.toString()),
                    onBack = { if (!busy) selection = selection.exit() },
                    backIcon = Icons.Filled.Close,
                    backDescription = QhInteractionRules.trashExitSelection,
                    actions = {
                        QhTextButton(
                            onClick = { selection = selection.toggleAll(availableIds) },
                            enabled = availableIds.isNotEmpty() && !busy,
                            modifier = Modifier.testTag("trash-select-all"),
                        ) {
                            Text(
                                if (selection.allSelected(availableIds)) {
                                    QhInteractionRules.trashDeselectAll
                                } else {
                                    QhInteractionRules.trashSelectAll
                                },
                            )
                        }
                    },
                )
            } else {
                PlanningTopBar(
                    "最近删除",
                    close,
                    actions = {
                        if (!rows.isNullOrEmpty()) {
                            QhTextButton(
                                onClick = {
                                    choosing = null
                                    selection = selection.start()
                                },
                                enabled = !busy,
                                modifier = Modifier.testTag("trash-enter-selection"),
                            ) {
                                Text(QhInteractionRules.trashSelectAction)
                            }
                        }
                    },
                )
            }
            LazyColumn(
                modifier = Modifier.weight(1f).testTag("recently-deleted-list"),
                state = listState,
                contentPadding = PaddingValues(QhSpacing.md),
                verticalArrangement = Arrangement.spacedBy(QhSpacing.sm),
            ) {
                for (slot in order) {
                    if (slot == "items") {
                        val allRows = rows.orEmpty()
                        if (rows == null) {
                            item {
                                Column(Modifier.fillMaxWidth()) {
                                    Text(
                                        if (readError) QhInteractionRules.trashReadError
                                        else QhInteractionRules.trashLoadingText,
                                        color = Muted,
                                    )
                                    if (readError) {
                                        QhTextButton(onClick = { refresh++ }) {
                                            Text(QhInteractionRules.trashRetryRead)
                                        }
                                    }
                                }
                            }
                        } else if (allRows.isEmpty()) item { Text(QhInteractionRules.trashEmptyText, color = Muted) }
                        else {
                            val pendingRestores = allRows.count { it.restorePending }
                            if (pendingRestores > 0) {
                                item {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            QhInteractionRules.trashPendingSyncTemplate.format(pendingRestores),
                                            color = Muted,
                                            modifier = Modifier.weight(1f),
                                        )
                                        QhTextButton(onClick = onSync) {
                                            Text(QhInteractionRules.trashSyncNow)
                                        }
                                    }
                                }
                            }
                            // Rows are paged by 50 with an explicit "show more".
                            items(allRows.take(visibleLimit), key = { it.id }) { task ->
                            val selected = task.id in selection.ids
                            val original = projectById[task.projectId]
                            val background = when {
                                selected -> card.accent?.soft ?: BlueSoft
                                else -> card.accent?.soft ?: Surface
                            }
                            Surface(
                                color = background,
                                shape = card.shape(QhRadius.lg),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .testTag("trash-row-${task.id}")
                                    .then(
                                        if (selecting) {
                                            Modifier.clickable(enabled = !busy) {
                                                selection = selection.toggle(task.id)
                                            }
                                        } else {
                                            Modifier
                                        },
                                    ),
                            ) {
                                Column(Modifier.fillMaxWidth().padding(QhSpacing.sm)) {
                                    Row(verticalAlignment = Alignment.Top) {
                                        if (selecting) {
                                            QhCheckbox(
                                                checked = selected,
                                                onCheckedChange = { selection = selection.toggle(task.id) },
                                                enabled = !busy,
                                                modifier = Modifier.testTag("trash-check-${task.id}")
                                                    .semantics {
                                                        contentDescription = if (selected) {
                                                            "取消选择：${task.title}"
                                                        } else {
                                                            "选择：${task.title}"
                                                        }
                                                    },
                                            )
                                        }
                                        Column(Modifier.weight(1f)) {
                                            Text(task.title, color = Ink, style = MaterialTheme.typography.titleMedium)
                                            val label = original?.let(::projectDisplayName)
                                                ?: QhInteractionRules.trashOriginalMissing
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
                                        }
                                    }
                                    if (!selecting) {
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
                                                Text(
                                                    if (restoringId == task.id) {
                                                        QhInteractionRules.trashRestoringLabel
                                                    } else {
                                                        "恢复"
                                                    },
                                                )
                                            }
                                            QhTextButton(
                                                onClick = { deleteCandidates = listOf(task) },
                                                enabled = !busy,
                                                variant = QhTextButtonVariant.Danger,
                                                modifier = Modifier.testTag("delete-task-${task.id}"),
                                            ) {
                                                Text(
                                                    if (task.id in purgingIds) {
                                                        QhInteractionRules.trashDeletingLabel
                                                    } else {
                                                        QhInteractionRules.trashDeleteAction
                                                    },
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                            }
                            if (allRows.size > visibleLimit) {
                                item {
                                    QhTextButton(onClick = { visibleLimit += 50 }) {
                                        Text(QhInteractionRules.trashShowMore)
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
            if (selecting) {
                Surface(color = Surface) {
                    Column {
                        QhHorizontalDivider()
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(QhSpacing.sm),
                            horizontalArrangement = Arrangement.spacedBy(QhSpacing.sm),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            QhButton(
                                onClick = { deleteCandidates = selectedTasks },
                                enabled = selectedCount > 0 && !busy,
                                variant = QhButtonVariant.Danger,
                                modifier = Modifier.weight(1f).testTag("trash-delete-selected"),
                            ) {
                                Text(
                                    if (purgingIds.isNotEmpty()) {
                                        QhInteractionRules.trashBatchDeletingLabel
                                    } else {
                                        QhInteractionRules.trashBatchDeleteActionTemplate
                                            .replace("%d", selectedCount.toString())
                                    },
                                )
                            }
                        }
                    }
                }
            }
        }
        QhSnackbarHost(
            snackbar,
            Modifier.align(Alignment.BottomCenter).navigationBarsPadding()
                .padding(top = QhSpacing.md, bottom = if (selecting) 72.dp else QhSpacing.md),
        )
    }
}
