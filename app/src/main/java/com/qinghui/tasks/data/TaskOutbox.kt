package com.qinghui.tasks.data

import android.database.sqlite.SQLiteDatabase
import org.json.JSONObject

/**
 * One queued HTTP mutation per task. [editedAt] is the task revision that produced the command, so
 * an acknowledgement can tell whether a newer local edit landed meanwhile; [commandJson] is the
 * full idempotent mutation body (mutationId + baseVersion + entity) replayed on retry.
 */
internal data class TaskOutboxEntry(val taskId: String, val editedAt: Long, val commandJson: String) {
    val command get() = JSONObject(commandJson)
    val mutationId get() = command.getString("mutationId")
    val baseVersion get() = command.getLong("baseVersion")
    val operation get() = command.getString("op")
}

internal fun createTaskOutbox(db: SQLiteDatabase) {
    // task_id is the primary key, so repeated edits coalesce into one pending command per task
    // instead of queueing an unbounded history.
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
    // Advance updatedAt so the tombstone wins the S3 updatedAt merge and local observers see a new
    // revision.
    updatedAt = maxOf(updatedAt + 1, whenDeleted),
    restorePending = false,
    dirty = pending,
)

internal fun Task.markTrashPurged(
    whenPurged: Long,
    // Only a task that exists remotely (or has pending edits) needs a push; a purely local
    // tombstone can be purged without network work.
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
        // Tags, board column and manual rank belong to the old list; keep them only when the
        // task stays in the same list.
        tagIdsJson = if (moved) "" else tagIdsJson,
        kanbanStatus = if (moved) "" else kanbanStatus,
        sortOrder = if (moved) 0 else sortOrder,
        deleted = false,
        deletedAt = null,
        purgedAt = null,
        // A restore of a remotely deleted task is a special operation the server understands.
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
    // Compares user-visible content only, ignoring sync metadata: the restore acknowledgement uses
    // it to decide whether local restore content still differs from the server copy.
    title == other.title && note == other.note && dueDate == other.dueDate && dueTime == other.dueTime &&
        endDate == other.endDate && endTime == other.endTime && deadlineDate == other.deadlineDate &&
        url == other.url && completed == other.completed && completedAt == other.completedAt &&
        priority == other.priority && kanbanStatus == other.kanbanStatus && sortOrder == other.sortOrder &&
        projectId == other.projectId && categoryId == other.categoryId && parentId == other.parentId &&
        pinned == other.pinned && repeatJson == other.repeatJson && tagIds.toSet() == other.tagIds.toSet() &&
        checklistItems == other.checklistItems && reminderTimesJson == other.reminderTimesJson
