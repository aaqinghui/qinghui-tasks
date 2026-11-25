package com.qinghui.tasks.sync

import android.content.Context
import com.qinghui.tasks.data.TaskDatabase
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.projectOverlay
import com.qinghui.tasks.data.parseProjectTags
import com.qinghui.tasks.data.toJsonArray
import org.json.JSONArray
import org.json.JSONObject

class TaskProjectStore(context: Context) {
    private val appContext = context.applicationContext
    private val preferences = appContext.getSharedPreferences("task_projects", Context.MODE_PRIVATE)

    fun all(): List<TaskProject> = TaskDatabase(appContext).use { it.organizer().projectOverlay(legacy()) }

    internal fun legacy(): List<TaskProject> = runCatching {
        val saved = preferences.getString(KEY_PROJECTS, null) ?: return TaskProject.defaultProjects
        parse(JSONArray(saved)).ifEmpty { TaskProject.defaultProjects }
    }.getOrDefault(TaskProject.defaultProjects)

    fun hasSaved(): Boolean = preferences.contains(KEY_PROJECTS)

    fun save(projects: List<TaskProject>) {
        val encoded = JSONArray().apply {
            projects.forEach { project ->
                put(
                    JSONObject()
                        .put("id", project.id)
                        .put("name", project.name)
                        .put("color", project.color)
                        .put("sort", project.sort)
                        .put("folderId", project.folderId)
                        .put("tags", project.tags.toJsonArray())
                        .put("modifiedAt", project.modifiedAt)
                        .put("archived", project.archived),
                )
            }
        }
        preferences.edit().putString(KEY_PROJECTS, encoded.toString()).apply()
    }

    internal fun savePresentation(project: TaskProject) {
        val existing = legacy().associateBy { it.id }.toMutableMap()
        existing[project.id] = project.copy(tags = existing[project.id]?.tags.orEmpty())
        save(existing.values.toList())
    }

    private fun parse(array: JSONArray): List<TaskProject> = buildList {
        for (index in 0 until array.length()) {
            val raw = array.optJSONObject(index) ?: continue
            val id = raw.optString("id", "").takeUnless { it == "null" }.orEmpty()
            if (id.isBlank()) continue
            val name = raw.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id }
            val color = raw.optString("color", "#5479D4").takeUnless { it == "null" }.orEmpty().ifBlank { "#5479D4" }
            add(
                TaskProject(
                    id = id,
                    name = name,
                    color = color,
                    sort = raw.optInt("sort", 0),
                    folderId = raw.optString("folderId", "").takeUnless { it == "null" }.orEmpty(),
                    tags = parseProjectTags(raw.optJSONArray("tags")),
                    modifiedAt = raw.optLong("modifiedAt", 0L),
                    archived = raw.optBoolean("archived", false),
                ),
            )
        }
    }.ensureInbox()

    private fun List<TaskProject>.ensureInbox(): List<TaskProject> =
        if (any { it.id == "inbox" }) this else this + TaskProject.defaultProjects

    private companion object {
        const val KEY_PROJECTS = "projects_json"
    }
}
