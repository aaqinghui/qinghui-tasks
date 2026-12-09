package com.qinghui.tasks.agent

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentModelConfigTest {
    private class FakePreferences : AgentStringPreferences {
        val values = linkedMapOf<String, String>()

        override fun getString(key: String): String? = values[key]

        override fun contains(key: String): Boolean = values.containsKey(key)

        override fun putString(key: String, value: String) {
            values[key] = value
        }
    }

    private class FakeCipher : AgentSecretCipher {
        override fun encrypt(value: String): String = "enc:${value.reversed()}"

        override fun decrypt(value: String?): String? =
            value?.takeIf { it.startsWith("enc:") }
                ?.removePrefix("enc:")
                ?.reversed()
    }

    private fun configured(
        provider: String = AgentModelCatalog.DEFAULT_PROVIDER,
        api: String = AgentModelCatalog.DEFAULT_API,
        baseUrl: String = AgentModelCatalog.DEFAULT_BASE_URL,
        model: String = AgentModelCatalog.DEFAULT_MODEL,
        key: String = "test-key",
        keyProvider: String = provider,
    ): FakePreferences = FakePreferences().apply {
        values[AgentConfigKeys.PROVIDER] = provider
        values[AgentConfigKeys.API] = api
        values[AgentConfigKeys.BASE_URL] = baseUrl
        values[AgentConfigKeys.MODEL] = model
        values[AgentConfigKeys.KEY_PROVIDER] = keyProvider
        values[AgentConfigKeys.THINKING_LEVEL] = "medium"
        values[AgentConfigKeys.CUSTOM_MODELS] = "[]"
        values[AgentConfigKeys.API_KEY] = FakeCipher().encrypt(key)
    }

    private fun legacy(
        baseUrl: String,
        model: String = "legacy-model",
    ): FakePreferences = FakePreferences().apply {
        values[AgentConfigKeys.BASE_URL] = baseUrl
        values[AgentConfigKeys.MODEL] = model
        values[AgentConfigKeys.API_KEY] = FakeCipher().encrypt("test-key")
    }

    private fun store(preferences: FakePreferences) =
        AgentModelConfigStore(preferences, FakeCipher())

    @Test
    fun emptyPreferencesUseDocumentedDefaults() {
        val preferences = FakePreferences()
        val draft = store(preferences).loadDraft()

        assertEquals("opencode-go", draft.provider)
        assertEquals("openai-completions", draft.api)
        assertEquals("https://opencode.ai/inference/go/openai/v1", draft.baseUrl)
        assertEquals("deepseek-v4.1-flash", draft.model)
        assertEquals("medium", draft.thinkingLevel)
        assertEquals("opencode-go", draft.keyProvider)
        assertFalse(draft.hasApiKey)
        assertTrue(draft.customModels.isEmpty())
        assertTrue(draft.enabledTools.contains("task_create"))
        assertEquals("", draft.promptTemplate)

        assertNull(store(preferences).load())
        assertEquals("opencode-go", preferences.values[AgentConfigKeys.PROVIDER])
        assertEquals("[]", preferences.values[AgentConfigKeys.CUSTOM_MODELS])
    }

    @Test
    fun legacyBaseUrlInfersProviderAndProtocol() {
        val cases = listOf(
            LegacyCase("https://opencode.ai/inference/go/openai/v1", "opencode-go", "openai-completions"),
            LegacyCase("https://api.deepseek.com", "deepseek", "openai-completions"),
            LegacyCase("https://api.openai.com/v1", "openai", "openai-responses"),
            LegacyCase("https://api.anthropic.com", "anthropic", "anthropic-messages"),
            LegacyCase(
                "https://generativelanguage.googleapis.com/v1beta",
                "google",
                "google-generative-ai",
            ),
            LegacyCase("https://example.com/v1", "custom", "openai-completions"),
        )
        for (case in cases) {
            val preferences = legacy(case.baseUrl)
            val store = store(preferences)
            val draft = store.loadDraft()

            assertEquals(case.baseUrl, draft.baseUrl)
            assertEquals("legacy-model", draft.model)
            assertEquals(case.provider, draft.provider)
            assertEquals(case.api, draft.api)
            assertEquals("medium", draft.thinkingLevel)
            assertEquals(case.provider, draft.keyProvider)
            assertTrue(draft.hasApiKey)
            assertEquals("test-key", store.load()!!.apiKey)
            assertTrue(
                "legacy model should stay selectable for ${case.provider}",
                draft.customModels.any {
                    it.provider == case.provider && it.api == case.api && it.id == "legacy-model"
                },
            )
            assertEquals(case.provider, preferences.values[AgentConfigKeys.PROVIDER])
            assertEquals(case.api, preferences.values[AgentConfigKeys.API])
        }
    }

    private data class LegacyCase(val baseUrl: String, val provider: String, val api: String)

    @Test
    fun legacyBuiltInModelStaysOutOfCustomModels() {
        val defaultModel = store(legacy(AgentModelCatalog.DEFAULT_BASE_URL, "deepseek-v4.1-flash"))
            .loadDraft()
        assertTrue(defaultModel.customModels.isEmpty())

        val knownSecond = store(legacy(AgentModelCatalog.DEFAULT_BASE_URL, "deepseek-v4-pro"))
            .loadDraft()
        assertTrue(knownSecond.customModels.isEmpty())
    }

    @Test
    fun legacyKeyProviderIsBoundToInferredProvider() {
        val preferences = legacy("https://api.deepseek.com")
        val store = store(preferences)
        assertTrue(store.loadDraft().hasApiKey)
        assertEquals("deepseek", preferences.values[AgentConfigKeys.KEY_PROVIDER])
    }

    @Test
    fun storedKeyDoesNotLeakAcrossProviders() {
        val preferences = configured(keyProvider = "deepseek")
        val store = store(preferences)

        assertTrue(store.hasStoredKey())
        assertFalse(store.loadDraft().hasApiKey)
        assertFalse(store.hasKeyFor("opencode-go"))
        assertTrue(store.hasKeyFor("deepseek"))
        assertNull(store.load())
    }

    @Test
    fun blankKeyKeepsOnlySameProviderKey() {
        val store = store(configured())
        val draft = store.loadDraft()

        assertTrue(store.saveSettings(draft.copy(model = "deepseek-v4-pro"), ""))
        assertEquals("test-key", store.load()!!.apiKey)
        assertEquals("deepseek-v4-pro", store.loadDraft().model)

        val unconfigured = FakePreferences()
        val emptyStore = store(unconfigured)
        val emptyDraft = emptyStore.loadDraft()
        assertFalse(
            emptyStore.saveSettings(
                emptyDraft.copy(baseUrl = "https://api.deepseek.com", model = "deepseek-chat"),
                "",
            ),
        )
        assertNull(emptyStore.load())
    }

    @Test
    fun providerSwitchRequiresAKeyForTheNewProvider() {
        val preferences = configured()
        val store = store(preferences)

        assertFalse(store.saveModel("deepseek", "openai-completions", "deepseek-chat"))
        assertEquals("opencode-go", store.loadDraft().provider)

        val deepseekDraft = store.loadDraft().copy(
            provider = "deepseek",
            api = "openai-completions",
            baseUrl = "https://api.deepseek.com",
            model = "deepseek-chat",
        )
        assertFalse(store.saveSettings(deepseekDraft, ""))
        assertEquals("opencode-go", store.loadDraft().provider)

        assertTrue(store.saveSettings(deepseekDraft, "new-test-key"))
        val config = store.load()!!
        assertEquals("deepseek", config.provider)
        assertEquals("openai-completions", config.api)
        assertEquals("https://api.deepseek.com", config.baseUrl)
        assertEquals("deepseek-chat", config.model)
        assertEquals("new-test-key", config.apiKey)
        assertEquals("deepseek", config.keyProvider)
        assertTrue(store.hasKeyFor("deepseek"))
        assertFalse(store.hasKeyFor("opencode-go"))

        val backToOpenCode = store.loadDraft().copy(
            provider = "opencode-go",
            api = "openai-completions",
            baseUrl = AgentModelCatalog.DEFAULT_BASE_URL,
            model = AgentModelCatalog.DEFAULT_MODEL,
        )
        assertFalse(store.saveSettings(backToOpenCode, ""))
        assertEquals("deepseek", store.loadDraft().provider)
    }

    @Test
    fun settingsValidationRejectsBadInput() {
        val store = store(configured())
        val draft = store.loadDraft()

        assertFalse(store.saveSettings(draft.copy(baseUrl = "not-a-url"), "test-key"))
        assertFalse(
            store.saveSettings(
                draft.copy(
                    provider = "custom",
                    api = "openai-completions",
                    baseUrl = "",
                    model = "custom-model",
                ),
                "test-key",
            ),
        )
        assertFalse(store.saveSettings(draft.copy(model = "   "), "test-key"))
        assertFalse(store.saveSettings(draft.copy(promptTemplate = "{{foo}}"), "test-key"))

        assertTrue(
            store.saveSettings(
                draft.copy(
                    provider = "openai",
                    api = "openai-completions",
                    baseUrl = "https://api.openai.com/v1",
                    model = "gpt-test",
                ),
                "test-key",
            ),
        )
        assertEquals("openai-responses", store.loadDraft().api)
    }

    @Test
    fun compatibilitySaveMethodsDelegateToExtendedConfig() {
        val store = store(configured())

        store.save(AgentModelCatalog.DEFAULT_BASE_URL, "deepseek-v4-pro", "another-key")
        assertEquals("another-key", store.load()!!.apiKey)
        assertEquals("deepseek-v4-pro", store.loadDraft().model)

        assertTrue(
            store.saveSettings(
                AgentModelCatalog.DEFAULT_BASE_URL,
                "deepseek-v4.1-flash",
                "",
                setOf("task_list", "unknown_tool"),
                "先给结论 {{time}}",
            ),
        )
        val draft = store.loadDraft()
        assertEquals(setOf("task_list"), draft.enabledTools)
        assertEquals("先给结论 {{time}}", draft.promptTemplate)
        assertEquals("another-key", store.load()!!.apiKey)
    }

    @Test
    fun customModelsRoundTripAndSerialize() {
        val store = store(configured())
        val custom = AgentCustomModel("opencode-go", "openai-completions", "my-model", "My Model")

        assertTrue(store.saveCustomModels(listOf(custom)))
        assertEquals(listOf(custom), store.loadDraft().customModels)

        val json = JSONObject(store.toJson())
        val array = json.getJSONArray("customModels")
        assertEquals(1, array.length())
        assertEquals("my-model", array.getJSONObject(0).getString("id"))
        assertEquals("My Model", array.getJSONObject(0).getString("name"))

        val ignored = AgentCustomModel("opencode-go", "unsupported-api", "bad")
        assertTrue(store.saveCustomModels(listOf(custom, ignored)))
        assertEquals(listOf(custom), store.loadDraft().customModels)
    }

    @Test
    fun toJsonContainsEveryExtendedField() {
        val store = store(configured())
        val json = JSONObject(store.toJson())

        assertEquals("opencode-go", json.getString("provider"))
        assertEquals("OpenCode Go", json.getString("providerName"))
        assertEquals("openai-completions", json.getString("api"))
        assertEquals(AgentModelCatalog.DEFAULT_BASE_URL, json.getString("baseUrl"))
        assertEquals(AgentModelCatalog.DEFAULT_MODEL, json.getString("model"))
        assertEquals("test-key", json.getString("apiKey"))
        assertEquals("opencode-go", json.getString("keyProvider"))
        assertEquals("medium", json.getString("thinkingLevel"))
        assertTrue(json.getJSONArray("customModels").isEmpty())
        assertFalse(json.getString("sessionId").isBlank())
        assertFalse(json.getString("timezone").isBlank())
        assertFalse(json.getString("now").isBlank())
        assertEquals(AgentToolCatalog.tools.size, json.getJSONArray("enabledTools").length())
        assertEquals("", json.getString("promptTemplate"))
    }

    @Test
    fun existingToolSelectionGainsNewToolsOnce() {
        val preferences = configured().apply {
            values[AgentConfigKeys.ENABLED_TOOLS] =
                JSONArray(listOf("task_list", "task_get")).toString()
        }
        val store = store(preferences)

        val oldTools = setOf("task_list", "task_get")
        val introduced = AgentToolCatalog.tools
            .filter { it.sinceVersion > 0 }
            .map { it.name }
            .toSet()
        assertEquals(oldTools + introduced, store.loadDraft().enabledTools)
        assertEquals(
            AgentToolCatalog.VERSION.toString(),
            preferences.values[AgentConfigKeys.TOOLS_VERSION],
        )

        assertTrue(store.saveTools(setOf("task_list", "task_get")))
        assertEquals(setOf("task_list", "task_get"), store.loadDraft().enabledTools)
    }

    @Test
    fun explicitAllOffStaysOffOnUpgrade() {
        val preferences = configured().apply {
            values[AgentConfigKeys.ENABLED_TOOLS] = "[]"
        }
        val store = store(preferences)

        assertEquals(emptySet<String>(), store.loadDraft().enabledTools)
        assertEquals(
            AgentToolCatalog.VERSION.toString(),
            preferences.values[AgentConfigKeys.TOOLS_VERSION],
        )
    }

    @Test
    fun fieldSavesWorkBeforeAKeyIsConfigured() {
        val store = store(FakePreferences())

        assertTrue(store.saveThinkingLevel("high"))
        assertEquals("high", store.loadDraft().thinkingLevel)
        assertFalse(store.saveThinkingLevel("turbo"))

        assertTrue(store.saveTools(setOf("task_list", "unknown_tool")))
        assertEquals(setOf("task_list"), store.loadDraft().enabledTools)
        assertTrue(store.saveTools(emptySet()))
        assertTrue(store.loadDraft().enabledTools.isEmpty())

        assertFalse(store.savePromptTemplate("{{foo}}"))
        assertTrue(store.savePromptTemplate("回答先给结论 {{time}}"))
        assertEquals("回答先给结论 {{time}}", store.loadDraft().promptTemplate)
        assertNull(store.load())
    }

    @Test
    fun reconcileAddsSavedModelMissingFromTheLiveCatalog() {
        val preferences = configured(model = "old-model")
        val store = store(preferences)
        val emptyCatalog = AgentModelCatalog.parse("""{"providers":[]}""")!!

        assertTrue(store.reconcileModelCatalog(emptyCatalog))
        assertTrue(store.loadDraft().customModels.any { it.id == "old-model" })
        assertFalse(store.reconcileModelCatalog(emptyCatalog))
    }

    @Test
    fun reconcileLeavesModelsPresentInTheCatalogAlone() {
        val store = store(configured(model = "known-model"))
        val catalog = AgentModelCatalog.parse(
            """
            {
              "providers": [
                {
                  "id": "opencode-go",
                  "apis": ["openai-completions"],
                  "models": [
                    {"id": "known-model", "name": "Known", "api": "openai-completions"}
                  ]
                }
              ]
            }
            """.trimIndent(),
        )!!

        assertFalse(store.reconcileModelCatalog(catalog))
        assertTrue(store.loadDraft().customModels.isEmpty())
    }

    private fun JSONArray.isEmpty(): Boolean = length() == 0
}
