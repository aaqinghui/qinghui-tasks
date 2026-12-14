package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskDatabase

class TaskCategoryStore(context: Context) {
    private val appContext = context.applicationContext

    fun all(): List<TaskCategory> = TaskDatabase(appContext).use { it.metadata().categories() }

    fun active(): List<TaskCategory> = all().filter { it.deletedAt == null }

    fun hasSaved(): Boolean = TaskDatabase(appContext).use { it.metadata().categoriesSaved() }

    /** True when a local create, edit or delete has not been confirmed by any sync channel yet. */
    fun hasPendingEdits(): Boolean = TaskDatabase(appContext).use { it.metadata().categoriesPending() }

    /** Confirm only the snapshot sent over HTTP or S3. A concurrent edit keeps the pending bit. */
    internal fun acknowledge(expected: List<TaskCategory>, merged: List<TaskCategory>? = null) = synchronized(lock) {
        // HTTP receipts may reorder categories when assigning server timestamps.
        check(all().associateBy { it.id } == expected.associateBy { it.id }) { "分类已更新，请重新同步。" }
        if (merged != null) save(merged)
        TaskDatabase(appContext).use { it.metadata().markCategoriesSynced() }
    }

    fun mergeRemote(remote: TaskCategory, acknowledged: TaskCategory? = null) = synchronized(lock) {
        val local = all().associateByTo(linkedMapOf()) { it.id }
        val previous = local[remote.id]
        // Compare-and-set: an acknowledgement only applies if the row is still what the request
        // saw, and a plain pull never replaces a newer local edit.
        if (acknowledged != null && previous != acknowledged) {
            // The server timestamp belongs to the older edit we just uploaded.
            // Keep the intervening edit newer on the next LWW comparison (CategorySync.ets).
            if (previous != null && previous.updatedAt <= remote.updatedAt) {
                val next = Math.addExact(remote.updatedAt, 1L)
                local[remote.id] = previous.copy(updatedAt = next, deletedAt = previous.deletedAt?.let { next })
                save(local.values.toList(), markDirty = true)
            }
            return@synchronized
        }
        if (acknowledged == null && previous != null && previous.updatedAt > remote.updatedAt) return@synchronized
        local[remote.id] = remote
        if (remote != previous) save(local.values.sortedWith(compareBy<TaskCategory> { it.name }.thenBy { it.id }))
    }

    fun save(categories: List<TaskCategory>, markDirty: Boolean = false) = synchronized(lock) {
        TaskDatabase(appContext).use { it.metadata().saveCategories(categories, markDirty) }
    }

    private companion object {
        val lock = Any()
    }
}
