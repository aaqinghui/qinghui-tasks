import assert from "node:assert/strict";
import {
  applyLiveToolStatuses,
  buildSnapshotMessages,
  buildStreamingMessage,
  toolResultsFromEntries,
} from "../src/snapshot.mjs";
import { summarizeToolInput, summarizeToolResult } from "../src/tools.mjs";

function entry(id, kind, message) {
  return { id, kind, model: [message] };
}

const projectName = (id) => (id === "work" ? "工作" : "");

assert.equal(
  summarizeToolInput("task_list", {
    status: "completed",
    completedPreset: "this_week",
  }),
  "查询已完成 · 本周完成",
);

const entries = [
  entry(1, "pi.user", { role: "user", content: "请创建任务" }),
  entry(2, "pi.assistant", {
    role: "assistant",
    content: [
      { type: "thinking", thinking: "先确认标题" },
      { type: "thinking", thinking: "hidden", redacted: true },
      {
        type: "toolCall",
        id: "call_1",
        name: "task_create",
        arguments: {
          title: "交周报",
          dueDate: "2026-12-10",
          dueTime: "15:00",
          projectId: "work",
        },
      },
    ],
  }),
  entry(3, "pi.tool-result", {
    role: "toolResult",
    toolCallId: "call_1",
    toolName: "task_create",
    isError: false,
    content: [{ type: "text", text: "{}" }],
    details: {
      task: {
        id: "task_1",
        title: "交周报",
        dueDate: "2026-12-10",
        dueTime: "15:00",
        projectId: "work",
      },
      warnings: [],
    },
  }),
  entry(4, "pi.assistant", {
    role: "assistant",
    content: [{ type: "thinking", thinking: "redacted only", redacted: true }],
  }),
  entry(5, "pi.assistant", {
    role: "assistant",
    content: [{ type: "text", text: "已经创建好了。" }],
  }),
  entry(6, "pi.tool-result", {
    role: "toolResult",
    toolCallId: "call_meta",
    toolName: "metadata_list",
    isError: false,
    content: [{ type: "text", text: "{}" }],
    details: {
      projects: [{ id: "work", name: "工作" }],
      categories: [{ id: "c1", name: "工作" }],
    },
  }),
];

const { byCallId, results, syncCandidates } = toolResultsFromEntries(entries);
assert.equal(byCallId.size, 2);
assert.equal(results.length, 1, "only business results produce legacy cards");
assert.equal(results[0].toolName, "task_create");
assert.equal(results[0].task.title, "交周报");
assert.equal(syncCandidates.length, 2, "every tool result can request a sync");
assert.ok(syncCandidates.some((candidate) => candidate.toolName === "metadata_list"));

const messages = buildSnapshotMessages(entries, { byCallId, projectName });
assert.equal(messages.length, 3, "redacted-only assistant entries are dropped");
assert.deepEqual(messages[0], { id: "1", role: "user", text: "请创建任务" });
assert.equal(messages[1].id, "2");
assert.equal(messages[1].text, "");
assert.equal(messages[1].thinking, "先确认标题");
assert.equal(messages[1].toolCalls.length, 1);
const call = messages[1].toolCalls[0];
assert.equal(call.callId, "call_1");
assert.equal(call.name, "task_create");
assert.deepEqual(call.arguments, {
  title: "交周报",
  dueDate: "2026-12-10",
  dueTime: "15:00",
  projectId: "work",
});
assert.equal(call.status, "done");
assert.equal(call.result.task.title, "交周报");
assert.equal(call.result.deleted, false);
assert.equal(call.result.isError, false);
assert.equal(call.resultSummary, "已创建「交周报」");
assert.equal(call.inputSummary, "交周报 · 2026-12-10 15:00 · 工作");
assert.ok(!call.inputSummary.includes("task_1"), "input summary must not expose task ids");
assert.ok(!call.resultSummary.includes("task_1"), "result summary must not expose task ids");
assert.equal(messages[2].text, "已经创建好了。");
assert.equal(messages[2].thinking, "");
assert.deepEqual(messages[2].toolCalls, []);

// Approval previews enrich the streaming/committed tool row without changing args.
const previews = new Map([["call_1", { inputSummary: "预览摘要" }]]);
const previewMessages = buildSnapshotMessages(entries, { byCallId, projectName, previews });
assert.equal(previewMessages[1].toolCalls[0].inputSummary, "预览摘要");

