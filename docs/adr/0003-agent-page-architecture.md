# ADR-0003 Agent 页面架构与 Pi 运行时接入

- 状态：已接受（架构方向）；Android Gate A / Gate B 已通过；HarmonyOS 存储/恢复、Tab/页面/WebView 生命周期已通过，真实 renderer kill 待可调试镜像（2026-12-07）
- 日期：2026-12-07
- 决策者：清辉清单技术负责人
- 关联：[ADR-0001 原生同构组件库](0001-native-qh-component-parity.md)、[ADR-0002 个人计划与清单整理](0002-personal-planning.md)、[体验一致性](../EXPERIENCE_CONSISTENCY.md)、[新页面设计与组件选用](../UI_BUILD_GUIDE.md)、[API](../API.md)、[数据模型](../DATA_MODEL.md)

## 1. 背景

清辉清单要新增「助手」主分区：一个完整的 Agent 页面，不是普通 AI 聊天客户端。用户从底栏进入，能对话、看到流式回复、看到工具调用与审批、在任务创建/修改后看到清辉原生业务卡片；Android 与 HarmonyOS 必须经历同一段入口、结构、状态、反馈和返回；iOS 后续接入同一套协议。

约束：

- Android 使用原生 Jetpack Compose，HarmonyOS 使用原生 ArkUI；品牌可见控件必须使用 `Qh*` 组件和 `design/tokens.json`。
- Agent Runtime 固定 Pi 1.8.0：`@earendil-works/pi-ai`、`pi-agent-core`、`pi-durable`，MIT。Pi 负责 Agent Loop、模型请求和工具调度，清辉不重新实现。
- 本地优先：Agent 要能看到尚未同步到服务器的本地任务；模型请求仍需要网络。
- 当前 Android 工具链：AGP 8.11.2、Kotlin 2.2.20、Gradle 8.13、Compose BOM 2026.06.00、compileSdk/targetSdk 36、minSdk 26。
- 当前 HarmonyOS 工具链：API 26、Hvigor 6.26.9、DevEco 26、ArkTS 状态管理 V2。

## 2. 调研结论

本轮实际拉取并阅读了四个候选的源码、构建配置、许可证、Maven/ohpm 元数据、AAR metadata 和发布记录，核对了现有 Pi WebView spike、清辉 CLI、Skill 和服务端 Agent/任务接口，并在仓库外做了一个 AI Elements chat core 的最小 PoC。结论：

1. 没有任何一个已发布 UI 能直接满足「原生 + Qh + 双端 + 当前工具链 + Pi 唯一 Runtime」的全部约束。
2. AI Elements for Kotlin 的 UI 设计、流式/审批/性能架构最好，但已发布 AAR 与当前 Android 工具链硬冲突；纯 Kotlin `ai-elements-chat` 核心可以复用。
3. ArkGenie 是距离最近的原生 ArkUI 聊天 UI，但没有发布物、与 `core` 强耦合、缺少工具审批/业务卡片槽位，只适合局部复用。
4. KuiklyChatUI 是唯一发布物完整、覆盖 Android/Harmony/iOS 的聊天 UI，但需要 Kuikly 页面运行时，不值得为一个 Agent 页面引入。
5. FluidMarkdown 提供的是两套独立渲染器，不是共享渲染结果；Android 侧是 AppCompat View + 源码集成，性能和维护风险高，不作为两端统一层。
6. Pi 1.8.0 的现有 WebView bundle 是可用骨架；Android 的 origin/CORS、renderer 生命周期和 Durable/IndexedDB 已在 Spike 中验证，HarmonyOS 仍待验证。

## 3. 架构决策

