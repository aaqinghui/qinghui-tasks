package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.TaskCategory
import org.json.JSONArray
import org.json.JSONObject

class TaskCategoryStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("task_categories", Context.MODE_PRIVATE)

    fun all(): List<TaskCategory> = runCatching {
        val saved = preferences.getString(KEY_CATEGORIES, null) ?: return TaskCategory.defaultCategories
        parse(JSONArray(saved)).ifEmpty { TaskCategory.defaultCategories }
    }.getOrDefault(TaskCategory.defaultCategories)

    fun active(): List<TaskCategory> = all().filter { it.deletedAt == null }

    fun hasSaved(): Boolean = preferences.contains(KEY_CATEGORIES)

    fun save(categories: List<TaskCategory>) {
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
        const val KEY_CATEGORIES = "categories_json"
    }
}
