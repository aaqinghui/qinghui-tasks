package com.qinghui.tasks

import android.content.Context
import com.qinghui.tasks.data.PendingSyncFlag
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.TaskFilterCriteria
import com.qinghui.tasks.data.mergeSavedFilters
import com.qinghui.tasks.data.parseSavedTaskFilter
import com.qinghui.tasks.data.toFilterJson
import org.json.JSONArray

internal class TaskFilterStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("task_filters", Context.MODE_PRIVATE)
    private val pending = PendingSyncFlag(
        read = { preferences.getBoolean(KEY_PENDING_SYNC, false) },
        write = { value -> preferences.edit().putBoolean(KEY_PENDING_SYNC, value).apply() },
    )

    fun all(includeDeleted: Boolean = false): List<SavedTaskFilter> = runCatching {
        val raw = preferences.getString(KEY_FILTERS, null) ?: return emptyList()
        val array = JSONArray(raw)
        buildList {
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val filter = parseSavedTaskFilter(item) ?: continue
                if (includeDeleted || !filter.deleted) add(filter)
            }
        }
    }.getOrDefault(emptyList())

    fun hasSaved(): Boolean = preferences.contains(KEY_FILTERS)

    /** True when a local create, edit or delete has not been confirmed by any sync channel yet. */
    fun hasPendingEdits(): Boolean = pending.isPending()

    /** Called after a sync channel has accepted or imported every saved filter row. */
    fun markSynced() = pending.markSynced()

    fun hiddenKeys(): Set<String> = preferences.getStringSet(KEY_HIDDEN, emptySet()).orEmpty().toSet()

    fun setVisible(key: String, visible: Boolean): Set<String> = synchronized(preferences) {
        val next = if (visible) hiddenKeys() - key else hiddenKeys() + key
        preferences.edit().putStringSet(KEY_HIDDEN, next).apply()
        next
    }

    fun storeDefinition(original: SavedTaskFilter?, name: String, criteria: TaskFilterCriteria): SavedTaskFilter? =
        synchronized(preferences) {
            val rows = all(includeDeleted = true)
            val next = if (original == null) {
                SavedTaskFilter(name = name.trim(), criteria = criteria)
            } else {
                val current = rows.find { it.id == original.id && !it.deleted } ?: return@synchronized null
                if (current != original) return@synchronized null
                current.copy(name = name.trim(), criteria = criteria, version = current.version + 1,
                    updatedAt = maxOf(System.currentTimeMillis(), current.updatedAt + 1))
            }
            write(rows.filterNot { it.id == next.id } + next)
            pending.markDirty()
            next
        }

    fun delete(filter: SavedTaskFilter) = synchronized(preferences) {
        val rows = all(includeDeleted = true)
        val current = rows.find { it.id == filter.id && !it.deleted } ?: return@synchronized
        val tombstone = current.copy(updatedAt = maxOf(System.currentTimeMillis(), current.updatedAt + 1),
            version = current.version + 1, deleted = true)
        write(rows.filterNot { it.id == current.id } + tombstone)
        setVisible(customTaskFilterKey(current.id), true)
        pending.markDirty()
        Unit
    }

    fun merge(filters: List<SavedTaskFilter>, markDirty: Boolean = false) = synchronized(preferences) {
        write(mergeSavedFilters(all(includeDeleted = true), filters))
        if (markDirty) pending.markDirty()
    }

    fun save(filters: List<SavedTaskFilter>) = synchronized(preferences) { write(filters) }

    private fun write(filters: List<SavedTaskFilter>) {
        val array = JSONArray()
        filters.forEach { array.put(it.toFilterJson()) }
        preferences.edit().putString(KEY_FILTERS, array.toString()).apply()
    }

    private companion object {
        const val KEY_HIDDEN = "hidden_navigation_filter_keys"
        const val KEY_FILTERS = "saved_filters_json"
        const val KEY_PENDING_SYNC = "filters_pending_sync"
    }
}
