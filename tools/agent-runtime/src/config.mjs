// Configuration normalization shared by the runtime and its tests.
//
// Native hosts may still send the pre-overhaul shape `{baseUrl, model, apiKey}`.
// Everything below infers the provider/api/thinking defaults from that shape so
// the old configuration keeps starting without losing baseUrl, model or apiKey.

// Runtime-side copies of the shared contract defaults; the native pages read the same values
// from design/parity/control-policy.json (agent.*). Change both together or the settings UI
// and the running provider disagree.
export const PROVIDER_IDS = ["opencode-go", "deepseek", "openai", "anthropic", "google", "custom"];
export const BUILTIN_PROVIDER_IDS = ["opencode-go", "deepseek", "openai", "anthropic", "google"];
export const API_IDS = [
  "openai-completions",
  "openai-responses",
  "anthropic-messages",
  "google-generative-ai",
];
export const THINKING_LEVELS = ["off", "minimal", "low", "medium", "high", "xhigh", "max"];

export const DEFAULT_PROVIDER = "opencode-go";
export const DEFAULT_API = "openai-completions";
export const DEFAULT_BASE_URL = "https://opencode.ai/inference/go/openai/v1";
export const DEFAULT_MODEL = "deepseek-v4.1-flash";
export const DEFAULT_THINKING_LEVEL = "medium";

export const PROVIDER_NAMES = {
  "opencode-go": "OpenCode Go",
  deepseek: "DeepSeek",
  openai: "OpenAI",
  anthropic: "Anthropic",
  google: "Google",
  custom: "自定义",
};

/** API protocols each built-in provider factory can stream. */
export const PROVIDER_APIS = {
  "opencode-go": [...API_IDS],
  deepseek: ["openai-completions"],
  openai: ["openai-responses"],
  anthropic: ["anthropic-messages"],
  google: ["google-generative-ai"],
  custom: [...API_IDS],
};

/** Static default endpoint per provider/API, used to prefill native settings. */
export const PROVIDER_BASE_URLS = {
  "opencode-go": {
    "openai-completions": "https://opencode.ai/inference/go/openai/v1",
    "openai-responses": "https://opencode.ai/inference/go/openai/v1",
    "anthropic-messages": "https://opencode.ai/inference/go/anthropic",
    "google-generative-ai": "https://opencode.ai/inference/go/google/v1beta",
  },
  deepseek: { "openai-completions": "https://api.deepseek.com" },
  openai: { "openai-responses": "https://api.openai.com/v1" },
  anthropic: { "anthropic-messages": "https://api.anthropic.com" },
  google: { "google-generative-ai": "https://generativelanguage.googleapis.com/v1beta" },
};

function text(value) {
  return typeof value === "string" ? value.trim() : "";
}

function isKnownProvider(value) {
  return PROVIDER_IDS.includes(value);
}

/** Document 11.2 rule 1: infer the provider from an old baseUrl. Unknown endpoints are custom. */
export function inferProvider(baseUrl) {
  const value = text(baseUrl).toLowerCase();
  if (value.includes("opencode.ai")) {
    return "opencode-go";
  }
  if (value.includes("api.deepseek.com")) {
    return "deepseek";
  }
  if (value.includes("api.openai.com")) {
    return "openai";
  }
  if (value.includes("api.anthropic.com")) {
    return "anthropic";
  }
  if (value.includes("generativelanguage.googleapis.com")) {
    return "google";
  }
  return "custom";
}

export function defaultApiFor(provider) {
  const apis = PROVIDER_APIS[provider];
  return apis && apis.length > 0 ? apis[0] : DEFAULT_API;
}

export function defaultBaseUrlFor(provider, api) {
  const urls = PROVIDER_BASE_URLS[provider];
  return (urls && urls[api]) || DEFAULT_BASE_URL;
}

function parseArray(value) {
  if (Array.isArray(value)) {
    return value;
  }
  if (typeof value === "string" && value.trim().length > 0) {
    try {
      const parsed = JSON.parse(value);
      return Array.isArray(parsed) ? parsed : null;
    } catch (_) {
      return null;
    }
  }
  return null;
}