| 领域 | 决策 |
| --- | --- |
| UI | Android Compose + HarmonyOS ArkUI，品牌可见层使用 Qh 组件 |
| UI 复用 | AI Elements Core 选择性复用 + ArkGenie 局部复用 |
| Markdown | 两端各自选择合适的原生 Renderer，共享行为规范与测试样例 |
| Agent Runtime | Pi 1.8.0，固定采用，不再重新选型 |
| Runtime 生命周期 | App 级 `AgentRuntimeHost`，页面只订阅，不拥有 Runtime |
| Runtime 容器 | 隐藏 WebView / ArkWeb，一份 `agent-runtime.js` 跨端复用 |
| 网络请求 | Native HTTP/SSE Bridge，API Key 不进入 WebView JS |
| API Key | Android Keystore / iOS Keychain / Harmony HUKS |
| 业务工具 | 完整审计清辉 CLI/Skill/服务端 API/两端 Repository 后确定，不提前冻结 |
| 会话持久化 | 优先验证 Pi Durable + IndexedDB |
| Durable 失败方案 | Native Snapshot + Run Journal，明确恢复能力边界 |
| iOS | 后续单独验证 WKWebView、持久化与 ITP |

### 3.1 UI 与 Qh 边界

- 底栏新增第 5 项「助手」：`MainTabId.Assistant("助手")`、`MainSection.Assistant("助手", 4)`；图标新增语义名 `assistant`（Material `auto_awesome`），补 SVG、`QhIcons` 和 Harmony media。
- 底栏偏好迁移：旧默认用户追加 Assistant；已有隐藏/重排的用户不强制覆盖，可在「底栏页面」里打开。
- 侧栏入口、返回根分区、隐藏 FAB、IME/键盘、主分区状态保留，与其他主分区共用同一套壳层规则。
- 新增 Qh 组件：`QhAgentMessageList`、`QhAgentBubble`、`QhAgentComposer`、`QhAgentToolCard`、`QhAgentApprovalCard`、`QhAgentTaskCard`、`QhAgentSettings`。
- 实现备注（2026-12-10）：最终未 vendor AI Elements 的 `ChatModels.kt`/`MessageReducer.kt`，实际采用自研 `AgentMessageModels.kt`/`AgentUiModels.kt` 与 Qh 原生渲染；组件语义名以本 ADR 为准，源码符号以 `docs/AGENT_PAGE_UX.md` 的映射为准。
- 复用 Qh 组件：`QhButton`、`QhIconButton`、`QhOutlinedTextField`、`QhSpinner`、`QhSnackbar`、`QhTopAppBar`、`QhSettings*`、`QhEmptyState`。
- 角色复用 `card`、`row`、`feedback`、`input`、`button`、`empty`、`progress`；新增组件登记到 `design/parity/components.json`、`design/layout-v2.json`、`design/parity/presentations.json`、`design/parity/actions.json`。
- 两端可见结构由共同契约决定，不由 AI Elements/ArkGenie 的默认值决定。至少固定：用户气泡右对齐、assistant 整宽、工具卡/审批卡/业务卡同槽位、错误/取消/重试文案一致、200% 字体与读屏逐项验证。

### 3.2 Android 选择性复用 AI Elements

复用：

- `ai-elements-chat` 的 `Message`、`Part`、`TextPart`、`ReasoningPart`、`ToolPart`、`DataPart`、`ToolState`、`ApprovalAnswers`、`ToolKind`、`ToolCategory`。
- `ChatBackend`、`ChatEvent`、`ToolApprover`、`ToolDecision` 的协议形状。
- `MessageReducer` 的纯函数 reducer 思路和按 part id upsert/保持交错顺序的行为。

不复用：

- 不使用 `ai-elements-ui` AAR。已发布 0.4.0 要求 compileSdk 37.2、Kotlin 元数据 2.5.0、Compose 1.13.1、Material3 1.5.0，与当前工具链硬冲突；0.3.0 同样要求 compileSdk 37.2 和 Kotlin 2.4.20。
- 不把 `ChatController` 作为权威会话状态。它可以作为 UI 投影的参考，但不得与 Pi 各自维护一套 messages、queue、history 和持久化。推荐只复用 `Message`/`Part`/`ToolPart` + `MessageReducer`，由 `AgentRuntimeHost` 把 Pi 事件投影成 `AgentUiState`。
- 不引入 `ai-elements-core`、协议客户端、harness、Koog 或网络层。

接入方式：

