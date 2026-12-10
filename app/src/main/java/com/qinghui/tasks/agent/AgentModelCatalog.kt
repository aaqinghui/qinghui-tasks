package com.qinghui.tasks.agent

import com.qinghui.tasks.interaction.QhControlPolicy

import org.json.JSONArray
import org.json.JSONObject

/*
 * Catalog of providers, protocols and models parsed from the runtime `agentModels` event, plus an
 * offline fallback table so settings stay usable before the runtime is ready.
 *
 * The runtime directory wins for model capabilities; custom models are merged into their provider
 * list and also kept in [AgentModelCatalog.customModels] so the editor can delete them. Parsing
 * never throws. Harmony counterpart: harmony/entry/src/main/ets/agent/AgentModelCatalog.ets.
 */
/** A user-added model row from the local settings, shared with the Pi runtime config. */
data class AgentCustomModel(
    val provider: String,
    val api: String,
    val id: String,
    val name: String = "",
) {
    companion object {
        /**
         * Trims fields, maps unknown providers to `custom`, rejects unknown protocols and
         * removes duplicate provider/api/id rows. The key never enters this structure.
         */
        fun normalize(models: List<AgentCustomModel>): List<AgentCustomModel> {
            val result = ArrayList<AgentCustomModel>(models.size)
            val seen = HashSet<String>()
            for (model in models) {
                val rawProvider = model.provider.trim()
                if (rawProvider.isEmpty()) continue
                val provider = if (AgentProviderRegistry.isKnownProvider(rawProvider)) {
                    rawProvider.lowercase()
                } else {
                    AgentProviderRegistry.CUSTOM
                }
                val api = model.api.trim().lowercase()
                if (api.isEmpty() || api !in AgentProviderRegistry.apiIds) continue
                val id = model.id.trim()
                if (id.isEmpty()) continue
                val key = "$provider\u0000$api\u0000$id"
                if (!seen.add(key)) continue
                result += AgentCustomModel(provider, api, id, model.name.trim())
            }
            return result
        }

        fun fromJson(array: JSONArray?): List<AgentCustomModel> {
            if (array == null) return emptyList()
            val result = ArrayList<AgentCustomModel>(array.length())
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val provider = item.optString("provider").trim()
                val api = item.optString("api").trim()
                val id = item.optString("id").trim()
                if (provider.isEmpty() || api.isEmpty() || id.isEmpty()) continue
                result += AgentCustomModel(provider, api, id, item.optString("name").trim())
            }
            return normalize(result)
        }

        /** Malformed JSON produces an empty list; stored settings must never crash the page. */
        fun fromJson(raw: String?): List<AgentCustomModel> {
            if (raw.isNullOrBlank()) return emptyList()
            val array = runCatching { JSONArray(raw) }.getOrNull() ?: return emptyList()
            return fromJson(array)
        }

        fun toJsonArray(models: List<AgentCustomModel>): JSONArray {
            val array = JSONArray()
            for (model in normalize(models)) {
                array.put(
                    JSONObject()
                        .put("provider", model.provider)
                        .put("api", model.api)
                        .put("id", model.id)
                        .put("name", model.name),
                )
            }
            return array
        }

        fun toJsonString(models: List<AgentCustomModel>): String = toJsonArray(models).toString()
    }
}

/** One model from the runtime directory; capabilities drive the thinking-level picker. */
data class AgentModelInfo(
    val id: String,
    val name: String,
    val api: String,
    val reasoning: Boolean = false,
    val thinkingLevels: List<String> = emptyList(),
    val contextWindow: Long? = null,
    val maxTokens: Long? = null,
)

/** Provider entry with its supported protocols, default base URLs and model list. */
data class AgentProviderInfo(
    val id: String,
    val name: String,
    val apis: List<String> = emptyList(),
    val baseUrls: Map<String, String> = emptyMap(),
    val models: List<AgentModelInfo> = emptyList(),
)

/**
 * Offline provider metadata from the shared settings contract (docs/AGENT_PAGE_OVERHAUL.md 7.2).
 * It keeps the provider/protocol picker usable before the runtime `agentModels` event arrives.
 */
