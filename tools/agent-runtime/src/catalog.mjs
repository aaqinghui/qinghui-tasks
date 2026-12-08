// Provider construction and the model catalog for the agent settings page.
//
// Uses the pi-ai 1.8.0 provider factories for the five built-in providers and
// `createProvider` plus the matching API adapter for a custom provider.

import {
  InMemoryCredentialStore,
  clampThinkingLevel,
  createModels,
  createProvider,
  getSupportedThinkingLevels,
} from "@earendil-works/pi-ai";
import { opencodeGoProvider } from "@earendil-works/pi-ai/providers/opencode-go";
import { deepseekProvider } from "@earendil-works/pi-ai/providers/deepseek";
import { openaiProvider } from "@earendil-works/pi-ai/providers/openai";
import { anthropicProvider } from "@earendil-works/pi-ai/providers/anthropic";
import { googleProvider } from "@earendil-works/pi-ai/providers/google";
import { openAICompletionsApi } from "@earendil-works/pi-ai/api/openai-completions.lazy";
import { openAIResponsesApi } from "@earendil-works/pi-ai/api/openai-responses.lazy";
import { anthropicMessagesApi } from "@earendil-works/pi-ai/api/anthropic-messages.lazy";
import { googleGenerativeAIApi } from "@earendil-works/pi-ai/api/google-generative-ai.lazy";
import {
  API_IDS,
  BUILTIN_PROVIDER_IDS,
  DEFAULT_THINKING_LEVEL,
  PROVIDER_APIS,
  PROVIDER_BASE_URLS,
  PROVIDER_NAMES,
  THINKING_LEVELS,
} from "./config.mjs";

const FACTORIES = {
  "opencode-go": opencodeGoProvider,
  deepseek: deepseekProvider,
  openai: openaiProvider,
  anthropic: anthropicProvider,
  google: googleProvider,
};

const API_ADAPTERS = {
  "openai-completions": openAICompletionsApi,
  "openai-responses": openAIResponsesApi,
  "anthropic-messages": anthropicMessagesApi,
  "google-generative-ai": googleGenerativeAIApi,
};

const FALLBACK_CONTEXT_WINDOW = 128000;
const FALLBACK_MAX_TOKENS = 8192;

function adapterFor(api) {
  return (API_ADAPTERS[api] || API_ADAPTERS["openai-completions"])();
}

/** Minimal chat model so an old configuration that names an unknown model still starts. */
export function minimalModel(config, id, name) {
  return {
    type: "chat",
    id,
    name: name || id,
    api: config.api,
    provider: config.provider,
    baseUrl: config.baseUrl,
    reasoning: false,
    input: ["text"],
    cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
    contextWindow: FALLBACK_CONTEXT_WINDOW,
    maxTokens: FALLBACK_MAX_TOKENS,
  };
}

function customApiKeyAuth() {
  return {
    name: "API Key",
    login: async (interaction) => {
      interaction.signal.throwIfAborted();
      const key = await interaction.prompt({ type: "secret", message: "Enter API key" });
      interaction.signal.throwIfAborted();
      return { type: "api_key", key };
    },
    resolve: async ({ credential, signal }) => {
      signal.throwIfAborted();
      if (credential && typeof credential.key === "string" && credential.key.length > 0) {
        return { auth: { apiKey: credential.key }, source: "stored credential" };
      }
      return undefined;
    },
  };
}

function providerModels(catalog, config) {
  const models = [];
  const ids = new Set();
  for (const model of catalog) {
    if (!model || model.api !== config.api || typeof model.id !== "string") {
      continue;
    }
    if (ids.has(model.id)) {
      continue;
    }
    ids.add(model.id);
    models.push({ ...model, provider: config.provider, baseUrl: config.baseUrl });
  }
  for (const record of config.customModels) {
    if (record.provider !== config.provider || record.api !== config.api || ids.has(record.id)) {
      continue;
    }
    ids.add(record.id);
    models.push(minimalModel(config, record.id, record.name));
  }
  if (!models.some((model) => model.id === config.model)) {
    models.push(minimalModel(config, config.model, config.model));
  }
  return models;
}

/** The concrete pi-ai provider used for streaming the configured model. */
export function buildProvider(config) {
  const factory = FACTORIES[config.provider];
  if (factory) {
    const base = factory();
    const models = providerModels(base.getModels(), config);
    return {
      ...base,
      baseUrl: config.baseUrl,
      getModels: () => models,
      getAllModels: () => models,
    };
  }
  const models = providerModels([], config);
  return createProvider({
    id: config.provider,
    name: config.providerName || PROVIDER_NAMES.custom,
    baseUrl: config.baseUrl,
    auth: customApiKeyAuth(),
    models,
    api: adapterFor(config.api),
  });
}