- 把 `ai-elements-chat` 的 5 个源文件（`ChatModels.kt`、`ChatBackend.kt`、`ChatController.kt`、`MessageReducer.kt`、`TerminalText.kt`，约 1,164 行，Apache-2.0）作为源码 vendor 到独立模块，保留 LICENSE/NOTICE 归属，记录上游 tag/commit。
- 用当前 Kotlin 2.2.20、coroutines 1.10.2、serialization 1.9.0 编译；仓库外 PoC 已通过 1 个假 Pi 流式事件测试。若只使用 `Message`/`Part`/`MessageReducer`，可以不引入 `ChatController`。
- 可见层全部用 Qh 重建；AI Elements 的 Material/M3 Expressive 视觉不进入清辉页面。

### 3.3 HarmonyOS 局部复用 ArkGenie

复用：

- `Composer` 的输入/发送/停止交互思路。
- `MarkdownRenderer` 与 `StreamingMarkdownParser` 的流式 Markdown 思路。
- `ChatTheme` 的字段映射思路，以及 `Repeat.virtualScroll()`、上滚暂停跟随等列表行为。

不复用：

- 不使用 `ChatView`/`MessageList`/`MessageBubble` 作为生产组件；它们要求 `@arkgenie/core` 的 `ChatController`，会形成第二套上下文/重试/会话状态机。
- 不使用 ArkGenie 的会话持久化（Preferences 全量 JSON）作为 Agent 会话真相。
- 不引入 `genui`/A2UI；Pi 当前事件是文本和工具结果，不是 A2UI 组件树。

接入方式：

- 消息列表、气泡、工具卡、审批卡、业务结果卡用 Qh 重建。
- 若复用 ArkGenie 源码，按 Apache-2.0 保留归属，记录上游提交；对 `chat-ui` 的 fork 只保留需要的 UI-only 部分。
- 预计 Qh-compliant 的 Pi-only Harmony 方案约 1,100–2,100 行一次性代码 + 长期维护；不得把 ArkGenie 的 `ChatController` 作为第二状态机。

### 3.4 Markdown

- Android 优先 Compose 原生方案：`mikepenz/multiplatform-markdown-renderer` 0.46.0（Apache-2.0，流式只重解析不稳定尾部），或复用 AI Elements 的 Markdown/流式管线（前提是只在 Android 使用其源码，不引入不兼容 AAR）。
- HarmonyOS 优先 ArkUI 原生方案：ArkGenie 的 Markdown（子集够用时）或 `@luvi/lv-markdown-in` 3.4.7（MIT，需验证 V1/V2 混用与 API 26）。
- 不把 FluidMarkdown 作为两端统一层。它的 Android 入口是 `AppCompatTextView`，需要源码集成 10 个模块、约 2.95 万行 Java，LazyColumn 有严重卡顿报告，表格/公式/选择复制仍有开放问题；HarmonyOS 版本更合适，但存在流式闪烁、不自动滚底、暗色/标题间距等问题。
- 两端共享 Markdown 行为规范和测试样例：支持的语法子集、标题/列表/代码块/表格/链接、流式尾部修复、复制/选择、200% 字体、深色主题。渲染实现可以不同，可见结果必须按同一组 fixture 验证。

### 3.5 Pi 1.8.0 与事件契约

- 固定 `@earendil-works/pi-ai@1.8.0`、`pi-agent-core@1.8.0`、`pi-durable@1.8.0`。
- 基线 bundle 先使用 `pi-ai` + `pi-agent-core`，打成单个 IIFE `agent-runtime.js`；`pi-durable` 在 Gate A 通过后加入，不在第一版 bundle 中默认启用。
- 暴露命令：`configure`、`prompt`、`cancel`、`snapshot`、`restore`、`reset`。
- JS→native 事件统一为版本化契约，UI 不直接消费 Pi 原生事件名：

```json
{ "v": 1, "type": "agent.event", "eventId": "run_123:17", "runId": "run_123", "seq": 17, "event": { "type": "assistant_delta", "messageId": "msg_2", "delta": "已" } }
```

事件类型至少包括：

