package com.qinghui.tasks.agent

import org.json.JSONArray
import org.json.JSONObject

/** One model the user explicitly added to a provider profile. */
data class AgentModelEntry(
    val id: String,
    val name: String = "",
) {
    val displayName: String get() = name.trim().ifBlank { id }
}

/**
 * A user-created provider entry. [preset] selects the platform factory; [name] is the
 * user-visible provider name and may differ from the preset name.
 */
data class AgentProviderProfile(
    val id: String,
    val preset: String,
    val name: String,
    val api: String,
    val baseUrl: String,
    val enabled: Boolean = true,
    val models: List<AgentModelEntry> = emptyList(),
    val selectedModel: String = "",
) {
    fun model(id: String): AgentModelEntry? = models.firstOrNull { it.id == id }
}

/**
 * Pure profile list rules shared by the settings pages and local tests.
 *
 * The list only contains providers the user added. Presets are templates used when adding,
 * never rows in the list by themselves.
 */
object AgentProviderProfileLogic {
    const val NAME_MAX_LENGTH = 30
    const val MODEL_ID_MAX_LENGTH = 100

    fun decode(raw: String?): List<AgentProviderProfile> {
        if (raw.isNullOrBlank()) return emptyList()
        val array = runCatching { JSONArray(raw) }.getOrNull() ?: return emptyList()
        val profiles = ArrayList<AgentProviderProfile>(array.length())
        val seen = HashSet<String>()
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val id = item.optString("id").trim()
            if (id.isEmpty() || !seen.add(id)) continue
            // Older rows may name a provider that is no longer known; keep them editable as custom.
            val preset = AgentProviderRegistry.normalizeProvider(item.optString("preset"))
                ?: "custom"
            val api = AgentProviderRegistry.normalizeApi(preset, item.optString("api"))
            val name = item.optString("name").trim().ifBlank {
                AgentProviderRegistry.name(preset)
            }
            val baseUrl = item.optString("baseUrl").trim().ifBlank {
                AgentProviderRegistry.defaultBaseUrl(preset, api)
            }
            val models = decodeModels(item.optJSONArray("models"))
            // A selected model must exist in this profile; otherwise the editor starts unselected.
            val selected = item.optString("model").trim()
                .takeIf { candidate -> models.any { it.id == candidate } }
                .orEmpty()
            profiles += AgentProviderProfile(
                id = id,
                preset = preset,
                name = name,
                api = api,
                baseUrl = baseUrl,
                enabled = item.optBoolean("enabled", true),
                models = models,
                selectedModel = selected,
            )
        }
        return profiles
    }

    fun encode(profiles: List<AgentProviderProfile>): String {
        val array = JSONArray()
        profiles.forEach { profile ->
            val models = JSONArray()
            profile.models.forEach { model ->
                models.put(
                    JSONObject()
                        .put("id", model.id)
                        .put("name", model.name),
                )
            }
            array.put(
                JSONObject()
                    .put("id", profile.id)
                    .put("preset", profile.preset)
                    .put("name", profile.name)
                    .put("api", profile.api)
                    .put("baseUrl", profile.baseUrl)
                    .put("enabled", profile.enabled)
                    .put("models", models)
                    .put("model", profile.selectedModel),
            )
        }
        return array.toString()
    }

    /** First enabled profile wins when the stored active id is gone, so the runtime always has a config. */
    fun active(profiles: List<AgentProviderProfile>, activeId: String): AgentProviderProfile? {
        profiles.firstOrNull { it.id == activeId }?.let { return it }
        return profiles.firstOrNull { it.enabled } ?: profiles.firstOrNull()
    }

    fun uniqueName(profiles: List<AgentProviderProfile>, base: String): String {
        val wanted = base.trim().ifBlank { "提供商" }
        if (profiles.none { it.name.equals(wanted, ignoreCase = true) }) return wanted
        var index = 2
        while (profiles.any { it.name.equals("$wanted $index", ignoreCase = true) }) {
            index += 1
        }
        return "$wanted $index"
    }

    fun normalizeName(value: String): String =
        value.trim().take(NAME_MAX_LENGTH)

    fun normalizeModel(id: String, name: String): AgentModelEntry? {
        val trimmedId = id.trim().take(MODEL_ID_MAX_LENGTH)
        if (trimmedId.isEmpty()) return null
        return AgentModelEntry(trimmedId, name.trim().take(MODEL_ID_MAX_LENGTH))
    }

    fun withModel(profile: AgentProviderProfile, model: AgentModelEntry): AgentProviderProfile {
        val models = (profile.models.filterNot { it.id == model.id } + model)
        val selected = profile.selectedModel.ifBlank { model.id }
        return profile.copy(models = models, selectedModel = selected)
    }

    fun withoutModel(profile: AgentProviderProfile, modelId: String): AgentProviderProfile {
        val models = profile.models.filterNot { it.id == modelId }
        val selected = if (profile.selectedModel == modelId) {
            models.firstOrNull()?.id.orEmpty()
        } else {
            profile.selectedModel
        }
        return profile.copy(models = models, selectedModel = selected)
    }

    fun mergeModels(
        profile: AgentProviderProfile,
        incoming: List<AgentModelEntry>,
    ): AgentProviderProfile {
        val seen = profile.models.map { it.id }.toHashSet()
        val merged = profile.models.toMutableList()
        incoming.forEach { model ->
            val normalized = normalizeModel(model.id, model.name) ?: return@forEach
            if (seen.add(normalized.id)) merged += normalized
        }
        return profile.copy(models = merged)
    }

    /** Enables or disables one profile. The last enabled profile cannot be disabled. */
    fun setEnabled(
        profiles: List<AgentProviderProfile>,
        id: String,
        enabled: Boolean,
    ): List<AgentProviderProfile>? {
        val target = profiles.firstOrNull { it.id == id } ?: return null
        if (!enabled && target.enabled &&
            profiles.count { it.enabled } <= 1
        ) {
            return null
        }
        return profiles.map { if (it.id == id) it.copy(enabled = enabled) else it }
    }

    private fun decodeModels(array: JSONArray?): List<AgentModelEntry> {
        if (array == null) return emptyList()
        val models = ArrayList<AgentModelEntry>(array.length())
        val seen = HashSet<String>()
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val normalized = normalizeModel(
                item.optString("id"),
                item.optString("name"),
            ) ?: continue
            if (seen.add(normalized.id)) models += normalized
        }
        return models
    }
}
