package com.qinghui.tasks.agent

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import java.util.TimeZone
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/*
 * Assistant model/provider settings: legacy single-provider keys, provider profiles, encrypted API
 * keys and the tool catalog version. Flat keys live in [AgentConfigKeys] because older builds and
 * the runtime still read them; [syncLegacy] keeps both generations in sync.
 *
 * Raw keys are encrypted with an Android Keystore AES/GCM key; only ciphertext reaches
 * SharedPreferences. Counterpart: harmony/entry/src/main/ets/agent/AgentModelConfigStore.ets;
 * the catalog revision is shared through design/parity/control-policy.json (QhControlPolicy).
 */
/** SharedPreferences keys written by older and current releases. */
internal object AgentConfigKeys {
    const val BASE_URL = "base_url"
    const val MODEL = "model"
    const val SESSION = "session_id"
    const val API_KEY = "api_key"
    const val ENABLED_TOOLS = "enabled_tools"
    const val TOOLS_VERSION = "tools_version"
    const val PROMPT_TEMPLATE = "prompt_template"
    const val PROVIDER = "provider"
    const val API = "api"
    const val KEY_PROVIDER = "key_provider"
    const val THINKING_LEVEL = "thinking_level"
    const val CUSTOM_MODELS = "custom_models"
    const val PROVIDERS = "providers"
    const val ACTIVE_PROVIDER = "active_provider"
    const val PROVIDER_KEYS = "provider_keys"
}

/** Minimal string store so config and prompt logic can be tested without an Android runtime. */
internal interface AgentStringPreferences {
    fun getString(key: String): String?
    fun contains(key: String): Boolean
    fun putString(key: String, value: String)
}

internal class SharedPreferencesStringStore(
    private val preferences: SharedPreferences,
) : AgentStringPreferences {
    override fun getString(key: String): String? = preferences.getString(key, null)

    override fun contains(key: String): Boolean = preferences.contains(key)

    override fun putString(key: String, value: String) {
        preferences.edit().putString(key, value).apply()
    }
}

/** Secret boundary so config logic stays testable without an Android Keystore. */
internal interface AgentSecretCipher {
    fun encrypt(value: String): String
    fun decrypt(value: String?): String?
}

data class AgentModelConfig(
    val baseUrl: String,
    val model: String,
    val apiKey: String,
    val sessionId: String,
    val enabledTools: Set<String>,
    val promptTemplate: String,
    val provider: String = AgentModelCatalog.DEFAULT_PROVIDER,
    val api: String = AgentModelCatalog.DEFAULT_API,
    val keyProvider: String = AgentModelCatalog.DEFAULT_PROVIDER,
    val thinkingLevel: String = AgentModelCatalog.DEFAULT_THINKING_LEVEL,
    val customModels: List<AgentCustomModel> = emptyList(),
)

data class AgentSettingsDraft(
    val baseUrl: String,
    val model: String,
    val hasApiKey: Boolean,
    val enabledTools: Set<String>,
    val promptTemplate: String,
    val provider: String = AgentModelCatalog.DEFAULT_PROVIDER,
    val api: String = AgentModelCatalog.DEFAULT_API,
    val keyProvider: String = AgentModelCatalog.DEFAULT_PROVIDER,
    val thinkingLevel: String = AgentModelCatalog.DEFAULT_THINKING_LEVEL,
    val customModels: List<AgentCustomModel> = emptyList(),
)

/**
 * Model and assistant settings. The API key is encrypted with an Android Keystore AES/GCM key;
 * SharedPreferences only holds the ciphertext. The raw key never enters source or logs.
 *
 * A stored key is bound to the provider it was saved for. [load] and [saveSettings] only use it
 * for that provider, so switching providers cannot silently reuse another provider's key.
 */