/** Models collection for one runtime configuration; credentials are in memory only. */
export async function createRuntimeModels(config) {
  const credentials = new InMemoryCredentialStore();
  if (typeof config.apiKey === "string" && config.apiKey.length > 0) {
    await credentials.modify(config.provider, async () => ({
      type: "api_key",
      key: config.apiKey,
    }));
  }
  const models = createModels({ credentials });
  models.setProvider(buildProvider(config));
  return models;
}

export function activeModel(config, models) {
  if (models && typeof models.getModel === "function") {
    const found = models.getModel(config.provider, config.model);
    if (found) {
      return found;
    }
  }
  const provider = buildProvider(config);
  return provider.getModels().find((model) => model.id === config.model) ||
    minimalModel(config, config.model, config.model);
}

/** Document 12.3: reasoning=false is always off; otherwise clamp to a supported level. */
export function resolveThinkingLevel(config, model) {
  if (!model || model.reasoning !== true) {
    return "off";
  }
  try {
    return clampThinkingLevel(model, config.thinkingLevel || DEFAULT_THINKING_LEVEL);
  } catch (_) {
    return "off";
  }
}

function thinkingLevelsFor(model) {
  try {
    const levels = getSupportedThinkingLevels(model);
    if (Array.isArray(levels) && levels.length > 0) {
      return levels;
    }
  } catch (_) {
    // Fall through to the conservative list.
  }
  return model && model.reasoning === true ? [...THINKING_LEVELS] : ["off"];
}

function catalogModel(model) {
  return {
    id: model.id,
    name: model.name || model.id,
    api: model.api,
    reasoning: model.reasoning === true,
    thinkingLevels: thinkingLevelsFor(model),
    contextWindow: typeof model.contextWindow === "number" ? model.contextWindow : 0,
    maxTokens: typeof model.maxTokens === "number" ? model.maxTokens : 0,
  };
}

function catalogForProvider(config, id) {
  const factory = FACTORIES[id];
  const provider = factory();
  const models = [];
  const ids = new Set();
  for (const model of provider.getModels()) {
    if (!model || typeof model.id !== "string" || ids.has(model.id)) {
      continue;
    }
    ids.add(model.id);
    models.push(catalogModel(model));
  }
  for (const record of config.customModels) {
    if (record.provider !== id || ids.has(record.id)) {
      continue;
    }
    ids.add(record.id);
    models.push(catalogModel(minimalModel({
      ...config,
      provider: id,
      api: record.api,
    }, record.id, record.name)));
  }
  if (id === config.provider &&
      !models.some((model) => model.id === config.model && model.api === config.api)) {
    models.push(catalogModel(minimalModel(config, config.model, config.model)));
  }
  const name = id === config.provider && config.providerName
    ? config.providerName
    : (provider.name || PROVIDER_NAMES[id]);
  return {
    id,
    name,
    baseUrls: { ...(PROVIDER_BASE_URLS[id] || {}) },
    apis: [...(PROVIDER_APIS[id] || [])],
    models,
  };
}

function customCatalogFor(config) {
  const models = [];
  const ids = new Set();
  for (const record of config.customModels) {
    if (record.provider !== "custom" || ids.has(record.id)) {
      continue;
    }
    ids.add(record.id);
    models.push(catalogModel(minimalModel({
      ...config,
      provider: "custom",
      api: record.api,
    }, record.id, record.name)));
  }
  if (config.provider === "custom" &&
      !models.some((model) => model.id === config.model && model.api === config.api)) {
    models.push(catalogModel(minimalModel(config, config.model, config.model)));
  }
  const baseUrls = {};
  for (const api of API_IDS) {
    baseUrls[api] = config.baseUrl;
  }
  return {
    id: "custom",
    name: config.provider === "custom" ? config.providerName : PROVIDER_NAMES.custom,
    baseUrls,
    apis: [...PROVIDER_APIS.custom],
    models,
  };
}

/** The `agentModels` event payload. Static catalogs only; no network, no API key. */
export function buildCatalog(config) {
  const providers = BUILTIN_PROVIDER_IDS.map((id) => catalogForProvider(config, id));
  providers.push(customCatalogFor(config));
  return {
    type: "agentModels",
    v: 1,
    providers,
    customModels: config.customModels.map((record) => ({
      provider: record.provider,
      api: record.api,
      id: record.id,
      name: record.name,
    })),
  };
}
