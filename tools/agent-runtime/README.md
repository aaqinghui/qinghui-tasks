# 清辉清单 Agent Runtime

隐藏 WebView / ArkWeb 内运行的 Pi 1.8.0 运行时。页面不直接访问模型或任务数据库。

## 构建

```bash
cd tools/agent-runtime
npm ci
npm run build
npm run sync
```

`npm run sync` 把同一份产物写入：

- `app/src/main/assets/agent/index.html`
- `harmony/entry/src/main/resources/rawfile/agent/index.html`

`dist/` 是生成目录，不提交；两端资源文件提交。

## 运行时协议

原生宿主通过 `QhHost` 暴露：

- `getConfig()`：返回 `{baseUrl, model, apiKey, sessionId, timezone, now}`。
- `callTool(name, argsJson, operationId)`：执行 8 个工具；写工具未审批返回 `APPROVAL_REQUIRED`。
- `approveOperation(operationId)`：批准一次调用。
- `startHttp/cancelHttp`（Android）：原生 HTTP/SSE 转发。
- `postMessage(json)`：运行时向宿主推送事件。

页面通过 `QhAgent` 调用：

- `start()`、`send(text, requestId?)`、`stop()`、`newConversation()`、`approve(operationId, allow)`。
- `history()`、`openConversation(id)`、`renameConversation(id, title)`、`deleteConversation(id)`。

事件：

- `agentReady` / `agentConfigMissing`
- `agentSnapshot`：用户/assistant 消息、`streamingText`、工具状态
- `agentApproval`
- `agentHistory`
- `agentError`

## 真实模型测试

测试只允许使用 `deepseek-v4.1-flash`：

```bash
QH_AGENT_API_KEY=... node test/runtime.test.mjs
QH_AGENT_NATIVE_FETCH=1 QH_AGENT_API_KEY=... node test/runtime.test.mjs
```

第二种模式通过模拟的 `startHttp` 分块回放，验证原生 HTTP/SSE 协议。API Key 只从环境变量读取，不写入仓库。
