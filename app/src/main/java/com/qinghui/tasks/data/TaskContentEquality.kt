package com.qinghui.tasks.data

/**
 * Compares only the fields a user can observe or edit. Sync bookkeeping
 * (`localVersion`, `updatedBy`, server revisions, outbox/conflict snapshots)
 * must never turn an otherwise identical backup into a content conflict.
 */
internal fun sameTaskContent(first: Task, second: Task): Boolean {
    fun Task.normalized() = copy(
        dirty = false,
        conflictRemoteJson = "",
        conflictRemoteDeleted = false,
        remoteJson = "",
        baselineJson = "",
        restorePending = false,
        serverVersion = 0L,
        serverRevision = 0L,
        updatedBy = "",
        localVersion = 0L,
        updatedAt = 0L,
        httpRemoteJson = "",
        httpConflictRemoteJson = "",
        httpConflictRemoteDeleted = false,
    )
    return first.normalized() == second.normalized()
}
