// Agent runtime entry point shared by the Flutter hidden WebView hosts.
//
// The host injects `globalThis.QhHost` (config, synchronous tool bridge, streaming HTTP,
// postMessage) and the runtime owns conversation persistence, approvals, and the
// snapshot/markdown event protocol. Event shapes are consumed by the Flutter
// WebView bridge in lib/platform/webview_agent_runtime.dart.
import { BACKGROUND_CONTEXT } from "@earendil-works/chord/context";
import {
  Harness,
  createRegistry,
  defineExtension,
  defineTool,
} from "@earendil-works/pi-durable";
import { IndexedDbStorage } from "@earendil-works/pi-durable/storage/indexeddb";
import { MemoryStorage } from "@earendil-works/pi-durable/storage/memory";
import { arr, bool, int, num, obj, oneOf, opt, str, unknown } from "@earendil-works/pi-schema";
import {
  activeModel,
  buildCatalog,
  createRuntimeModels,
  resolveThinkingLevel,
} from "./catalog.mjs";
import { normalizeConfig } from "./config.mjs";
import { createCurrentTimeTool } from "./current-time-tool.mjs";
import { buildInstructions, normalizeEnabledTools } from "./instructions.mjs";
import { markdownToAst } from "./markdown.mjs";
import {
  applyLiveToolStatuses,
  buildSnapshotMessages,
  buildStreamingMessage,
  toolResultData,
  toolResultsFromEntries,
} from "./snapshot.mjs";
import { buildApprovalPreview, previewApproval, projectsOf } from "./tools.mjs";
import { fetchRemoteModels } from "./remote-models.mjs";

const context = BACKGROUND_CONTEXT;
const DATABASE_NAME = "qh-agent-v1";
const APPROVAL_TIMEOUT_MS = 5 * 60 * 1000;
const MARKDOWN_INTERVAL_MS = 120;

/** Every native tool that writes business data should request a background sync. */
const SYNC_TRIGGER_TOOLS = [
  "task_create", "task_update", "task_complete", "task_move", "task_delete",
  "task_restore", "task_purge", "task_batch_reschedule", "task_batch_move",
  "project_create", "project_update",
  "category_create", "category_update", "category_delete",
  "tag_create", "tag_update", "tag_delete",
  "filter_create", "filter_update", "filter_delete",
  "matrix_rules_update", "matrix_rules_restore",
];

// One hidden page owns one conversation/watch pair. `starting` coalesces concurrent
// start() calls because the host may trigger start from both page load and settings save.
let state = null;
let starting = null;
let requestSequence = 0;
let activeRequestId = "";
const stoppedRequests = new Set();
let httpSequence = 0;
let previewSequence = 0;
let lastFailureSignature = "";
let taskResultsInitialized = false;
const announcedTaskChanges = new Set();
const pendingApprovals = new Map();
const httpRequests = new Map();
const markdownCache = new Map();
let streamingMarkdownCache = { text: "", ast: null };
let lastStreamingMarkdownText = "";
let lastMarkdownAt = 0;
let markdownReset = true;

/**
 * Rebuilds a fetch Response from native streaming events (`headers`, base64 `chunk`, `end`,
 * `error`). Unknown requestIds are dropped: an aborted request removes its entry before the
 * host's late event arrives, and must not revive a closed stream.
 */
function dispatchHttp(raw) {
  const event = JSON.parse(raw);
  const request = httpRequests.get(event.requestId);
  if (!request) {
    return;
  }
  if (event.type === "headers") {
    request.resolve(new Response(request.stream, {
      status: event.status,
      headers: event.headers || {},
    }));
  } else if (event.type === "chunk") {
    const binary = atob(event.data);
    const bytes = new Uint8Array(binary.length);
    for (let index = 0; index < binary.length; index += 1) {
      bytes[index] = binary.charCodeAt(index);
    }
    request.controller.enqueue(bytes);
  } else if (event.type === "end") {
    httpRequests.delete(event.requestId);
    request.controller.close();
  } else if (event.type === "error") {
    httpRequests.delete(event.requestId);
    request.controller.error(new Error(event.message || "网络请求失败"));
  }
}

/**
 * fetch() replacement that streams through the native HTTP bridge. Only string bodies are
 * forwarded (Pi sends JSON/SSE requests); abort must cancel the native request or a stopped
 * run keeps consuming the socket. The host enforces HTTPS before opening the request.
 */
function nativeFetch(input, init = {}) {
  const url = typeof input === "string" ? input : input.url;
  const method = init.method || (typeof input === "string" ? "GET" : input.method) || "GET";
  const headers = new Headers(init.headers || (typeof input === "string" ? undefined : input.headers));
  const headerObject = {};
  headers.forEach((value, key) => {
    headerObject[key] = value;
  });
  const body = typeof init.body === "string" ? init.body : null;
  const requestId = `http-${Date.now()}-${++httpSequence}`;
  return new Promise((resolve, reject) => {
    let controller = null;
    const stream = new ReadableStream({
      start(value) {
        controller = value;
      },
    });
    httpRequests.set(requestId, { resolve, reject, controller, stream });
    if (init.signal) {
      if (init.signal.aborted) {
        httpRequests.delete(requestId);
        reject(new DOMException("Aborted", "AbortError"));
        return;
      }
      init.signal.addEventListener("abort", () => {
        httpRequests.delete(requestId);
        if (typeof globalThis.QhHost.cancelHttp === "function") {
          globalThis.QhHost.cancelHttp(requestId);
        }
        try {
          controller.error(new DOMException("Aborted", "AbortError"));
        } catch (_) {
          // Stream already closed.
        }
        reject(new DOMException("Aborted", "AbortError"));
      });
    }
    globalThis.QhHost.startHttp(
      requestId,
      method,
      url,
      JSON.stringify(headerObject),
      body,
    );
  });
}

if (typeof globalThis.QhHost !== "undefined" && globalThis.QhHost &&
    typeof globalThis.QhHost.startHttp === "function") {
  globalThis.QhHostHttp = { dispatch: dispatchHttp };
  globalThis.fetch = nativeFetch;
}


// `__qhLastMessage` is an in-page observability/test hook; the host only sees postMessage.
function post(message) {
  const text = JSON.stringify(message);
  if (typeof globalThis.QhHost !== "undefined" && globalThis.QhHost &&
      typeof globalThis.QhHost.postMessage === "function") {
    globalThis.QhHost.postMessage(text);
  }
  globalThis.__qhLastMessage = message;
}