// A task_get row gets its input summary from the fetched result, without ids.
const readEntries = [
  entry(10, "pi.assistant", {
    role: "assistant",
    content: [{ type: "toolCall", id: "call_get", name: "task_get", arguments: { taskId: "task_9" } }],
  }),
  entry(11, "pi.tool-result", {
    role: "toolResult",
    toolCallId: "call_get",
    toolName: "task_get",
    isError: false,
    content: [{ type: "text", text: "{}" }],
    details: {
      id: "task_9",
      title: "交周报",
      dueDate: "2026-12-10",
      dueTime: "15:00",
      projectId: "work",
      completed: false,
    },
  }),
];
const readResult = toolResultsFromEntries(readEntries);
const readMessages = buildSnapshotMessages(readEntries, {
  byCallId: readResult.byCallId,
  projectName,
});
assert.equal(readMessages[0].toolCalls[0].status, "done");
assert.equal(readMessages[0].toolCalls[0].inputSummary, "交周报 · 2026-12-10 15:00 · 工作");
assert.equal(readMessages[0].toolCalls[0].resultSummary, "未完成");
assert.ok(!readMessages[0].toolCalls[0].inputSummary.includes("task_9"));

// Failed tool calls carry failed status and a generic error summary.
const failedEntries = [
  entry(20, "pi.assistant", {
    role: "assistant",
    content: [{ type: "toolCall", id: "call_fail", name: "task_update", arguments: { taskId: "t" } }],
  }),
  entry(21, "pi.tool-result", {
    role: "toolResult",
    toolCallId: "call_fail",
    toolName: "task_update",
    isError: true,
    content: [{ type: "text", text: "{\"code\":\"VERSION_CONFLICT\"}" }],
    details: null,
  }),
];
const failed = toolResultsFromEntries(failedEntries);
const failedMessages = buildSnapshotMessages(failedEntries, { byCallId: failed.byCallId });
assert.equal(failedMessages[0].toolCalls[0].status, "failed");
assert.equal(failedMessages[0].toolCalls[0].result.isError, true);
assert.equal(failedMessages[0].toolCalls[0].resultSummary, "执行失败");

// Thrown tool errors keep their Chinese message instead of the generic fallback.
const thrownEntries = [
  entry(22, "pi.assistant", {
    role: "assistant",
    content: [{ type: "toolCall", id: "call_thrown", name: "task_create", arguments: { title: "交周报" } }],
  }),
  entry(23, "pi.tool-result", {
    role: "toolResult",
    toolCallId: "call_thrown",
    toolName: "task_create",
    isError: true,
    content: [{ type: "text", text: "<harness>\n[error] INVALID_ARGUMENT: 时间格式必须是 HH:mm\n</harness>" }],
    details: null,
  }),
];
const thrown = toolResultsFromEntries(thrownEntries);
const thrownMessages = buildSnapshotMessages(thrownEntries, { byCallId: thrown.byCallId });
assert.equal(thrownMessages[0].toolCalls[0].status, "failed");
assert.equal(thrownMessages[0].toolCalls[0].error, "时间格式必须是 HH:mm");

