package com.qinghui.tasks.data

import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

data class ProjectTag(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val color: String = "#5479D4",
)

internal enum class ManagedTagSave { Saved, Unchanged, Duplicate, Unavailable }

object TaskTagIds {
    fun decode(raw: String): List<String> = runCatching {
        // Stored ids may be plain strings or objects with an `id` field from older payloads;
        // duplicates are dropped so tag membership stays a set.
        val array = JSONArray(raw)
        buildList {
            for (index in 0 until array.length()) {
                val value = when (val item = array.opt(index)) {
                    is String -> item
                    is JSONObject -> item.optString("id", "")
                    else -> ""
                }.trim()
                if (value.isNotBlank() && value !in this) add(value)
            }
        }
    }.getOrDefault(emptyList())

    fun encode(ids: List<String>): String = if (ids.isEmpty()) "" else JSONArray().apply {
        ids.map(String::trim).filter(String::isNotBlank).distinct().forEach(::put)
    }.toString()
}

fun ProjectTag.toJson(): JSONObject = JSONObject()
    .put("id", id)
    .put("name", name)
    .put("color", color)

fun parseProjectTags(array: JSONArray?): List<ProjectTag> = buildList {
    if (array == null) return@buildList
    // Legacy project JSON stored tags as plain names; derive a stable id from the name so merges
    // stay deterministic, and give those name-only rows the legacy blue.
    for (index in 0 until array.length()) {
        when (val item = array.opt(index)) {
            is JSONObject -> {
                val name = item.optString("name", "").trim()
                val id = item.optString("id", "").trim().ifBlank { "legacy_${name.hashCode()}" }
                if (name.isNotBlank()) {
                    add(ProjectTag(id, name, item.optString("color", "#5479D4").ifBlank { "#5479D4" }))
                }
            }
            is String -> {
                val name = item.trim()
                if (name.isNotBlank()) add(ProjectTag("legacy_${name.hashCode()}", name, "#3498db"))
            }
        }
    }
}.distinctBy { it.id }

fun List<ProjectTag>.toJsonArray(): JSONArray = JSONArray().apply { forEach { put(it.toJson()) } }
