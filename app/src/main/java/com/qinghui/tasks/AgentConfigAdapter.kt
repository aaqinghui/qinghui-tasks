package com.qinghui.tasks

import com.qinghui.tasks.agent.AgentCustomModel
import com.qinghui.tasks.agent.AgentModelCatalog
import com.qinghui.tasks.agent.AgentModelConfigStore
import com.qinghui.tasks.agent.AgentSettingsDraft

/**
 * Adapter between the agent page's UI models and the model configuration store.
 *
 * Keeping these conversions in one place means the page does not know the persistence shape.
 */
internal fun AgentModelConfigStore.settingsForm(): AgentSettingsForm {
    val draft = loadDraft()
    return AgentSettingsForm(
        provider = draft.provider,
        api = draft.api,
        baseUrl = draft.baseUrl,
        model = draft.model,
        hasApiKey = draft.hasApiKey,
        keyProvider = draft.keyProvider,
        thinkingLevel = draft.thinkingLevel,
        customModels = draft.customModels.map {
            AgentCustomModelUi(it.provider, it.api, it.id, it.name)
        },
    )
}

internal fun AgentModelConfigStore.saveSettingsForm(form: AgentSettingsForm, apiKey: String): Boolean {
    val current = loadDraft()
    val draft = AgentSettingsDraft(
        baseUrl = form.baseUrl,
        model = form.model,
        hasApiKey = form.hasApiKey,
        enabledTools = current.enabledTools,
        promptTemplate = current.promptTemplate,
        provider = form.provider,
        api = form.api,
        keyProvider = form.keyProvider,
        thinkingLevel = form.thinkingLevel,
        customModels = form.customModels.map {
            AgentCustomModel(it.provider, it.api, it.id, it.name)
        },
    )
    return saveSettings(draft, apiKey)
}

internal fun AgentModelConfigStore.thinkingLevel(): String =
    loadDraft().thinkingLevel.ifBlank { AgentModelCatalog.DEFAULT_THINKING_LEVEL }

internal fun AgentModelConfigStore.saveAgentThinkingLevel(level: String): Boolean =
    saveThinkingLevel(level)

internal fun AgentModelConfigStore.promptTemplate(): String = loadDraft().promptTemplate

internal fun AgentModelConfigStore.saveAgentPromptTemplate(template: String): Boolean =
    savePromptTemplate(template)

internal fun AgentModelConfigStore.saveEnabledTools(tools: Set<String>): Boolean = saveTools(tools)

internal fun AgentModelCatalog.toUi(): AgentCatalogUi = AgentCatalogUi(
    providers = providers.map {
        AgentProviderUi(
            id = it.id,
            name = it.name,
            apis = it.apis,
            baseUrls = it.baseUrls,
        )
    },
    models = providers.flatMap { provider ->
        provider.models.map { model ->
            AgentModelUi(
                provider = provider.id,
                id = model.id,
                name = model.name,
                api = model.api,
                reasoning = model.reasoning,
                thinkingLevels = model.thinkingLevels,
            )
        }
    },
    customModels = customModels.map {
        AgentCustomModelUi(it.provider, it.api, it.id, it.name)
    },
)
