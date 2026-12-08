package com.qinghui.tasks.agent

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentModelCatalogTest {
    private val event = """
        {
          "type": "agentModels",
          "v": 1,
          "providers": [
            {
              "id": "opencode-go",
              "name": "OpenCode Go",
              "apis": [
                "openai-completions",
                "openai-responses",
                "anthropic-messages",
                "google-generative-ai"
              ],
              "baseUrls": {
                "openai-completions": "https://opencode.ai/inference/go/openai/v1",
                "anthropic-messages": "https://opencode.ai/inference/go/anthropic"
              },
              "models": [
                {
                  "id": "deepseek-v4.1-flash",
                  "name": "DeepSeek V4.1 Flash",
                  "api": "openai-completions",
                  "reasoning": true,
                  "thinkingLevels": ["off", "low", "high", "max"],
                  "contextWindow": 1000000,
                  "maxTokens": 384000
                },
                {
                  "id": "claude-haiku-5-5",
                  "name": "Claude Haiku 5.5",
                  "api": "anthropic-messages",
                  "reasoning": true,
                  "thinkingLevels": ["off", "low", "high", "max"],
                  "contextWindow": 1000000,
                  "maxTokens": 128000
                }
              ]
            }
          ],
          "customModels": [
            {
              "provider": "opencode-go",
              "api": "openai-completions",
              "id": "my-model",
              "name": "My Model"
            }
          ]
        }
    """.trimIndent()

    private fun catalog() = AgentModelCatalog.parse(event)!!

    @Test
    fun modelsAreFilteredByProviderAndProtocol() {
        val catalog = catalog()

        assertEquals(
            listOf("deepseek-v4.1-flash", "my-model"),
            catalog.models("opencode-go", "openai-completions").map { it.id },
        )
        assertEquals(
            listOf("claude-haiku-5-5"),
            catalog.models("opencode-go", "anthropic-messages").map { it.id },
        )
        assertTrue(catalog.models("deepseek", "openai-completions").isEmpty())
        assertTrue(catalog.models("opencode-go", "openai-responses").isEmpty())
    }

    @Test
    fun parsedModelKeepsMetadata() {
        val model = catalog().find("opencode-go", "openai-completions", "deepseek-v4.1-flash")!!

        assertEquals("DeepSeek V4.1 Flash", model.name)
        assertEquals("openai-completions", model.api)
        assertTrue(model.reasoning)
        assertEquals(listOf("off", "low", "high", "max"), model.thinkingLevels)
        assertEquals(1_000_000L, model.contextWindow)
        assertEquals(384_000L, model.maxTokens)
    }

    @Test
    fun customModelsAppearOnceWithSafeDefaults() {
        val models = catalog().models("opencode-go", "openai-completions")
        val custom = models.first { it.id == "my-model" }

        assertEquals("My Model", custom.name)
        assertEquals("openai-completions", custom.api)
        assertFalse(custom.reasoning)
        assertEquals(listOf("off"), custom.thinkingLevels)
        assertNull(catalog().find("opencode-go", "anthropic-messages", "my-model"))
    }

    @Test
    fun customModelsAreMergedIntoProviderModels() {
        val provider = catalog().provider("opencode-go")!!

        assertEquals(1, provider.models.count { it.id == "my-model" })
        assertEquals("My Model", provider.models.first { it.id == "my-model" }.name)
    }

    @Test
    fun findRequiresExactProtocol() {
        val catalog = catalog()

        assertNotNull(catalog.find("opencode-go", "openai-completions", "deepseek-v4.1-flash"))
        assertNull(catalog.find("opencode-go", "anthropic-messages", "deepseek-v4.1-flash"))
        assertNull(catalog.find("opencode-go", "openai-completions", "missing"))
        assertNull(catalog.find("opencode-go", "openai-completions", "  "))
    }

    @Test
    fun searchMatchesIdAndNameCaseInsensitively() {
        val catalog = catalog()

        assertEquals(
            listOf("deepseek-v4.1-flash"),
            catalog.search("opencode-go", "openai-completions", "FLASH").map { it.id },
        )
        assertEquals(
            listOf("deepseek-v4.1-flash"),
            catalog.search("opencode-go", "openai-completions", "v4.1").map { it.id },
        )
        assertEquals(
            listOf("my-model"),
            catalog.search("opencode-go", "openai-completions", "MY").map { it.id },
        )
        assertEquals(2, catalog.search("opencode-go", "openai-completions", " ").size)
        assertTrue(catalog.search("opencode-go", "openai-completions", "no-match").isEmpty())
    }

    @Test
    fun clampFollowsPiUpwardThenDownwardOrder() {
        val catalog = catalog()

        assertEquals("medium", catalog.clampThinking("medium", listOf("off", "low", "medium", "high")))
        assertEquals("high", catalog.clampThinking("medium", listOf("off", "low", "high", "max")))
        assertEquals("max", catalog.clampThinking("xhigh", listOf("off", "low", "high", "max")))
        assertEquals("high", catalog.clampThinking("max", listOf("off", "low", "high")))
        assertEquals("low", catalog.clampThinking("off", listOf("low", "high")))
        assertEquals("low", catalog.clampThinking("bogus", listOf("low", "high")))
        assertEquals("off", catalog.clampThinking("medium", emptyList()))
        assertEquals("off", catalog.clampThinking("bogus", listOf("bogus")))
    }

    @Test
    fun providerMetadataComesFromTheOfflineTable() {
        val catalog = AgentModelCatalog()

        assertEquals("OpenCode Go", catalog.providerName("opencode-go"))
        assertEquals("DeepSeek", catalog.providerName("deepseek"))
        assertEquals("OpenAI", catalog.providerName("openai"))
        assertEquals("Anthropic", catalog.providerName("anthropic"))
        assertEquals("Google", catalog.providerName("google"))
        assertEquals("自定义", catalog.providerName("custom"))

        assertEquals(
            "https://opencode.ai/inference/go/openai/v1",
            catalog.defaultBaseUrl("opencode-go", "openai-completions"),
        )
        assertEquals(
            "https://opencode.ai/inference/go/anthropic",
            catalog.defaultBaseUrl("opencode-go", "anthropic-messages"),
        )
        assertEquals(
            "https://opencode.ai/inference/go/google/v1beta",
            catalog.defaultBaseUrl("opencode-go", "google-generative-ai"),
        )
        assertEquals(
            "https://api.deepseek.com",
            catalog.defaultBaseUrl("deepseek", "openai-completions"),
        )
        assertEquals(
            "https://api.openai.com/v1",
            catalog.defaultBaseUrl("openai", "openai-responses"),
        )
        assertEquals("", catalog.defaultBaseUrl("custom", "openai-completions"))

        assertEquals(listOf("openai-completions"), catalog.providerApis("deepseek"))
        assertEquals(listOf("google-generative-ai"), catalog.providerApis("google"))
        assertEquals(4, catalog.providerApis("custom").size)
        assertTrue(catalog.providerApis("missing").isEmpty())
    }

    @Test
    fun emptyCatalogStillAnswersProviderQuestions() {
        val catalog = AgentModelCatalog()

        assertNull(catalog.provider("opencode-go")?.models?.firstOrNull())
        assertEquals("opencode-go", catalog.provider("opencode-go")!!.id)
        assertTrue(catalog.models("opencode-go", "openai-completions").isEmpty())
        assertEquals(
            listOf(
                "opencode-go",
                "deepseek",
                "openai",
                "anthropic",
                "google",
                "custom",
            ),
            AgentModelCatalog.builtInProviderIds,
        )
        assertEquals(
            listOf("off", "minimal", "low", "medium", "high", "xhigh", "max"),
            AgentModelCatalog.thinkingLevelOrder,
        )
    }

    @Test
    fun parseReturnsNullForMalformedInputAndToleratesIncompleteRows() {
        assertNull(AgentModelCatalog.parse(null))
        assertNull(AgentModelCatalog.parse(""))
        assertNull(AgentModelCatalog.parse("not json"))
        assertNull(AgentModelCatalog.parse("[]"))

        val empty = AgentModelCatalog.parse("{}")
        assertNotNull(empty)
        assertTrue(empty!!.models("opencode-go", "openai-completions").isEmpty())

        val partial = AgentModelCatalog.parse(
            """
            {
              "providers": [
                {"id": "", "models": []},
                {
                  "id": "opencode-go",
                  "models": [
                    {"name": "missing id"},
                    {"id": "plain", "api": "openai-completions"},
                    {"id": "plain", "api": "openai-completions"}
                  ]
                }
              ]
            }
            """.trimIndent(),
        )!!
        assertEquals(listOf("plain"), partial.models("opencode-go", "openai-completions").map { it.id })
        assertEquals("plain", partial.models("opencode-go", "openai-completions").first().name)
        assertEquals(listOf("off"), partial.models("opencode-go", "openai-completions").first().thinkingLevels)
    }

    @Test
    fun duplicateCustomModelsCollapseOnFirstRecord() {
        val catalog = AgentModelCatalog.parse(
            """
            {
              "providers": [],
              "customModels": [
                {"provider": "opencode-go", "api": "openai-completions", "id": "x", "name": "X"},
                {"provider": "opencode-go", "api": "openai-completions", "id": "x", "name": "Y"}
              ]
            }
            """.trimIndent(),
        )!!

        val models = catalog.models("opencode-go", "openai-completions")
        assertEquals(1, models.size)
        assertEquals("X", models.first().name)
    }
}