/**
 * Maps provider/network failures to actionable Chinese text. Order matters: auth phrases are
 * checked before network phrases so a 401 page containing "network" is not mislabeled.
 */
function friendlyError(message) {
  const text = String(message || "");
  if (/401|unauthorized|invalid.*api.*key|incorrect.*api.*key/i.test(text)) {
    return "API Key 无效或已过期，请在设置中更新。";
  }
  if (/429|rate limit|too many requests/i.test(text)) {
    return "请求过于频繁，请稍后再试。";
  }
  if (/network|fetch failed|timeout|timed out|econn|enotfound|socket|网络/i.test(text)) {
    return "网络不可用，请检查连接后重试。";
  }
  return text.length > 0 ? text : "助手暂时不可用，请稍后重试。";
}

function postError(error, code = "RUNTIME_ERROR") {
  post({
    type: "agentError",
    code,
    message: friendlyError(error instanceof Error ? error.message : String(error)),
  });
}

function hostOnline() {
  try {
    if (typeof globalThis.QhHost !== "undefined" && globalThis.QhHost &&
        typeof globalThis.QhHost.getOnline === "function") {
      return String(globalThis.QhHost.getOnline()) !== "0";
    }
  } catch (_) {
    // Fall back to the browser signal.
  }
  return typeof navigator === "undefined" || navigator.onLine !== false;
}

function postConnectivity() {
  post({
    type: "agentConnectivity",
    online: hostOnline(),
  });
}

if (typeof globalThis.addEventListener === "function") {
  globalThis.addEventListener("online", postConnectivity);
  globalThis.addEventListener("offline", postConnectivity);
}

function readConfig() {
  let raw = {};
  if (globalThis.__QH_AGENT_CONFIG__) {
    raw = typeof globalThis.__QH_AGENT_CONFIG__ === "string"
      ? JSON.parse(globalThis.__QH_AGENT_CONFIG__)
      : globalThis.__QH_AGENT_CONFIG__;
  } else if (typeof globalThis.QhHost !== "undefined" && globalThis.QhHost &&
      typeof globalThis.QhHost.getConfig === "function") {
    const value = globalThis.QhHost.getConfig();
    if (typeof value === "string" && value.length > 0) {
      raw = JSON.parse(value);
    } else if (value && typeof value === "object") {
      raw = value;
    }
  }
  return normalizeConfig(raw);
}

let runtimeModels = null;
const metadataProjects = new Map();
const approvalPreviews = new Map();

/**
 * Process-level cache of `metadata_list` project names for tool-row labels. It is shared by all
 * conversations and never cleared; only the inbox label has a fallback ("收集箱"), and unknown
 * ids resolve to an empty string.
 */
function rememberMetadata(entries) {
  for (const entry of entries) {
    if (!entry || entry.kind !== "pi.tool-result" || !Array.isArray(entry.model) ||
        entry.model.length === 0) {
      continue;
    }
    const message = entry.model[0];
    if (!message || message.toolName !== "metadata_list") {
      continue;
    }
    const projects = projectsOf(toolResultData(message));
    if (!projects) {
      continue;
    }
    for (const project of projects) {
      if (project && typeof project.id === "string" && typeof project.name === "string" &&
          project.name.length > 0) {
        metadataProjects.set(project.id, project.name);
      }
    }
  }
}

function projectNameForId(id) {
  const key = typeof id === "string" ? id : "";
  if (key.length === 0) {
    return "";
  }
  const cached = metadataProjects.get(key);
  if (cached) {
    return cached;
  }
  return key === "inbox" ? "收集箱" : "";
}

// Bounded by callId because approval previews are addressed by the call, not by operationId,
// and the same preview must survive until the approval sheet renders.
function cacheApprovalPreview(callId, preview) {
  if (typeof callId !== "string" || callId.length === 0) {
    return;
  }
  approvalPreviews.set(callId, preview);
  while (approvalPreviews.size > 50) {
    const oldest = approvalPreviews.keys().next().value;
    approvalPreviews.delete(oldest);
  }
}

// The first snapshot replays the restored transcript; treat those results as already
// announced so a reload does not re-trigger background sync for old writes. Later snapshots
// notify once per callId for successful write tools only.
function announceTaskChanges(results) {
  if (!taskResultsInitialized) {
    results.forEach((result) => {
      if (result.callId) {
        announcedTaskChanges.add(result.callId);
      }
    });
    taskResultsInitialized = true;
    return;
  }
  for (const result of results) {
    if (!result.callId || announcedTaskChanges.has(result.callId)) {
      continue;
    }
    announcedTaskChanges.add(result.callId);
    if (result.isError || !SYNC_TRIGGER_TOOLS.includes(result.toolName)) {
      continue;
    }
    post({
      type: "agentTaskChanged",
      toolName: result.toolName,
      taskId: result.task ? result.task.id : "",
    });
  }
}

function resetMarkdown() {
  markdownCache.clear();
  streamingMarkdownCache = { text: "", ast: null };
  lastStreamingMarkdownText = "";
  lastMarkdownAt = 0;
  markdownReset = true;
}

function markdownForMessage(id, text) {
  const key = String(id);
  const cached = markdownCache.get(key);
  if (cached && cached.text === text) {
    return { ast: cached.ast, changed: false };
  }
  const ast = markdownToAst(text);
  markdownCache.set(key, { text, ast });
  return { ast, changed: true };
}

/**
 * Publishes incremental `agentMarkdown` v1 events. `reset` replaces the page's cache after a
 * conversation switch or reload; otherwise only changed messages are sent. Throttled while a
 * run streams, forced on reset and when the run settles so the final AST is never dropped.
 */
