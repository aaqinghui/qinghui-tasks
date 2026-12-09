import assert from "node:assert/strict";
import {
  fetchRemoteModels,
  modelsEndpoint,
  modelsHeaders,
  parseRemoteModels,
} from "../src/remote-models.mjs";

const deepseek = {
  provider: "deepseek",
  api: "openai-completions",
  baseUrl: "https://api.deepseek.com/",
  apiKey: "sk-test",
};
assert.equal(modelsEndpoint(deepseek), "https://api.deepseek.com/models");
assert.deepEqual(modelsHeaders(deepseek), { Authorization: "Bearer sk-test" });

const openai = {
  provider: "openai",
  api: "openai-responses",
  baseUrl: "https://api.openai.com/v1",
  apiKey: "sk-test",
};
assert.equal(modelsEndpoint(openai), "https://api.openai.com/v1/models");

const anthropic = {
  provider: "anthropic",
  api: "anthropic-messages",
  baseUrl: "https://api.anthropic.com",
  apiKey: "sk-ant-test",
};
assert.equal(modelsEndpoint(anthropic), "https://api.anthropic.com/v1/models");
assert.deepEqual(modelsHeaders(anthropic), {
  "x-api-key": "sk-ant-test",
  "anthropic-version": "2023-06-01",
});

const google = {
  provider: "google",
  api: "google-generative-ai",
  baseUrl: "https://generativelanguage.googleapis.com/v1beta",
  apiKey: "goog-key",
};
assert.equal(
  modelsEndpoint(google),
  "https://generativelanguage.googleapis.com/v1beta/models?key=goog-key",
);
assert.deepEqual(modelsHeaders(google), {});

assert.deepEqual(
  parseRemoteModels({
    data: [
      { id: "deepseek-chat", display_name: "DeepSeek Chat" },
      { id: "deepseek-chat", display_name: "duplicate" },
      { id: "" },
      { name: "no-id" },
      "not-an-object",
    ],
  }),
  [
    { id: "deepseek-chat", name: "DeepSeek Chat" },
    { id: "no-id", name: "no-id" },
  ],
);
assert.deepEqual(
  parseRemoteModels({
    models: [
      { name: "models/gemini-2.5-pro", displayName: "Gemini 2.5 Pro" },
      { name: "models/gemini-2.5-flash" },
    ],
  }),
  [
    { id: "gemini-2.5-pro", name: "Gemini 2.5 Pro" },
    { id: "gemini-2.5-flash", name: "gemini-2.5-flash" },
  ],
);
assert.deepEqual(parseRemoteModels({ data: [] }), []);
assert.deepEqual(parseRemoteModels(null), []);

const calls = [];
const fakeFetch = async (url, init) => {
  calls.push({ url, init });
  return {
    ok: true,
    status: 200,
    statusText: "OK",
    json: async () => ({ data: [{ id: "remote-a", name: "Remote A" }] }),
  };
};
const models = await fetchRemoteModels(deepseek, fakeFetch);
assert.deepEqual(models, [{ id: "remote-a", name: "Remote A" }]);
assert.equal(calls.length, 1);
assert.equal(calls[0].url, "https://api.deepseek.com/models");
assert.equal(calls[0].init.method, "GET");
assert.equal(calls[0].init.headers.Authorization, "Bearer sk-test");

await assert.rejects(
  () => fetchRemoteModels({ ...deepseek, apiKey: "" }, fakeFetch),
  /API Key/,
);
await assert.rejects(
  () => fetchRemoteModels(deepseek, async () => ({
    ok: false,
    status: 401,
    statusText: "Unauthorized",
    json: async () => ({}),
  })),
  /401/,
);
await assert.rejects(
  () => fetchRemoteModels(deepseek, async () => ({
    ok: true,
    status: 200,
    statusText: "OK",
    json: async () => ({ data: [] }),
  })),
  /没有返回可用模型/,
);
await assert.rejects(
  () => fetchRemoteModels(deepseek, async () => {
    const aborted = new Error("Aborted");
    aborted.name = "AbortError";
    throw aborted;
  }),
  /network timeout/,
);

console.log("remote-models.test.mjs: OK");
