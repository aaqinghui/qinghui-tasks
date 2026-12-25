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

// Fallback metadata keeps an unknown/old model usable: settings can still start and the
// user sees the real provider error instead of a catalog failure.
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

/**
 * Builds the provider that streams the configured model. Built-in presets get their factory
 * models plus user custom models; an unknown provider id becomes a `createProvider` instance
 * with the configured API adapter (docs/AGENT_PAGE_OVERHAUL.md 12.2). `baseUrl` from settings
 * overrides every model so a proxy address applies to the whole list.
 */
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

/** Document 12.3: reasoning=false is always off; otherwise clamp to a supported level.
 * This is the final clamp; native pages only pre-clamp for display. */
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

function remoteCatalogModels(config, id, remoteModels, knownModels) {
  const models = [];
  const ids = new Set();
  const known = new Map();
  for (const model of knownModels) {
    if (model && model.api === config.api && typeof model.id === "string") {
      known.set(model.id, model);
    }
  }
  for (const remote of remoteModels) {
    const idValue = remote && typeof remote.id === "string" ? remote.id.trim() : "";
    if (idValue.length === 0 || ids.has(idValue)) {
      continue;
    }
    ids.add(idValue);
    const baseModel = known.get(idValue);
    if (baseModel) {
      models.push(catalogModel({ ...baseModel, name: remote.name || baseModel.name }));
    } else {
      models.push(catalogModel(minimalModel({
        ...config,
        provider: id,
        api: config.api,
      }, idValue, remote.name || idValue)));
    }
  }
  if (!models.some((model) => model.id === config.model)) {
    const current = known.get(config.model);
    models.push(current
      ? catalogModel(current)
      : catalogModel(minimalModel(config, config.model, config.model)));
  }
  return models;
}

// Remote listing is only merged into the active provider; other providers keep the static
// directory so switching providers never shows models the user never fetched.
function catalogForProvider(config, id, remoteModels = null) {
  const factory = FACTORIES[id];
  const provider = factory();
  if (id === config.provider && Array.isArray(remoteModels)) {
    return {
      id,
      name: config.providerName || provider.name || PROVIDER_NAMES[id],
      baseUrls: { ...(PROVIDER_BASE_URLS[id] || {}) },
      apis: [...(PROVIDER_APIS[id] || [])],
      models: remoteCatalogModels(config, id, remoteModels, provider.getModels()),
    };
  }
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

// The custom provider has no factory directory: its models are exactly the saved custom
// records plus the current model, and every API shares the configured base URL.
function customCatalogFor(config, remoteModels = null) {
  if (config.provider === "custom" && Array.isArray(remoteModels)) {
    const baseUrls = {};
    for (const api of API_IDS) {
      baseUrls[api] = config.baseUrl;
    }
    return {
      id: "custom",
      name: config.providerName || PROVIDER_NAMES.custom,
      baseUrls,
      apis: [...PROVIDER_APIS.custom],
      models: remoteCatalogModels(config, "custom", remoteModels, []),
    };
  }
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

/**
 * The `agentModels` event payload. `remoteModels` is present only after an explicit,
 * confirmed refresh; without it this returns the bundled static directory.
 */
export function buildCatalog(config, remoteModels = null) {
  const providers = BUILTIN_PROVIDER_IDS.map((id) =>
    catalogForProvider(config, id, id === config.provider ? remoteModels : null));
  providers.push(customCatalogFor(config, remoteModels));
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