function publishMarkdown(messages, streamingText, running) {
  if (!state) {
    return;
  }
  const now = Date.now();
  const force = markdownReset || !running;
  if (!force && now - lastMarkdownAt < MARKDOWN_INTERVAL_MS) {
    return;
  }
  const reset = markdownReset;
  const changed = [];
  for (const message of messages) {
    if (!message || message.role !== "assistant" || typeof message.text !== "string" ||
        message.text.length === 0) {
      continue;
    }
    const result = markdownForMessage(message.id, message.text);
    if (reset || result.changed) {
      changed.push({
        id: String(message.id),
        blocks: result.ast.blocks,
        truncated: result.ast.truncated === true,
      });
    }
  }
  const currentStreaming = running && typeof streamingText === "string" ? streamingText : "";
  let streaming = null;
  let streamingChanged = currentStreaming !== lastStreamingMarkdownText;
  if (currentStreaming.length > 0) {
    if (streamingMarkdownCache.text !== currentStreaming) {
      streamingMarkdownCache = {
        text: currentStreaming,
        ast: markdownToAst(currentStreaming),
      };
    }
    streaming = {
      id: "streaming",
      blocks: streamingMarkdownCache.ast.blocks,
      truncated: streamingMarkdownCache.ast.truncated === true,
    };
  } else {
    streamingMarkdownCache = { text: "", ast: null };
  }
  if (reset || changed.length > 0 || streamingChanged) {
    post({
      type: "agentMarkdown",
      v: 1,
      conversationId: String(state.conversation.id),
      reset,
      messages: changed,
      streaming,
    });
    lastStreamingMarkdownText = currentStreaming;
    markdownReset = false;
    lastMarkdownAt = now;
  }
}

/**
 * Emits `agentSnapshot` v2 (docs/AGENT_PAGE_OVERHAUL.md 12.5). Failure events are deduped by
 * reason+detail so a persistent run failure does not spam the page on every snapshot tick.
 */
function publishSnapshot(view) {
  if (!state) {
    return;
  }
  touchConversation(view);
  const live = (view.docs && view.docs["pi.live"]) || {};
  const generation = live.generation && live.generation.message;
  const tools = Array.isArray(live.tools)
    ? live.tools.map((slot) => ({
      callId: slot.callId,
      name: slot.name,
      status: slot.status,
    }))
    : [];
  const failure = live.runFailure
    ? { reason: live.runFailure.reason, detail: live.runFailure.detail || "" }
    : null;
  rememberMetadata(view.entries);
  const { byCallId, results, syncCandidates } = toolResultsFromEntries(view.entries);
  announceTaskChanges(syncCandidates);
  if (failure) {
    const signature = `${failure.reason}:${failure.detail}`;
    if (signature !== lastFailureSignature) {
      lastFailureSignature = signature;
      post({
        type: "agentError",
        code: failure.reason,
        message: friendlyError(failure.detail || failure.reason),
      });
    }
  } else {
    lastFailureSignature = "";
  }
  const messages = buildSnapshotMessages(view.entries, {
    byCallId,
    projectName: projectNameForId,
    previews: approvalPreviews,
  });
  const streaming = buildStreamingMessage(generation, {
    projectName: projectNameForId,
    previews: approvalPreviews,
  });
  applyLiveToolStatuses(messages, streaming, live.tools);
  const streamingText = streaming ? streaming.text : "";
  post({
    type: "agentSnapshot",
    v: 2,
    conversationId: String(state.conversation.id),
    status: live.run ? (generation ? "streaming" : "tool") : "idle",
    messages,
    streaming,
    streamingText,
    streamingThinking: streaming ? streaming.thinking : "",
    results,
    tools,
    failure,
  });
  publishMarkdown(messages, streamingText, Boolean(live.run));
}

const METADATA_KINDS = {
  projects: "projects",
  categories: "categories",
  tags: "tags",
  filters: "filters",
};

/** Normalize native read results so the model sees one envelope on both platforms. */
function normalizeNativeToolData(name, args, data) {
  const value = data && typeof data === "object" ? data : {};
  if (name === "metadata_list") {
    const metadata = value.metadata && typeof value.metadata === "object" ? value.metadata : value;
    const kind = typeof args?.kind === "string" ? args.kind : "all";
    if (kind !== "all") {
      const key = METADATA_KINDS[kind];
      if (!key) {
        return metadata;
      }
      const filtered = { revision: metadata.revision };
      for (const collection of ["projects", "categories", "tags", "filters"]) {
        filtered[collection] = collection === key && Array.isArray(metadata[collection])
          ? metadata[collection]
          : [];
      }
      return { metadata: filtered };
    }
    return { metadata };
  }
  if (name === "task_get" && !value.task && typeof value.id === "string" && typeof value.title === "string") {
    return { task: value };
  }
  return value;
}

/**
 * Wraps a native tool. Calls the native executor synchronously; a write tool returns
 * APPROVAL_REQUIRED on the first attempt, we surface the approval sheet, and after approval
 * re-issue the same operationId so the native write-ahead record makes the retry idempotent.
 * A rejected approval never reaches the store.
 */
function nativeTool(name, description, parameters) {
  return defineTool({
    name,
    description,
    parameters,
    replay: "safe",
    // A round with any Qh tool runs one call at a time so multiple write approvals
    // cannot overwrite each other in the native single-approval surface.
    executionMode: "sequential",
    execute: async (args, api) => {
      if (typeof globalThis.QhHost === "undefined" || !globalThis.QhHost ||
          typeof globalThis.QhHost.callTool !== "function") {
        throw new Error("native tool bridge unavailable");
      }
      const operationId = `${String(api.conversationId)}:${String(api.callId)}`;
      let result = JSON.parse(globalThis.QhHost.callTool(name, JSON.stringify(args), operationId));
      if (name === "matrix_rules_preview" || name === "matrix_analyze") {
        const until = Date.now() + 30000;
        while (result.ok && result.data?.state === "preparing") {
          const cancel = Date.now() >= until || Boolean(api.signal?.aborted);
          const requestRef = result.data.requestRef;
          if (!requestRef) throw new Error("矩阵试算引用丢失");
          if (!cancel) await new Promise(resolve => setTimeout(resolve, 160));
          result = JSON.parse(globalThis.QhHost.callTool(name, JSON.stringify({requestRef,cancel}), operationId));
          if (cancel) throw new Error("矩阵试算已取消，请重新预览");
        }
      }
      if (!result.ok && result.code === "APPROVAL_REQUIRED") {
        const approved = await requestApproval(operationId, name, args, String(api.callId));
        if (!approved) {
          return {
            output: [{ type: "text", text: JSON.stringify({ ok: false, code: "USER_REJECTED", message: "用户拒绝执行" }) }],
            isError: true,
          };
        }
        if (typeof globalThis.QhHost.approveOperation === "function") {
          globalThis.QhHost.approveOperation(operationId);
        }
        result = JSON.parse(globalThis.QhHost.callTool(name, JSON.stringify(args), operationId));
      }
      if (!result.ok) {
        throw new Error(`${result.code || "TOOL_ERROR"}: ${result.message || "工具执行失败"}`);
      }
      const data = normalizeNativeToolData(name, args, result.data);
      return {
        output: [{ type: "text", text: JSON.stringify(data) }],
        details: data,
      };
    },
  });
}

