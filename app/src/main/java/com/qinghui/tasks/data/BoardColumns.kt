package com.qinghui.tasks.data

import org.json.JSONArray
import org.json.JSONObject

internal fun List<TaskKanbanStatus>.boardData(): JSONObject = JSONObject().put("columns", JSONArray().apply {
    sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id }).forEach { column ->
        put(JSONObject().put("id", column.id).put("name", column.name).put("color", column.color)
            .put("sort", column.sort).put("isFixed", column.isFixed).apply {
                if (column.icon.isNotBlank()) put("icon", column.icon)
            })
    }
})

internal fun JSONArray.readKanbanStatuses(projectId: String? = null): List<TaskKanbanStatus> = buildList {
    for (index in 0 until length()) {
        val raw = optJSONObject(index) ?: continue
        val id = raw.optString("id").takeIf { it.isNotBlank() && it != "null" } ?: continue
        add(TaskKanbanStatus(
            id = id,
            name = raw.optString("name", id).takeUnless { it == "null" }.orEmpty().ifBlank { id },
            color = raw.optString("color", "#5479D4").takeUnless { it == "null" }.orEmpty().ifBlank { "#5479D4" },
            icon = raw.optString("icon").takeUnless { it == "null" }.orEmpty(),
            isFixed = raw.optBoolean("isFixed", false),
            sort = raw.optInt("sort", index * 10),
            projectId = projectId ?: raw.optString("projectId").takeUnless { it == "null" }.orEmpty(),
        ))
    }
}.distinctBy { it.projectId to it.id }.sortedWith(compareBy<TaskKanbanStatus> { it.sort }.thenBy { it.id })

internal fun OrganizerStore.boardColumnOverlay(legacy: List<TaskKanbanStatus>): List<TaskKanbanStatus> {
    // Board columns are stored as one organizer row per project; a configured project replaces
    // its legacy metadata columns entirely, while unconfigured projects keep the old rows.
    val rows = rows(OrganizerKind.BoardColumns)
    if (rows.isEmpty()) return legacy
    val configured = rows.mapTo(hashSetOf()) { it.key.id }
    return legacy.filterNot { it.projectId in configured } + rows.flatMap { row ->
        row.data.optJSONArray("columns")?.readKanbanStatuses(row.key.id).orEmpty()
    }
}