// Identity is provider+api+id, so the same model id may exist under different protocols.
// Unknown providers become `custom`; the list is capped to bound the runtime config payload.
function normalizeCustomModels(raw, provider, api) {
  const items = parseArray(raw);
  if (!items) {
    return [];
  }
  const models = [];
  const seen = new Set();
  for (const item of items) {
    if (!item || typeof item !== "object" || Array.isArray(item)) {
      continue;
    }
    const id = text(item.id);
    if (id.length === 0) {
      continue;
    }
    const recordProvider = text(item.provider) || provider;
    const recordApi = API_IDS.includes(item.api) ? item.api : api;
    const normalizedProvider = isKnownProvider(recordProvider) ? recordProvider : "custom";
    const key = `${normalizedProvider}\u0000${recordApi}\u0000${id}`;
    if (seen.has(key)) {
      continue;
    }
    seen.add(key);
    models.push({
      provider: normalizedProvider,
      api: recordApi,
      id,
      name: text(item.name) || id,
    });
    if (models.length >= 200) {
      break;
    }
  }
  return models;
}

export function normalizeThinkingLevel(value) {
  return THINKING_LEVELS.includes(value) ? value : DEFAULT_THINKING_LEVEL;
}

/**
 * Normalize any host configuration (old or new) into the runtime shape.
 * Unknown fields such as `memoryStorage` and `databaseName` are preserved.
 *
 * Migration rules (docs/AGENT_PAGE_OVERHAUL.md 11.2): missing provider is inferred from
 * baseUrl, unknown provider becomes custom, unknown/missing api falls back to the preset
 * default, and a missing keyProvider binds to the inferred provider. `enabledTools` is only
 * deleted when the field is absent (meaning "all"); an explicit empty array stays empty and
 * means all tools are off.
 */
export function normalizeConfig(raw) {
  const source = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
  const rawProvider = text(source.provider);
  let provider;
  if (rawProvider === "custom") {
    provider = "custom";
  } else if (isKnownProvider(rawProvider)) {
    provider = rawProvider;
  } else if (rawProvider.length === 0) {
    // Document 11.2: infer from an old baseUrl; with no baseUrl at all, the
    // defaults in 11.1 (OpenCode Go) apply.
    provider = text(source.baseUrl).length > 0
      ? inferProvider(source.baseUrl)
      : DEFAULT_PROVIDER;
  } else {
    // Document 12.2: an unknown provider id behaves as the custom provider.
    provider = "custom";
  }

  const rawApi = text(source.api);
  const api = API_IDS.includes(rawApi) ? rawApi : defaultApiFor(provider);
  const baseUrl = text(source.baseUrl) || defaultBaseUrlFor(provider, api);
  // A saved model may not be in the catalog; settings still needs to round-trip it, so the
  // value is kept verbatim and the catalog adds a minimal fallback entry.
  const model = text(source.model) || DEFAULT_MODEL;
  const providerName = text(source.providerName) ||
    (provider === "custom" && rawProvider.length > 0 && rawProvider !== "custom"
      ? rawProvider
      : PROVIDER_NAMES[provider]);

  const normalized = {
    ...source,
    provider,
    providerName,
    api,
    baseUrl,
    model,
    apiKey: typeof source.apiKey === "string" ? source.apiKey : "",
    keyProvider: text(source.keyProvider) || provider,
    thinkingLevel: normalizeThinkingLevel(source.thinkingLevel),
    customModels: normalizeCustomModels(source.customModels, provider, api),
    sessionId: typeof source.sessionId === "string" ? source.sessionId : "",
    timezone: typeof source.timezone === "string" ? source.timezone : "",
    now: typeof source.now === "string" ? source.now : "",
    promptTemplate: typeof source.promptTemplate === "string" ? source.promptTemplate : "",
  };
  const tools = parseArray(source.enabledTools);
  if (tools) {
    normalized.enabledTools = tools.filter((name) => typeof name === "string");
  } else {
    delete normalized.enabledTools;
  }
  return normalized;
}
