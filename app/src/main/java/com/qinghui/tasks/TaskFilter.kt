package com.qinghui.tasks

import android.content.Context
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.defineSavedFilter
import com.qinghui.tasks.data.mergeSavedFilters
import com.qinghui.tasks.data.tombstone

internal class TaskFilterStore(
    context: Context,
    private val databaseName: String = "qinghui_tasks.db",
) {
    private val appContext = context.applicationContext

    fun all(includeDeleted: Boolean = false): List<SavedTaskFilter> {
        val rows = withDatabase { it.metadata().savedFilters() }
        return if (includeDeleted) rows else rows.filterNot { it.deleted }
    }

    fun hasSaved(): Boolean = withDatabase { it.metadata().filtersSaved() }

    /** True when a local create, edit or delete has not been confirmed by any sync channel yet. */
    fun hasPendingEdits(): Boolean = withDatabase { it.metadata().filtersPending() }

    // One pending bit covers all filters. Never clear an edit made during HTTP or S3 IO.
    fun acknowledge(sent: List<SavedTaskFilter>, remote: List<SavedTaskFilter>) = synchronized(lock) {
        check(all(includeDeleted = true) == sent) { "筛选器已更新，请重新同步。" }
        val received = remote.associateBy { it.id }
        check(sent.all { row -> (received[row.id]?.updatedAt ?: Long.MIN_VALUE) >= row.updatedAt }) {
            "筛选器同步回执不完整，请重新同步。"
        }
        write(mergeSavedFilters(sent, remote), markDirty = false)
        withDatabase { it.metadata().markFiltersSynced() }
    }

    fun hiddenKeys(): Set<String> = withDatabase { it.metadata().hiddenFilterKeys() }

    fun setVisible(key: String, visible: Boolean): Set<String> = synchronized(lock) {
        val next = if (visible) hiddenKeys() - key else hiddenKeys() + key
        withDatabase { it.metadata().setHiddenFilterKeys(next) }
        next
    }

    fun storeDefinition(
        original: SavedTaskFilter?,
        name: String,
        criteria: TaskFilterCriteria,
        id: String? = null,
    ): SavedTaskFilter? =
        synchronized(lock) {
            val rows = all(includeDeleted = true)
            val next = defineSavedFilter(rows, original, name, criteria, id = id) ?: return@synchronized null
            write(rows.filterNot { it.id == next.id } + next, markDirty = true)
            next
        }

    fun delete(filter: SavedTaskFilter) = synchronized(lock) {
        val rows = all(includeDeleted = true)
        val current = rows.find { it.id == filter.id && !it.deleted } ?: return@synchronized
        write(rows.filterNot { it.id == current.id } + current.tombstone(), markDirty = true)
        setVisible(customTaskFilterKey(current.id), true)
        Unit
    }

    fun merge(filters: List<SavedTaskFilter>, markDirty: Boolean = false) = synchronized(lock) {
        write(mergeSavedFilters(all(includeDeleted = true), filters), markDirty)
    }

    fun save(filters: List<SavedTaskFilter>) = synchronized(lock) { write(filters, markDirty = false) }

    private fun write(filters: List<SavedTaskFilter>, markDirty: Boolean) {
        withDatabase { it.metadata().saveSavedFilters(filters, markDirty) }
    }

    private inline fun <T> withDatabase(block: (TaskDatabase) -> T): T =
        TaskDatabase(appContext, databaseName).use(block)

    private companion object {
        val lock = Any()
    }
}
