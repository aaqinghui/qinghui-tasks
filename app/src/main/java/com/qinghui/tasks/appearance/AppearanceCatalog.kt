package com.qinghui.tasks.appearance

import android.content.Context
import com.google.gson.JsonObject
import com.google.gson.JsonParser

internal data class AppearanceLayout(val label: String, val choices: Map<String, String>)
internal data class AppearanceScene(val label: String, val page: String, val slots: Map<String, String>)

internal class AppearanceCatalog private constructor(
    val defaultPreset: String,
    val presets: Map<String, Map<String, String>>,
    val roles: Map<String, String>,
    val layouts: Map<String, AppearanceLayout>,
    val pages: Map<String, String>,
    val scenes: Map<String, AppearanceScene>,
    private val presetOrders: Map<String, Map<String, List<String>>>,
) {
    fun order(preset: String, scene: String): List<String> =
        presetOrders[preset]?.get(scene) ?: scenes.getValue(scene).slots.keys.toList()

    companion object {
        @Volatile
        private var cached: AppearanceCatalog? = null

        fun get(context: Context): AppearanceCatalog = cached ?: synchronized(this) {
            cached ?: context.assets.open("layout-v2.json").bufferedReader(Charsets.UTF_8).use {
                fromJson(it.readText())
            }.also { cached = it }
        }

        private fun JsonObject.labels(): Map<String, String> = asMap().mapValues { it.value.asString }

        fun fromJson(text: String): AppearanceCatalog {
            val root = JsonParser.parseString(text).asJsonObject
            check(root["version"].asInt == 2)
            return AppearanceCatalog(
                defaultPreset = root["defaultPreset"].asString,
                presets = root.getAsJsonObject("presets").asMap().mapValues { it.value.asJsonObject.labels() },
                roles = root.getAsJsonObject("roles").labels(),
                layouts = root.getAsJsonObject("layouts").asMap().mapValues { (_, value) ->
                    val layout = value.asJsonObject
                    AppearanceLayout(layout["label"].asString, layout.getAsJsonObject("choices").labels())
                },
                pages = root.getAsJsonObject("pages").labels(),
                scenes = root.getAsJsonObject("scenes").asMap().mapValues { (_, value) ->
                    val scene = value.asJsonObject
                    AppearanceScene(scene["label"].asString, scene["page"].asString, scene.getAsJsonObject("slots").labels())
                },
                presetOrders = root.getAsJsonObject("presetOrders").asMap().mapValues { (_, value) ->
                    value.asJsonObject.asMap().mapValues { (_, order) -> order.asJsonArray.map { it.asString } }
                },
            )
        }
    }
}
