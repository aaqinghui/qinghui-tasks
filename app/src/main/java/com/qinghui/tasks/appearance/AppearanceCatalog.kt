package com.qinghui.tasks.appearance

import android.content.Context
import com.google.gson.JsonObject
import com.google.gson.JsonParser

internal data class AppearanceLayout(val label: String, val choices: Map<String, String>)
internal data class AppearanceScene(val label: String, val page: String, val slots: Map<String, String>)

internal class AppearanceTokens(
    val roleRadius: Map<String, Int>,
    val compactReduction: Int,
    val rhythmGap: Map<String, Int>,
) {
    fun radius(role: String, preset: String, explicit: Int? = null): Int =
        explicit ?: (roleRadius.getValue(role) - if (preset == "compact") compactReduction else 0).coerceAtLeast(0)

    fun gap(preset: String, explicit: AppearanceRhythm? = null): Int =
        rhythmGap.getValue((explicit ?: if (preset == "compact") AppearanceRhythm.Compact else AppearanceRhythm.Regular).id)
}

internal class AppearanceCatalog private constructor(
    val defaultPreset: String,
    val tokens: AppearanceTokens,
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
            fun asset(name: String) = context.assets.open(name).bufferedReader(Charsets.UTF_8).use { it.readText() }
            cached ?: fromJson(asset("layout-v2.json"), asset("appearance-tokens.json")).also { cached = it }
        }

        private fun JsonObject.labels(): Map<String, String> = asMap().mapValues { it.value.asString }

        fun fromJson(text: String, tokensText: String): AppearanceCatalog {
            val root = JsonParser.parseString(text).asJsonObject
            check(root["version"].asInt == 2)
            val tokens = JsonParser.parseString(tokensText).asJsonObject.getAsJsonObject("appearanceV2")
            val roles = root.getAsJsonObject("roles").labels()
            val radii = tokens.getAsJsonObject("roleRadius").asMap().mapValues { it.value.asInt }
            val gaps = tokens.getAsJsonObject("rhythmGap").asMap().mapValues { it.value.asInt }
            check(radii.keys == roles.keys && gaps.keys == AppearanceRhythm.entries.map { it.id }.toSet())
            return AppearanceCatalog(
                defaultPreset = root["defaultPreset"].asString,
                tokens = AppearanceTokens(radii, tokens["compactRadiusReduction"].asInt, gaps),
                presets = root.getAsJsonObject("presets").asMap().mapValues { it.value.asJsonObject.labels() },
                roles = roles,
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
