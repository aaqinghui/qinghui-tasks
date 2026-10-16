package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.ProjectFolder
import org.json.JSONArray
import org.json.JSONObject

class ProjectFolderStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("project_folders", Context.MODE_PRIVATE)

    fun all(): List<ProjectFolder> = runCatching {
        val saved = preferences.getString(KEY_FOLDERS, null) ?: return emptyList()
        parse(JSONArray(saved))
    }.getOrDefault(emptyList())

    fun hasSaved(): Boolean = preferences.contains(KEY_FOLDERS)

    fun save(folders: List<ProjectFolder>) {
        val encoded = JSONArray().apply { folders.forEach { put(it.toJson()) } }
        preferences.edit().putString(KEY_FOLDERS, encoded.toString()).apply()
    }

    private fun parse(array: JSONArray): List<ProjectFolder> = buildList {
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").takeUnless { it == "null" }.orEmpty()
            if (id.isBlank()) continue
            add(
                ProjectFolder(
                    id = id,
                    name = raw.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id },
                    sort = raw.optInt("sort", 0),
                    parentId = raw.optString("parentId", "").takeUnless { it == "null" }.orEmpty(),
                    icon = raw.optString("icon", "📂").takeUnless { it == "null" }.orEmpty().ifBlank { "📂" },
                    collapsed = raw.optBoolean("collapsed", false),
                ),
            )
        }
    }.distinctBy { it.id }.sortedWith(compareBy<ProjectFolder> { it.sort }.thenBy { it.name })

    private fun ProjectFolder.toJson() = JSONObject()
        .put("id", id)
        .put("name", name)
        .put("sort", sort)
        .put("parentId", parentId)
        .put("icon", icon)
        .put("collapsed", collapsed)

    private companion object {
        const val KEY_FOLDERS = "folders_json"
    }
}