internal object AgentProviderRegistry {
    const val OPENCODE_GO = AgentModelCatalog.PROVIDER_OPENCODE_GO
    const val DEEPSEEK = AgentModelCatalog.PROVIDER_DEEPSEEK
    const val OPENAI = AgentModelCatalog.PROVIDER_OPENAI
    const val ANTHROPIC = AgentModelCatalog.PROVIDER_ANTHROPIC
    const val GOOGLE = AgentModelCatalog.PROVIDER_GOOGLE
    const val CUSTOM = AgentModelCatalog.PROVIDER_CUSTOM

    const val API_COMPLETIONS = AgentModelCatalog.API_COMPLETIONS
    const val API_RESPONSES = AgentModelCatalog.API_RESPONSES
    const val API_MESSAGES = AgentModelCatalog.API_MESSAGES
    const val API_GEMINI = AgentModelCatalog.API_GEMINI

    const val DEFAULT_API = AgentModelCatalog.DEFAULT_API
    const val DEFAULT_THINKING_LEVEL = AgentModelCatalog.DEFAULT_THINKING_LEVEL

    val apiIds: List<String> = listOf(API_COMPLETIONS, API_RESPONSES, API_MESSAGES, API_GEMINI)
    val thinkingLevelOrder: List<String> = listOf(
        "off", "minimal", "low", "medium", "high", "xhigh", "max",
    )

    data class Definition(
        val id: String,
        val name: String,
        val apis: List<String>,
        val baseUrls: Map<String, String>,
    )

    val builtIns: List<Definition> = listOf(
        Definition(
            OPENCODE_GO,
            "OpenCode Go",
            apiIds,
            mapOf(
                API_COMPLETIONS to "https://opencode.ai/inference/go/openai/v1",
                API_RESPONSES to "https://opencode.ai/inference/go/openai/v1",
                API_MESSAGES to "https://opencode.ai/inference/go/anthropic",
                API_GEMINI to "https://opencode.ai/inference/go/google/v1beta",
            ),
        ),
        Definition(
            DEEPSEEK,
            "DeepSeek",
            listOf(API_COMPLETIONS),
            mapOf(API_COMPLETIONS to "https://api.deepseek.com"),
        ),
        Definition(
            OPENAI,
            "OpenAI",
            listOf(API_RESPONSES),
            mapOf(API_RESPONSES to "https://api.openai.com/v1"),
        ),
        Definition(
            ANTHROPIC,
            "Anthropic",
            listOf(API_MESSAGES),
            mapOf(API_MESSAGES to "https://api.anthropic.com"),
        ),
        Definition(
            GOOGLE,
            "Google",
            listOf(API_GEMINI),
            mapOf(API_GEMINI to "https://generativelanguage.googleapis.com/v1beta"),
        ),
        Definition(CUSTOM, "自定义", apiIds, emptyMap()),
    )

    /**
     * Only used to keep the model of a pre-provider configuration selectable while the live
     * directory is unavailable. The runtime catalog remains the source of truth.
     */
    private val builtInModelIds: Map<String, Set<String>> = mapOf(
        OPENCODE_GO to setOf("deepseek-v4.1-flash", "deepseek-v4-pro"),
    )

    private val byId: Map<String, Definition> = builtIns.associateBy { it.id }

    fun find(id: String?): Definition? = byId[id?.trim()?.lowercase()]

    fun isKnownProvider(id: String?): Boolean = find(id) != null

    /** Empty or unknown providers become `custom`, matching the runtime build rule. */
    fun normalizeProvider(raw: String?): String? {
        val value = raw?.trim()?.lowercase().orEmpty()
        if (value.isEmpty()) return null
        return if (value in byId) value else CUSTOM
    }

    fun apis(provider: String): List<String> = find(provider)?.apis.orEmpty()

    fun defaultApi(provider: String): String =
        apis(provider).firstOrNull() ?: DEFAULT_API

    fun supports(provider: String, api: String): Boolean =
        api.trim().lowercase() in apis(provider)