```text
runtime_ready {bundleVersion, modelId}
run_started {runId}
assistant_started {messageId}
assistant_delta {messageId, delta}
assistant_message {messageId, text, stopReason}
tool_started {toolCallId, toolName, label, input}
tool_progress {toolCallId, partialResult}
tool_finished {toolCallId, toolName, ok, result, error, durationMs, source}
run_finished {runId, stopReason}
run_cancelled {runId}
run_failed {runId, code, message, retryable}
restored {messageCount, snapshotVersion}
```

- native→JS 工具结果带 `callId`、`ok`、`result`、`error`；工具审批在 native bridge 挂起，不套 spike 的 30 秒工具超时。
- `streamFn` 的网络失败会以流内 error/stopReason 出现，不能只 catch `prompt()` 的异常。
- 事件 schema、工具 schema、fixtures 和 reducer 测试由两端共享；Android Compose 与 Harmony ArkUI 各自实现 reducer，但使用同一组输入/期望输出。

### 3.6 状态所有权

只有一份权威：

| 层 | 所有者 | 负责 | 不负责 |
| --- | --- | --- | --- |
| 会话与 Agent 执行 | Pi Runtime | messages、tool loop、submission、run 状态 | UI 布局、页面生命周期 |
| Runtime 生命周期 | `AgentRuntimeHost` | WebView/ArkWeb、bridge、native fetch/SSE、ToolHost、ApprovalQueue、SessionRegistry、持久化 | 具体页面的滚动/草稿 |
| 页面展示 | Agent 页面 | 订阅 `AgentUiState`、滚动、输入草稿、展开/折叠 | 创建/销毁 Runtime、持有权威消息 |
| UI 数据模型 | AI Elements `Message`/`Part`/`ToolPart` + `MessageReducer` | 纯投影/纯 reducer | 不作为第二套 `ChatController`、不发送、不持久化 |

- Pi 负责会话和 Agent 执行状态；AI Elements 的代码只作为 UI 状态转换和数据模型辅助。
- 不使用 AI Elements `ChatController` 的 `send/stop/persist` 作为权威；如果使用它，只能是被 Pi 事件驱动的被动投影，且不得持久化或重发历史。
- ArkGenie 的 `ChatController` 不进入生产路径。

### 3.7 App 级 Runtime Host

`AgentRuntimeHost` 是进程级所有者，不是 AI 页面的一部分：

- Android：由 `Application` 或应用级单例持有；惰性创建；持有一个隐藏 WebView；AI Tab 只 `collect` 它的状态。Application 级 Host 不等于必须直接用 Application Context 创建 WebView：WebView 的 Context、Activity 配置变更、View 挂载和重建都必须通过 Gate B 的 PoC 决定，不能让 Activity Context 泄漏影响整个 App。
- HarmonyOS：由 `EntryAbility`/`AbilityStage` 或根级单例持有；隐藏 `Web` 组件放在根 `Index.ets` 的 `Stack` 中（1vp、透明、始终组合），不放在 Agent Tab 内；`WebviewController` 由 Host 管理。
- 页面只订阅 `AgentUiState`；切 Tab 不销毁 Runtime，页面重建只重新订阅，流式请求不因页面重建丢失。
- 多会话：Host 维护 `SessionRegistry`，一个活跃 run；切换会话时恢复对应 snapshot/Durable conversation；不要每个页面创建一个 Pi controller。
- 审批：待审批队列在 Host；页面只渲染；App 退后台再回来审批卡仍在；进程被杀后由 Durable/journal 恢复审批状态。

四种生命周期问题必须分开处理：

| 事件 | Agent Runtime | 页面 | 处理 |
| --- | --- | --- | --- |
| Tab 切换 | 继续运行 | 取消订阅/重新订阅 | 不销毁 WebView，不取消 run |
| 页面重建 | 继续运行 | 重新绑定当前状态 | 从 Host 读取 `AgentUiState`，不重放事件 |
| WebView renderer 崩溃 | 重建并恢复 | 显示“正在恢复” | Host 监听 `onRenderProcessGone`/`onRenderExited`/`webViewWebContentProcessDidTerminate`，重建后 restore |
| App 进程被杀 | 不存活 | 不存活 | 下次启动由 Durable 或 native snapshot + journal 恢复 |

