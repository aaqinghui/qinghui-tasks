// Remote model listing for the assistant settings page.
//
// The user must explicitly confirm a refresh before this module is called. It talks to the
// configured provider's model endpoint with the saved API key; it never runs during startup,
// page entry or model-menu opening.

const REQUEST_TIMEOUT_MS = 15000;
// Bound the settings payload; providers can return thousands of variants.
const MAX_MODELS = 500;

function text(value) {
  return typeof value === "string" ? value.trim() : "";
}

/** Versioned model endpoint for the provider protocol. Anthropic needs `/v1` unless the
 * configured base already carries a version; Gemini takes the key as a query parameter. */
export function modelsEndpoint(config) {
  const base = text(config && config.baseUrl).replace(/\/+$/, "");
  if (base.length === 0) {
    return "";
  }
  const api = text(config && config.api);
  if (api === "google-generative-ai") {
    const key = encodeURIComponent(text(config.apiKey));
    return `${base}/models${key.length > 0 ? `?key=${key}` : ""}`;
  }
  if (api === "anthropic-messages" && !/\/v\d+[a-z0-9-]*$/i.test(base)) {
    return `${base}/v1/models`;
  }
  return `${base}/models`;
}

/** Authentication headers for the provider protocol. API keys stay out of URLs except Gemini. */
export function modelsHeaders(config) {
  const api = text(config && config.api);
  const key = text(config && config.apiKey);
  if (api === "anthropic-messages") {
    return {
      "x-api-key": key,
      "anthropic-version": "2023-06-01",
    };
  }
  if (api === "google-generative-ai") {
    return {};
  }
  return key.length > 0 ? { Authorization: `Bearer ${key}` } : {};
}

/** Accepts OpenAI/Anthropic `{data:[...]}` and Gemini `{models:[...]}` payloads. */
export function parseRemoteModels(payload) {
  if (!payload || typeof payload !== "object") {
    return [];
  }
  const raw = Array.isArray(payload.data)
    ? payload.data
    : (Array.isArray(payload.models) ? payload.models : null);
  if (!raw) {
    return [];
  }
  const models = [];
  const seen = new Set();
  for (const item of raw) {
    if (!item || typeof item !== "object") {
      continue;
    }
    const rawName = text(item.name);
    let id = text(item.id);
    if (id.length === 0) {
      id = rawName.replace(/^models\//, "");
    }
    if (id.length === 0 || seen.has(id)) {
      continue;
    }
    seen.add(id);
    const name = text(item.display_name) || text(item.displayName) ||
      (rawName.startsWith("models/") ? "" : rawName) || id;
    models.push({ id, name });
    if (models.length >= MAX_MODELS) {
      break;
    }
  }
  return models;
}

export async function fetchRemoteModels(config, fetchImpl = globalThis.fetch) {
  const apiKey = text(config && config.apiKey);
  if (apiKey.length === 0) {
    throw new Error("请先填写 API Key");
  }
  const endpoint = modelsEndpoint(config);
  if (endpoint.length === 0) {
    throw new Error("API 地址不能为空");
  }
  if (typeof fetchImpl !== "function") {
    throw new Error("network unavailable");
  }
  const controller = typeof AbortController === "function" ? new AbortController() : null;
  const timer = controller
    ? setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS)
    : null;
  try {
    const response = await fetchImpl(endpoint, {
      method: "GET",
      headers: modelsHeaders(config),
      signal: controller ? controller.signal : undefined,
    });
    if (!response || typeof response.ok !== "boolean") {
      throw new Error("network unavailable");
    }
    if (!response.ok) {
      throw new Error(`${response.status} ${response.statusText || ""}`.trim());
    }
    const payload = await response.json();
    const models = parseRemoteModels(payload);
    if (models.length === 0) {
      // An empty success is a contract mismatch, not a valid empty selection; surface it as
      // an error so the page keeps the previous catalog instead of clearing the model list.
      throw new Error("提供商没有返回可用模型");
    }
    return models;
  } catch (error) {
    // Native fetch rejects with AbortError/DOMException; normalize it to the same "network
    // timeout" text both hosts already map to a retryable message.
    if (error && (error.name === "AbortError" || /aborted/i.test(String(error.message)))) {
      throw new Error("network timeout");
    }
    throw error;
  } finally {
    if (timer) {
      clearTimeout(timer);
    }
  }
}