    fun name(provider: String): String =
        find(provider)?.name ?: provider.trim().ifEmpty { CUSTOM }

    fun defaultBaseUrl(provider: String, api: String): String {
        val definition = find(provider) ?: return ""
        return definition.baseUrls[api.trim().lowercase()].orEmpty()
    }

    fun normalizeApi(provider: String, raw: String?): String {
        val value = raw?.trim()?.lowercase().orEmpty()
        return if (value in apis(provider)) value else defaultApi(provider)
    }

    fun inferProvider(baseUrl: String): String {
        val value = baseUrl.trim().lowercase()
        return when {
            value.isEmpty() -> AgentModelCatalog.DEFAULT_PROVIDER
            value.contains("opencode.ai") -> OPENCODE_GO
            value.contains("api.deepseek.com") -> DEEPSEEK
            value.contains("api.openai.com") -> OPENAI
            value.contains("api.anthropic.com") -> ANTHROPIC
            value.contains("generativelanguage.googleapis.com") -> GOOGLE
            else -> CUSTOM
        }
    }

    fun normalizeThinking(raw: String?): String? =
        raw?.trim()?.lowercase()?.takeIf { it in thinkingLevelOrder }

    fun normalizeThinkingOr(raw: String?, fallback: String = DEFAULT_THINKING_LEVEL): String =
        normalizeThinking(raw) ?: normalizeThinking(fallback) ?: DEFAULT_THINKING_LEVEL

    fun isBuiltinModel(provider: String, id: String): Boolean =
        builtInModelIds[provider]?.contains(id) == true
}

/**
 * Parsed `agentModels` directory. Parsing never throws; a malformed event returns null while
 * the offline provider table still answers provider metadata questions through an empty catalog.
 *
 * Custom models are merged into their provider's model list (docs 12.4) and kept in
 * [customModels] so the settings page can still delete them.
 */