// Read summaries accept both Android (direct) and HarmonyOS (wrapped) shapes.
assert.equal(
  summarizeToolResult("metadata_list", {
    projects: [{}, {}, {}],
    categories: [{}, {}, {}, {}, {}],
  }, false),
  "3 个清单、5 个分类",
);
assert.equal(
  summarizeToolResult("metadata_list", {
    metadata: { projects: [{}, {}], categories: [], tags: [{}], filters: [] },
  }, false),
  "2 个清单、1 个标签",
);
assert.equal(summarizeToolResult("task_list", { tasks: [{}, {}, {}, {}, {}] }, false), "共 5 条任务");
assert.equal(
  summarizeToolResult("task_list", { tasks: [{}], truncated: true }, false),
  "共 1 条任务，结果已截断",
);
assert.equal(summarizeToolResult("task_list", { tasks: [] }, false), "没有匹配的任务或外部日程");
assert.equal(
  summarizeToolResult("task_list", {
    tasks: [],
    external: { status: "not_configured", reason: "尚未配置外部日历。" },
  }, false),
  "没有匹配的任务，外部日历不可用",
);
assert.equal(
  summarizeToolResult("task_list", {
    tasks: [{ title: "交周报" }],
    externalEvents: [{ title: "飞书评审", readOnly: true }],
  }, false),
  "共 1 条任务、1 条外部日程",
);
assert.equal(
  summarizeToolResult("task_list", {
    tasks: [],
    externalEvents: [{ title: "飞书评审", readOnly: true }],
  }, false),
  "共 1 条外部日程",
);
assert.equal(
  summarizeToolResult("task_list", {
    tasks: [{ title: "交周报" }],
    externalEvents: [{ title: "飞书评审", readOnly: true }],
    externalTruncated: true,
  }, false),
  "共 1 条任务、1 条外部日程，结果已截断",
);
assert.equal(
  summarizeToolResult("task_list", {
    tasks: [{ title: "交周报" }],
    external: { status: "error", reason: "外部日历读取失败。" },
  }, false),
  "共 1 条任务，外部日历不可用",
);
assert.equal(
  summarizeToolResult("task_list", {
    tasks: [],
    externalEvents: [{ title: "飞书评审", readOnly: true }],
    external: { status: "syncing" },
  }, false),
  "共 1 条外部日程，外部日历同步中",
);
assert.equal(
  summarizeToolResult("task_get", {
    externalEvent: { id: "external::evt_1", title: "飞书评审", readOnly: true },
  }, false),
  "外部日程 · 只读",
);
assert.equal(
  summarizeToolInput("task_list", { from: "2026-12-01", to: "2026-12-31" }),
  "查询2026-12-01 至 2026-12-31",
);
assert.equal(
  summarizeToolResult("current_time", {
    datetime: "2026-12-08 20:34",
    weekday: "星期二",
  }, false),
  "2026-12-08 20:34（星期二）",
);
assert.equal(summarizeToolResult("current_time", null, false), "已读取当前时间");
assert.equal(summarizeToolResult("current_time", {}, true), "执行失败");
assert.equal(summarizeToolInput("current_time", {}), "");
assert.equal(summarizeToolResult("task_delete", { deleted: true }, false), "任务已移到最近删除");
assert.equal(
  summarizeToolResult("task_delete", { task: null, alreadyDeleted: true }, false),
  "任务已移到最近删除",
);
assert.equal(summarizeToolResult("task_move", {
  task: { title: "交周报", projectId: "work" },
}, false, { projectName }), "已移到「工作」");
assert.equal(summarizeToolResult("task_create", { task: { title: "交周报" } }, false), "已创建「交周报」");
assert.equal(summarizeToolInput("task_list", { status: "deleted" }), "查询最近删除");
assert.equal(
  summarizeToolResult("task_batch_reschedule", { updated: [{}, {}], failed: [{}] }, false),
  "已更新 2 个，失败 1 个",
);
assert.equal(
  summarizeToolResult("task_batch_move", { updated: [], failed: [] }, false),
  "已更新 0 个，失败 0 个",
);
assert.equal(summarizeToolResult("task_restore", { task: { title: "交周报" } }, false), "已恢复「交周报」");
assert.equal(summarizeToolResult("task_purge", { purged: true }, false), "已彻底删除任务");
assert.equal(
  summarizeToolResult("project_create", { project: { name: "工作" } }, false),
  "已创建清单「工作」",
);
assert.equal(
  summarizeToolResult("project_update", { project: { name: "工作" } }, false),
  "已更新清单「工作」",
);
assert.equal(
  summarizeToolResult("category_delete", { deleted: true }, false),
  "分类已删除",
);
assert.equal(
  summarizeToolResult("tag_delete", { deleted: true, affectedTasks: 3 }, false),
  "已删除标签，更新 3 个任务",
);
assert.equal(
  summarizeToolResult("filter_create", { filter: { name: "本周" } }, false),
  "已创建筛选器「本周」",
);
assert.equal(
  summarizeToolInput("task_batch_reschedule", {
    tasks: [{}, {}],
    dueDate: "2026-12-20",
    dueTime: "09:00",
  }),
  "2 个任务 · 2026-12-20 09:00",
);
assert.equal(
  summarizeToolInput("task_batch_move", {
    tasks: [{}, {}],
    projectId: "work",
  }, { projectName }),
  "2 个任务 · 移到「工作」",
);
assert.equal(
  summarizeToolInput("category_create", { name: "新分类", color: "#334455" }),
  "新分类 · #334455",
);


assert.equal(
  summarizeToolInput("task_create", {
    title: "交周报",
    dueDate: "2026-12-10",
    dueTime: "15:00",
    projectId: "work",
  }, { projectName }),
  "交周报 · 2026-12-10 15:00 · 工作",
);
assert.equal(summarizeToolInput("task_update", {
  taskId: "secret",
  patch: { title: "新标题" },
}, { projectName }), "新标题");
assert.equal(summarizeToolInput("task_get", { taskId: "secret" }), "");
assert.equal(summarizeToolInput("task_list", { query: "周报", status: "open" }), "查询「周报」 · 未完成");
assert.equal(
  summarizeToolInput("task_list", { from: "2026-12-01", to: "2026-12-31" }),
  "查询2026-12-01 至 2026-12-31",
);
assert.equal(summarizeToolInput("metadata_list", {}), "读取清单、分类和标签");
assert.equal(
  summarizeToolInput("task_create", {
    title: "交周报",
    dueDate: "2026-12-10",
    dueTime: "15:00",
    projectId: "work",
    checklistItems: [{ title: "一" }, { title: "二" }],
  }, { projectName }),
  "交周报 · 2026-12-10 15:00 · 工作 · 清单项 2 项",
);
assert.equal(
  summarizeToolInput("task_update", { taskId: "secret", patch: { checklistItems: [] } }),
  "清空清单项",
);
assert.equal(
  summarizeToolResult("task_get", {
    id: "task_1",
    title: "交周报",
    completed: false,
    checklistItems: [{ completed: true }, { completed: false }],
  }, false),
  "未完成 · 清单项 1/2",
);
assert.equal(
  summarizeToolResult("task_create", {
    task: { title: "交周报", checklistItems: [{ completed: true }] },
  }, false),
  "已创建「交周报」 · 清单项 1/1",
);

