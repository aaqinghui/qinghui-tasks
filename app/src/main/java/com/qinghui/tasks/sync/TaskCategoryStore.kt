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

    /** Called after a sync channel has accepted or imported every category row. */
    fun markSynced() {
        TaskDatabase(appContext).use { it.metadata().markCategoriesSynced() }
    }

    fun mergeRemote(remote: TaskCategory, acknowledged: TaskCategory? = null) = synchronized(lock) {
        val local = all().associateByTo(linkedMapOf()) { it.id }
        val previous = local[remote.id]
        // Compare-and-set: an acknowledgement only applies if the row is still what the request
        // saw, and a plain pull never replaces a newer local edit.
        if (acknowledged != null && previous != acknowledged) return@synchronized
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