class AgentModelCatalog(
    rawProviders: List<AgentProviderInfo> = emptyList(),
    rawCustomModels: List<AgentCustomModel> = emptyList(),
) {
    val customModels: List<AgentCustomModel> = AgentCustomModel.normalize(rawCustomModels)
    val providers: List<AgentProviderInfo> = mergeCustomModels(rawProviders, customModels)
    private val providerMap: Map<String, AgentProviderInfo> =
        providers.associateBy { it.id.trim().lowercase() }

    /** Parsed provider, or the offline definition with an empty model list. */
    fun provider(id: String): AgentProviderInfo? {
        val key = id.trim().lowercase()
        if (key.isEmpty()) return null
        providerMap[key]?.let { return it }
        val definition = AgentProviderRegistry.find(key) ?: return null
        return AgentProviderInfo(
            id = definition.id,
            name = definition.name,
            apis = definition.apis,
            baseUrls = definition.baseUrls,
            models = emptyList(),
        )
    }

    /** Models matching the exact provider/protocol, with custom models appended once. */
    fun models(provider: String, api: String): List<AgentModelInfo> {
        val providerId = provider.trim().lowercase()
        val apiId = api.trim().lowercase()
        if (providerId.isEmpty() || apiId.isEmpty()) return emptyList()
        val result = ArrayList<AgentModelInfo>()
        val seen = HashSet<String>()
        providerMap[providerId]?.models?.forEach { model ->
            if (model.api == apiId && seen.add(model.id)) result += model
        }
        for (custom in customModels) {
            if (custom.provider != providerId || custom.api != apiId) continue
            if (!seen.add(custom.id)) continue
            result += AgentModelInfo(
                id = custom.id,
                name = custom.name.ifBlank { custom.id },
                api = apiId,
                reasoning = false,
                thinkingLevels = listOf("off"),
            )
        }
        return result
    }

    fun find(provider: String, api: String, id: String): AgentModelInfo? {
        val modelId = id.trim()
        if (modelId.isEmpty()) return null
        return models(provider, api).firstOrNull { it.id == modelId }
    }

    /** Case-insensitive match on model id and display name; an empty query returns the list. */
    fun search(provider: String, api: String, query: String): List<AgentModelInfo> {
        val needle = query.trim()
        val models = models(provider, api)
        if (needle.isEmpty()) return models
        return models.filter {
            it.id.contains(needle, ignoreCase = true) || it.name.contains(needle, ignoreCase = true)
        }
    }

    /**
     * Mirrors Pi's `clampThinkingLevel`: exact match first, then the nearest higher supported
     * level, then the nearest lower one. A model without supported levels reports `off`.
     */
    fun clampThinking(level: String, supported: List<String>): String {
        val available = supported
            .mapNotNull { AgentProviderRegistry.normalizeThinking(it) }
            .distinct()
            .sortedBy { AgentProviderRegistry.thinkingLevelOrder.indexOf(it) }
        if (available.isEmpty()) return "off"
        val requested = AgentProviderRegistry.normalizeThinking(level)
            ?: return available.first()
        if (requested in available) return requested
        val requestedIndex = AgentProviderRegistry.thinkingLevelOrder.indexOf(requested)
        for (index in requestedIndex until AgentProviderRegistry.thinkingLevelOrder.size) {
            val candidate = AgentProviderRegistry.thinkingLevelOrder[index]
            if (candidate in available) return candidate
        }
        for (index in requestedIndex - 1 downTo 0) {
            val candidate = AgentProviderRegistry.thinkingLevelOrder[index]
            if (candidate in available) return candidate
        }
        return available.first()
    }

    fun providerName(id: String): String {
        val key = id.trim().lowercase()
        AgentProviderRegistry.find(key)?.let { return it.name }
        return providerMap[key]?.name?.takeIf { it.isNotBlank() } ?: id
    }

    fun defaultBaseUrl(provider: String, api: String): String {
        val providerId = provider.trim().lowercase()
        val apiId = api.trim().lowercase()
        val parsed = providerMap[providerId]?.baseUrls?.get(apiId)
        if (!parsed.isNullOrBlank()) return parsed
        return AgentProviderRegistry.defaultBaseUrl(providerId, apiId)
    }

    fun providerApis(provider: String): List<String> {
        val providerId = provider.trim().lowercase()
        val parsed = providerMap[providerId]?.apis.orEmpty().filter { it.isNotBlank() }
        if (parsed.isNotEmpty()) return parsed.distinct()
        return AgentProviderRegistry.apis(providerId)
    }

    companion object {
        const val PROVIDER_OPENCODE_GO = "opencode-go"
        const val PROVIDER_DEEPSEEK = "deepseek"
        const val PROVIDER_OPENAI = "openai"
        const val PROVIDER_ANTHROPIC = "anthropic"
        const val PROVIDER_GOOGLE = "google"
        const val PROVIDER_CUSTOM = "custom"

        const val API_COMPLETIONS = "openai-completions"
        const val API_RESPONSES = "openai-responses"
        const val API_MESSAGES = "anthropic-messages"
        const val API_GEMINI = "google-generative-ai"

        const val DEFAULT_PROVIDER = QhControlPolicy.agentDefaultProvider
        const val DEFAULT_API = QhControlPolicy.agentDefaultApi
        const val DEFAULT_BASE_URL = QhControlPolicy.agentDefaultBaseUrl
        const val DEFAULT_MODEL = QhControlPolicy.agentDefaultModel
        const val DEFAULT_THINKING_LEVEL = QhControlPolicy.agentDefaultThinking

        val builtInProviderIds: List<String>
            get() = AgentProviderRegistry.builtIns.map { it.id }

        val thinkingLevelOrder: List<String>
            get() = AgentProviderRegistry.thinkingLevelOrder

        /** Returns null only when [json] is blank or is not a JSON object. */
        fun parse(json: String?): AgentModelCatalog? {
            if (json.isNullOrBlank()) return null
            return runCatching {
                val root = JSONObject(json)
                val providerArray = root.optJSONArray("providers") ?: JSONArray()
                val providers = ArrayList<AgentProviderInfo>(providerArray.length())
                for (index in 0 until providerArray.length()) {
                    val item = providerArray.optJSONObject(index) ?: continue
                    val id = item.optString("id").trim().lowercase()
                    if (id.isEmpty()) continue
                    val definition = AgentProviderRegistry.find(id)
                    val apis = item.optJSONArray("apis")?.toStringList().orEmpty()
                    val modelsJson = item.optJSONArray("models") ?: JSONArray()
                    val models = ArrayList<AgentModelInfo>(modelsJson.length())
                    for (modelIndex in 0 until modelsJson.length()) {
                        val modelObject = modelsJson.optJSONObject(modelIndex) ?: continue
                        val modelId = modelObject.optString("id").trim()
                        if (modelId.isEmpty()) continue
                        val reasoning = modelObject.optBoolean("reasoning", false)
                        val parsedLevels = modelObject.optJSONArray("thinkingLevels")
                            ?.toStringList()
                            ?.mapNotNull { AgentProviderRegistry.normalizeThinking(it) }
                            ?.distinct()
                            .orEmpty()
                        val levels = when {
                            !reasoning -> listOf("off")
                            parsedLevels.isNotEmpty() -> parsedLevels
                            else -> AgentProviderRegistry.thinkingLevelOrder
                        }
                        models += AgentModelInfo(
                            id = modelId,
                            name = modelObject.optString("name").trim().ifEmpty { modelId },
                            api = modelObject.optString("api").trim().lowercase()
                                .ifEmpty { AgentProviderRegistry.defaultApi(id) },
                            reasoning = reasoning,
                            thinkingLevels = levels,
                            contextWindow = modelObject.optPositiveLong("contextWindow"),
                            maxTokens = modelObject.optPositiveLong("maxTokens"),
                        )
                    }
                    providers += AgentProviderInfo(
                        id = id,
                        name = item.optString("name").trim()
                            .ifEmpty { definition?.name ?: id },
                        apis = apis.distinct().ifEmpty { definition?.apis.orEmpty() },
                        baseUrls = item.optJSONObject("baseUrls").toStringMap(),
                        models = models,
                    )
                }
                val custom = AgentCustomModel.fromJson(root.optJSONArray("customModels"))
                AgentModelCatalog(providers, custom)
            }.getOrNull()
        }
    }
}

