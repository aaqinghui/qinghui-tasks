# 助手架构与契约

本文件是助手页面、Agent 运行包、工具契约与回复内卡片的权威说明。阶段调研与主人原始反馈
归档在 [`docs/history/assistant/`](history/assistant/)，仅作历史记录；与当前实现冲突时以本文为准。

## 1. 组成与边界

- **隐藏 WebView 运行包**：Pi 1.8.0 运行时，负责模型请求、会话循环、工具调用编排与
  Markdown AST 输出。源码在 `tools/agent-runtime/`，构建为 `assets/agent/index.html`。
- **Dart 宿主**：`lib/application/agent_host_*`、`agent_tool_*`、`agent_controller.dart`
  与 `lib/domain/services/agent_card_builder.dart`。持有配置、凭据、工具执行、账本、
  会话快照和卡片缓存；所有任务读写仍走 Dart 应用的命令路径。
- **界面**：`lib/features/assistant/`。只展示宿主状态与注册表渲染的卡片，不直接访问数据库或模型密钥。

运行包不能直接读任务库、安全存储或模型 Key。HTTP/SSE 由原生宿主转发（`startHttp`/`cancelHttp`），
工具经 `QhHost.callTool` 回调 Dart 执行；写工具未获批返回 `APPROVAL_REQUIRED`，工具被禁用返回
`TOOL_DISABLED`。

## 2. 运行包源码、构建与测试

- 源码：`tools/agent-runtime/src/`（`main.mjs`、`instructions.mjs`、`tools.mjs`、
  `current-time-tool.mjs`、`snapshot.mjs`、`markdown.mjs`、`config.mjs`、`catalog.mjs`、
  `remote-models.mjs`）。测试：`tools/agent-runtime/test/*.test.mjs`。
- 构建入口：`scripts/fetch-agent-runtime.sh`。缺少 `node_modules` 时 `npm ci`，然后
  `npm run build` 并复制 `dist/index.html` 到 `assets/agent/index.html`。
- `scripts/check.sh` 先执行 `fetch-agent-runtime.sh`，再运行 `tools/agent-runtime` 的
  `npm test`；`scripts/package-flutter.sh` 在打包 APK/HAP 前也会重建运行包，避免只改
  `src/` 却打包旧产物。
- `assets/agent/index.html` 是提交的生成物；不要手改压缩产物。修改 `src/` 后运行构建脚本，
  再把更新后的 `assets/agent/index.html` 一并提交。
- 运行包对外契约：`QhAgent.start/send/stop/newConversation/approve/history/openConversation/renameConversation/deleteConversation`；
  事件 `agentReady`、`agentConfigMissing`、`agentRun`、`agentSnapshot`、`agentMarkdown`、
  `agentApproval`、`agentHistory`、`agentError`。细节见 `tools/agent-runtime/README.md`。
- 真实模型测试只允许 `deepseek-v4.1-flash`；API Key 只从环境变量读取，不写入仓库。

## 3. 工具契约与查询语义

- 工具白名单由 `lib/domain/models/agent_tool_catalog.dart` 与运行包 schema 共同维护，当前 30 项；
  每次会话提交前按 `enabledTools` 生成会话级 allowlist，用户关闭的工具不会进入模型可见列表。
- `task_list`：
  - `from`/`to` 只筛选任务到期/结束日期（`dueDate ?? endDate`），格式 `YYYY-MM-DD`，语义不变。
  - `status` 取值 `all|open|completed|deleted`（默认 `all`）；`status=all` 才可能附带外部只读日程，
    且传 `projectId`、`categoryId` 或完成时间筛选时不返回外部日程。
  - 查询实际完成时间必须用 `status=completed`，并传 `completedPreset=this_week` 或成对的
    `completedFrom`/`completedTo`。`this_week` 按设备本地时区的周一至周日计算；`completedFrom`
    与 `completedTo` 必须成对且含首尾日；不满足组合直接返回 `INVALID_ARGUMENT`，不退化成“全部已完成”。
  - 完成时间匹配真实 `completedAt` 与重复任务的 `completedOccurrences`；旧 `from/to` 到期日筛选不受影响。
  - 返回任务包含 `completedAt` 与 `completedOccurrenceDates`；`limit` 默认 100、范围 1–1000，
    有截断时返回 `truncated=true`。
- `task_create` 和 `task_update.patch` 里的 `title` 保持纯文本。模型需要补充说明时将 Markdown 源文写入 `note`，简单任务可省略。可勾选步骤单独传 `checklistItems`，不重复写进描述。修改无关字段时省略 `note`。
- 写工具与本地编辑共用原文保存路径，保留缩进、行尾空格和换行。任务查询用可见文字匹配描述，工具仍返回原文，方便按版本编辑。任务详情离线解析，和助手消息共用 Flutter 块渲染器，实现见[任务描述](TASK_NOTE_MARKDOWN.md)。
- `task_create.repeat` 与 `task_update.patch` 的字段说明同步写在 schema 与 `AgentToolCatalog` 中，
  由契约测试核对关键约束。