/**
 * Runs a read-only native lookup for the approval preview. The synthetic operationId keeps
 * previews out of the write-operation table; any failure returns null so the approval event
 * still fires with argument-only content.
 */
function readToolData(name, args) {
  if (typeof globalThis.QhHost === "undefined" || !globalThis.QhHost ||
      typeof globalThis.QhHost.callTool !== "function") {
    return null;
  }
  try {
    const operationId = `preview:${name}:${Date.now()}:${++previewSequence}`;
    const raw = globalThis.QhHost.callTool(name, JSON.stringify(args || {}), operationId);
    const parsed = JSON.parse(raw);
    if (!parsed || parsed.ok !== true) {
      return null;
    }
    return parsed.data && typeof parsed.data === "object" ? parsed.data : null;
  } catch (_) {
    return null;
  }
}

/**
 * Emits `agentApproval` v1 and waits for the host's `approve`. Times out after five minutes
 * (the sheet may be dismissed without an explicit answer) and always posts a resolved event
 * so the native page cannot keep a stale approval visible.
 */
async function requestApproval(operationId, name, args, callId) {
  let preview;
  try {
    preview = await previewApproval(name, args, readToolData);
  } catch (_) {
    preview = buildApprovalPreview(name, args, {});
  }
  cacheApprovalPreview(callId, preview);
  return new Promise((resolve) => {
    const timer = setTimeout(() => {
      pendingApprovals.delete(operationId);
      post({
        type: "agentApprovalResolved",
        operationId,
        approved: false,
        reason: "timeout",
      });
      resolve(false);
    }, APPROVAL_TIMEOUT_MS);
    pendingApprovals.set(operationId, (allow) => {
      clearTimeout(timer);
      pendingApprovals.delete(operationId);
      resolve(Boolean(allow));
    });
    post({
      type: "agentApproval",
      v: 1,
      operationId,
      name,
      label: preview.label,
      title: preview.title,
      summary: preview.summary,
      fields: preview.fields,
      warning: preview.warning,
      details: preview.details,
      arguments: args,
    });
  });
}

/**
 * Read-only clock tool. It runs inside the shared runtime so Android and HarmonyOS return the
 * same shape; the instant is read per call, not per session.
 */
const currentTimeTool = createCurrentTimeTool({
  readConfig: () => (state && state.config ? state.config : readConfig()),
});

