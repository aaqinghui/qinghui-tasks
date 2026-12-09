import assert from "node:assert/strict";
import {
  activeModel,
  buildCatalog,
  buildProvider,
  createRuntimeModels,
  resolveThinkingLevel,
} from "../src/catalog.mjs";
import { normalizeConfig } from "../src/config.mjs";

const base = normalizeConfig({
  provider: "deepseek",
  api: "openai-completions",
  baseUrl: "https://api.deepseek.com",
  model: "deepseek-flash",
  apiKey: "sk-not-a-real-key",
});

const catalog = buildCatalog(base);
assert.equal(catalog.type, "agentModels");
assert.equal(catalog.v, 1);
const ids = catalog.providers.map((provider) => provider.id);
assert.deepEqual(ids, ["opencode-go", "deepseek", "openai", "anthropic", "google", "custom"]);

const opencode = catalog.providers.find((provider) => provider.id === "opencode-go");
assert.deepEqual(opencode.apis, [
  "openai-completions",
  "openai-responses",
  "anthropic-messages",
  "google-generative-ai",
]);
assert.equal(
  opencode.baseUrls["anthropic-messages"],
  "https://opencode.ai/inference/go/anthropic",
);
assert.equal(
  opencode.baseUrls["google-generative-ai"],
  "https://opencode.ai/inference/go/google/v1beta",
);
const opencodeFlash = opencode.models.find((model) => model.id === "deepseek-v4.1-flash");
assert.ok(opencodeFlash, "opencode-go catalog should include deepseek-v4.1-flash");
assert.equal(opencodeFlash.api, "openai-completions");
assert.equal(opencodeFlash.reasoning, true);
assert.ok(Array.isArray(opencodeFlash.thinkingLevels));
assert.equal(opencodeFlash.contextWindow, 1000000);
assert.equal(opencodeFlash.maxTokens, 384000);

const deepseek = catalog.providers.find((provider) => provider.id === "deepseek");
assert.deepEqual(deepseek.apis, ["openai-completions"]);
const flash = deepseek.models.find((model) => model.id === "deepseek-flash");
assert.ok(flash, "deepseek catalog should include deepseek-flash");
assert.equal(flash.name, "DeepSeek V4.1 Flash");
assert.deepEqual(flash.thinkingLevels, ["off", "low", "high", "max"]);

// Every provider entry is chat-only: no classifier/image ids leak in.
for (const provider of catalog.providers) {
  for (const model of provider.models) {
    assert.equal(typeof model.api, "string");
    assert.equal(typeof model.reasoning, "boolean");
    assert.ok(Array.isArray(model.thinkingLevels));
  }
}

// Thinking level clamping: deepseek-flash has no medium, so it becomes high.
const flashModel = activeModel(base);
assert.equal(flashModel.id, "deepseek-flash");
assert.equal(resolveThinkingLevel(base, flashModel), "high");
assert.equal(resolveThinkingLevel({ ...base, thinkingLevel: "xhigh" }, flashModel), "max");
assert.equal(resolveThinkingLevel({ ...base, thinkingLevel: "low" }, flashModel), "low");

const nonReasoning = normalizeConfig({
  provider: "openai",
  api: "openai-responses",
  baseUrl: "https://api.openai.com/v1",
  model: "gpt-4.1",
});
assert.equal(resolveThinkingLevel(nonReasoning, activeModel(nonReasoning)), "off");

// Unknown model: a minimal model keeps the old configuration startable.
const fallback = normalizeConfig({
  provider: "opencode-go",
  api: "openai-completions",
  baseUrl: "https://opencode.ai/inference/go/openai/v1",
  model: "ghost-model",
});
const fallbackProvider = buildProvider(fallback);
const fallbackModel = fallbackProvider.getModels().find((model) => model.id === "ghost-model");
assert.ok(fallbackModel, "unknown model should get a minimal fallback entry");
assert.equal(fallbackModel.baseUrl, fallback.baseUrl);
assert.equal(fallbackModel.provider, "opencode-go");
assert.equal(resolveThinkingLevel(fallback, fallbackModel), "off");