- `current_time` 在调用时刻按配置的 IANA 时区生成；固定提示词不写具体时刻；成功调用不在用户
  主流程显示（过程展开时才可见）。
- 同一用户轮内，同名同参数的只读工具调用复用宿主缓存（`_readToolCache`，键为
  `name:canonicalArguments`）；新发送、新会话、删除/打开会话、切换工作区和运行时重建会清空缓存。

### 3.1 矩阵与助手界面共用的接口

- [矩阵执行器](../lib/application/matrix_agent_tools.dart)负责读取、分析、解释和预览。`matrix_rules_update` 与 `matrix_rules_restore` 只接收预览引用和已知修订。运行包、Flutter 目录、工具页、审批面板及写操作触发列表必须同时保留。矩阵读跳过会话内普通读取缓存。工具权限变化后销毁在内存中的候选，不改变任务。
- [结果卡注册表](../lib/features/assistant/assistant_cards.dart) 复用卡片外框、事实行和 `cardRef`。`matrix_preview` 的手动接手、审批按钮依赖宿主的有效候选映射。重新打开历史仅保留数量，不能用存档参数重建执行权。`matrix_result` 展示已保存的变化或只读分布。
- 模型申请与用户点卡片都用 `AgentHostState.approval` 和 `AgentHostController.approve`。面板字段取自当前本机候选，不能用普通工具的参数回退。审批中收到第二条同提案请求拒绝重复申请。操作回执按身份和提案查重，其他工具的单次审批不变。
- 新试算开始即废止旧候选、审批和异步结果，含无变化、模拟和校验失败。模拟与无变化只返回 `inspectionRef`，查看可用，提交拒绝。运行包和卡片两条成功路径通过 `matrixSaveProvider` 发出同一版本的查看与撤销事件；查回执不会重复提示。
- 从矩阵进入复用 `AssistantPage` 当前输入和返回草稿信号。`matrixSourceProvider` 只在本机保存来源任务键，关键词与任务文本不作为附加提示发送。详细协议及场景见[矩阵方案](MATRIX_RULES_IMPLEMENTATION.md)。

## 4. 回复内卡片协议

### 生成与持久化

- 宿主在 `invokeTool` 回调捕获完整 Dart 结果（运行包快照只带精简结果），由
  `buildAgentCardFromToolResult` 生成版本化 `AgentCardView`（`version: 1`），白名单 kind：
  `task_collection`、`task_result`、`batch_result`、`summary`、`matrix_preview`、`matrix_result`；`current_time` 不生成卡片。
- 预览调用（`operationId` 以 `preview:` 开头）不写卡片缓存。缓存按工作区 + 会话 + `callId`
  隔离，最多保留 50 条；卡片引用 `cardRef` 形如 `qhc-<12位哈希>`，由会话与 `callId` 派生。
- `agentSnapshot` 在解析与持久化前按 `callId` 把缓存卡片合并回消息的 `toolCalls[].presentation`；
  历史会话打开时从已保存消息重建缓存。旧快照、未知版本、未知 kind 或无效字段回退到
  工具详情或文本，不渲染模型提供的 HTML 或任意 UI 树。
- 会话数据变化或运行时重建时清理卡片与读缓存：切换工作区、删除当前会话、新建会话、
  打开/切换会话、清除 WebView 存储后重建，都重新按当前工作区/会话隔离。

### 位置与解析

- 工具行（`_ToolCallRow`）只显示折叠的调用、状态、错误与参数摘要，不再自动挂卡片。
- 模型在最终回复中用独立段落 `[[qh-card:<cardRef>]]` 指定卡片位置；Flutter 在
  `lib/features/assistant/assistant_cards.dart` 同时解析 Markdown AST（独立段落与行内文本）
  和纯文本 fallback。
- 按消息顺序为每条回复解析同一用户轮内已有的引用。用户消息和存档边界重置可用引用，
  保留历史轮次已解析的卡片。未知、伪造、重复、跨会话或跨轮引用会被忽略。复制时移除占位符。
- 模型自行决定是否展示卡片。流式和最终正文都只在有效占位符处展示卡片，工具执行、旧任务结果和
  未被引用的卡片均不会触发自动追加。
- 卡片数据上限：100 条任务、100 条外部日程、50 条失败项、10 条事实；超出或工具结果本身
  被截断时 `truncated=true`，卡片明确标注“结果已截断，仅展示本次返回的内容”。

### 展开与显示

