// Snapshot v2 assembly: transcript entries -> user/assistant messages, thinking,
// tool calls with attached results, and the current streaming assistant item.
//
// Pure module: tests feed fake entries and live slots without a host bridge.

import {
  formatSchedule,
  projectNameFor,
  summarizeToolInput,
  summarizeToolResult,
  taskOf,
} from "./tools.mjs";

// UI bounds, not model bounds: a long transcript is drawn in a scrolling list, so cap the
// per-message text and the retained message count to keep snapshot copies cheap.
const MAX_MESSAGE_TEXT = 64 * 1024;
const MAX_MESSAGES = 100;

function truncate(value) {
  const text = typeof value === "string" ? value : "";
  return text.length > MAX_MESSAGE_TEXT ? text.slice(0, MAX_MESSAGE_TEXT) : text;
}

function textOf(message) {
  if (!message || !Array.isArray(message.content)) {
    return "";
  }
  return message.content
    .filter((block) => block && block.type === "text" && typeof block.text === "string")
    .map((block) => block.text)
    .join("");
}

/** Non-redacted thinking blocks, in order. */
function thinkingOf(message) {
  if (!message || !Array.isArray(message.content)) {
    return "";
  }
  return message.content
    .filter((block) => block && block.type === "thinking" && block.redacted !== true &&
      typeof block.thinking === "string" && block.thinking.length > 0)
    .map((block) => block.thinking)
    .join("\n\n");
}

function object(value) {
  return value && typeof value === "object" && !Array.isArray(value) ? value : null;
}

function text(value) {
  return typeof value === "string" ? value.trim() : "";
}

/**
 * Tool result data: `details` first, then the JSON text of the first text block.
 * Android returns the bare map for `metadata_list`/`task_get`; Harmony wraps it
 * (`{metadata}`, `{task}`, `{externalEvent}`), and older entries may only carry text.
 */
export function toolResultData(message) {
  if (!message || typeof message !== "object") {
    return null;
  }
  const details = object(message.details);
  if (details && Object.keys(details).length > 0) {
    return details;
  }
  if (Array.isArray(message.content)) {
    const block = message.content.find((item) => item && item.type === "text" &&
      typeof item.text === "string");
    if (block) {
      try {
        const parsed = JSON.parse(block.text);
        if (object(parsed)) {
          return parsed;
        }
      } catch (_) {
        // Non-JSON tool output has no structured result.
      }
    }
  }
  return details;
}

/**
 * Thrown tool errors reach pi as plain text (`CODE: message`). Keep the
 * user-facing part so a failed row can explain itself instead of always
 * showing the generic fallback.
 */
export function toolResultError(message) {
  if (!message || message.isError !== true || !Array.isArray(message.content)) {
    return "";
  }
  const block = message.content.find((item) => item && item.type === "text" &&
    typeof item.text === "string");
  let raw = block ? block.text.trim() : "";
  if (raw.length === 0) {
    return "";
  }
  // pi wraps thrown tool errors as `<harness>\n[error] CODE: message\n</harness>`.
  const harness = raw.match(/^<harness>\s*\[error\]\s*([\s\S]*?)\s*<\/harness>$/);
  if (harness) {
    raw = harness[1].trim();
  } else {
    raw = raw.replace(/^<harness>\s*/, "").replace(/\s*<\/harness>$/, "");
    raw = raw.replace(/^\[error\]\s*/, "");
  }
  try {
    const parsed = JSON.parse(raw);
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
      return typeof parsed.message === "string" ? parsed.message.trim().slice(0, 300) : "";
    }
  } catch (_) {
    // Plain text from a thrown error, not JSON.
  }
  return raw.replace(/^[A-Z][A-Z0-9_]*:\s*/, "").slice(0, 300);
}

function normalizedTask(task) {
  if (!task || typeof task !== "object") {
    return null;
  }
  return {
    id: typeof task.id === "string" ? task.id : "",
    title: typeof task.title === "string" ? task.title : "",
    dueDate: typeof task.dueDate === "string" ? task.dueDate : "",
    dueTime: typeof task.dueTime === "string" ? task.dueTime : "",
    projectId: typeof task.projectId === "string" ? task.projectId : "",
    completed: task.completed === true,
    deleted: task.deleted === true,
    readOnly: task.readOnly === true,
    sourceName: typeof task.sourceName === "string" ? task.sourceName : "",
  };
}