/** Custom models join their provider without replacing a directory entry with the same api/id. */
private fun mergeCustomModels(
    providers: List<AgentProviderInfo>,
    customModels: List<AgentCustomModel>,
): List<AgentProviderInfo> {
    if (customModels.isEmpty()) return providers
    val byProvider = customModels.groupBy { it.provider }
    return providers.map { provider ->
        val extras = byProvider[provider.id.trim().lowercase()].orEmpty()
        if (extras.isEmpty()) return@map provider
        val models = provider.models.toMutableList()
        val seen = models.mapTo(HashSet()) { "${it.api}\u0000${it.id}" }
        extras.forEach { custom ->
            if (seen.add("${custom.api}\u0000${custom.id}")) {
                models += AgentModelInfo(
                    id = custom.id,
                    name = custom.name.ifBlank { custom.id },
                    api = custom.api,
                    reasoning = false,
                    thinkingLevels = listOf("off"),
                )
            }
        }
        provider.copy(models = models)
    }
}

private fun JSONArray.toStringList(): List<String> {
    val result = ArrayList<String>(length())
    for (index in 0 until length()) {
        val value = optString(index).trim()
        if (value.isNotEmpty()) result += value
    }
    return result
}

private fun JSONObject?.toStringMap(): Map<String, String> {
    if (this == null) return emptyMap()
    val result = LinkedHashMap<String, String>()
    val keys = this.keys()
    while (keys.hasNext()) {
        val key = keys.next()
        val value = optString(key).trim()
        if (value.isNotEmpty()) result[key.trim().lowercase()] = value
    }
    return result
}

private fun JSONObject.optPositiveLong(name: String): Long? {
    if (!has(name) || isNull(name)) return null
    val value = optLong(name, 0L)
    return value.takeIf { it > 0L }
}