### 3.8 会话持久化：Pi Durable 优先，Snapshot + Journal 兜底

**目标候选**：Pi Durable + IndexedDB，放在隐藏 WebView/ArkWeb 中。它能提供 submission 幂等、Task checkpoint、崩溃恢复和 replay-safe 工具续跑；Native Snapshot + Journal 不等价于 Durable，不能为了绕开 SQLite 兼容性而自己写一套不完整的 Durable Runtime。

**已知阻断**：Pi Durable 1.8.0 的 SQLite schema 使用 `STRICT` 表和 JSON1。`STRICT` 需要 SQLite 3.37+，JSON1 默认需要 3.38+；Android API 26 的系统 SQLite 是 3.18，直接不可用。因此移动端优先验证 IndexedDB，而不是 SQLite。

**两套幂等必须分开**：

| 机制 | 解决的问题 | 实现 |
| --- | --- | --- |
| Pi submission `requestId` | 同一条用户消息重复提交 | Durable `submit({requestId})`；同一 `requestId` 返回原 submission |
| 业务工具 `operationId` | 同一个工具操作重复写入业务数据库 | `operationId = runId + toolCallId`；执行前持久化；Repository/服务端用唯一约束或操作记录保证只写一次 |

**业务幂等的关键顺序**：

1. 生成 `operationId = runId + toolCallId`。
2. 在执行工具前把 operation 记录写入持久化（本地 SQLite/RelationalStore 或服务端 operation 表）。
3. 执行业务写入；业务表用唯一约束/事务与 operation 记录关联。
4. 把结果返回 Pi。
5. 如果进程在 2–4 之间被杀，重启后按 `operationId` 查询 operation 记录和业务数据，返回已有结果，不重复写入。

**Gate A 至少模拟三个崩溃位置**：

1. 工具尚未执行：重启后应重新执行一次。
2. 业务数据已经写入，但工具结果尚未返回 Pi：重启后应识别已写入，返回已有结果，不创建第二条。
3. 工具结果已经保存，但 Agent 尚未生成最终回答：重启后应恢复工具结果，继续或结束 run，不重复调用工具。

**验收矩阵**：

| 项 | 通过标准 |
| --- | --- |
| 稳定 origin | Android WebView / Harmony ArkWeb 的 `location.origin` 非 `null` 且每次启动一致 |
| IndexedDB | 打开、写入、读取、事务回滚、quota 查询正常 |
| Durable 会话 | 会话、entry、submission、task 在 reopen 后存在 |
| renderer 被杀 | 重建 WebView 后会话、submission、工具结果仍在 |
| App 进程被杀 | 重启后 Durable 恢复；replay-safe 工具能续跑或完成结算 |
| 重复提交 | 同一 `requestId` 在三个崩溃点重放，不产生第二条任务 |
| 单写者 | 同一数据库只有一个 owner；多会话有 Web Locks 或 native 串行化 |
| 性能 | 打开/恢复延迟、长会话写入、quota 可接受 |
| iOS WKWebView | 用实际 WKWebView + persistent data store 验证 ITP，不把 Safari 行为直接等同于 WKWebView |

`navigator.storage.persist()` 返回 `false` 不作为不合格判据；它属于浏览器存储持久化权限机制，不同 WebView 的支持和授权策略可能不同。核心验收是数据能否跨 WebView 重建和 App 重启保留。

**决策规则**：

- 关键项（origin、IndexedDB、renderer kill、app kill、重复提交）全部通过 → Pi Durable 作为移动端权威存储；native 只保留启动缓存/备份，不保留第二套权威。
- 任一项失败 → 启用 Native Snapshot + Run Journal，并在 ADR/交付记录中明确边界：能恢复对话、避免重复创建、解释未完成工具；不保证进程被杀后自动续跑 Agent Loop。
- 只有 iOS 失败 → Android/Harmony 可用 Durable，iOS 单独用 native 或服务端；不要为了统一牺牲 Android/Harmony 的恢复能力。
- 如果产品必须“关掉 App 也继续跑/多设备共享一个 agent 会话”，使用服务端 Node + `pi-durable` + SQLite 的第二形态；工具只能看到已同步数据。

