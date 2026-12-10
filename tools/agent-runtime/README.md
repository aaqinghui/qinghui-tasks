# 清辉清单 Agent Runtime

隐藏 WebView / ArkWeb 内运行的 Pi 1.8.0 运行时。页面不直接访问模型或任务数据库。

## 构建

```bash
cd tools/agent-runtime
npm ci
npm test
npm run build
npm run sync
```

`npm test` 覆盖运行时协议和 Markdown AST；`npm run build` 生成隐藏页面。

## Markdown

`src/markdown.mjs` 用 `markdown-it` 解析消息，输出 `v: 1` 的块级 AST：标题、段落、列表、
引用、代码块、表格、分隔线，以及粗体、斜体、删除线、行内代码、链接等行内节点。原始
Markdown 文本仍是消息权威数据，AST 只用于展示，可随时从原文重建。

- 流式输出每 120ms 合批解析一次，生成结束后完整解析校正；未变化的消息不重复推送。
- 图片只输出 alt 文本，不加载远程资源；原始 HTML 按文本显示。
- 链接只保留 `http`/`https`/`mailto`，两端打开前再次校验。
- 单条源文本上限 64 KiB，代码块 32 KiB，块和行内节点有数量上限；超限时事件带
  `truncated`，原始文本不受影响。

`npm run sync` 把同一份产物写入：

- `app/src/main/assets/agent/index.html`
- `harmony/entry/src/main/resources/rawfile/agent/index.html`

`dist/` 是生成目录，不提交；两端资源文件提交。

## 运行时协议

原生宿主通过 `QhHost` 暴露：

- `getConfig()`：返回 `{baseUrl, model, apiKey, sessionId, timezone, now, enabledTools, promptTemplate}`；每次 `send` 重新读取，`now` 是当前时刻。
- `callTool(name, argsJson, operationId)`：执行已启用的工具；写工具未审批返回 `APPROVAL_REQUIRED`，工具已关闭返回 `TOOL_DISABLED`。
- `approveOperation(operationId)`：批准一次调用。
- `startHttp/cancelHttp`（Android）：原生 HTTP/SSE 转发。
- `postMessage(json)`：运行时向宿主推送事件。

页面通过 `QhAgent` 调用：

- `start()`、`send(text, requestId?)`、`stop()`、`newConversation()`、`approve(operationId, allow)`。
- `history()`、`openConversation(id)`、`renameConversation(id, title)`、`deleteConversation(id)`。

事件：

- `agentReady` / `agentConfigMissing`
- `agentRun`：`submitted` / `settled` / `stopped` / `failed`，供两端显示等待首包占位
- `agentSnapshot`：用户/assistant 消息、`streamingText`、工具状态
- `agentMarkdown`：同一会话的 Markdown AST；`reset` 表示整份替换，`streaming` 是当前流式消息
- `agentApproval`
- `agentHistory`
- `agentError`

## 时间与工具过滤

每个会话在提交前重新读取 native 配置，并把 `enabledTools` 转成 Pi 会话级 allowlist。
固定系统提示只携带稳定时区和工具规则（用户自定义时间变量除外），不写入具体时刻；需要当前日期、时间或星期时，模型调用
只读的 `current_time` 工具，结果在调用时刻从配置的 IANA 时区生成，长会话和跨午夜都不会
沿用旧时间。用户在工具管理中关闭 `current_time` 后，该工具不进入模型可用列表，提示词也
明确说明无法确认当前时间。`instructions` 由固定安全核心和用户追加指令组成，用户指令不能
覆盖时间、审批和工具规则；未知 `{{变量}}` 由两端设置页在保存时拒绝。

## 真实模型测试

测试只允许使用 `deepseek-v4.1-flash`：

```bash
QH_AGENT_API_KEY=... node test/runtime.test.mjs
QH_AGENT_NATIVE_FETCH=1 QH_AGENT_API_KEY=... node test/runtime.test.mjs
```

第二种模式通过模拟的 `startHttp` 分块回放，验证原生 HTTP/SSE 协议。API Key 只从环境变量读取，不写入仓库。
