package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.PendingSyncFlag
import com.qinghui.tasks.data.TaskCategory
import org.json.JSONArray
import org.json.JSONObject

class TaskCategoryStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("task_categories", Context.MODE_PRIVATE)
    private val pending = PendingSyncFlag(
        read = { preferences.getBoolean(KEY_PENDING_SYNC, false) },
        write = { value -> preferences.edit().putBoolean(KEY_PENDING_SYNC, value).apply() },
    )

    fun all(): List<TaskCategory> = runCatching {
        val saved = preferences.getString(KEY_CATEGORIES, null) ?: return TaskCategory.defaultCategories
        parse(JSONArray(saved)).ifEmpty { TaskCategory.defaultCategories }
    }.getOrDefault(TaskCategory.defaultCategories)

    fun active(): List<TaskCategory> = all().filter { it.deletedAt == null }

    fun hasSaved(): Boolean = preferences.contains(KEY_CATEGORIES)

    /** True when a local create, edit or delete has not been confirmed by any sync channel yet. */
    fun hasPendingEdits(): Boolean = pending.isPending()

    /** Called after a sync channel has accepted or imported every category row. */
    fun markSynced() = pending.markSynced()

    fun mergeRemote(remote: TaskCategory, acknowledged: TaskCategory? = null) = synchronized(lock) {
        val local = all().associateByTo(linkedMapOf()) { it.id }
        val previous = local[remote.id]
        if (acknowledged != null && previous != acknowledged) return@synchronized
        if (acknowledged == null && previous != null && previous.updatedAt > remote.updatedAt) return@synchronized
        local[remote.id] = remote
        if (remote != previous) save(local.values.sortedWith(compareBy<TaskCategory> { it.name }.thenBy { it.id }))
    }

    fun save(categories: List<TaskCategory>, markDirty: Boolean = false) = synchronized(lock) {
        val encoded = JSONArray().apply {
            categories.forEach { category ->
                put(
                    JSONObject()
                        .put("id", category.id)
                        .put("name", category.name)
                        .put("color", category.color)
                        .put("icon", category.icon)
                        .put("updatedAt", category.updatedAt)
                        .put("deletedAt", category.deletedAt ?: JSONObject.NULL),
                )
            }
        }
        preferences.edit().putString(KEY_CATEGORIES, encoded.toString()).apply()
        if (markDirty) pending.markDirty()
    }

    private fun parse(array: JSONArray): List<TaskCategory> = buildList {
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").takeUnless { it == "null" }.orEmpty()
            if (id.isBlank()) continue
            val name = raw.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id }
            val color = raw.optString("color", "#27AE60").takeUnless { it == "null" }.orEmpty().ifBlank { "#27AE60" }
            val icon = raw.optString("icon", "").takeUnless { it == "null" }.orEmpty()
            add(
                TaskCategory(
                    id,
                    name,
                    color,
                    icon,
                    raw.optLong("updatedAt", 0L),
                    if (raw.isNull("deletedAt")) null else raw.optLong("deletedAt").takeIf { it > 0L },
                ),
            )
        }
    }

    private companion object {
        val lock = Any()
        const val KEY_CATEGORIES = "categories_json"
        const val KEY_PENDING_SYNC = "categories_pending_sync"
    }
}