// Check the explicit `deleted` flag first; for result shapes that only carry `alreadyDeleted`
// (or omit the flag), a successful task_delete is itself proof of deletion.
function deletedOf(toolName, data, isError) {
  if (isError) {
    return false;
  }
  if (data && data.deleted === true) {
    return true;
  }
  // HarmonyOS delete results carry `alreadyDeleted` rather than `deleted`.
  return toolName === "task_delete" && data !== null;
}

/**
 * Every `pi.tool-result` entry, indexed by callId, plus the legacy business-card
 * list used by `results` and `announceTaskChanges`.
 */
export function toolResultsFromEntries(entries) {
  const byCallId = new Map();
  const results = [];
  const syncCandidates = [];
  for (const entry of entries) {
    if (!entry || entry.kind !== "pi.tool-result" || !Array.isArray(entry.model) ||
        entry.model.length === 0) {
      continue;
    }
    const message = entry.model[0];
    if (!message || typeof message !== "object") {
      continue;
    }
    const data = toolResultData(message);
    const toolName = typeof message.toolName === "string" ? message.toolName : "";
    const callId = typeof message.toolCallId === "string" ? message.toolCallId : "";
    const isError = message.isError === true;
    const rejected = data !== null && data.code === "USER_REJECTED";
    const errorText = rejected ? "" : toolResultError(message);
    const task = normalizedTask(taskOf(data));
    const deleted = deletedOf(toolName, data, isError);
    if (callId.length > 0) {
      byCallId.set(callId, { data, task, deleted, isError, rejected, errorText });
      syncCandidates.push({ callId, toolName, isError });
    }
    if (!task && !deleted) {
      continue;
    }
    results.push({
      callId,
      toolName,
      isError,
      deleted,
      task,
    });
  }
  // `byCallId` keeps every result so any restored tool row can attach its result; the two
  // legacy lists are bounded to the most recent 20 because only business cards and sync
  // notifications consume them.
  return { byCallId, results: results.slice(-20), syncCandidates: syncCandidates.slice(-20) };
}

function previewInputSummary(options, callId) {
  if (options && options.previews && typeof options.previews.get === "function") {
    const preview = options.previews.get(callId);
    if (preview && typeof preview.inputSummary === "string" && preview.inputSummary.length > 0) {
      return preview.inputSummary;
    }
  }
  return "";
}

function projectNameResolver(options) {
  return (id) => projectNameFor(id, { projectName: options && options.projectName });
}

function scheduleOf(task) {
  return task ? formatSchedule(task.dueDate, task.dueTime) : "";
}

function enrichInputSummary(call, task, resolveProjectName) {
  if (call.inputSummary || !task) {
    return;
  }
  const parts = [];
  if (text(task.title).length > 0) parts.push(text(task.title));
  const when = scheduleOf(task);
  if (when.length > 0) parts.push(when);
  const project = resolveProjectName(text(task.projectId));
  if (project.length > 0) parts.push(project);
  if (parts.length > 0) {
    call.inputSummary = parts.join(" · ");
  }
}

function toolCallsOfMessage(message, options) {
  if (!message || !Array.isArray(message.content)) {
    return [];
  }
  const resolveProjectName = projectNameResolver(options);
  const calls = [];
  for (const block of message.content) {
    if (!block || block.type !== "toolCall" || typeof block.id !== "string" || block.id.length === 0) {
      continue;
    }
    const name = typeof block.name === "string" ? block.name : "";
    const args = object(block.arguments) || {};
    const call = {
      callId: block.id,
      name,
      arguments: args,
      status: "unknown",
      result: null,
    };
    const preview = previewInputSummary(options, block.id);
    const summary = preview || summarizeToolInput(name, args, { projectName: resolveProjectName });
    if (summary.length > 0) {
      call.inputSummary = summary;
    }
    calls.push(call);
  }
  return calls;
}