### 3.9 工具面：CLI 是能力来源，不是一一映射

- 完整审计 `tools/qinghui-cli` 的全部 Cobra 命令/flag/JSON 输出/退出码、`.agents/skills/qinghui-tasks/SKILL.md`、`server/internal/httpapi` 的任务/元数据路由与 `taskCreate`/`taskPatch` 字段、`docs/API.md`、Android/Harmony 本地 Repository 的实际能力。
- CLI 是能力来源，不意味着每条 CLI 命令都必须成为 Agent Tool。环境诊断、配置管理、开发运维操作不暴露给 Agent；`auth`/`config`/`doctor` 不进入工具面。
- 先识别实际业务能力和不同执行环境的差异，再决定 Agent 如何组合这些能力，最后生成统一工具 Schema 和契约测试。
- 输出：`docs/agent-tools.schema.json`（或 `design/parity/agent-tools.json`），每个工具包含 name、description、JSON Schema、执行位置、审批策略、幂等/版本策略、错误映射、审计字段、来源命令/API。
- 契约测试：把 schema 示例参数反序列化到 Go 的 `taskCreate`/`taskPatch`，对照 CLI 命令树；确保没有 CLI 之外的工具，也没有漏掉 CLI 已有能力。
- 审计完成前，不实现工具层；本文附录 A 的 8 个工具只是当前发现的临时映射，不是最终范围。

## 4. Gate A / Gate B 与 PoC 组织

两个 Gate 共用一个独立 worktree 和一个 Host 骨架，避免产生两套 WebView/Origin/Bridge/Host 实现。

建议 worktree：`../worktree/qinghui-tasks/native-agent-host-spike`，分支 `feat(both)/native-agent-host-spike`。不修改正式业务代码；PoC 结果写入仓库外证据或 `docs/evidence/agent-host-spike/`，只有结论和可复现步骤进入文档。

### Gate A：存储与恢复

- 固定 Origin、IndexedDB、Pi Durable。
- Renderer Kill、App Kill、幂等重放。
- 三个崩溃点 × 两个幂等层（Pi submission / 业务 operation）。
- 未通过前，不确定 Durable 方案。

### Gate B：Runtime 生命周期

- App 级 Host、隐藏 WebView/ArkWeb。
- Tab 切换、页面重建、Renderer 重建、多会话订阅。
- Android Context/挂载/配置变更 PoC；Harmony 根页面隐藏 Web/EntryAbility。
- 未通过前，不确定 Host 实现。

CLI 工具审计和 UI 交互契约可以并行进行，不必等两个 Gate 全部通过才开始研究。

### 4.1 Gate 结果（2026-12-07）

Android 原生 Spike 已在独立模拟器 `emulator-5556`（AVD `qinghui_visual_api36`，API 36）完成：

- Gate A：
  - 稳定 origin `https://appassets.androidplatform.net`，IndexedDB 可用。
  - Durable `seed`/`verify` 同一 `submissionId=8`；中断恢复前后 `submissionId=33` 不变。
  - 三个崩溃点：工具未完成、业务写入完成但结果未返回、工具结果已落盘但最终回答未生成；恢复后 `status=done`，工具结果数不增加。
  - 业务 `operationId=run-fixed:call-fixed` 在 clean/verify/中断恢复后均保持 `taskCount=1`，第二次 `replayed=true`。
  - WebView 重建、renderer kill、app kill 后 `verify` 仍返回同一 `submissionId`，业务 verify 仍 `replayed=true`。
- Gate B：
  - Tab 切换 ticks 109→119→126；Agent 页面重建 ticks 167→188。
  - WebView 重建 `webViewGeneration=2`；renderer kill `rendererRestarts=1`、`webViewGeneration=3`。
  - Activity `recreate()` 后 logcat 出现 `Schedule relaunch activity`，WebView 未重载，ticks 继续。