// Tool schemas are the cross-platform runtime contract in this file (QINGHUI_TOOLS); the native
// executors own validation and business rules, so descriptions here only guide the model.
// docs/agent-tools.schema.json is historical (8 tools) and must not be treated as current.
// Every write call returns APPROVAL_REQUIRED on the first attempt and is re-issued by
// nativeTool after the user approves the same operationId.
const QINGHUI_TOOLS = [
  currentTimeTool,
  nativeTool("matrix_rules_get", "读取矩阵当前规则和修订号、方案及条件句柄。", obj({profileId:opt(str())})),
  nativeTool("matrix_analyze", "按当前日期或模拟日期统计矩阵各格、例外和失效数量，不返回任务明细。", obj({scope:opt(oneOf(["all","current"])),asOf:opt(str({format:"date"}))})),
  nativeTool("matrix_explain", "解释选定任务的矩阵归属。只在有明确实例时使用原 occurrenceDate，未给任务则使用从矩阵带来的选择。", obj({taskId:opt(str()),occurrenceDate:opt(str({format:"date"})),baseDraftRef:opt(str())})),
  nativeTool("matrix_rules_preview", "只试算，追加用 baseDraftRef。changes 数组逐项传 op。setGroup 传 group 和 value；addCondition 传 group、list 和 value；removeCondition 传 group、list、index、digest；setWindow/setName/setMapping/upsertException 传 value；moveException 传 id 和 index；removeException 传 id。group 为 importance 或 urgency，list 为 include 或 exclude。", obj({
    expectedRevision:int({minimum:0}),profileId:opt(str()),baseDraftRef:opt(str()),asOf:opt(str({format:"date"})),scope:opt(oneOf(["all","current"])),
    intent:oneOf(["apply","saveOnly","activate","restoreDefault","restorePrevious"]),
    changes:opt(unknown({description:"有序条件操作数组。窗口 value 示例 {type:window,source:deadlineFirst,days:1,overdue:true}。优先级 {type:priority,values:[high,medium]}，标签 {type:tag,match:any,refs:[{projectId,tagId}]}，category/project 用 ids 数组。"}))
  })),
  nativeTool("matrix_rules_update", "仅在明确要求应用时提交当前试算，经用户核对，不改变任务。", obj({previewRef:str(),expectedRevision:int({minimum:0})})),
  nativeTool("matrix_rules_restore", "仅提交预览过的恢复方案，需要确认。", obj({previewRef:str(),expectedRevision:int({minimum:0})})),
  nativeTool("metadata_list", "读取清单、分类、标签和筛选器。", obj({
    kind: opt(oneOf(["all", "projects", "categories", "tags", "filters"], {
      description: "读取类别；省略或 all 返回全部",
    })),
  })),
  nativeTool("task_list", "查询任务和外部只读日程。返回 tasks、externalEvents 和 external 元数据；externalEvents 是外部只读日程，不能修改、完成、删除或移动。from/to 只筛选任务到期/结束日期，格式 YYYY-MM-DD；查询实际完成时间必须用 status=completed，并传 completedPreset=this_week 或成对的 completedFrom/completedTo，不能把 from/to 当作完成时间。查询日程/会议时用 status=all（默认）；status=open/completed/deleted 或传 projectId/categoryId 时不返回外部日程。不传 from/to 时，外部日程默认今天前 30 天到后 90 天；结果可能被 limit 截断。", obj({
    from: opt(str({ format: "date", description: "YYYY-MM-DD；按任务到期/结束日期筛选，不是完成时间" })),
    to: opt(str({ format: "date", description: "YYYY-MM-DD；按任务到期/结束日期筛选，不是完成时间" })),
    completedPreset: opt(oneOf(["this_week"], {
      description: "完成时间预设；this_week 表示设备本地时区本周一至周日，必须同时传 status=completed",
    })),
    completedFrom: opt(str({ format: "date", description: "YYYY-MM-DD；实际完成时间范围起点，必须与 completedTo 同时提供" })),
    completedTo: opt(str({ format: "date", description: "YYYY-MM-DD；实际完成时间范围终点，必须与 completedFrom 同时提供" })),
    projectId: opt(str({ description: "清单 ID；传后不返回外部日程" })),
    categoryId: opt(str({ description: "分类 ID；传后不返回外部日程" })),
    status: opt(oneOf(["all", "open", "completed", "deleted"], {
      description: "任务状态；默认 all",
    })),
    query: opt(str({ description: "按标题、备注、链接、标签、清单、分类或清单项搜索" })),
    limit: opt(int({ minimum: 1, maximum: 1000, description: "最多返回条数，默认 100" })),
  })),
  nativeTool("task_get", "按完整 ID 读取任务或外部只读日程；外部日程返回 externalEvent。includeDeleted 可读取最近删除中的任务。", obj({
    taskId: str({ description: "任务完整 ID；外部日程使用 external:: 前缀" }),
    includeDeleted: opt(bool({ description: "是否允许读取最近删除中的任务" })),
  })),
  nativeTool("task_create", "创建任务；需要宿主预览确认。repeat 可传 {enabled:true,type:'yearly_lunar',lunarMonth:11,lunarDay:5,lunarLeap:false,interval:1,endType:'never'} 表示每年农历重复。checklistItems 最多 100 项，title 非空且不超过 500 字；parentId 必须是未删除任务且不能形成循环。", obj({
    title: str({ description: "简洁纯文本任务标题，不使用 Markdown" }),
    note: opt(str({ description: "可选 Markdown 任务描述，按需用标题、强调、列表或表格。可勾选步骤用 checklistItems，简单任务省略描述。" })),
    url: opt(str()),
    projectId: opt(str()),
    categoryId: opt(str()),
    priority: opt(str()),
    pinned: opt(bool()),
    dueDate: opt(str({ description: "YYYY-MM-DD" })),
    dueTime: opt(str({ description: "HH:mm" })),
    endDate: opt(str({ description: "YYYY-MM-DD" })),
    endTime: opt(str({ description: "HH:mm" })),
    deadlineDate: opt(str({ description: "YYYY-MM-DD" })),
    timezone: opt(str({ description: "IANA 时区；省略时使用设备时区" })),
    allDay: opt(bool({ description: "是否全天；省略时按是否有时间推导" })),
    parentId: opt(str({ description: "父任务完整 ID；必须存在且不能形成循环" })),
    checklistItems: opt(arr(obj({
      id: opt(str({ description: "省略时生成稳定 ID" })),
      title: str({ description: "清单项标题，1-500 字" }),
      completed: opt(bool()),
    }), { description: "清单项列表，最多 100 项" })),
    kanbanStatus: opt(str({ description: "看板状态值；空字符串表示无，不创建新列" })),
    sortOrder: opt(num({ description: "手动排序，非负整数" })),
    tagNames: opt(arr(str(), { description: "标签名" })),
    reminderTimes: opt(arr(str({ description: "HH:mm" }), {
      description: "HH:mm 格式的提醒时间列表；省略时按 dueTime 提醒",
    })),
    repeat: opt(unknown({ description: "重复规则对象；例如 {enabled:true,type:'yearly_lunar',lunarMonth:11,lunarDay:5,lunarLeap:false,interval:1,endType:'never'}" })),
  })),
  nativeTool("task_update", "更新任务；需要宿主展示 diff。patch 支持 title、note、url、priority、pinned、dueDate、dueTime、endDate、endTime、deadlineDate、timezone、allDay、projectId、categoryId、tagNames、reminderTimes、repeat、parentId、checklistItems、kanbanStatus、sortOrder；checklistItems 传完整数组，空数组清空。", obj({
    taskId: str({ description: "任务完整 ID" }),
    expectedVersion: int({ minimum: 1, description: "读取任务时拿到的版本号" }),
    patch: unknown({ description: "至少一个可更新字段；title 为纯文本，note 为 Markdown 原文，可勾选步骤使用 checklistItems。不要覆盖未请求修改的描述；日期用 YYYY-MM-DD，时间用 HH:mm，timezone 用 IANA 时区，repeat 为重复规则对象" }),
  })),
  nativeTool("task_complete", "完成或恢复任务；需要宿主显式确认。", obj({
    taskId: str(),
    completed: bool(),
    expectedVersion: num(),
  })),
  nativeTool("task_move", "移动到已存在的清单；需要宿主显式确认。", obj({
    taskId: str(),
    projectId: str(),
    expectedVersion: num(),
  })),
  nativeTool("task_delete", "软删除任务；需要宿主二次确认。", obj({
    taskId: str(),
    expectedVersion: num(),
  })),
  nativeTool("task_restore", "从最近删除恢复任务；需要宿主确认。", obj({
    taskId: str(),
    expectedVersion: num(),
  })),
  nativeTool("task_purge", "彻底删除最近删除中的任务，不可恢复；需要宿主二次确认。", obj({
    taskId: str(),
    expectedVersion: num(),
  })),
  nativeTool("task_batch_reschedule", "把多个任务改到同一日期；一次审批，允许部分成功。tasks 每项包含 taskId 和 expectedVersion。", obj({
    tasks: arr(obj({
      taskId: str(),
      expectedVersion: num(),
    }), { description: "待改期任务，1-200 项" }),
    dueDate: str({ description: "YYYY-MM-DD" }),
    dueTime: opt(str({ description: "HH:mm；省略时保留原时间" })),
    endDate: opt(str({ description: "YYYY-MM-DD；省略时保留原结束日期" })),
    endTime: opt(str({ description: "HH:mm；省略时保留原结束时间" })),
    timezone: opt(str({ description: "IANA 时区；省略时保留原时区" })),
  })),
  nativeTool("task_batch_move", "把多个任务移到同一清单；一次审批，允许部分成功。tasks 每项包含 taskId 和 expectedVersion。", obj({
    tasks: arr(obj({
      taskId: str(),
      expectedVersion: num(),
    }), { description: "待移动任务，1-200 项" }),
    projectId: str({ description: "目标清单 ID" }),
  })),
  nativeTool("project_create", "新建清单；需要宿主确认。清单图标暂不支持。", obj({
    name: str(),
    color: opt(str({ description: "#RRGGBB 或 #AARRGGBB" })),
    icon: opt(str({ description: "暂不支持，传入非空值会返回 UNSUPPORTED_FIELD" })),
  })),
  nativeTool("project_update", "修改清单名称、颜色或归档状态；需要宿主确认。", obj({
    projectId: str(),
    expectedVersion: num(),
    patch: obj({
      name: opt(str()),
      color: opt(str({ description: "#RRGGBB 或 #AARRGGBB" })),
      icon: opt(str({ description: "暂不支持，传入非空值会返回 UNSUPPORTED_FIELD" })),
      archived: opt(bool()),
    }, { description: "至少一个字段" }),
  })),
  nativeTool("category_create", "新建分类；需要宿主确认。", obj({
    name: str(),
    color: opt(str({ description: "#RRGGBB 或 #AARRGGBB" })),
    icon: opt(str({ description: "分类图标，最多 16 个字符" })),
  })),
  nativeTool("category_update", "修改分类名称、颜色或图标；需要宿主确认。", obj({
    categoryId: str(),
    expectedVersion: num(),
    patch: obj({
      name: opt(str()),
      color: opt(str({ description: "#RRGGBB 或 #AARRGGBB" })),
      icon: opt(str()),
    }, { description: "至少一个字段" }),
  })),
  nativeTool("category_delete", "删除未使用的分类；仍有任务使用时会被拒绝；需要宿主二次确认。", obj({
    categoryId: str(),
    expectedVersion: num(),
  })),
  nativeTool("tag_create", "在清单下新建标签；需要宿主确认。", obj({
    projectId: str(),
    name: str(),
    color: opt(str({ description: "#RRGGBB 或 #AARRGGBB" })),
  })),
  nativeTool("tag_update", "修改标签名称或颜色；需要宿主确认。", obj({
    tagId: str(),
    expectedVersion: num(),
    patch: obj({
      name: opt(str()),
      color: opt(str({ description: "#RRGGBB 或 #AARRGGBB" })),
    }, { description: "至少一个字段" }),
  })),
  nativeTool("tag_delete", "删除标签并移除任务上的引用；需要宿主二次确认。", obj({
    tagId: str(),
    expectedVersion: num(),
  })),
  nativeTool("filter_create", "保存一个筛选器；需要宿主确认。", obj({
    name: str(),
    criteria: obj({
      projectId: opt(str({ description: "清单 ID 或 全部" })),
      categoryId: opt(str({ description: "分类 ID 或 全部" })),
      tagId: opt(str({ description: "标签 ID 或 全部" })),
      priority: opt(str({ description: "全部、none、low、medium 或 high" })),
      dateScope: opt(str({ description: "All、Today、Overdue、Next7Days 或 NoDate" })),
      includeCompleted: opt(bool()),
    }),
  })),
  nativeTool("filter_update", "修改筛选器名称或条件；需要宿主确认。", obj({
    filterId: str(),
    expectedVersion: num(),
    patch: obj({
      name: opt(str()),
      criteria: opt(obj({
        projectId: opt(str()),
        categoryId: opt(str()),
        tagId: opt(str()),
        priority: opt(str()),
        dateScope: opt(str()),
        includeCompleted: opt(bool()),
      })),
    }, { description: "至少一个字段" }),
  })),
  nativeTool("filter_delete", "删除保存的筛选器；需要宿主二次确认。", obj({
    filterId: str(),
    expectedVersion: num(),
  })),
];
const QINGHUI_TOOL_NAMES = QINGHUI_TOOLS.map((tool) => tool.name);