class AgentModelConfigStore internal constructor(
    private val preferences: AgentStringPreferences,
    private val cipher: AgentSecretCipher,
) {
    private var migratingProfiles = false

    constructor(context: Context) : this(
        SharedPreferencesStringStore(
            context.applicationContext.getSharedPreferences(STORE_NAME, Context.MODE_PRIVATE),
        ),
        KeystoreAgentCipher(),
    )

    /** Full runtime configuration, or null when the current provider has no usable key. */
    fun load(): AgentModelConfig? {
        val draft = loadDraft()
        // Provider-bound key: switching providers must never reuse another provider's secret.
        val apiKey = readStoredKey()?.takeIf { draft.keyProvider == draft.provider } ?: return null
        val sessionId = preferences.getString(AgentConfigKeys.SESSION)
            ?.takeIf { it.isNotBlank() }
            ?: UUID.randomUUID().toString().also {
                preferences.putString(AgentConfigKeys.SESSION, it)
            }
        return AgentModelConfig(
            baseUrl = draft.baseUrl,
            model = draft.model,
            apiKey = apiKey,
            sessionId = sessionId,
            enabledTools = draft.enabledTools,
            promptTemplate = draft.promptTemplate,
            provider = draft.provider,
            api = draft.api,
            keyProvider = draft.keyProvider,
            thinkingLevel = draft.thinkingLevel,
            customModels = draft.customModels,
        )
    }

    /**
     * Settings for the editor and the runtime config. Reading performs the one-time migration of
     * configurations written before the provider/protocol contract existed.
     */
    fun loadDraft(): AgentSettingsDraft {
        if (!migratingProfiles) {
            ensureProfiles()
        }
        val rawProvider = preferences.getString(AgentConfigKeys.PROVIDER)
        val rawApi = preferences.getString(AgentConfigKeys.API)
        val rawBaseUrl = preferences.getString(AgentConfigKeys.BASE_URL)
        val rawModel = preferences.getString(AgentConfigKeys.MODEL)
        val rawKeyProvider = preferences.getString(AgentConfigKeys.KEY_PROVIDER)
        val rawThinking = preferences.getString(AgentConfigKeys.THINKING_LEVEL)
        val hasCustomModels = preferences.contains(AgentConfigKeys.CUSTOM_MODELS)

        val provider = AgentProviderRegistry.normalizeProvider(rawProvider)
            ?: rawBaseUrl?.takeIf { it.isNotBlank() }
                ?.let { AgentProviderRegistry.inferProvider(it) }
            ?: AgentModelCatalog.DEFAULT_PROVIDER
        val api = AgentProviderRegistry.normalizeApi(provider, rawApi)
        val baseUrl = rawBaseUrl?.trim().orEmpty()
            .ifBlank { AgentProviderRegistry.defaultBaseUrl(provider, api) }
        val model = rawModel?.trim().orEmpty()
            .ifBlank { AgentModelCatalog.DEFAULT_MODEL }
        val keyProvider = rawKeyProvider
            ?.trim()
            ?.takeIf { it.isNotBlank() }
            ?.let { if (AgentProviderRegistry.isKnownProvider(it)) it.lowercase() else it }
            ?: provider
        val thinkingLevel = AgentProviderRegistry.normalizeThinkingOr(rawThinking)

        var customModels = AgentCustomModel.fromJson(
            preferences.getString(AgentConfigKeys.CUSTOM_MODELS),
        )
        // A pre-provider configuration cannot be checked against the live directory, so keep its
        // current model selectable as a custom model. Known built-in ids stay out of the list.
        val legacy = rawProvider.isNullOrBlank() || rawApi.isNullOrBlank()
        if (legacy &&
            !AgentProviderRegistry.isBuiltinModel(provider, model) &&
            customModels.none { it.provider == provider && it.api == api && it.id == model }
        ) {
            customModels = AgentCustomModel.normalize(
                customModels + AgentCustomModel(provider, api, model, model),
            )
        }

        val changed = rawProvider.isNullOrBlank() || rawApi.isNullOrBlank() ||
            rawBaseUrl.isNullOrBlank() || rawModel.isNullOrBlank() ||
            rawKeyProvider.isNullOrBlank() || rawThinking.isNullOrBlank() || !hasCustomModels
        if (changed) {
            preferences.putString(AgentConfigKeys.PROVIDER, provider)
            preferences.putString(AgentConfigKeys.API, api)
            preferences.putString(AgentConfigKeys.BASE_URL, baseUrl)
            preferences.putString(AgentConfigKeys.MODEL, model)
            preferences.putString(AgentConfigKeys.KEY_PROVIDER, keyProvider)
            preferences.putString(AgentConfigKeys.THINKING_LEVEL, thinkingLevel)
            preferences.putString(
                AgentConfigKeys.CUSTOM_MODELS,
                AgentCustomModel.toJsonString(customModels),
            )
        }

        return AgentSettingsDraft(
            baseUrl = baseUrl,
            model = model,
            hasApiKey = readStoredKey() != null && keyProvider == provider,
            enabledTools = readEnabledTools(),
            promptTemplate = preferences.getString(AgentConfigKeys.PROMPT_TEMPLATE).orEmpty(),
            provider = provider,
            api = api,
            keyProvider = keyProvider,
            thinkingLevel = thinkingLevel,
            customModels = customModels,
        )
    }

    /** Whether any provider has a stored key. */
    fun hasStoredKey(): Boolean = readStoredKey() != null

    /** User-created provider profiles, in creation order. */
    fun profiles(): List<AgentProviderProfile> {
        ensureProfiles()
        return AgentProviderProfileLogic.decode(
            preferences.getString(AgentConfigKeys.PROVIDERS),
        )
    }

    fun activeProfileId(): String {
        ensureProfiles()
        val stored = preferences.getString(AgentConfigKeys.ACTIVE_PROVIDER).orEmpty()
        val all = profiles()
        val active = AgentProviderProfileLogic.active(all, stored)
        if (active != null && active.id != stored) {
            preferences.putString(AgentConfigKeys.ACTIVE_PROVIDER, active.id)
        }
        return active?.id.orEmpty()
    }

    fun activeProfile(): AgentProviderProfile? {
        val all = profiles()
        return AgentProviderProfileLogic.active(all, activeProfileId())
    }

    fun profile(profileId: String): AgentProviderProfile? =
        profiles().firstOrNull { it.id == profileId }

    fun hasKeyForProfile(profileId: String): Boolean =
        providerKeyCipher(profileId) != null

    fun profileKey(profileId: String): String? {
        val cipherText = providerKeyCipher(profileId) ?: return null
        return runCatching { cipher.decrypt(cipherText) }.getOrNull()?.takeIf { it.isNotBlank() }
    }

    /** Adds a provider from a preset or custom template and makes it active. */
    fun addProvider(preset: String, api: String, name: String): AgentProviderProfile? {
        ensureProfiles()
        val normalizedPreset = AgentProviderRegistry.normalizeProvider(preset) ?: return null
        val normalizedApi = AgentProviderRegistry.normalizeApi(normalizedPreset, api)
        val all = profiles()
        val profile = AgentProviderProfile(
            id = "profile-${UUID.randomUUID()}",
            preset = normalizedPreset,
            name = AgentProviderProfileLogic.uniqueName(
                all,
                AgentProviderProfileLogic.normalizeName(name).ifBlank {
                    AgentProviderRegistry.name(normalizedPreset)
                },
            ),
            api = normalizedApi,
            baseUrl = AgentProviderRegistry.defaultBaseUrl(normalizedPreset, normalizedApi),
            enabled = true,
        )
        writeProfiles(all + profile, profile.id)
        syncLegacy(profile)
        return profile
    }

    /**
     * Saves the editable fields of one provider. A blank [apiKey] keeps the stored key.
     * Returns false for invalid names/URLs, unsupported protocols or a missing model.
     */
    fun updateProvider(
        profileId: String,
        name: String,
        api: String,
        baseUrl: String,
        model: String,
        models: List<AgentModelEntry>,
        apiKey: String,
    ): Boolean {
        ensureProfiles()
        val all = profiles()
        val existing = all.firstOrNull { it.id == profileId } ?: return false
        val normalizedName = AgentProviderProfileLogic.normalizeName(name)
        if (normalizedName.isEmpty()) return false
        val normalizedApi = AgentProviderRegistry.normalizeApi(existing.preset, api)
        val normalizedUrl = baseUrl.trim()
        val scheme = normalizedUrl.lowercase()
        if (!scheme.startsWith("http://") && !scheme.startsWith("https://")) return false
        val cleanModels = models.mapNotNull {
            AgentProviderProfileLogic.normalizeModel(it.id, it.name)
        }.distinctBy { it.id }
        if (cleanModels.isEmpty()) return false
        val selected = model.trim().takeIf { candidate ->
            cleanModels.any { it.id == candidate }
        } ?: cleanModels.first().id
        val updated = existing.copy(
            name = normalizedName,
            api = normalizedApi,
            baseUrl = normalizedUrl,
            models = cleanModels,
            selectedModel = selected,
        )
        val key = apiKey.trim()
        if (key.isNotEmpty()) {
            if (!saveKeyForProfile(profileId, key)) return false
        }
        if (!hasKeyForProfile(profileId)) return false
        writeProfiles(all.map { if (it.id == profileId) updated else it }, activeProfileId())
        if (profileId == activeProfileId()) syncLegacy(updated)
        return true
    }

    fun setProviderEnabled(profileId: String, enabled: Boolean): Boolean {
        ensureProfiles()
        val all = profiles()
        val next = AgentProviderProfileLogic.setEnabled(all, profileId, enabled) ?: return false
        val active = activeProfileId()
        val nextActive = if (enabled) {
            active
        } else if (active == profileId) {
            next.firstOrNull { it.enabled }?.id.orEmpty()
        } else {
            active
        }
        writeProfiles(next, nextActive)
        next.firstOrNull { it.id == nextActive }?.let(::syncLegacy)
        return true
    }

    /** Makes [profileId] active; returns false when the profile does not exist. */
    fun selectProvider(profileId: String): Boolean {
        ensureProfiles()
        val all = profiles()
        val profile = all.firstOrNull { it.id == profileId } ?: return false
        if (!profile.enabled) return false
        writeProfiles(all, profile.id)
        syncLegacy(profile)
        return true
    }

    fun addModelToProvider(profileId: String, modelId: String, name: String): Boolean {
        val model = AgentProviderProfileLogic.normalizeModel(modelId, name) ?: return false
        return mutateProfile(profileId) { profile ->
            if (profile.models.any { it.id == model.id }) {
                null
            } else {
                AgentProviderProfileLogic.withModel(profile, model)
            }
        }
    }

    fun removeModelFromProvider(profileId: String, modelId: String): Boolean =
        mutateProfile(profileId) { profile ->
            if (profile.models.none { it.id == modelId }) {
                null
            } else {
                AgentProviderProfileLogic.withoutModel(profile, modelId)
            }
        }

    fun selectModel(profileId: String, modelId: String): Boolean =
        mutateProfile(profileId) { profile ->
            val target = profile.models.firstOrNull { it.id == modelId } ?: return@mutateProfile null
            profile.copy(selectedModel = target.id)
        }

    /** Adds fetched models without changing the current selection. Returns how many were new. */
    fun mergeRemoteModels(profileId: String, models: List<AgentModelEntry>): Int {
        ensureProfiles()
        val all = profiles()
        val existing = all.firstOrNull { it.id == profileId } ?: return 0
        val merged = AgentProviderProfileLogic.mergeModels(existing, models)
        val added = merged.models.size - existing.models.size
        if (added <= 0) return 0
        writeProfiles(all.map { if (it.id == profileId) merged else it }, activeProfileId())
        if (profileId == activeProfileId()) syncLegacy(merged)
        return added
    }

    private fun mutateProfile(
        profileId: String,
        transform: (AgentProviderProfile) -> AgentProviderProfile?,
    ): Boolean {
        ensureProfiles()
        val all = profiles()
        val existing = all.firstOrNull { it.id == profileId } ?: return false
        val updated = transform(existing) ?: return false
        writeProfiles(all.map { if (it.id == profileId) updated else it }, activeProfileId())
        if (profileId == activeProfileId()) syncLegacy(updated)
        return true
    }

    private fun writeProfiles(profiles: List<AgentProviderProfile>, activeId: String) {
        preferences.putString(AgentConfigKeys.PROVIDERS, AgentProviderProfileLogic.encode(profiles))
        preferences.putString(AgentConfigKeys.ACTIVE_PROVIDER, activeId)
    }

    /**
     * Keeps the pre-profile keys usable for the runtime and for older readers. The active
     * profile is mirrored into provider/api/base_url/model/key_provider/api_key.
     */
    private fun syncLegacy(profile: AgentProviderProfile) {
        val models = profile.models.map {
            AgentCustomModel(profile.preset, profile.api, it.id, it.name)
        }
        preferences.putString(AgentConfigKeys.PROVIDER, profile.preset)
        preferences.putString(AgentConfigKeys.API, profile.api)
        preferences.putString(AgentConfigKeys.BASE_URL, profile.baseUrl)
        preferences.putString(AgentConfigKeys.MODEL, profile.selectedModel)
        preferences.putString(AgentConfigKeys.KEY_PROVIDER, profile.preset)
        preferences.putString(
            AgentConfigKeys.CUSTOM_MODELS,
            AgentCustomModel.toJsonString(models),
        )
        preferences.putString(
            AgentConfigKeys.API_KEY,
            providerKeyCipher(profile.id).orEmpty(),
        )
        preferences.putString(AgentConfigKeys.ACTIVE_PROVIDER, profile.id)
    }

    private fun ensureProfiles() {
        if (preferences.contains(AgentConfigKeys.PROVIDERS)) return
        // A brand-new install has no provider configuration and must start with an empty
        // provider list. Only migrate when a legacy single-provider configuration exists.
        val hasLegacyConfig = preferences.contains(AgentConfigKeys.PROVIDER) ||
            preferences.contains(AgentConfigKeys.API) ||
            preferences.contains(AgentConfigKeys.BASE_URL) ||
            preferences.contains(AgentConfigKeys.MODEL) ||
            preferences.contains(AgentConfigKeys.KEY_PROVIDER) ||
            preferences.contains(AgentConfigKeys.CUSTOM_MODELS) ||
            preferences.contains(AgentConfigKeys.THINKING_LEVEL) ||
            readStoredKey() != null
        if (!hasLegacyConfig) {
            // Brand-new installs start with no provider; the migration below must not invent one.
            preferences.putString(AgentConfigKeys.PROVIDERS, "[]")
            preferences.putString(AgentConfigKeys.ACTIVE_PROVIDER, "")
            preferences.putString(AgentConfigKeys.PROVIDER_KEYS, "{}")
            return
        }
        migratingProfiles = true
        // Re-entrancy guard: loadDraft() calls ensureProfiles(), and we are already inside it.
        val draft = try {
            loadDraft()
        } finally {
            migratingProfiles = false
        }
        val profileId = "profile-${UUID.randomUUID()}"
        val models = LinkedHashMap<String, AgentModelEntry>()
        draft.customModels
            .filter { it.provider == draft.provider && it.api == draft.api }
            .forEach { custom ->
                models.putIfAbsent(
                    custom.id,
                    AgentModelEntry(custom.id, custom.name.ifBlank { custom.id }),
                )
            }
        if (draft.model.isNotBlank()) {
            models.putIfAbsent(draft.model, AgentModelEntry(draft.model, draft.model))
        }
        val profile = AgentProviderProfile(
            id = profileId,
            preset = draft.provider,
            name = AgentProviderRegistry.name(draft.provider),
            api = draft.api,
            baseUrl = draft.baseUrl,
            enabled = true,
            models = models.values.toList(),
            selectedModel = draft.model,
        )
        preferences.putString(
            AgentConfigKeys.PROVIDERS,
            AgentProviderProfileLogic.encode(listOf(profile)),
        )
        preferences.putString(AgentConfigKeys.ACTIVE_PROVIDER, profileId)
        val keys = JSONObject()
        if (draft.hasApiKey) {
            preferences.getString(AgentConfigKeys.API_KEY)
                ?.takeIf { it.isNotBlank() }
                ?.let { keys.put(profileId, it) }
        }
        preferences.putString(AgentConfigKeys.PROVIDER_KEYS, keys.toString())
    }

    private fun providerKeyCipher(profileId: String): String? {
        val raw = preferences.getString(AgentConfigKeys.PROVIDER_KEYS) ?: return null
        val keys = runCatching { JSONObject(raw) }.getOrNull() ?: return null
        return keys.optString(profileId).takeIf { it.isNotBlank() }
    }

    private fun saveKeyForProfile(profileId: String, key: String): Boolean {
        val encrypted = runCatching { cipher.encrypt(key) }.getOrNull() ?: return false
        val raw = preferences.getString(AgentConfigKeys.PROVIDER_KEYS)
        val keys = runCatching { JSONObject(raw.orEmpty()) }.getOrElse { JSONObject() }
        keys.put(profileId, encrypted)
        preferences.putString(AgentConfigKeys.PROVIDER_KEYS, keys.toString())
        return true
    }

    /** Whether the stored key belongs to [provider] and may be used for it. */
    fun hasKeyFor(provider: String): Boolean {
        val target = AgentProviderRegistry.normalizeProvider(provider) ?: return false
        val draft = loadDraft()
        return draft.keyProvider == target && readStoredKey() != null
    }

    /** Compatibility entry point; delegates to the extended settings form. */
    fun save(baseUrl: String, model: String, apiKey: String) {
        val current = loadDraft()
        saveSettings(current.copy(baseUrl = baseUrl, model = model), apiKey)
    }

    /**
     * Compatibility entry point. A blank [apiKey] keeps the stored key only when it belongs to
     * the current provider. Returns false when no usable key exists or validation fails.
     */
    fun saveSettings(
        baseUrl: String,
        model: String,
        apiKey: String,
        enabledTools: Set<String>,
        promptTemplate: String,
    ): Boolean {
        val current = loadDraft()
        return saveSettings(
            current.copy(
                baseUrl = baseUrl,
                model = model,
                enabledTools = enabledTools,
                promptTemplate = promptTemplate,
            ),
            apiKey,
        )
    }

    /**
     * Persists the whole settings form. A blank [apiKey] keeps the stored key only when it is
     * bound to [AgentSettingsDraft.provider]. Returns false when no usable key exists.
     */
    fun saveSettings(draft: AgentSettingsDraft, apiKey: String): Boolean {
        // Reading first applies the legacy migration and binds a pre-provider key to the
        // provider it was configured for, so a blank key can never cross provider boundaries.
        val current = loadDraft()
        val provider = AgentProviderRegistry.normalizeProvider(draft.provider) ?: return false
        val api = AgentProviderRegistry.normalizeApi(provider, draft.api)
        val baseUrl = draft.baseUrl.trim().ifBlank {
            AgentProviderRegistry.defaultBaseUrl(provider, api)
        }
        val normalizedUrl = baseUrl.lowercase()
        if (!normalizedUrl.startsWith("http://") && !normalizedUrl.startsWith("https://")) {
            return false
        }
        val model = draft.model.trim()
        if (model.isEmpty()) return false
        if (AgentPromptTemplate.validate(draft.promptTemplate) != null) return false

        val existingCipherText = preferences.getString(AgentConfigKeys.API_KEY)
        // Decrypt explicitly: a blank form field may inherit only a key saved for this provider.
        val existingKey = runCatching { cipher.decrypt(existingCipherText) }
            .getOrNull()
            ?.takeIf { it.isNotBlank() }
        val storedKeyProvider = preferences.getString(AgentConfigKeys.KEY_PROVIDER)
            ?.trim()
            ?.takeIf { it.isNotBlank() }
            ?: current.keyProvider
        val providedKey = apiKey.trim()
        val encryptedKey = when {
            providedKey.isNotEmpty() -> cipher.encrypt(providedKey)
            existingKey != null && existingCipherText != null && storedKeyProvider == provider ->
                existingCipherText
            else -> return false
        }

        val sessionId = preferences.getString(AgentConfigKeys.SESSION)
            ?.takeIf { it.isNotBlank() }
            ?: UUID.randomUUID().toString()
        val tools = AgentToolCatalog.tools.map { it.name }.filter { it in draft.enabledTools }
        val customModels = AgentCustomModel.normalize(draft.customModels)
        val thinkingLevel = AgentProviderRegistry.normalizeThinking(draft.thinkingLevel)
            ?: AgentModelCatalog.DEFAULT_THINKING_LEVEL

        preferences.putString(AgentConfigKeys.PROVIDER, provider)
        preferences.putString(AgentConfigKeys.API, api)
        preferences.putString(AgentConfigKeys.BASE_URL, baseUrl)
        preferences.putString(AgentConfigKeys.MODEL, model)
        preferences.putString(AgentConfigKeys.KEY_PROVIDER, provider)
        preferences.putString(AgentConfigKeys.THINKING_LEVEL, thinkingLevel)
        preferences.putString(
            AgentConfigKeys.CUSTOM_MODELS,
            AgentCustomModel.toJsonString(customModels),
        )
        preferences.putString(AgentConfigKeys.ENABLED_TOOLS, JSONArray(tools).toString())
        preferences.putString(AgentConfigKeys.TOOLS_VERSION, AgentToolCatalog.VERSION.toString())
        preferences.putString(AgentConfigKeys.PROMPT_TEMPLATE, draft.promptTemplate.trim())
        preferences.putString(AgentConfigKeys.SESSION, sessionId)
        preferences.putString(AgentConfigKeys.API_KEY, encryptedKey)
        return true
    }

    /**
     * Model-only change. Provider/protocol changes reset the API address to that provider's
     * default. Returns false when the target provider has no usable key.
     */
    fun saveModel(provider: String, api: String, model: String): Boolean {
        val current = loadDraft()
        val targetProvider = AgentProviderRegistry.normalizeProvider(provider) ?: return false
        val targetApi = AgentProviderRegistry.normalizeApi(targetProvider, api)
        val targetModel = model.trim()
        if (targetModel.isEmpty()) return false
        if (!hasKeyFor(targetProvider)) return false
        val targetBaseUrl = when {
            targetProvider == current.provider && targetApi == current.api -> current.baseUrl
            // A provider/protocol switch takes the new provider's default endpoint. Providers
            // without a default (for example custom) retain the current endpoint.
            AgentProviderRegistry.defaultBaseUrl(targetProvider, targetApi).isNotBlank() ->
                AgentProviderRegistry.defaultBaseUrl(targetProvider, targetApi)
            else -> current.baseUrl
        }
        return saveSettings(
            current.copy(
                provider = targetProvider,
                api = targetApi,
                baseUrl = targetBaseUrl,
                model = targetModel,
            ),
            "",
        )
    }

    /** Saves one thinking level. The runtime still clamps to the model's supported levels. */
    fun saveThinkingLevel(level: String): Boolean {
        val normalized = AgentProviderRegistry.normalizeThinking(level) ?: return false
        loadDraft()
        preferences.putString(AgentConfigKeys.THINKING_LEVEL, normalized)
        return true
    }

    /** Tool toggles save immediately and work before a model has been configured. */
    fun saveTools(enabledTools: Set<String>): Boolean {
        loadDraft()
        val tools = AgentToolCatalog.tools.map { it.name }.filter { it in enabledTools }
        preferences.putString(AgentConfigKeys.ENABLED_TOOLS, JSONArray(tools).toString())
        preferences.putString(AgentConfigKeys.TOOLS_VERSION, AgentToolCatalog.VERSION.toString())
        return true
    }

    fun savePromptTemplate(template: String): Boolean {
        if (AgentPromptTemplate.validate(template) != null) return false
        loadDraft()
        preferences.putString(AgentConfigKeys.PROMPT_TEMPLATE, template.trim())
        return true
    }

    fun saveCustomModels(models: List<AgentCustomModel>): Boolean {
        loadDraft()
        preferences.putString(
            AgentConfigKeys.CUSTOM_MODELS,
            AgentCustomModel.toJsonString(models),
        )
        return true
    }

    /**
     * Migration hook for when the live `agentModels` directory arrives: a saved model that is
     * neither in the directory nor in `customModels` is appended so old configurations remain
     * selectable. Returns true when the list changed.
     */
    fun reconcileModelCatalog(catalog: AgentModelCatalog): Boolean {
        val draft = loadDraft()
        if (draft.model.isBlank()) return false
        if (catalog.find(draft.provider, draft.api, draft.model) != null) return false
        if (draft.customModels.any {
                it.provider == draft.provider && it.api == draft.api && it.id == draft.model
            }
        ) {
            return false
        }
        val next = AgentCustomModel.normalize(
            draft.customModels + AgentCustomModel(draft.provider, draft.api, draft.model, draft.model),
        )
        preferences.putString(AgentConfigKeys.CUSTOM_MODELS, AgentCustomModel.toJsonString(next))
        return true
    }

    /** Runtime config payload; the raw key is decrypted here only for the hidden local runtime. */
    fun toJson(): String {
        val draft = loadDraft()
        val config = load()
        return JSONObject()
            .put("provider", draft.provider)
            .put("providerName", activeProfile()?.name ?: AgentProviderRegistry.name(draft.provider))
            .put("api", draft.api)
            .put("baseUrl", draft.baseUrl)
            .put("model", draft.model)
            .put("apiKey", config?.apiKey.orEmpty())
            .put("keyProvider", draft.keyProvider)
            .put("thinkingLevel", draft.thinkingLevel)
            .put("customModels", AgentCustomModel.toJsonArray(draft.customModels))
            .put("sessionId", config?.sessionId.orEmpty())
            .put("timezone", TimeZone.getDefault().id)
            .put("now", java.time.Instant.now().toString())
            .put(
                "enabledTools",
                JSONArray(AgentToolCatalog.tools.map { it.name }.filter { it in draft.enabledTools }),
            )
            .put("promptTemplate", draft.promptTemplate)
            .toString()
    }

    /**
     * Tools introduced after the stored catalog version default on once. Writing the version
     * back makes a later explicit off choice stable across restarts.
     */
    private fun readEnabledTools(): Set<String> {
        val present = preferences.contains(AgentConfigKeys.ENABLED_TOOLS)
        val parsed = AgentToolCatalog.parseEnabled(
            preferences.getString(AgentConfigKeys.ENABLED_TOOLS),
            present,
        )
        val storedVersion = preferences.getString(AgentConfigKeys.TOOLS_VERSION)
            ?.toIntOrNull()
            ?: 0
        if (storedVersion >= AgentToolCatalog.VERSION) {
            return parsed
        }
        val explicitAllOff = present && parsed.isEmpty()
        val upgraded = AgentToolCatalog.upgradeEnabled(
            parsed,
            storedVersion,
            addNewTools = !explicitAllOff,
        )
        if (present) {
            val known = AgentToolCatalog.tools.map { it.name }.filter { it in upgraded }
            preferences.putString(AgentConfigKeys.ENABLED_TOOLS, JSONArray(known).toString())
        }
        preferences.putString(AgentConfigKeys.TOOLS_VERSION, AgentToolCatalog.VERSION.toString())
        return upgraded
    }

    private fun readStoredKey(): String? =
        runCatching { cipher.decrypt(preferences.getString(AgentConfigKeys.API_KEY)) }
            .getOrNull()
            ?.takeIf { it.isNotBlank() }

    private companion object {
        const val STORE_NAME = "agent_model"
    }
}

/**
 * AES/GCM ciphertext stored as `iv:ciphertext` (both base64). A decryption failure returns null,
 * so a key restored from another install reads as "no key" and the user is asked for it again.
 */
private class KeystoreAgentCipher : AgentSecretCipher {
    override fun encrypt(value: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + ":" +
            Base64.encodeToString(encrypted, Base64.NO_WRAP)
    }

    override fun decrypt(value: String?): String? {
        if (value.isNullOrBlank()) return null
        val parts = value.split(':', limit = 2)
        if (parts.size != 2) return null
        val iv = Base64.decode(parts[0], Base64.NO_WRAP)
        val encrypted = Base64.decode(parts[1], Base64.NO_WRAP)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(encrypted), Charsets.UTF_8)
    }

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (keyStore.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    private companion object {
        const val KEYSTORE = "AndroidKeyStore"
        const val KEY_ALIAS = "qh_agent_model_key"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
    }
}
