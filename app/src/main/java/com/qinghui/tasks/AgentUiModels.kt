package com.qinghui.tasks

internal data class AgentCatalogUi(
    val providers: List<AgentProviderUi>,
    val models: List<AgentModelUi>,
    val customModels: List<AgentCustomModelUi> = emptyList(),
) {
    fun provider(id: String): AgentProviderUi? = providers.firstOrNull { it.id == id }

    fun model(provider: String, api: String, id: String): AgentModelUi? =
        models.firstOrNull { it.provider == provider && it.api == api && it.id == id }

    fun models(provider: String, api: String): List<AgentModelUi> =
        models.filter { it.provider == provider && it.api == api }
}

internal data class AgentProviderUi(
    val id: String,
    val name: String,
    val apis: List<String>,
    val baseUrls: Map<String, String> = emptyMap(),
)

internal data class AgentModelUi(
    val provider: String,
    val id: String,
    val name: String,
    val api: String,
    val reasoning: Boolean = false,
    val thinkingLevels: List<String> = emptyList(),
)

internal data class AgentCustomModelUi(
    val provider: String,
    val api: String,
    val id: String,
    val name: String,
)

internal data class AgentSettingsForm(
    val provider: String,
    val api: String,
    val baseUrl: String,
    val model: String,
    val hasApiKey: Boolean,
    val keyProvider: String,
    val thinkingLevel: String,
    val customModels: List<AgentCustomModelUi> = emptyList(),
)

internal data class AgentPromptItem(
    val id: String,
    val label: String,
    val content: String,
)

internal object AgentProtocols {
    val all: List<String> = listOf(
        "openai-completions",
        "openai-responses",
        "anthropic-messages",
        "google-generative-ai",
    )

    fun label(api: String): String = when (api) {
        "openai-completions" -> "Completions"
        "openai-responses" -> "Responses"
        "anthropic-messages" -> "Messages"
        "google-generative-ai" -> "Gemini"
        else -> api
    }

    fun shortLabel(api: String): String = when (api) {
        "openai-completions" -> "聊天"
        "openai-responses" -> "Responses"
        "anthropic-messages" -> "Messages"
        "google-generative-ai" -> "Gemini"
        else -> api
    }
}

internal object AgentProviderDefaults {
    val all: List<AgentProviderUi> = listOf(
        AgentProviderUi(
            id = "opencode-go",
            name = "OpenCode Go",
            apis = AgentProtocols.all,
            baseUrls = mapOf(
                "openai-completions" to "https://opencode.ai/inference/go/openai/v1",
                "openai-responses" to "https://opencode.ai/inference/go/openai/v1",
                "anthropic-messages" to "https://opencode.ai/inference/go/anthropic",
                "google-generative-ai" to "https://opencode.ai/inference/go/google/v1beta",
            ),
        ),
        AgentProviderUi(
            id = "deepseek",
            name = "DeepSeek",
            apis = listOf("openai-completions"),
            baseUrls = mapOf("openai-completions" to "https://api.deepseek.com"),
        ),
        AgentProviderUi(
            id = "openai",
            name = "OpenAI",
            apis = listOf("openai-responses"),
            baseUrls = mapOf("openai-responses" to "https://api.openai.com/v1"),
        ),
        AgentProviderUi(
            id = "anthropic",
            name = "Anthropic",
            apis = listOf("anthropic-messages"),
            baseUrls = mapOf("anthropic-messages" to "https://api.anthropic.com"),
        ),
        AgentProviderUi(
            id = "google",
            name = "Google",
            apis = listOf("google-generative-ai"),
            baseUrls = mapOf("google-generative-ai" to "https://generativelanguage.googleapis.com/v1beta"),
        ),
        AgentProviderUi(
            id = "custom",
            name = "自定义",
            apis = AgentProtocols.all,
        ),
    )

    fun provider(id: String): AgentProviderUi =
        all.firstOrNull { it.id == id } ?: AgentProviderUi(id, id, AgentProtocols.all)
}

internal object AgentThinkingLevels {
    val order: List<String> = listOf("off", "minimal", "low", "medium", "high", "xhigh", "max")

    fun label(level: String): String = when (level) {
        "off" -> "关闭"
        "minimal" -> "最小"
        "low" -> "低"
        "medium" -> "中"
        "high" -> "高"
        "xhigh" -> "极高"
        "max" -> "最大"
        else -> level
    }

    /**
     * Mirrors Pi's clamp: exact match, then the nearest higher supported level, then the
     * nearest lower one. An unknown model keeps the requested level; the runtime still
     * clamps it against the real model before a request.
     */
    fun clamp(level: String, supported: List<String>): String {
        if (supported.isEmpty()) return level
        if (level in supported) return level
        val target = order.indexOf(level).takeIf { it >= 0 } ?: order.indexOf("medium")
        for (index in target until order.size) {
            if (order[index] in supported) return order[index]
        }
        for (index in target - 1 downTo 0) {
            if (order[index] in supported) return order[index]
        }
        return supported.first()
    }
}
