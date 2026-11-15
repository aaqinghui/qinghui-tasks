package com.qinghui.tasks

import android.content.Context
import com.qinghui.tasks.data.SavedTaskFilter
import com.qinghui.tasks.data.parseSavedTaskFilter
import com.qinghui.tasks.data.toFilterJson
import org.json.JSONArray

internal class TaskFilterStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("task_filters", Context.MODE_PRIVATE)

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

    fun upsert(filter: SavedTaskFilter) {
        val updated = all(includeDeleted = true)
            .filterNot { it.id == filter.id } + filter
        save(updated)
    }

    fun delete(filter: SavedTaskFilter) {
        val tombstone = filter.copy(
            updatedAt = System.currentTimeMillis(),
            version = filter.version + 1,
            deleted = true,
        )
        val updated = all(includeDeleted = true)
            .filterNot { it.id == filter.id } + tombstone
        save(updated)
    }

    fun save(filters: List<SavedTaskFilter>) {
        val array = JSONArray().apply {
            filters.forEach { filter ->
                put(filter.toFilterJson())
            }
        }
        preferences.edit().putString(KEY_FILTERS, array.toString()).apply()
    }

    private companion object {
        const val KEY_FILTERS = "saved_filters_json"
    }
}
