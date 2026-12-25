import assert from "node:assert/strict";

const events = [];

globalThis.window = globalThis;
globalThis.QhHost = {
  getConfig() {
    return JSON.stringify({
      // Legacy shape: no provider/api/thinkingLevel/customModels.
      baseUrl: "https://api.deepseek.com",
      model: "deepseek-flash",
      apiKey: "sk-test",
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
  startHttp(requestId, method, url) {
    assert.equal(method, "GET");
    assert.equal(url, "https://api.deepseek.com/models");
    const payload = JSON.stringify({
      data: [
        { id: "deepseek-flash", display_name: "DeepSeek Flash" },
        { id: "remote-pro", display_name: "Remote Pro" },
      ],
    });
    setTimeout(() => {
      const dispatch = globalThis.QhHostHttp.dispatch;
      dispatch(JSON.stringify({ type: "headers", requestId, status: 200, headers: {} }));
      dispatch(JSON.stringify({
        type: "chunk",
        requestId,
        data: Buffer.from(payload, "utf8").toString("base64"),
      }));
      dispatch(JSON.stringify({ type: "end", requestId }));
    }, 0);
  },
  cancelHttp() {},
};

await import("../src/main.mjs");
await new Promise((resolve) => setTimeout(resolve, 0));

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
assert.equal(flash.name, "DeepSeek Flash");
assert.ok(deepseek.models.some((model) => model.id === "remote-pro"));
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