function buildRegistry() {
  const registry = createRegistry();
  registry.install(defineExtension({
    name: "qinghui-tools",
    tools: QINGHUI_TOOLS,
  }));
  return registry;
}

function enabledToolNames(config) {
  return normalizeEnabledTools(config && config.enabledTools, QINGHUI_TOOL_NAMES);
}

function enabledTools(config) {
  const names = new Set(enabledToolNames(config));
  return QINGHUI_TOOLS.filter((tool) => names.has(tool.name));
}

/** A conversation-level change; the runtime re-applies it before every user message. */
function agentChange(config, models) {
  const names = enabledToolNames(config);
  const model = activeModel(config, models);
  return {
    model: { provider: config.provider, modelId: config.model },
    thinkingLevel: resolveThinkingLevel(config, model),
    instructions: buildInstructions(config, {
      tools: names,
      promptTemplate: typeof config.promptTemplate === "string" ? config.promptTemplate : "",
    }),
    // null clears an older filter so "all" keeps following the registry.
    tools: names.length === QINGHUI_TOOL_NAMES.length ? null : enabledTools(config),
  };
}

async function applyAgentConfig(conversation, config, models) {
  await conversation.configure(agentChange(config, models), context);
}

/** Rebuild the provider/catalog for the latest native configuration. */
async function applyRuntimeModels(config) {
  const models = await createRuntimeModels(config);
  runtimeModels = models;
  if (state) {
    state.models = models;
    state.config = config;
  }
  return models;
}

/**
 * Opens storage, builds the provider catalog, and restores the last conversation recorded in
 * the localStorage index. A deleted/missing root falls back to a new ownerless conversation.
 * Re-applying `agentChange` is required because a restored transcript keeps the instructions
 * captured when it was created (clock rules, timezone, enabled tools would be stale).
 */
async function openRuntime(config) {
  const storage = config.memoryStorage
    ? new MemoryStorage()
    : await IndexedDbStorage.open(config.databaseName || DATABASE_NAME);
  const models = await applyRuntimeModels(config);
  const registry = buildRegistry();
  const harness = await Harness.open(storage, { models: () => runtimeModels, registry }, context);
  const agent = agentChange(config, models);
  const root = await harness.root(context, { agent });
  let conversation = root;
  const preferred = readCurrentId();
  if (preferred.length > 0) {
    const record = readIndex().find((item) => String(item.id) === preferred);
    if (record && record.deleted !== true) {
      const numericId = Number(preferred);
      const found = await harness.conversation(
        Number.isInteger(numericId) ? numericId : preferred,
        context,
      );
      if (found) {
        conversation = found;
      }
    }
  }
  const rootRecord = readIndex().find((item) => String(item.id) === String(root.id));
  if (conversation === root && rootRecord && rootRecord.deleted === true) {
    conversation = await harness.createConversation({
      ownership: { kind: "ownerless" },
      agent,
    }, context);
  }
  // A restored transcript keeps its old instructions; refresh timezone, tool rules and filters.
  await applyAgentConfig(conversation, config, models);
  const watch = await conversation.watch(context, { min: 50, max: 100 });
  watch.start(async (call) => {
    if (call.kind === "value") {
      publishSnapshot(call.value);
    }
  });
  taskResultsInitialized = false;
  announcedTaskChanges.clear();
  approvalPreviews.clear();
  resetMarkdown();
  return { harness, conversation, watch, config, models };
}

