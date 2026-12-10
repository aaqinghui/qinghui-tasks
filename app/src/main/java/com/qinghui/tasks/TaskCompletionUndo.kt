// Completion undo runs from a transient snackbar. The action must re-read the row and reject the
// write when localVersion moved, otherwise a newer edit or sync echo would be overwritten.
// Harmony counterpart: pages/Index.ets undoCompletion().
package com.qinghui.tasks

import androidx.compose.material3.SnackbarHostState
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskRepository
import com.qinghui.tasks.design.showQhSnackbar
import com.qinghui.tasks.interaction.QhInteractionRules

/**
 * Re-reads the series row before undoing completion. A newer local edit or sync echo changes
 * [Task.localVersion], so the stale snackbar action cannot overwrite it.
 */
internal suspend fun undoCompletedTask(
    repository: TaskRepository,
    host: SnackbarHostState,
    completedTask: Task,
    onUndo: (Task) -> Unit,
) {
    val target = QhInteractionRules.completionTarget(
        completedTask.id,
        completedTask.repeatSeriesId.orEmpty(),
        completedTask.repeatInstanceDate.orEmpty(),
    )
    val current = runCatching { repository.byId(target.id) }.getOrNull()
    if (current == null || current.localVersion != completedTask.localVersion) {
        host.showQhSnackbar("任务已更新，无法撤销。")
        return
    }
    onUndo(
        completedTask.copy(
            serverVersion = current.serverVersion,
            serverRevision = current.serverRevision,
            updatedAt = current.updatedAt,
            localVersion = current.localVersion,
        ),
    )
}
