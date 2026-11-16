package com.qinghui.tasks

import android.content.Context
import com.qinghui.tasks.data.ProjectTag
import com.qinghui.tasks.data.Task
import com.qinghui.tasks.data.TaskCategory
import com.qinghui.tasks.data.TaskChecklistItem
import com.qinghui.tasks.data.TaskChecklistItems
import com.qinghui.tasks.data.TaskPriority
import com.qinghui.tasks.data.TaskProject
import com.qinghui.tasks.data.TaskTagIds
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

internal data class QhParityFixture(
    val version: Int,
    val projects: List<TaskProject>,
    val categories: List<TaskCategory>,
    val tasks: List<Task>,
    val screens: Map<String, List<String>>,
) {
    fun tasksForScreen(screen: String): List<Task> {
        val ids = screens[screen] ?: error("fixture screen '$screen' is missing")
        val tasksById = tasks.associateBy(Task::id)
        return ids.map { id ->
            tasksById[id] ?: error("fixture screen '$screen' references unknown task '$id'")
        }
    }

    fun firstTaskIdForScreen(screen: String): String? = screens[screen]?.firstOrNull()

    companion object {
        const val ASSET_NAME = "qh_parity_fixtures.json"

        fun load(context: Context, baseDate: LocalDate): QhParityFixture {
            val raw = context.assets.open(ASSET_NAME).bufferedReader().use { it.readText() }
            val json = JSONObject(raw)
            val version = json.optInt("version", 0)
            require(version > 0) { "fixture version must be positive" }
            require(json.optString("dateStrategy") == "relative") {
                "unsupported fixture dateStrategy"
            }
            require(json.optString("baseDate") == "today") {
                "unsupported fixture baseDate"
            }
            return QhParityFixture(
                version = version,
                projects = json.requiredArray("projects").mapObjects(::parseProject),
                categories = json.requiredArray("categories").mapObjects(::parseCategory),
                tasks = json.requiredArray("tasks").mapObjects { parseTask(it, baseDate) },
                screens = json.requiredObject("screens").keys().asSequence().associateWith { screen ->
                    json.getJSONObject("screens").requiredArray(screen).strings()
                },
            )
        }

        private fun parseProject(json: JSONObject): TaskProject = TaskProject(
            id = json.requiredString("id"),
            name = json.requiredString("name"),
            color = json.requiredString("color"),
            sort = json.optInt("sort", 0),
            tags = json.optJSONArray("tags")?.mapObjects(::parseTag).orEmpty(),
        )

        private fun parseTag(json: JSONObject): ProjectTag = ProjectTag(
            id = json.requiredString("id"),
            name = json.requiredString("name"),
            color = json.optString("color", "#5479D4"),
        )

        private fun parseCategory(json: JSONObject): TaskCategory = TaskCategory(
            id = json.requiredString("id"),
            name = json.requiredString("name"),
            color = json.requiredString("color"),
            icon = json.optString("icon", ""),
        )

        private fun parseTask(json: JSONObject, baseDate: LocalDate): Task {
            val checklist = json.optJSONArray("checklist")?.mapObjects { item ->
                TaskChecklistItem(
                    id = item.optionalString("id"),
                    title = item.requiredString("title"),
                    completed = item.optBoolean("completed", false),
                )
            }.orEmpty()
            val dueOffset = if (json.isNull("dueOffsetDays")) {
                null
            } else {
                json.optInt("dueOffsetDays")
            }
            return Task(
                id = json.requiredString("id"),
                title = json.requiredString("title"),
                note = json.optString("note", ""),
                projectId = json.requiredString("projectId"),
                categoryId = json.requiredString("categoryId"),
                tagIdsJson = TaskTagIds.encode(
                    json.optJSONArray("tagIds")?.strings().orEmpty(),
                ),
                dueDate = dueOffset?.let { baseDate.plusDays(it.toLong()).toString() }.orEmpty(),
                dueTime = json.optString("time", ""),
                priority = TaskPriority.fromWire(json.optString("priority", "none")),
                completed = json.optBoolean("completed", false),
                checklistItemsJson = TaskChecklistItems.encode(checklist),
                repeatJson = json.optJSONObject("repeat")?.toString().orEmpty(),
                url = json.optString("url", ""),
            )
        }
    }
}

private fun JSONObject.requiredObject(name: String): JSONObject =
    optJSONObject(name) ?: error("fixture field '$name' must be an object")

private fun JSONObject.requiredArray(name: String): JSONArray =
    optJSONArray(name) ?: error("fixture field '$name' must be an array")

private fun JSONObject.requiredString(name: String): String =
    optString(name, "").trim().ifBlank { error("fixture field '$name' must be a non-empty string") }

private fun JSONObject.optionalString(name: String): String = optString(name, "").trim()

private fun JSONArray.strings(): List<String> = buildList {
    for (index in 0 until length()) {
        val value = optString(index, "").trim()
        if (value.isNotBlank()) add(value)
    }
}

private fun <T> JSONArray.mapObjects(transform: (JSONObject) -> T): List<T> = buildList {
    for (index in 0 until length()) {
        val item = optJSONObject(index) ?: error("fixture array item $index must be an object")
        add(transform(item))
    }
}
