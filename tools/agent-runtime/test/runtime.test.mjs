import assert from "node:assert/strict";

const nodeFetch = globalThis.fetch;

const apiKey = process.env.QH_AGENT_API_KEY || "";
if (!apiKey) {
  console.log("SKIP: QH_AGENT_API_KEY is not set");
  process.exit(0);
}

const messages = [];
const calls = [];
const approved = new Set();
const tasks = new Map();

globalThis.window = globalThis;
globalThis.__QH_AGENT_DEBUG__ = Boolean(process.env.QH_AGENT_DEBUG);
globalThis.__QH_AGENT_CONFIG__ = {
  apiKey,
  baseUrl: process.env.QH_AGENT_BASE_URL || "https://opencode.ai/inference/go/openai/v1",
  model: "deepseek-v4.1-flash",
  timezone: "Asia/Shanghai",
  now: "2026-12-07T10:00:00+08:00",
  memoryStorage: true,
};
globalThis.QhHost = {
  getConfig() {
    return JSON.stringify(globalThis.__QH_AGENT_CONFIG__);
  },
  callTool(name, argsJson, operationId) {
    calls.push({ name, argsJson, operationId });
    const write = ["task_create", "task_update", "task_complete", "task_move", "task_delete"].includes(name);
    if (write && !approved.has(operationId)) {
      return JSON.stringify({ ok: false, code: "APPROVAL_REQUIRED", message: "需要审批", data: null });
    }
    approved.delete(operationId);
    const args = JSON.parse(argsJson);
    if (name === "task_create") {
      const task = {
        id: `task_${operationId.replace(/[^a-zA-Z0-9]/g, "_")}`,
        title: args.title,
        dueDate: args.dueDate || null,
        dueTime: args.dueTime || null,
        projectId: args.projectId || "inbox",
        version: 1,
      };
      tasks.set(task.id, task);
      return JSON.stringify({ ok: true, data: { task, replayed: false, warnings: [] } });
    }
    return JSON.stringify({ ok: true, data: {} });
  },
  approveOperation(operationId) {
    approved.add(operationId);
  },
  ...(process.env.QH_AGENT_NATIVE_FETCH ? {
    startHttp(requestId, method, url, headersJson, body) {
      nodeFetch(url, {
        method,
        headers: JSON.parse(headersJson),
        body: body || undefined,
      }).then(async (response) => {
        const headers = {};
        response.headers.forEach((value, key) => { headers[key] = value; });
        globalThis.QhHostHttp.dispatch(JSON.stringify({
          type: "headers",
          requestId,
          status: response.status,
          headers,
        }));
        const reader = response.body.getReader();
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          globalThis.QhHostHttp.dispatch(JSON.stringify({
            type: "chunk",
            requestId,
            data: Buffer.from(value).toString("base64"),
          }));
        }
        globalThis.QhHostHttp.dispatch(JSON.stringify({ type: "end", requestId }));
      }).catch((error) => {
        globalThis.QhHostHttp.dispatch(JSON.stringify({
          type: "error",
          requestId,
          message: error.message,
        }));
      });
    },
    cancelHttp() {},
  } : {}),
  postMessage(raw) {
    const message = JSON.parse(raw);
    messages.push(message);
    if (process.env.QH_AGENT_DEBUG) {
      console.error("MSG", JSON.stringify(message).slice(0, 600));
    }
    if (message.type === "agentApproval") {
      setTimeout(() => globalThis.QhAgent.approve(message.operationId, true), 0);
    }
  },
};

await import("../src/main.mjs");

function waitFor(predicate, timeoutMs = 120000) {
  return new Promise((resolve, reject) => {
    const started = Date.now();
    const timer = setInterval(() => {
      if (predicate()) {
        clearInterval(timer);
        resolve();
      } else if (Date.now() - started > timeoutMs) {
        clearInterval(timer);
        reject(new Error("timeout waiting for runtime"));
      }
    }, 100);
  });
}

// Send before the runtime reports ready: the runtime must wait for its pending start
// instead of reporting "模型尚未配置".
await globalThis.QhAgent.send("请用 task_create 创建任务：明天下午三点交周报。", "e2e-create");
await waitFor(() => {
  const snapshots = messages.filter((message) => message.type === "agentSnapshot");
  return snapshots.some((snapshot) => snapshot.status === "idle" &&
    snapshot.messages.some((message) => message.role === "assistant" && message.text.length > 0) &&
    snapshot.messages.filter((message) => message.role === "user").length === 1);
});

const snapshots = messages.filter((message) => message.type === "agentSnapshot");
assert.ok(snapshots.some((snapshot) => snapshot.streamingText.length > 0), "expected streamed assistant text");
assert.ok(messages.some((message) => message.type === "agentApproval"), "expected an approval request");
assert.equal(tasks.size, 1, "expected exactly one created task");
assert.ok(calls.some((call) => call.name === "task_create" && call.operationId.includes(":")), "expected a native tool call");
const created = [...tasks.values()][0];
assert.equal(created.title, "交周报");
assert.equal(created.dueDate, "2026-12-08");
assert.equal(created.dueTime, "15:00");