// Custom models matching provider/api are appended and use the configured baseUrl.
const withCustom = normalizeConfig({
  provider: "deepseek",
  api: "openai-completions",
  baseUrl: "https://gateway.example.com/v1",
  model: "my-model",
  customModels: [
    { provider: "deepseek", api: "openai-completions", id: "my-model", name: "My Model" },
    { provider: "deepseek", api: "anthropic-messages", id: "other-api", name: "Other API" },
  ],
});
const customProvider = buildProvider(withCustom);
const customModel = customProvider.getModels().find((model) => model.id === "my-model");
assert.ok(customModel, "custom model should be appended to the provider");
assert.equal(customModel.name, "My Model");
assert.equal(customModel.baseUrl, "https://gateway.example.com/v1");
assert.equal(customModel.api, "openai-completions");
assert.ok(customProvider.getModels().some((model) => model.id === "deepseek-flash"));
assert.ok(!customProvider.getModels().some((model) => model.id === "other-api"));

const customCatalog = buildCatalog(withCustom);
const deepseekCatalog = customCatalog.providers.find((provider) => provider.id === "deepseek");
assert.ok(deepseekCatalog.models.some((model) => model.id === "my-model"));
assert.deepEqual(customCatalog.customModels, [
  { provider: "deepseek", api: "openai-completions", id: "my-model", name: "My Model" },
  { provider: "deepseek", api: "anthropic-messages", id: "other-api", name: "Other API" },
]);

// Custom provider uses createProvider with the configured API adapter.
const customOnly = normalizeConfig({
  provider: "custom",
  providerName: "我的网关",
  api: "anthropic-messages",
  baseUrl: "https://gateway.example.com/anthropic",
  model: "my-model",
  customModels: [
    { provider: "custom", api: "anthropic-messages", id: "my-model", name: "My Model" },
  ],
});
const customOnlyProvider = buildProvider(customOnly);
assert.equal(customOnlyProvider.id, "custom");
assert.equal(customOnlyProvider.name, "我的网关");
assert.equal(customOnlyProvider.baseUrl, "https://gateway.example.com/anthropic");
const customOnlyModel = customOnlyProvider.getModels().find((model) => model.id === "my-model");
assert.ok(customOnlyModel);
assert.equal(customOnlyModel.provider, "custom");
assert.equal(customOnlyModel.api, "anthropic-messages");
assert.equal(typeof customOnlyProvider.stream, "function");
assert.equal(typeof customOnlyProvider.streamSimple, "function");

const customOnlyCatalog = buildCatalog(customOnly);
const customEntry = customOnlyCatalog.providers.find((provider) => provider.id === "custom");
assert.equal(customEntry.name, "我的网关");
assert.deepEqual(customEntry.apis, [
  "openai-completions",
  "openai-responses",
  "anthropic-messages",
  "google-generative-ai",
]);
assert.equal(customEntry.baseUrls["anthropic-messages"], "https://gateway.example.com/anthropic");
assert.ok(customEntry.models.some((model) => model.id === "my-model"));

// A model configured under another API still appears in the active catalog.
const switched = normalizeConfig({
  provider: "deepseek",
  api: "anthropic-messages",
  baseUrl: "https://api.deepseek.com",
  model: "deepseek-flash",
});
const switchedCatalog = buildCatalog(switched).providers.find((provider) => provider.id === "deepseek");
assert.ok(switchedCatalog.models.some((model) =>
  model.id === "deepseek-flash" && model.api === "anthropic-messages"));

// Models collection resolves the configured provider/model without a key.
const models = await createRuntimeModels(base);
const resolved = models.getModel("deepseek", "deepseek-flash");
assert.ok(resolved);
assert.equal(resolved.provider, "deepseek");
assert.equal(models.getProvider("deepseek").id, "deepseek");

console.log("catalog.test.mjs: OK");

// A confirmed remote refresh replaces the active provider's directory with the fetched list.
const remoteCatalog = buildCatalog(base, [
  { id: "remote-flash", name: "Remote Flash" },
  { id: "remote-pro", name: "Remote Pro" },
]);
const remoteDeepseek = remoteCatalog.providers.find((provider) => provider.id === "deepseek");
assert.ok(remoteDeepseek.models.some((model) => model.id === "remote-flash"));
assert.ok(remoteDeepseek.models.some((model) => model.id === "remote-pro"));
assert.ok(remoteDeepseek.models.some((model) => model.id === base.model));
assert.ok(!remoteDeepseek.models.some((model) => model.id === "deepseek-v4-pro"));
const staticDeepseek = catalog.providers.find((provider) => provider.id === "deepseek");
assert.ok(staticDeepseek.models.some((model) => model.id === "deepseek-v4-pro"));

console.log("catalog.test.mjs: remote OK");
