package com.qinghui.tasks.agent

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class AgentModelConfig(
    val baseUrl: String,
    val model: String,
    val apiKey: String,
    val sessionId: String,
    val enabledTools: Set<String>,
    val promptTemplate: String,
)

data class AgentSettingsDraft(
    val baseUrl: String,
    val model: String,
    val hasApiKey: Boolean,
    val enabledTools: Set<String>,
    val promptTemplate: String,
)

/**
 * Model and assistant settings. The API key is encrypted with an Android Keystore AES/GCM key;
 * SharedPreferences only holds the ciphertext. The raw key never enters source or logs.
 */
class AgentModelConfigStore(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("agent_model", Context.MODE_PRIVATE)

    fun load(): AgentModelConfig? {
        val apiKey = runCatching { decrypt(preferences.getString(KEY_ENCRYPTED_KEY, null)) }
            .getOrNull()
            ?.takeIf { it.isNotBlank() }
            ?: return null
        val draft = loadDraft()
        val sessionId = preferences.getString(KEY_SESSION, null)
            ?: UUID.randomUUID().toString().also {
                preferences.edit().putString(KEY_SESSION, it).apply()
            }
        return AgentModelConfig(
            baseUrl = draft.baseUrl,
            model = draft.model,
            apiKey = apiKey,
            sessionId = sessionId,
            enabledTools = draft.enabledTools,
            promptTemplate = draft.promptTemplate,
        )
    }

    /** Settings that do not require a saved API key, for the editor and the runtime config. */
    fun loadDraft(): AgentSettingsDraft = AgentSettingsDraft(
        baseUrl = preferences.getString(KEY_BASE_URL, DEFAULT_BASE_URL).orEmpty().ifBlank { DEFAULT_BASE_URL },
        model = preferences.getString(KEY_MODEL, DEFAULT_MODEL).orEmpty().ifBlank { DEFAULT_MODEL },
        hasApiKey = hasStoredKey(),
        enabledTools = readEnabledTools(),
        promptTemplate = preferences.getString(KEY_PROMPT_TEMPLATE, "").orEmpty(),
    )

    fun hasStoredKey(): Boolean =
        runCatching { decrypt(preferences.getString(KEY_ENCRYPTED_KEY, null)) }
            .getOrNull()
            ?.isNotBlank() == true

    fun save(baseUrl: String, model: String, apiKey: String) {
        val current = loadDraft()
        saveSettings(baseUrl, model, apiKey, current.enabledTools, current.promptTemplate)
    }

    /**
     * Persists the whole settings form. A blank [apiKey] keeps the stored key, so changing
     * tools or instructions does not require re-entering it. Returns false when no key exists.
     */
    fun saveSettings(
        baseUrl: String,
        model: String,
        apiKey: String,
        enabledTools: Set<String>,
        promptTemplate: String,
    ): Boolean {
        val existingKey = runCatching { decrypt(preferences.getString(KEY_ENCRYPTED_KEY, null)) }
            .getOrNull()
            ?.takeIf { it.isNotBlank() }
        val key = apiKey.trim().ifBlank { existingKey.orEmpty() }
        if (key.isBlank()) {
            return false
        }
        val sessionId = preferences.getString(KEY_SESSION, null) ?: UUID.randomUUID().toString()
        val tools = JSONArray(
            AgentToolCatalog.tools.map { it.name }.filter { it in enabledTools },
        )
        preferences.edit()
            .putString(KEY_BASE_URL, baseUrl.trim().ifBlank { DEFAULT_BASE_URL })
            .putString(KEY_MODEL, model.trim().ifBlank { DEFAULT_MODEL })
            .putString(KEY_SESSION, sessionId)
            .putString(KEY_ENABLED_TOOLS, tools.toString())
            .putString(KEY_PROMPT_TEMPLATE, promptTemplate.trim())
            .putString(KEY_ENCRYPTED_KEY, encrypt(key))
            .apply()
        return true
    }

    fun toJson(): String {
        val draft = loadDraft()
        val config = load()
        return JSONObject()
            .put("baseUrl", draft.baseUrl)
            .put("model", draft.model)
            .put("apiKey", config?.apiKey.orEmpty())
            .put("sessionId", config?.sessionId.orEmpty())
            .put("timezone", java.util.TimeZone.getDefault().id)
            .put("now", java.time.Instant.now().toString())
            .put("enabledTools", JSONArray(AgentToolCatalog.tools.map { it.name }.filter { it in draft.enabledTools }))
            .put("promptTemplate", draft.promptTemplate)
            .toString()
    }

    private fun readEnabledTools(): Set<String> {
        if (!preferences.contains(KEY_ENABLED_TOOLS)) {
            return AgentToolCatalog.names
        }
        val raw = preferences.getString(KEY_ENABLED_TOOLS, null)
        if (raw.isNullOrBlank()) {
            return emptySet()
        }
        return runCatching {
            val array = JSONArray(raw)
            buildSet {
                for (index in 0 until array.length()) {
                    val name = array.optString(index)
                    if (AgentToolCatalog.isKnown(name)) add(name)
                }
            }
        }.getOrElse {
            raw.split(',').map { it.trim() }.filter { AgentToolCatalog.isKnown(it) }.toSet()
        }
    }

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + ":" +
            Base64.encodeToString(encrypted, Base64.NO_WRAP)
    }

    private fun decrypt(value: String?): String? {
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
        const val KEY_BASE_URL = "base_url"
        const val KEY_MODEL = "model"
        const val KEY_SESSION = "session_id"
        const val KEY_ENCRYPTED_KEY = "api_key"
        const val KEY_ENABLED_TOOLS = "enabled_tools"
        const val KEY_PROMPT_TEMPLATE = "prompt_template"
        const val DEFAULT_BASE_URL = "https://opencode.ai/inference/go/openai/v1"
        const val DEFAULT_MODEL = "deepseek-v4.1-flash"
    }
}