const final = snapshots[snapshots.length - 1];
const answer = final.messages.filter((message) => message.role === "assistant").pop();
assert.ok(answer && answer.text.length > 0, "expected a final assistant answer");
assert.ok(final.results.some((result) => result.task && result.task.title === "交周报"),
  "expected a business result card for the created task");
assert.ok(messages.some((message) => message.type === "agentTaskChanged"),
  "expected an agent task sync event");
const firstConversationId = messages.find((message) => message.type === "agentReady").conversationId;

await globalThis.QhAgent.newConversation();
await waitFor(() => messages.filter((message) => message.type === "agentReady").length >= 2);
const freshSnapshot = messages.filter((message) => message.type === "agentSnapshot").pop();
const secondConversationReady = messages.filter((message) => message.type === "agentReady").pop();
assert.equal(freshSnapshot.conversationId, secondConversationReady.conversationId);
assert.equal(freshSnapshot.messages.length, 0, "expected an empty snapshot for a new conversation");
await globalThis.QhAgent.send("请用 task_create 创建任务：明天上午十点开会。", "e2e-second");
await waitFor(() => {
  const latest = messages.filter((message) => message.type === "agentSnapshot").pop();
  return latest && latest.status === "idle" &&
    latest.messages.some((message) => message.role === "user" && message.text.includes("十点"));
});

await globalThis.QhAgent.history();
await waitFor(() => messages.some((message) => message.type === "agentHistory"));
const history = messages.filter((message) => message.type === "agentHistory").pop();
assert.equal(history.conversations.length, 2, "expected two conversations");
assert.ok(history.conversations.some((item) => item.title.includes("明天")), "expected conversation title from first user message");
assert.ok(history.conversations.some((item) => item.current), "expected a current conversation");
assert.ok(history.conversations.every((item) =>
  typeof item.updatedAt === "number" && item.updatedAt > 0), "expected epoch-ms updatedAt");
assert.ok(history.conversations[0].updatedAt >= history.conversations[1].updatedAt,
  "expected updatedAt descending");

await globalThis.QhAgent.openConversation(firstConversationId);
await waitFor(() => {
  const latest = messages.filter((message) => message.type === "agentSnapshot").pop();
  return latest && latest.conversationId === firstConversationId &&
    latest.messages.some((message) => message.role === "user");
});

await globalThis.QhAgent.renameConversation(firstConversationId, "周报会话");
await waitFor(() => {
  const latest = messages.filter((message) => message.type === "agentHistory").pop();
  return latest && latest.conversations.some((item) => item.id === firstConversationId && item.title === "周报会话");
});
const secondConversationId = history.conversations.find((item) => item.id !== firstConversationId).id;
await globalThis.QhAgent.deleteConversation(secondConversationId);
await waitFor(() => {
  const latest = messages.filter((message) => message.type === "agentHistory").pop();
  return latest && latest.conversations.length === 1 && latest.conversations[0].id === firstConversationId;
});

await globalThis.QhAgent.deleteConversation(firstConversationId);
await waitFor(() => {
  const latest = messages.filter((message) => message.type === "agentHistory").pop();
  return latest && latest.conversations.length === 1 &&
    latest.conversations[0].id !== firstConversationId && latest.conversations[0].current === true;
});
const replacementConversationId = messages.filter((message) => message.type === "agentHistory").pop()
  .conversations[0].id;
assert.ok(messages.some((message) => message.type === "agentMarkdown" &&
  Array.isArray(message.messages) &&
  message.messages.some((item) => Array.isArray(item.blocks) && item.blocks.length > 0)),
  "expected Markdown AST for assistant messages");
assert.ok(messages.some((message) => message.type === "agentMarkdown" && message.streaming !== null),
  "expected streaming Markdown AST while the model runs");
const replacementSnapshot = messages.filter((message) => message.type === "agentSnapshot").pop();
assert.equal(replacementSnapshot.conversationId, replacementConversationId);
assert.equal(replacementSnapshot.messages.length, 0,
  "expected an empty snapshot after deleting the current conversation");

console.log(JSON.stringify({
  ok: true,
  task: created,
  answer: answer.text,
  snapshots: snapshots.length,
  conversations: history.conversations,
  renamed: "周报会话",
  deleted: secondConversationId,
  deletedCurrent: firstConversationId,
  replacement: replacementConversationId,
  calls: calls.map((call) => ({ name: call.name, operationId: call.operationId })),
}, null, 2));
await globalThis.QhAgent.stop();
process.exit(0);
