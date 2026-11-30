package com.qinghui.tasks.data

import android.database.sqlite.SQLiteDatabase
import org.json.JSONObject

internal data class TaskOutboxEntry(val taskId: String, val editedAt: Long, val commandJson: String) {
    val command get() = JSONObject(commandJson)
    val mutationId get() = command.getString("mutationId")
    val baseVersion get() = command.getLong("baseVersion")
    val operation get() = command.getString("op")
}

internal fun createTaskOutbox(db: SQLiteDatabase) {
    db.execSQL(
        """CREATE TABLE task_http_outbox (
            task_id TEXT PRIMARY KEY NOT NULL,
            edited_at INTEGER NOT NULL,
            command TEXT NOT NULL
        )""".trimIndent(),
    )
}

internal fun Task.remoteIsDeleted(): Boolean =
    runCatching { taskTimestamp(JSONObject(httpRemoteJson).opt("deletedAt")) != null }.getOrDefault(false)

internal fun Task.remoteIsPurged(): Boolean =
    runCatching { taskTimestamp(JSONObject(httpRemoteJson).opt("purgedAt")) != null }.getOrDefault(false)

internal fun Task.markDeleted(whenDeleted: Long, pending: Boolean): Task = copy(
    deleted = true,
    deletedAt = deletedAt ?: whenDeleted,
    updatedAt = maxOf(updatedAt + 1, whenDeleted),
    restorePending = false,
    dirty = pending,
)

internal fun Task.markTrashPurged(
    whenPurged: Long,
    pending: Boolean = serverVersion > 0L || dirty,
): Task = copy(
    deleted = true,
    deletedAt = deletedAt ?: whenPurged,
    purgedAt = purgedAt ?: whenPurged,
    updatedAt = maxOf(updatedAt + 1, whenPurged),
    dirty = pending,
)

internal fun Task.clearTrashPurge(
    whenRestored: Long,
    pending: Boolean = serverVersion > 0L || remoteIsPurged(),
): Task = copy(
    deleted = true,
    deletedAt = deletedAt ?: whenRestored,
    purgedAt = null,
    updatedAt = maxOf(updatedAt + 1, whenRestored),
    dirty = pending,
)

internal fun Task.restoreTo(project: TaskProject): Task {
    val moved = project.id != projectId
    return copy(
        projectId = project.id,
        tagIdsJson = if (moved) "" else tagIdsJson,
        kanbanStatus = if (moved) "" else kanbanStatus,
        sortOrder = if (moved) 0 else sortOrder,
        deleted = false,
        deletedAt = null,
        purgedAt = null,
        restorePending = serverVersion > 0 && remoteIsDeleted(),
        dirty = true,
        updatedAt = maxOf(System.currentTimeMillis(), updatedAt + 1),
        conflictRemoteDeleted = false,
        conflictRemoteJson = "",
        httpConflictRemoteDeleted = false,
        httpConflictRemoteJson = "",
    )
}

internal fun Task.sameRestoredContent(other: Task): Boolean =
    title == other.title && note == other.note && dueDate == other.dueDate && dueTime == other.dueTime &&
        endDate == other.endDate && endTime == other.endTime && deadlineDate == other.deadlineDate &&
        url == other.url && completed == other.completed && completedAt == other.completedAt &&
        priority == other.priority && kanbanStatus == other.kanbanStatus && sortOrder == other.sortOrder &&
        projectId == other.projectId && categoryId == other.categoryId && parentId == other.parentId &&
        pinned == other.pinned && repeatJson == other.repeatJson && tagIds.toSet() == other.tagIds.toSet() &&
        checklistItems == other.checklistItems && reminderTimesJson == other.reminderTimesJson