// `state` also gates re-entry: a second start while ready only re-announces the conversation.
// Without an API key the runtime stays unstarted and reports `agentConfigMissing`, which the
// native page uses to show the settings empty state instead of an error.
async function start() {
  if (state) {
    post({ type: "agentReady", conversationId: String(state.conversation.id) });
    return;
  }
  if (starting) {
    await starting;
    if (!state && readConfig().apiKey) {
      return start();
    }
    return;
  }
  starting = (async () => {
    try {
      postConnectivity();
      post({ type: "agentConnecting" });
      const config = readConfig();
      if (!config.apiKey) {
        post({ type: "agentConfigMissing" });
        return;
      }
      state = await openRuntime(config);
      writeCurrentId(state.conversation.id);
      upsertConversation(state.conversation.id, "", Date.now());
      publishSnapshot(state.watch.value);
      post({ type: "agentReady", conversationId: String(state.conversation.id) });
    } catch (error) {
      if (globalThis.__QH_AGENT_DEBUG__) {
        console.error(error);
      }
      postError(error, "START_FAILED");
    } finally {
      starting = null;
    }
  })();
  return starting;
}

function postAgentRun(phase, id, conversationId) {
  post({
    type: "agentRun",
    v: 1,
    phase,
    requestId: id || "",
    conversationId: conversationId || (state ? String(state.conversation.id) : ""),
  });
}

async function abortActiveRun() {
  if (!state || !activeRequestId) {
    return;
  }
  stoppedRequests.add(activeRequestId);
  try {
    await state.conversation.abort(context);
  } catch (_) {
    // The run may already have settled; switching conversations can continue.
  }
}

/**
 * Submits one user turn. Configuration is re-read on every send so model, thinking level,
 * enabled tools and prompt edits apply to the next message without a runtime restart.
 * Offline is rejected before submitting; `stoppedRequests` lets the settles path report
 * "stopped" instead of treating the aborted submission as an unanswered failure.
 */
async function send(text, requestId) {
  const content = String(text || "").trim();
  if (content.length === 0) {
    return;
  }
  if (!state) {
    if (!readConfig().apiKey) {
      postError(new Error("模型尚未配置"), "NOT_CONFIGURED");
      return;
    }
    await start();
    if (!state) {
      return;
    }
  }
  if (!hostOnline()) {
    postError(new Error("网络不可用，请检查连接后重试"), "OFFLINE");
    return;
  }
  const config = readConfig();
  state.config = config;
  const conversation = state.conversation;
  const conversationId = String(conversation.id);
  const id = requestId || `qh-${Date.now()}-${++requestSequence}`;
  activeRequestId = id;
  writeCurrentId(conversationId);
  upsertConversation(conversationId, content, Date.now());
  postAgentRun("submitted", id, conversationId);
  try {
    const models = await applyRuntimeModels(config);
    // Refresh instructions (timezone and tool rules) and apply the enabled-tool filter.
    await applyAgentConfig(conversation, config, models);
    const submission = await conversation.submit({
      type: "input",
      content,
      requestId: id,
    }, context);
    const settled = await submission.wait(context);
    const stopped = stoppedRequests.delete(id);
    if (settled.status !== "done" && !stopped) {
      post({
        type: "agentError",
        code: "RUN_UNANSWERED",
        message: friendlyError(settled.detail || settled.reason || "本轮没有回答"),
      });
      postAgentRun("failed", id, conversationId);
    } else {
      postAgentRun(stopped ? "stopped" : "settled", id, conversationId);
    }
  } catch (error) {
    stoppedRequests.delete(id);
    postError(error, "RUN_FAILED");
    postAgentRun("failed", id, conversationId);
  } finally {
    if (activeRequestId === id) {
      activeRequestId = "";
    }
  }
}

async function stop() {
  if (!state) {
    return;
  }
  if (activeRequestId) {
    stoppedRequests.add(activeRequestId);
  }
  try {
    await state.conversation.abort(context);
  } catch (error) {
    postError(error, "ABORT_FAILED");
  }
}

// Switching conversation must abort the active run and stop the previous watcher; otherwise
// a late snapshot from the old conversation would overwrite the new page state.
async function newConversation() {
  if (!state) {
    return;
  }
  try {
    await abortActiveRun();
    await state.watch.stop();
    const config = readConfig();
    const models = await applyRuntimeModels(config);
    const conversation = await state.harness.createConversation({
      ownership: { kind: "ownerless" },
      agent: agentChange(config, models),
    }, context);
    const watch = await conversation.watch(context, { min: 50, max: 100 });
    watch.start(async (call) => {
      if (call.kind === "value") {
        publishSnapshot(call.value);
      }
    });
    state.conversation = conversation;
    state.watch = watch;
    taskResultsInitialized = false;
    announcedTaskChanges.clear();
    approvalPreviews.clear();
    writeCurrentId(conversation.id);
    upsertConversation(conversation.id, "", Date.now());
    resetMarkdown();
    publishSnapshot(watch.value);
    post({ type: "agentReady", conversationId: String(conversation.id) });
  } catch (error) {
    postError(error, "NEW_CONVERSATION_FAILED");
  }
}

const INDEX_KEY = "qh-agent-conversations-v1";
const CURRENT_KEY = "qh-agent-current-v1";

function readCurrentId() {
  try {
    if (typeof globalThis.localStorage !== "undefined" && globalThis.localStorage) {
      return globalThis.localStorage.getItem(CURRENT_KEY) || "";
    }
  } catch (_) {
    // Fall through.
  }
  return globalThis.__qhCurrentConversationId || "";
}

function writeCurrentId(id) {
  globalThis.__qhCurrentConversationId = String(id);
  try {
    if (typeof globalThis.localStorage !== "undefined" && globalThis.localStorage) {
      globalThis.localStorage.setItem(CURRENT_KEY, String(id));
    }
  } catch (_) {
    // In-memory fallback is enough for this session.
  }
}

// The conversation index is UI-owned metadata, not Pi state. localStorage is the source of
// truth; the in-memory copy only covers hosts that block storage, and both always accept a
// JSON array (a corrupt value falls back instead of throwing).
function readIndex() {
  try {
    if (typeof globalThis.localStorage !== "undefined" && globalThis.localStorage) {
      const raw = globalThis.localStorage.getItem(INDEX_KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (Array.isArray(parsed)) {
          return parsed;
        }
      }
    }
  } catch (_) {
    // Fall through to the in-memory index.
  }
  return Array.isArray(globalThis.__qhConversationIndex) ? globalThis.__qhConversationIndex : [];
}

