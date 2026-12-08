import assert from "node:assert/strict";

const events = [];

globalThis.window = globalThis;
globalThis.QhHost = {
  getConfig() {
    return JSON.stringify({
      // Legacy shape: no provider/api/thinkingLevel/customModels.
      baseUrl: "https://api.deepseek.com",
      model: "deepseek-flash",
      apiKey: "",
      timezone: "Asia/Shanghai",
      now: "2026-12-09T10:00:00Z",
      enabledTools: ["metadata_list", "task_list", "task_get"],
    });
  },
  postMessage(raw) {
    events.push(JSON.parse(raw));
  },
  callTool() {
    throw new Error("read tools are not expected in this test");
  },
};

await import("../src/main.mjs");
await new Promise((resolve) => setTimeout(resolve, 0));

// Without an API key the runtime reports the missing config but the catalog
// still answers, because the static directory does not need credentials.
assert.ok(events.some((event) => event.type === "agentConfigMissing"));
assert.equal(typeof globalThis.QhAgent.models, "function");
await globalThis.QhAgent.models();
await new Promise((resolve) => setTimeout(resolve, 0));

const catalog = events.find((event) => event.type === "agentModels");
assert.ok(catalog, "expected an agentModels event");
assert.equal(catalog.v, 1);
assert.deepEqual(catalog.providers.map((provider) => provider.id), [
  "opencode-go",
  "deepseek",
  "openai",
  "anthropic",
  "google",
  "custom",
]);
const deepseek = catalog.providers.find((provider) => provider.id === "deepseek");
assert.equal(deepseek.name, "DeepSeek");
const flash = deepseek.models.find((model) => model.id === "deepseek-flash");
assert.ok(flash);
assert.equal(flash.api, "openai-completions");
assert.deepEqual(flash.thinkingLevels, ["off", "low", "high", "max"]);
assert.equal(typeof flash.contextWindow, "number");
assert.equal(typeof flash.maxTokens, "number");
assert.ok(Array.isArray(catalog.customModels));

const serialized = JSON.stringify(catalog);
assert.ok(!serialized.includes("apiKey"), "catalog must not echo credentials");
assert.ok(!serialized.includes("enabledTools"), "catalog must not echo tool settings");

// The event is emitted through QhHost.postMessage, exactly like other events.
assert.ok(events.indexOf(catalog) > events.indexOf(events.find((event) =>
  event.type === "agentConfigMissing")));

console.log("models-event.test.mjs: OK");
