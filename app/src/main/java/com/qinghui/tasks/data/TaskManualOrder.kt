package com.qinghui.tasks.data

import com.qinghui.tasks.interaction.QhControlPolicy

// Ranks are stored as JSON numbers, so they must stay exactly representable in IEEE-754 doubles
// (2^53-1) for Harmony/JS clients to round-trip them without losing precision.
private const val MAX_TASK_SORT_ORDER = 9_007_199_254_740_991L
private val TASK_SORT_INTERVAL = QhControlPolicy.manualSortGap.toLong()

internal fun parseTaskSortOrder(raw: Any?): Long? {
    if (raw !is Number && raw !is String) return null
    // JSON may carry the rank as a number or a numeric string; reject values that cannot be
    // represented safely instead of wrapping or rounding them.
    val text = raw.toString()
    val value = text.toLongOrNull() ?: runCatching {
        require(text.length <= 32)
        text.toBigDecimal().longValueExact()
    }.getOrNull() ?: return null
    return value.takeIf { it in -MAX_TASK_SORT_ORDER..MAX_TASK_SORT_ORDER }
}

internal data class TaskManualGroup(
    val projectId: String,
    val parentId: String?,
    val pinned: Boolean,
    val completed: Boolean,
)

internal fun Task.manualGroup() = TaskManualGroup(
    projectId, parentId?.takeIf(String::isNotBlank), pinned, completed,
)

internal data class TaskReorder(
    val taskId: String,
    val anchorId: String,
    val group: TaskManualGroup,
    val beforeAnchor: Boolean,
)

private val siblingOrder = compareBy<Task> { it.sortOrder == 0L }
    // rank 0 means "unranked" (imported/legacy); unranked siblings sort after explicitly ranked
    // ones, then by id so the order is stable across devices.
    .thenBy { it.sortOrder }
    .thenBy { it.id }

internal fun tasksInManualOrder(tasks: List<Task>): List<Task> {
    // Completed and pinned buckets are rendered in a fixed order; within a bucket parents precede
    // their children so a subtask is never drawn detached from its parent.
    val groups = tasks.groupBy { it.completed to it.pinned }
    return buildList(tasks.size) {
        for (completed in listOf(false, true)) {
            for (pinned in listOf(true, false)) {
                val bucket = groups[completed to pinned].orEmpty().sortedWith(siblingOrder)
                val byId = bucket.associateBy { it.id }
                val children = bucket.groupBy { task ->
                    task.parentId?.takeIf { byId[it]?.projectId == task.projectId }
                }
                val visited = hashSetOf<String>()
                val pending = ArrayDeque<Task>()
                fun appendBranch(root: Task) {
                    pending.addLast(root)
                    while (pending.isNotEmpty()) {
                        val task = pending.removeLast()
                        if (!visited.add(task.id)) continue
                        add(task)
                        children[task.id].orEmpty().asReversed().forEach(pending::addLast)
                    }
                }
                children[null].orEmpty().forEach(::appendBranch)
                // Imported data can contain a cycle without a root. Keep those tasks visible.
                bucket.forEach(::appendBranch)
            }
        }
    }
}

internal fun planTaskReorder(tasks: List<Task>, request: TaskReorder): TaskEditBatch {
    val siblings = tasks.filter {
        !it.deleted && !isExternalCalendarTask(it) && it.manualGroup() == request.group
    }.sortedWith(siblingOrder)
    val moved = siblings.firstOrNull { it.id == request.taskId }
        ?: error("任务分组已变化，请重新拖动")
    if (request.anchorId == request.taskId) return TaskEditBatch(0, emptyList())
    val ordered = siblings.toMutableList()
    ordered.remove(moved)
    val anchor = ordered.indexOfFirst { it.id == request.anchorId }
    check(anchor >= 0) { "目标任务分组已变化，请重新拖动" }
    val insertion = if (request.beforeAnchor) anchor else anchor + 1
    ordered.add(insertion, moved)
    if (ordered == siblings) return TaskEditBatch(0, emptyList())

    val position = rankBetween(ordered.getOrNull(insertion - 1), ordered.getOrNull(insertion + 1))
    // No free rank between the neighbours (or the previous rank is 0): renumber the whole sibling
    // group with fixed gaps instead of moving other tasks' ranks.
    val edits = if (position != null) {
        listOf(TaskRowEdit(moved, moved.copy(sortOrder = position)))
    } else {
        ordered.mapIndexedNotNull { index, task ->
            val order = (index + 1L) * TASK_SORT_INTERVAL
            check(order <= MAX_TASK_SORT_ORDER) { "任务数量超出手动排序范围" }
            if (task.sortOrder == order) null else TaskRowEdit(task, task.copy(sortOrder = order))
        }
    }
    return TaskEditBatch(1, edits)
}

private fun rankBetween(previous: Task?, next: Task?): Long? {
    // A positive rank cannot sort after a zero rank.
    if (previous?.sortOrder == 0L) return null
    val lower = (previous?.sortOrder ?: 0L).coerceAtLeast(0L)
    val upper = next?.sortOrder?.takeIf { it != 0L }
    return if (upper == null) {
        (lower + TASK_SORT_INTERVAL).coerceAtMost(MAX_TASK_SORT_ORDER).takeIf { it > lower }
    } else {
        (lower + (upper - lower) / 2).takeIf { it > lower && it < upper }
    }
}