function writeIndex(conversations) {
  globalThis.__qhConversationIndex = conversations;
  try {
    if (typeof globalThis.localStorage !== "undefined" && globalThis.localStorage) {
      globalThis.localStorage.setItem(INDEX_KEY, JSON.stringify(conversations));
    }
  } catch (_) {
    // In-memory fallback is enough for this session.
  }
}

// `customTitle` protects renames: the first user message only names the conversation while
// the title is still the default, and later messages never overwrite it.
function upsertConversation(id, title, updatedAt) {
  const key = String(id);
  const conversations = readIndex();
  let record = conversations.find((item) => String(item.id) === key);
  if (!record) {
    record = { id: key, title: "新会话", updatedAt: 0, deleted: false, customTitle: false };
    conversations.push(record);
  }
  if (title && !record.customTitle && !record.deleted &&
      (record.title === "新会话" || record.title.length === 0)) {
    record.title = title.trim().slice(0, 24);
  }
  if (typeof updatedAt === "number" && updatedAt > 0) {
    record.updatedAt = Math.max(record.updatedAt, updatedAt);
  }
  writeIndex(conversations);
  return record;
}

function touchConversation(view) {
  if (!state) {
    return;
  }
  writeCurrentId(state.conversation.id);
  let title = "";
  for (const entry of view.entries) {
    const message = Array.isArray(entry.model) && entry.model.length > 0 ? entry.model[0] : undefined;
    if (entry.kind === "pi.user" && message && typeof message.content === "string" &&
        message.content.trim().length > 0) {
      title = message.content.trim();
    }
  }
  upsertConversation(state.conversation.id, title, Date.now());
}

async function history() {
  if (!state) {
    post({ type: "agentHistory", conversations: [] });
    return;
  }
  const conversations = readIndex()
    .filter((item) => item.deleted !== true)
    .slice()
    .sort((left, right) => (Number(right.updatedAt) || 0) - (Number(left.updatedAt) || 0));
  post({
    type: "agentHistory",
    conversations: conversations.map((item) => ({
      id: String(item.id),
      title: typeof item.title === "string" && item.title.length > 0 ? item.title : "新会话",
      updatedAt: typeof item.updatedAt === "number" ? item.updatedAt : 0,
      current: String(item.id) === String(state.conversation.id),
    })),
  });
}

async function renameConversation(id, title) {
  const key = String(id);
  const value = String(title || "").trim().slice(0, 40);
  if (value.length === 0) {
    postError(new Error("会话名称不能为空"), "INVALID_ARGUMENT");
    return;
  }
  const conversations = readIndex();
  const record = conversations.find((item) => String(item.id) === key);
  if (!record || record.deleted === true) {
    postError(new Error("会话不存在"), "CONVERSATION_NOT_FOUND");
    return;
  }
  record.title = value;
  record.customTitle = true;
  writeIndex(conversations);
  await history();
}

// Deliberately keeps a tombstone in the index: the Durable transcript may already be gone,
// and the tombstone must still hide it from history after a failed reset.
async function deleteConversation(id) {
  if (!state) {
    return;
  }
  const key = String(id);
  const conversations = readIndex();
  const record = conversations.find((item) => String(item.id) === key);
  if (!record || record.deleted === true) {
    return;
  }
  const wasCurrent = String(state.conversation.id) === key;
  if (wasCurrent) {
    await newConversation();
  }
  try {
    const numericId = Number(key);
    const conversation = await state.harness.conversation(
      Number.isInteger(numericId) ? numericId : key,
      context,
    );
    if (conversation) {
      await conversation.abort(context).catch(() => {});
      await conversation.reset(undefined, context);
    }
  } catch (_) {
    // The index tombstone still removes it from history if the transcript is already gone.
  }
  record.deleted = true;
  writeIndex(conversations);
  await history();
}

async function openConversation(id) {
  if (!state) {
    return;
  }
  const key = String(id);
  const record = readIndex().find((item) => String(item.id) === key);
  if (record && record.deleted === true) {
    postError(new Error("会话不存在"), "CONVERSATION_NOT_FOUND");
    return;
  }
  try {
    const numericId = Number(id);
    const conversation = await state.harness.conversation(
      Number.isInteger(numericId) ? numericId : id,
      context,
    );
    if (!conversation) {
      postError(new Error("会话不存在"), "CONVERSATION_NOT_FOUND");
      return;
    }
    await abortActiveRun();
    await state.watch.stop();
    const config = readConfig();
    const models = await applyRuntimeModels(config);
    // Restored conversations keep their old instructions; refresh timezone, tool rules and filters.
    await applyAgentConfig(conversation, config, models);
    const watch = await conversation.watch(context, { min: 50, max: 100 });
    watch.start(async (call) => {
      if (call.kind === "value") {
        publishSnapshot(call.value);
      }
    });
    state.conversation = conversation;
    state.watch = watch;
    taskResultsInitialized = false;
    announcedTaskChanges.clear();
    approvalPreviews.clear();
    writeCurrentId(conversation.id);
    upsertConversation(conversation.id, "", Date.now());
    resetMarkdown();
    publishSnapshot(watch.value);
    post({ type: "agentReady", conversationId: String(conversation.id) });
  } catch (error) {
    postError(error, "CONVERSATION_OPEN_FAILED");
  }
}

async function models() {
  const config = readConfig();
  try {
    const remoteModels = await fetchRemoteModels(config);
    post(buildCatalog(config, remoteModels));
  } catch (error) {
    postError(error, "MODELS_FAILED");
  }
}

// Resolves the pending requestApproval promise. The native page calls this after the sheet's
// confirm/reject action and before the runtime retries the write.
function approve(operationId, allow) {
  const resolver = pendingApprovals.get(operationId);
  if (resolver) {
    post({
      type: "agentApprovalResolved",
      operationId,
      approved: Boolean(allow),
      reason: "user",
    });
    resolver(Boolean(allow));
  }
}

// Public command surface invoked through QhHost.runJavaScript; keep it aligned with the
// native host wrappers in both AgentRuntimeHost implementations.
globalThis.window = globalThis.window || globalThis;
globalThis.QhAgent = {
  currentId: () => state ? String(state.conversation.id) : "",
  start,
  send,
  stop,
  newConversation,
  history,
  models,
  openConversation,
  renameConversation,
  deleteConversation,
  approve,
};
start().catch((error) => postError(error, "START_FAILED"));
