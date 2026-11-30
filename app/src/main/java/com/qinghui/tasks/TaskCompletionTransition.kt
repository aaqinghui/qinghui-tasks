package com.qinghui.tasks

import com.qinghui.tasks.data.Task

internal enum class TaskCompletionSection {
    Overdue,
    Active,
}

internal data class TaskCompletionSnapshot(
    val task: Task,
    val index: Int,
    val nextTaskId: String?,
    val section: TaskCompletionSection,
)

internal fun completionSnapshot(
    task: Task,
    source: List<Task>,
    section: TaskCompletionSection,
): TaskCompletionSnapshot {
    val index = source.indexOfFirst { it.id == task.id }.coerceAtLeast(0)
    return TaskCompletionSnapshot(
        task = task.copy(
            completed = true,
            completedAt = task.completedAt ?: System.currentTimeMillis(),
        ),
        index = index,
        nextTaskId = source.getOrNull(index + 1)?.id,
        section = section,
    )
}

internal fun shouldStartCompletionTransition(
    selecting: Boolean,
    task: Task,
    pending: Collection<TaskCompletionSnapshot>,
): Boolean =
    !selecting && !task.completed && pending.none { it.task.id == task.id }

internal fun shouldReleaseCompletionSnapshot(
    taskId: String,
    currentTasks: List<Task>,
    overdueTasks: List<Task>,
    elapsedMillis: Long,
    holdMillis: Long,
    timeoutMillis: Long,
): Boolean {
    if (elapsedMillis >= timeoutMillis) return true
    if (elapsedMillis < holdMillis) return false
    return currentTasks.none { it.id == taskId && !it.completed } &&
        overdueTasks.none { it.id == taskId && !it.completed }
}

internal fun mergeCompletionSnapshots(
    source: List<Task>,
    snapshots: List<TaskCompletionSnapshot>,
    section: TaskCompletionSection,
): List<Task> {
    val sectionSnapshots = snapshots.filter { it.section == section }
    if (sectionSnapshots.isEmpty()) return source
    val pendingIds = sectionSnapshots.mapTo(mutableSetOf()) { it.task.id }
    val merged = source.filterNot { it.id in pendingIds }.toMutableList()
    sectionSnapshots.sortedBy { it.index }.forEach { snapshot ->
        val nextIndex = snapshot.nextTaskId
            ?.let { id -> merged.indexOfFirst { it.id == id } }
            ?: -1
        val insertAt = if (nextIndex >= 0) nextIndex else snapshot.index.coerceIn(0, merged.size)
        merged.add(insertAt, snapshot.task)
    }
    return merged
}

internal fun withoutCompletionSnapshots(
    tasks: List<Task>,
    snapshots: List<TaskCompletionSnapshot>,
): List<Task> {
    if (snapshots.isEmpty()) return tasks
    val pendingIds = snapshots.mapTo(mutableSetOf()) { it.task.id }
    return tasks.filterNot { it.id in pendingIds }
}
