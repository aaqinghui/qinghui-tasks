package com.qinghui.tasks.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentProviderProfileTest {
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

    private fun store(preferences: FakePreferences) =
        AgentModelConfigStore(preferences, FakeCipher())

    private fun legacyPreferences(): FakePreferences = FakePreferences().apply {
        values[AgentConfigKeys.PROVIDER] = "deepseek"
        values[AgentConfigKeys.API] = "openai-completions"
        values[AgentConfigKeys.BASE_URL] = "https://api.deepseek.com"
        values[AgentConfigKeys.MODEL] = "deepseek-v4-flash"
        values[AgentConfigKeys.KEY_PROVIDER] = "deepseek"
        values[AgentConfigKeys.THINKING_LEVEL] = "medium"
        values[AgentConfigKeys.CUSTOM_MODELS] = "[]"
        values[AgentConfigKeys.API_KEY] = FakeCipher().encrypt("deepseek-key")
    }

    @Test
    fun freshInstallStartsWithNoProviders() {
        val config = store(FakePreferences())

        assertTrue(config.profiles().isEmpty())
        assertNull(config.activeProfile())
        assertEquals("", config.activeProfileId())
        assertFalse(config.hasStoredKey())
        assertNull(config.load())
    }

    @Test
    fun legacyConfigMigratesIntoOneProfile() {
        val preferences = legacyPreferences()
        val config = store(preferences)

        val profiles = config.profiles()
        assertEquals(1, profiles.size)
        val profile = profiles.first()
        assertEquals("deepseek", profile.preset)
        assertEquals("DeepSeek", profile.name)
        assertEquals("deepseek-v4-flash", profile.selectedModel)
        assertTrue(profile.models.any { it.id == "deepseek-v4-flash" })
        assertTrue(profile.enabled)
        assertTrue(config.hasKeyForProfile(profile.id))
        assertEquals("deepseek-key", config.profileKey(profile.id))
        assertEquals(profile.id, config.activeProfileId())
        assertEquals("deepseek-key", config.load()?.apiKey)
    }

    @Test
    fun addingProviderNamesAndSelectsItWithoutSharingKeys() {
        val preferences = legacyPreferences()
        val config = store(preferences)
        val first = config.profiles().first()

        val added = config.addProvider("openai", "openai-responses", "OpenAI")
        assertNotNull(added)
        assertEquals("OpenAI", added!!.name)
        assertEquals(added.id, config.activeProfileId())
        assertFalse(config.hasKeyForProfile(added.id))
        assertTrue(config.hasKeyForProfile(first.id))

        assertTrue(config.addModelToProvider(added.id, "gpt-5", "GPT-5"))
        assertTrue(config.addModelToProvider(added.id, "gpt-5-mini", ""))
        val withModel = config.profile(added.id)!!
        assertEquals("gpt-5", withModel.selectedModel)
        assertTrue(config.selectModel(added.id, "gpt-5-mini"))
        assertEquals("gpt-5-mini", config.profile(added.id)!!.selectedModel)

        assertFalse(config.updateProvider(
            profileId = added.id,
            name = "OpenAI",
            api = "openai-responses",
            baseUrl = "https://api.openai.com/v1",
            model = "gpt-5-mini",
            models = config.profile(added.id)!!.models,
            apiKey = "",
        ))
        assertTrue(config.updateProvider(
            profileId = added.id,
            name = "我的 OpenAI",
            api = "openai-responses",
            baseUrl = "https://api.openai.com/v1",
            model = "gpt-5-mini",
            models = config.profile(added.id)!!.models,
            apiKey = "openai-key",
        ))
        assertEquals("openai-key", config.profileKey(added.id))
        assertEquals("openai-key", config.load()?.apiKey)
        assertEquals("我的 OpenAI", config.profile(added.id)!!.name)

        assertTrue(config.selectProvider(first.id))
        assertEquals("deepseek-key", config.load()?.apiKey)
        assertEquals("deepseek-v4-flash", config.load()?.model)
    }

    @Test
    fun disablingActiveProviderSwitchesToAnotherEnabledOne() {
        val config = store(legacyPreferences())
        val first = config.profiles().first()
        val second = config.addProvider("openai", "openai-responses", "OpenAI")!!

        assertTrue(config.setProviderEnabled(first.id, false))
        assertEquals(second.id, config.activeProfileId())
        assertFalse(config.setProviderEnabled(second.id, false))
        assertTrue(config.setProviderEnabled(first.id, true))
        assertTrue(config.setProviderEnabled(second.id, false))
        assertEquals(first.id, config.activeProfileId())

        assertTrue(config.addModelToProvider(second.id, "gpt-5", ""))
        assertTrue(config.updateProvider(
            second.id, "OpenAI", "openai-responses", "https://api.openai.com/v1",
            "gpt-5", config.profile(second.id)!!.models, "key",
        ))
        assertTrue(config.setProviderEnabled(second.id, true))
        assertTrue(config.selectProvider(second.id))
        assertEquals("key", config.load()?.apiKey)
    }

    @Test
    fun profileLogicNormalizesAndDeduplicates() {
        val profile = AgentProviderProfile(
            id = "p1",
            preset = "custom",
            name = "自定义",
            api = "openai-completions",
            baseUrl = "https://example.com/v1",
            models = listOf(AgentModelEntry("a", "A")),
            selectedModel = "a",
        )
        val merged = AgentProviderProfileLogic.mergeModels(
            profile,
            listOf(AgentModelEntry("a", "重复"), AgentModelEntry("b", "")),
        )
        assertEquals(listOf("a", "b"), merged.models.map { it.id })
        assertEquals("A", merged.models.first().name)

        val removed = AgentProviderProfileLogic.withoutModel(merged, "a")
        assertEquals("b", removed.selectedModel)

        val decoded = AgentProviderProfileLogic.decode(
            AgentProviderProfileLogic.encode(listOf(removed)),
        )
        assertEquals(removed, decoded.first())
        assertNull(AgentProviderProfileLogic.normalizeModel("  ", "x"))
        assertEquals(
            "OpenAI 2",
            AgentProviderProfileLogic.uniqueName(
                listOf(profile.copy(name = "OpenAI")),
                "OpenAI",
            ),
        )
    }
}