function attachResult(call, result, resolveProjectName) {
  const rejected = result.rejected === true;
  call.status = rejected ? "rejected" : result.isError ? "failed" : "done";
  call.result = {
    task: result.task,
    deleted: result.deleted,
    isError: result.isError && !rejected,
    rejected,
  };
  if (rejected) {
    call.error = "已拒绝执行";
    call.resultSummary = "已拒绝";
  } else {
    if (result.isError) {
      const message = result.data && typeof result.data.message === "string"
        ? result.data.message
        : result.errorText || "工具执行失败";
      call.error = message;
    }
    const summary = summarizeToolResult(call.name, result.data, result.isError, {
      projectName: resolveProjectName,
    });
    if (summary.length > 0) {
      call.resultSummary = summary;
    }
  }
  enrichInputSummary(call, result.task, resolveProjectName);
}

function assistantMessage(entry, message, byCallId, options) {
  const resolveProjectName = projectNameResolver(options);
  const textValue = truncate(textOf(message));
  const thinking = truncate(thinkingOf(message));
  const toolCalls = toolCallsOfMessage(message, options);
  for (const call of toolCalls) {
    const result = byCallId.get(call.callId);
    if (result) {
      attachResult(call, result, resolveProjectName);
    }
  }
  if (textValue.length === 0 && thinking.length === 0 && toolCalls.length === 0) {
    return null;
  }
  const result = {
    id: String(entry.id),
    role: "assistant",
    text: textValue,
    thinking,
    toolCalls,
  };
  return result;
}

/** Transcript entries -> snapshot messages, newest last; `byCallId` may be shared with the
 * caller. Assistant messages are kept when they carry text, thinking or tool calls. */
export function buildSnapshotMessages(entries, options = {}) {
  const byCallId = options.byCallId || toolResultsFromEntries(entries).byCallId;
  const messages = [];
  for (const entry of entries) {
    if (!entry || !Array.isArray(entry.model) || entry.model.length === 0) {
      continue;
    }
    const message = entry.model[0];
    if (entry.kind === "pi.user") {
      const raw = typeof message.content === "string" ? message.content : textOf(message);
      messages.push({
        id: String(entry.id),
        role: "user",
        text: truncate(raw),
      });
    } else if (entry.kind === "pi.assistant") {
      const built = assistantMessage(entry, message, byCallId, options);
      if (built) {
        messages.push(built);
      }
    }
  }
  return messages.slice(-MAX_MESSAGES);
}

/** The in-flight assistant message; null when nothing streamed yet. */
export function buildStreamingMessage(generation, options = {}) {
  if (!generation || typeof generation !== "object") {
    return null;
  }
  const textValue = truncate(textOf(generation));
  const thinking = truncate(thinkingOf(generation));
  const toolCalls = toolCallsOfMessage(generation, options);
  if (textValue.length === 0 && thinking.length === 0 && toolCalls.length === 0) {
    return null;
  }
  return {
    id: "streaming",
    text: textValue,
    thinking,
    toolCalls,
  };
}

function findCall(messages, streaming, callId) {
  if (streaming && Array.isArray(streaming.toolCalls)) {
    const found = streaming.toolCalls.find((call) => call.callId === callId);
    if (found) {
      return found;
    }
  }
  for (let index = messages.length - 1; index >= 0; index -= 1) {
    const message = messages[index];
    if (!message || !Array.isArray(message.toolCalls)) {
      continue;
    }
    const found = message.toolCalls.find((call) => call.callId === callId);
    if (found) {
      return found;
    }
  }
  return null;
}

/** Attach running/parked live tool slots to streaming or committed tool calls. */
export function applyLiveToolStatuses(messages, streaming, liveTools) {
  if (!Array.isArray(liveTools)) {
    return;
  }
  for (const slot of liveTools) {
    if (!slot || typeof slot.callId !== "string" || slot.callId.length === 0) {
      continue;
    }
    const call = findCall(messages, streaming, slot.callId);
    if (!call) {
      continue;
    }
    if (call.status === "done" || call.status === "failed" || call.status === "rejected") {
      continue;
    }
    if (slot.status === "done") {
      // A done slot without an attached result entry stays "unknown" (unfinished).
      continue;
    }
    if (["pending", "running", "sleeping", "waiting"].includes(slot.status)) {
      call.status = slot.status;
    }
  }
}