- 任务集合卡初始显示 6 项，点击“显示全部 N 项”展开全部已返回项（不被折叠数截回）。
- 展开状态用 `PageStorage` + 稳定 key（`PageStorageKey('agent-card-<ref|callId>')`）保存，
  streaming 到最终快照重建后不丢；再次点击“收起”恢复折叠。
- 外部日程只读展示，不进入完成统计；卡片标题按筛选条件生成（例如“本周已完成任务”），
  不把完成时间筛选误标成“全部已完成”。

## 5. 页面交互约定

通用交互规则见 [UI_INTERACTION_RULES.md](UI_INTERACTION_RULES.md)，助手特有约定：

- 三点菜单只保留“历史记录”和“助手设置”；工具管理、自定义提示词、系统提示词统一从设置总览进入。
- 设置总览显示当前模型、连接/编辑状态、思考强度、工具与提示词数量/入口；思考强度只在此处
  通过 7 档底部面板写入。
- [四页设置与新对话](ASSISTANT_SETTINGS_PRD.md)保留模型菜单直达和设置总览两个入口。新会话配置完成后直接列出已有快捷词，点选只追加到草稿。快捷词面板和系统指令页分别保存，均为本机跨工作区偏好。系统指令配置失败时区分落盘与运行时，落盘后只需重连。新增的折叠、探测与变量选择均为临时状态。
- 模型与连接分为“模型提供商”“接口与密钥”“已添加模型”。展开“名称与接口协议”可编辑名称和协议。
  折叠时标题、协议名及按压轮廓保持稳定。输入中的密钥只用于填写时的有效服务器，改变传输方案、主机或端口要重填。留空沿用已绑定的可信密钥，不展示或清除已存值。
  地址测试只检查服务器地址和端口是否可达。只有最近一次未被编辑打断的结果可显示。添加模型面板支持手动输入、搜索和刷新远端列表。
  打开、搜索和取消刷新都不会写入配置或发起模型请求。确认刷新会先保存当前配置及密钥，
  再请求当前提供商的模型列表。选中的新模型留在编辑页，保存后生效。
  远端目录只在本次连接内复用。更换地址或输入新密钥时隐藏旧目录，重建连接时清空目录，
  旧连接的结果、错误和超时均不能覆盖新连接。滚动列表不会清除搜索输入。
- 顶栏模型入口为紧凑胶囊，点击使用局部 `NoSplash` 与轮廓内命中层，菜单向下展开
  （`PopupMenuPosition.under`），不覆盖胶囊，也不加 `boxShadow`。
- 收到正文前显示“正在思考…”或“正在整理结果…”。工具运行或等待确认时由工具行和审批面板
  说明进度，不再叠加等待提示。仅当前正在回复的用户轮显示运行进度，中断后重开的历史
  只把没有返回结果的运行中调用显示为“未完成”，不会自动批准或重试。
  流式正文随会话快照与 Markdown 更新。三枚错峰动态点使用
  `QhMotionMs.typingMs`，减少动态效果时只保留阶段文字。
- 历史记录按本地日期分组卡片，使用稳定排序和可注入 `now` 的纯函数，不按标题猜测图标。
- 工具管理按“查询与读取 / 任务操作 / 清单与分类 / 标签与筛选器 / 矩阵规则”五组展示 30 项，行内只保留
  标题、“读/写”标记与开关。
- 上下文重置：启动或打开历史时静默使用本机快照；只有发送被新运行时上下文接受后，才在
  对话内提示“已开启新的上下文，此前的记录仍保留在本机历史中”，旧消息保留在边界上方。
- 提示词名称上限为 200 个 Unicode 字素簇（输入框与校验一致）。

## 6. 验证分层

1. **运行包层**：`cd tools/agent-runtime && npm test`（schema、instructions、current_time、
   配置、模型目录、远端模型、快照、审批、模型事件、配置页、Markdown AST、运行时协议）。
2. **Flutter 层**：`test/agent_tool_contract_test.dart`、`test/agent_tool_executor_test.dart`、
   `test/assistant_page_test.dart`、`test/agent_controller_test.dart`、
   `test/agent_card_builder_test.dart`、`test/assistant_settings_test.dart` 等，覆盖工具契约、
   完成时间筛选、占位符与卡片解析、展开状态、菜单/胶囊命中区、200% 字号与状态恢复。
3. **完整门禁**：`./scripts/check.sh`（自动重建运行包并运行上述两层与格式、分析、隐私、
   文件预算、注释、验收文档覆盖检查）。
4. **设备验收（单列）**：真实模型是否按意图查询、卡片落位与展开手感、WebView 存储丢失后的
   恢复、键盘/读屏/减少动态效果/深色/200% 字号；源码或 Widget 测试通过不能写成设备验收通过。
