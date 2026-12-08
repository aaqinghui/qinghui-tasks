import assert from "node:assert/strict";
import {
  DEFAULT_API,
  DEFAULT_BASE_URL,
  DEFAULT_MODEL,
  DEFAULT_PROVIDER,
  DEFAULT_THINKING_LEVEL,
  inferProvider,
  normalizeConfig,
} from "../src/config.mjs";

const defaults = normalizeConfig({});
assert.equal(defaults.provider, DEFAULT_PROVIDER);
assert.equal(defaults.providerName, "OpenCode Go");
assert.equal(defaults.api, DEFAULT_API);
assert.equal(defaults.baseUrl, DEFAULT_BASE_URL);
assert.equal(defaults.model, DEFAULT_MODEL);
assert.equal(defaults.thinkingLevel, DEFAULT_THINKING_LEVEL);
assert.equal(defaults.keyProvider, DEFAULT_PROVIDER);
assert.deepEqual(defaults.customModels, []);
assert.equal(defaults.apiKey, "");
assert.equal(defaults.enabledTools, undefined);

// Old native configuration: provider/api/thinkingLevel/customModels are absent.
const old = normalizeConfig({
  baseUrl: "https://opencode.ai/inference/go/openai/v1",
  model: "deepseek-v4.1-flash",
  apiKey: "sk-test-not-real",
  sessionId: "session-1",
  timezone: "Asia/Shanghai",
  now: "2026-12-09T10:00:00Z",
  enabledTools: ["task_get", "metadata_list", 7],
  promptTemplate: "先给结论",
  memoryStorage: true,
});
assert.equal(old.provider, "opencode-go");
assert.equal(old.api, "openai-completions");
assert.equal(old.thinkingLevel, "medium");
assert.equal(old.baseUrl, "https://opencode.ai/inference/go/openai/v1");
assert.equal(old.model, "deepseek-v4.1-flash");
assert.equal(old.apiKey, "sk-test-not-real");
assert.equal(old.keyProvider, "opencode-go");
assert.deepEqual(old.customModels, []);
assert.deepEqual(old.enabledTools, ["task_get", "metadata_list"]);
assert.equal(old.promptTemplate, "先给结论");
assert.equal(old.timezone, "Asia/Shanghai");
assert.equal(old.now, "2026-12-09T10:00:00Z");
assert.equal(old.memoryStorage, true);

assert.equal(inferProvider("https://opencode.ai/inference/go/openai/v1"), "opencode-go");
assert.equal(inferProvider("https://api.deepseek.com/v1"), "deepseek");
assert.equal(inferProvider("https://api.openai.com/v1"), "openai");
assert.equal(inferProvider("https://api.anthropic.com"), "anthropic");
assert.equal(inferProvider("https://generativelanguage.googleapis.com/v1beta"), "google");
assert.equal(inferProvider("https://gateway.example.com/v1"), "custom");
assert.equal(inferProvider(""), "custom");

assert.equal(normalizeConfig({ baseUrl: "https://api.deepseek.com" }).provider, "deepseek");
assert.equal(normalizeConfig({ baseUrl: "https://api.deepseek.com" }).api, "openai-completions");
assert.equal(normalizeConfig({ baseUrl: "https://api.openai.com/v1" }).api, "openai-responses");
assert.equal(normalizeConfig({ baseUrl: "https://api.anthropic.com" }).api, "anthropic-messages");
assert.equal(
  normalizeConfig({ baseUrl: "https://generativelanguage.googleapis.com/v1beta" }).api,
  "google-generative-ai",
);

// Missing provider with no baseUrl falls back to OpenCode Go defaults.
assert.equal(normalizeConfig({ model: "other" }).provider, "opencode-go");
assert.equal(normalizeConfig({ model: "other" }).baseUrl, DEFAULT_BASE_URL);

// Unknown provider ids behave as custom (document 12.2).
const unknown = normalizeConfig({
  provider: "my-gateway",
  baseUrl: "https://gateway.example.com/v1",
  model: "my-model",
});
assert.equal(unknown.provider, "custom");
assert.equal(unknown.providerName, "my-gateway");
assert.equal(unknown.api, "openai-completions");
assert.equal(unknown.baseUrl, "https://gateway.example.com/v1");

// Custom provider without an api defaults to completions.
const custom = normalizeConfig({ provider: "custom", baseUrl: "https://gateway.example.com/v1" });
assert.equal(custom.provider, "custom");
assert.equal(custom.providerName, "自定义");
assert.equal(custom.api, "openai-completions");
assert.equal(custom.keyProvider, "custom");

// Bad thinking level falls back to medium; keyProvider defaults to the provider.
const thinking = normalizeConfig({ provider: "deepseek", thinkingLevel: "turbo" });
assert.equal(thinking.thinkingLevel, "medium");
assert.equal(thinking.keyProvider, "deepseek");
assert.equal(normalizeConfig({ provider: "deepseek", thinkingLevel: "high" }).thinkingLevel, "high");

// Custom models: valid ids kept, duplicates and invalid entries dropped.
const catalog = normalizeConfig({
  provider: "deepseek",
  api: "openai-completions",
  customModels: [
    { provider: "deepseek", api: "openai-completions", id: "my-model", name: "My Model" },
    { id: "my-model", name: "Duplicate" },
    { id: "", name: "Missing id" },
    { id: "second" },
    { id: "wrong-api", provider: "deepseek", api: "anthropic-messages" },
  ],
});
assert.deepEqual(catalog.customModels, [
  { provider: "deepseek", api: "openai-completions", id: "my-model", name: "My Model" },
  { provider: "deepseek", api: "openai-completions", id: "second", name: "second" },
  {
    provider: "deepseek",
    api: "anthropic-messages",
    id: "wrong-api",
    name: "wrong-api",
  },
]);

// A JSON string from the native bridge is parsed by the runtime, not here, but an
// object with only legacy fields must not lose them.
const legacy = normalizeConfig(JSON.parse(JSON.stringify({
  baseUrl: "https://api.deepseek.com",
  model: "deepseek-flash",
  apiKey: "sk-legacy",
})));
assert.equal(legacy.provider, "deepseek");
assert.equal(legacy.model, "deepseek-flash");
assert.equal(legacy.apiKey, "sk-legacy");
assert.equal(legacy.baseUrl, "https://api.deepseek.com");

// Native stores may forward the JSON columns as strings; both forms normalize.
const jsonStrings = normalizeConfig({
  provider: "deepseek",
  customModels: "[{\"provider\":\"deepseek\",\"api\":\"openai-completions\",\"id\":\"my-model\",\"name\":\"My Model\"}]",
  enabledTools: "[\"task_get\",\"metadata_list\"]",
});
assert.deepEqual(jsonStrings.customModels, [
  { provider: "deepseek", api: "openai-completions", id: "my-model", name: "My Model" },
]);
assert.deepEqual(jsonStrings.enabledTools, ["task_get", "metadata_list"]);
assert.deepEqual(normalizeConfig({ customModels: "not json" }).customModels, []);

console.log("config.test.mjs: OK");