结论：Android 采用 Pi Durable + IndexedDB，Host 采用 App 级单例 + 隐藏 WebView；Application Context 创建隐藏 WebView 在本 Spike 的 Activity 重建中可用。

HarmonyOS 原生 Spike 已在独立实例 `qh_agent_gate_390`（HarmonyOS 7.0.0 / API 26，headless）完成；现有 6 个实例未启动、未修改：

- 该 release 模拟器接受 unsigned HAP；真机仍按签名要求处理，不把这个结果外推。
- 初始 `origin=https://qinghui.local`，`indexedDb=true`。
- Gate A：`seed`/`verify` 同一 `submissionId=8`；中断恢复前后 `submissionId=33` 不变；业务 `taskCount=1`、第二次 `replayed=true`；三个崩溃点恢复后 `status=done`，after-tool 的 `toolResultCount` 不增加；WebView 重建、app kill 后 `verify` 仍为同一 `submissionId`。
- 发现并修复：WebView 重建曾重新从 `resource://rawfile` 加载，origin 变化导致 IndexedDB 换库；重建前重置 `fixedOriginLoaded` 后恢复固定 origin。
- Gate B：Tab 切换 ticks 16→59→62；Agent 页面重建 ticks 223→258；WebView 重建 `webViewGeneration=2`。
- 未验证：真实 renderer kill。release 镜像不可 debug，shell uid 2000 无法 kill `:render`，`smode` 返回 `Cannot set root run mode in undebuggable version`，`chrome://crash` 与 `chrome://inducebrowsercrashforrealz` 均未触发 `onRenderExited`；仅验证了显式模拟 `onRenderExited` 的恢复路径（`rendererRestarts=1`、固定 origin）。

当时的复现说明 `spike/README.md` 已不在当前源码树。上述结果仅作历史证据，现行实现见[助手页记录](../AGENT_PAGE_OVERHAUL.md)。

## 5. 后果与风险

正向：

- 保持原生 Compose/ArkUI 和 Qh 视觉所有权，两端可见结构由共同契约决定。
- Pi 1.8.0 仍是唯一 Runtime；清辉不重写 Agent Loop、模型请求或工具调度。
- 复用 AI Elements 的 chat 数据模型/reducer、ArkGenie 的 Composer/Markdown 思路和现有 Pi bundle，避免从零手搓轮子。
- App 级 Host 让 Agent 脱离页面生命周期，切 Tab/页面重建不中断流式；后续多会话、后台恢复、iOS 接入有统一位置。
- Durable 优先保留了真正的崩溃恢复能力，而不是一开始就接受 Snapshot + Journal 的能力边界。

风险与缓解：

| 风险 | 缓解 |
| --- | --- |
| AI Elements core 与 Pi 双状态 | 只复用 `Message`/`Part`/`MessageReducer`；Pi 是唯一权威；`ChatController` 不进入生产 |
| ArkGenie 早期/无发布物 | 只复用 UI-only 部分；不引入 `ChatController`；保留 Apache-2.0 归属 |
| Pi Durable IndexedDB 在移动 WebView 不可用 | Gate A 验证；失败则 Snapshot + Journal，明确边界 |
| WebView origin/CORS | 固定 origin + native fetch/SSE bridge；Gate A/B 验证 |
| renderer 生命周期 | App 级 Host + 重建/restore；Gate B 验证 |
| 工具重复写入 | `operationId` + 业务唯一约束/操作记录；三个崩溃点验收 |
| CLI 工具清单不完整 | 完整审计后再冻结；临时表只作附录 |
| Android WebView Context/配置变更 | Gate B 专项 PoC；Host 拥有 Runtime 生命周期，不让 Activity Context 泄漏影响 App |
| Qh 视觉与两端一致 | 共同契约 + Qh 组件 + fixtures/golden；不以两个库的默认 UI 为准 |

## 6. 非目标

