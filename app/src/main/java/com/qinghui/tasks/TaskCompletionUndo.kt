// Completion undo runs from a transient snackbar. The version check and write share one
// workspace-guarded SQLite transaction, so a newer edit, sync echo or account switch cannot be
// overwritten by the old receipt. Harmony counterpart: pages/Index.ets undoCompletion().
package com.qinghui.tasks

import com.qinghui.tasks.commands.TaskCommandCoordinator
import com.qinghui.tasks.commands.TaskCommandOutcome
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.WorkspaceChangedException

/**
 * Applies the snackbar receipt through [TaskCommandCoordinator.undoCompletion].
 * Returns null when the row, version or workspace changed after the receipt was created.
 */
internal suspend fun undoCompletedTask(
    commands: TaskCommandCoordinator,
    completedTask: Task,
    generation: Long,
    onRejected: suspend () -> Unit,
): TaskCommandOutcome? {
    val outcome = try {
        commands.undoCompletion(completedTask, generation)
    } catch (_: WorkspaceChangedException) {
        null
    }
    if (outcome == null || !outcome.applied) {
        onRejected()
        return null
    }
    return outcome
}