// Live tool slots attach to a matching streaming or committed tool call.
const runningEntries = [
  entry(30, "pi.assistant", {
    role: "assistant",
    content: [{ type: "toolCall", id: "call_run", name: "task_list", arguments: {} }],
  }),
];
const runningMessages = buildSnapshotMessages(runningEntries, {});
assert.equal(runningMessages[0].toolCalls[0].status, "unknown");
applyLiveToolStatuses(runningMessages, null, [
  { callId: "call_run", status: "running" },
  { callId: "call_other", status: "pending" },
  { callId: "call_done", status: "done" },
]);
assert.equal(runningMessages[0].toolCalls[0].status, "running");

const streaming = buildStreamingMessage({
  role: "assistant",
  content: [
    { type: "text", text: "正在为你" },
    { type: "thinking", thinking: "先确认任务标题" },
    { type: "toolCall", id: "call_stream", name: "task_create", arguments: { title: "交周报" } },
    { type: "thinking", thinking: "hidden", redacted: true },
  ],
}, { projectName });
assert.equal(streaming.id, "streaming");
assert.equal(streaming.text, "正在为你");
assert.equal(streaming.thinking, "先确认任务标题");
assert.equal(streaming.toolCalls.length, 1);
assert.equal(streaming.toolCalls[0].status, "unknown");
applyLiveToolStatuses([], streaming, [{ callId: "call_stream", status: "waiting" }]);
assert.equal(streaming.toolCalls[0].status, "waiting");

// No visible streamed content means no streaming object.
assert.equal(buildStreamingMessage(null), null);
assert.equal(buildStreamingMessage({
  role: "assistant",
  content: [{ type: "thinking", thinking: "hidden", redacted: true }],
}), null);

// Done live slots without a result stay unknown; messages truncate at 64 KiB.
const doneOnly = buildSnapshotMessages(runningEntries, {});
applyLiveToolStatuses(doneOnly, null, [{ callId: "call_run", status: "done" }]);
assert.equal(doneOnly[0].toolCalls[0].status, "unknown");
const longText = "a".repeat(70 * 1024);
const longMessages = buildSnapshotMessages([
  entry(40, "pi.user", { role: "user", content: longText }),
], {});
assert.equal(longMessages[0].text.length, 64 * 1024);

// Tool results whose status is already done are not overwritten by live slots.
const doneEntries = [entries[0], entries[1], entries[2]];
const doneResult = toolResultsFromEntries(doneEntries);
const doneMessages = buildSnapshotMessages(doneEntries, { byCallId: doneResult.byCallId, projectName });
applyLiveToolStatuses(doneMessages, null, [{ callId: "call_1", status: "running" }]);
assert.equal(doneMessages[1].toolCalls[0].status, "done");

console.log("snapshot.test.mjs: OK");

// User rejection is a neutral terminal state, not a failed execution.
const rejectedEntries = [
  entry(30, "pi.assistant", {
    role: "assistant",
    content: [{ type: "toolCall", id: "call_reject", name: "task_create", arguments: { title: "拒绝" } }],
  }),
  entry(31, "pi.tool-result", {
    role: "toolResult",
    toolCallId: "call_reject",
    toolName: "task_create",
    isError: true,
    content: [{ type: "text", text: "{\"ok\":false,\"code\":\"USER_REJECTED\",\"message\":\"用户拒绝执行\"}" }],
    details: null,
  }),
];
const rejected = toolResultsFromEntries(rejectedEntries);
const rejectedMessages = buildSnapshotMessages(rejectedEntries, { byCallId: rejected.byCallId });
assert.equal(rejectedMessages[0].toolCalls[0].status, "rejected");
assert.equal(rejectedMessages[0].toolCalls[0].result.rejected, true);
assert.equal(rejectedMessages[0].toolCalls[0].result.isError, false);
assert.equal(rejectedMessages[0].toolCalls[0].error, "已拒绝执行");
assert.equal(rejectedMessages[0].toolCalls[0].resultSummary, "已拒绝");
