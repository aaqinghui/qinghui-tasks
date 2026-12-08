import assert from "node:assert/strict";
import { BACKGROUND_CONTEXT } from "@earendil-works/chord/context";
import { createModels, InMemoryCredentialStore } from "@earendil-works/pi-ai";
import {
  Harness,
  createRegistry,
  defineExtension,
  defineTool,
} from "@earendil-works/pi-durable";
import { MemoryStorage } from "@earendil-works/pi-durable/storage/memory";
import { obj } from "@earendil-works/pi-schema";

const credentials = new InMemoryCredentialStore();
await credentials.modify("opencode-go", async () => ({ type: "api_key", key: "test" }));
const models = createModels({ credentials });

const tool = defineTool({
  name: "task_list",
  description: "查询任务。",
  parameters: obj({}),
  replay: "safe",
  execute: async () => ({ output: [{ type: "text", text: "{}" }] }),
});
const registry = createRegistry();
registry.install(defineExtension({ name: "test-tools", tools: [tool] }));

const harness = await Harness.open(new MemoryStorage(), { models, registry }, BACKGROUND_CONTEXT);
const conversation = await harness.root(BACKGROUND_CONTEXT, {
  agent: {
    model: { provider: "opencode-go", modelId: "test" },
    instructions: "初始提示",
    tools: null,
  },
});

// Every shape the runtime sends: all tools (null), a subset, and none (empty array).
await conversation.configure({ instructions: "第二条消息", tools: [tool] }, BACKGROUND_CONTEXT);
await conversation.configure({ instructions: "第三条消息", tools: [] }, BACKGROUND_CONTEXT);
await conversation.configure({ instructions: "第四条消息", tools: null }, BACKGROUND_CONTEXT);

assert.ok(conversation.id !== undefined);
console.log("configure.test.mjs: OK");