- 不在 Gate A/Gate B 通过前开始全面开发 Agent 页面。
- 不直接依赖 AI Elements UI AAR，不为一个页面升级整个 Android 工具链。
- 不引入 KuiklyChatUI 或第二套 UI Runtime。
- 不把 FluidMarkdown 作为两端统一 Markdown 层。
- 不提前冻结 CLI 工具清单。
- 不把 AI Elements/ArkGenie 的 `ChatController` 作为第二套 Agent 状态管理器。
- 不在本轮做设备验收；设备检查只在需求方当轮明确要求时执行。

## 附录 A：临时工具映射（不是最终范围）

以下只用于说明“CLI 能力 → Pi tool”的映射方法，审计完成前不得作为实现清单：

| Pi tool | CLI 对应 | 执行 | 审批 | 幂等/版本 |
| --- | --- | --- | --- | --- |
| `list_metadata` | `metadata projects/categories/tags/filters` | 本地 Repository / 服务端 | 自动 | 只读 |
| `list_tasks` | `task list` | 本地 / 服务端 | 自动 | 只读 |
| `get_task` | `task show` | 本地 / 服务端 | 自动 | 只读 |
| `create_task` | `task add --title` | 本地优先 | 预览+确认或创建后撤销 | `operationId` / `idempotencyKey` |
| `update_task` | `task edit` | 本地 / 服务端 | 必须确认，展示 diff | `version` |
| `complete_task` | `task done` / `--undo` | 本地 / 服务端 | 明确说完成可自动 | `version` |
| `move_task` | `task move` | 本地 / 服务端 | 确认目标清单 | `version` |
| `delete_task` | `task delete --yes` | 本地 / 服务端 | 二次确认 | `version`，软删 |

审计必须核对：`/v1/agent/commands` 只有自然语言 `create_task`；`taskPatch` 的 `version` 必填；重复任务/检查项/提醒/截止日/URL 等字段本地 Repository 是否支持；`scopes` 只是展示值，不是细粒度授权。

## 附录 B：候选评估摘要

| 候选 | 结论 | 关键证据 |
| --- | --- | --- |
| AI Elements for Kotlin | 只复用 chat core | Maven Central 0.4.0；AAR 要求 compileSdk 37.2 / Kotlin 2.5 / AGP 9.1+；核心 1,164 行用 Kotlin 2.2.20 编译通过 |
| ArkGenie | 局部复用 UI-only | 无 tag/Release/OHPM；`chat-ui` 依赖 `core`；无工具审批/业务卡片槽位；全 V2/API 26 结构匹配 |
| KuiklyChatUI | 不采用 | Kuikly 页面运行时；Kotlin 2.1.21 冲突；Android ~9.7MiB AAR；无 LICENSE 文件/POM license；无工具审批 |
| FluidMarkdown | 不做统一层 | Android View/源码集成/2.95 万行 Java；LazyColumn 卡顿 #41；Harmony 流式/暗色/标题问题；2026-01 后无提交 |
| Pi 1.8.0 | 固定采用 | MIT；现有 533,500 字节 bundle；隐藏 WebView + bridge；Android/Harmony Durable 已通过 Gate A，Harmony 真实 renderer kill 待验证 |

## 附录 C：PoC 与证据状态

- AI Elements chat core：5 个源文件、约 1,164 行，Apache-2.0；仓库外 PoC 用 Kotlin 2.2.20 / coroutines 1.10.2 / serialization 1.9.0 编译通过，假 Pi `TextDelta` 事件测试 1/1 通过。未集成 UI，未做设备验收。
- Pi 运行时：现有 spike 的 bundle 为 533,500 字节（gzip 127,625），隐藏 WebView + `KuiklyNativeHandler` JSON bridge；Android/HarmonyOS 有源码，iOS 只有 bundle；Android 与 HarmonyOS 均已完成原生设备验收（2026-12-07）；Harmony 真实 renderer kill 未执行。
- Gate A / Gate B：Android 已通过；HarmonyOS 存储/恢复、三个崩溃点、业务幂等和 Tab/页面/WebView 生命周期已通过，真实 renderer kill 待可调试镜像。本文档的“已接受”指架构方向，Durable 存储与 Host 实现已由两端 Spike 结果支持。
