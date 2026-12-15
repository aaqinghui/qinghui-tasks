# 助手页面改版：共同体验与实现文档

- 旧候选冻结状态已被[版本交付记录](DELIVERY.md)取代。工具目录与审批以[工具审计](AGENT_TOOL_AUDIT.md)和共享控制策略为准。
- 日期：2026-12-09
- 分支：`feat(both)/agent-page-overhaul`
- 适用范围：Android、HarmonyOS，共享 Pi Runtime 与协议
- 关联文档：
  - [Agent 页面共同体验契约](AGENT_PAGE_UX.md)
  - [Agent 页面生产化目标](AGENT_PAGE_GOAL.md)
  - [ADR-0003 Agent 页面架构与 Pi 运行时接入](adr/0003-agent-page-architecture.md)
  - [体验一致性](EXPERIENCE_CONSISTENCY.md)
  - [新页面设计与组件选用指南](UI_BUILD_GUIDE.md)
  - [设计令牌](../design/tokens.json)

> **2026-12-09 第二轮返工（覆盖本文以下相关条款）**
> - 助手子页改为助手主分区内的真实整屏页，打开时隐藏底栏；不再使用全屏 Dialog 或带遮罩的窗口，页面没有弹窗圆角。
> - assistant 消息取消气泡并占满可用宽度；仅用户消息保留气泡。思考、工具调用、业务卡和输入区按参考稿重做。
> - 空态去掉“管理提示词”按钮，默认提示词改为 4 条通用提问；旧的三条个人化默认在读取时迁移。
> - 助手设置的“提供商”改为用户自建列表：只展示已添加条目，支持启用开关和新增；新增时选择预置模板或自定义，并可命名。提供商、协议、地址、Key 和模型按条目保存。
> - 模型只展示用户手动添加的条目；刷新必须先确认，确认后才向 Runtime 请求目录，结果由用户逐项加入。进入设置或模型菜单不再自动拉取。

## 0. 已确认的产品决策

| 决策 | 结论 |
| --- | --- |
| 提供商范围 | 内置 OpenCode Go、DeepSeek、OpenAI、Anthropic、Google 五家，加“自定义”提供商 |
| 图片生成地址、高级采样选项 | 本期不做占位，不显示不生效的字段 |
| 联网搜索 | 本期不做；Pi 当前工具面没有联网搜索，不放假按钮 |
| 默认思考程度 | “中”；按模型支持级别自动夹取，例如 `deepseek-v4.1-flash` 会落到“高” |
| 新建会话 | 保留，行为不变 |
| 历史/设置入口 | 顶栏两个图标移除，合并为“更多”菜单 |
| 会话历史 | 从弹窗改为整屏页面，显示相对时间，支持进入、改名、删除 |
| 工具管理 | 从助手设置拆出，独立整屏页面 |
| 自定义提示词 | 本地提示词库；标签显示在空态，内容点击后填入输入框 |
| 思考显示 | 有思考就显示，默认折叠 |
| 工具显示 | 读工具自动执行并显示结果摘要；写工具逐次审批 |
| 审批文案 | 主视图不显示 operationId/taskId，原始参数收进“详情” |
| 滚动跟随 | 发送后强制跟随流式；用户上滑打断；回到底部或点“回到最新”恢复 |

## 1. 背景与目标

当前助手页已经具备对话、流式回复、工具审批、任务业务卡和会话持久化，但页面仍停留在“功能可用”阶段：

- 顶部只有“助手”标题，模型不可见、不可切换；
- 会话历史是居中弹窗，信息密度低，没有时间；
- 助手设置把模型、工具、自定义指令混在一页；
- 空态是写死的三个示例，和用户自己的常用提示词无关；
- Pi 的 `thinkingLevel` 没有设置，运行时默认关闭思考；
- 快照只提取正文，工具行依赖一轮运行期间的 live 状态，运行结束后看不到完整工具过程；
- 审批弹窗展示原始 JSON，用户看到的是 ID 而不是任务；
- 自动滚动只在新消息数量变化时跳到列表尾部，不跟随流式增长，也不识别用户上滑。

本次改版的目标不是“多几个入口”，而是让同一个用户在 Android 和 HarmonyOS 经历同一段完整的助手工作流：

> 从底栏“助手”进入，看到当前模型和会话；能直接切换模型、调整思考程度；提问后看到思考过程、工具调用和业务结果；写操作被友好地请求确认；向上翻看时不被强行拉回，点“回到最新”回到流式尾部；从“更多”进入历史、设置、提示词和工具管理，返回后对话、草稿和滚动位置都还在。

衡量完成度按以下顺序：

1. 同一动作在两端产生同一组可见结果。
2. 思考、工具、审批、业务卡的过程可解释、可恢复。
3. 用户不丢失对话、草稿、滚动位置和已输入内容。
4. 设置项真实生效，不做“画了但没用”的字段。
5. 页面结构、密度和反馈接近成熟 AI 助手，但品牌、图标和实现保持清辉自有。

## 2. 范围

### 2.1 本期范围

- 主对话页顶栏改版：模型菜单、新建会话、更多菜单。
- 会话历史整屏页：时间、进入、改名、删除。
- 助手设置整屏页：提供商、接口协议、API 地址、API Key、模型目录、搜索、刷新、手动添加。
- 自定义提示词库：空态标签、管理页、新建/编辑/删除、点击填入输入框。
- 自定义系统提示词独立页。
- 工具管理独立页。
- 思考程度调节；思考内容展示（默认折叠）。
- 工具调用过程展示；读/写工具的不同状态；友好审批面板。
- 发送后自动跟随流式；上滑打断；回到最新。
- 两端数据迁移、纯逻辑单测、构建检查与文档登记。

### 2.2 非目标

- 图片生成地址与图片生成能力。
- 高级采样参数（温度、最大输出等）。
- 联网搜索。
- 对话字号设置。
- 语音、附件、拍照、文件上传。
- 消息编辑、重新生成、分支对话、对话搜索。
- 提示词库跨设备同步。
- 设备验收（除非需求方当轮明确要求）。

## 3. 现状与差距

| 领域 | 当前实现 | 目标 | 关键差距 |
| --- | --- | --- | --- |
| 顶栏 | “助手” + 新会话/历史/设置 | 模型名下拉 + 新会话 + 更多 | 模型不可见；历史/设置占两个图标 |
| 模型配置 | 单 `baseUrl` + `model` + `apiKey` | 提供商 + 协议 + 地址 + Key + 模型目录 | 只走 OpenCode Go 的 OpenAI-compatible 目录；无模型列表 |
| 思考 | Pi 默认 `off`；快照不提取 thinking | 默认“中”，可调节；折叠显示 | 运行时未设置 `thinkingLevel`；无 thinking 数据 |
| 工具 | 只读 `live.tools`，显示原始工具名和状态 | 按消息顺序显示中文名、参数、结果 | 运行结束后 live 工具消失；无结果摘要 |
| 审批 | `QhConfirmDialog` 展示原始 JSON | 友好标题、字段、风险、详情折叠 | 主视图暴露 operationId/taskId |
| 历史 | 居中弹窗，只有标题和当前标记 | 整屏页，显示时间 | 数据已有 `updatedAt`，UI 未使用 |
| 设置 | 模型、工具、自定义指令混排 | 设置 / 工具 / 系统提示词拆分 | 工具与系统提示词应独立页面 |
| 空态 | 写死三条示例 | 来自提示词库的标签 | 无可管理数据 |
| 滚动 | 数量变化时 `animateScrollToItem` | 跟随流式、上滑打断、回到最新 | 无流式跟随；无用户意图判断；无回到底部入口 |

代码层面的关键事实：

- `tools/agent-runtime/src/main.mjs` 的 `agentChange()` 没有 `thinkingLevel`，Pi durable 的默认值是 `"off"`。
- `publishSnapshot()` 的 `messagesFromEntries()` 只取 `text`，不取 `thinking` 和 `toolCall` block。
- `live.tools` 只描述当前轮运行中的工具槽位；运行结束后工具行没有数据来源。
- `AgentPage.kt` / `AgentPage.ets` 的滚动只监听消息数量，不监听流式文本长度和用户滑动。
- `AgentConversationView` 没有 `updatedAt`，虽然 `agentHistory` 事件已经返回。
- Pi 1.8.0 已提供 `AgentChange.thinkingLevel`、`getSupportedThinkingLevels()`、`clampThinkingLevel()`、provider 工厂和模型目录，可直接使用。

## 4. 共同体验契约

### 4.1 体验一句话

用户从底栏第 5 项“助手”进入，看到当前模型和上一段会话；可以直接切换模型、调整思考程度并提问；助手先显示思考过程，再显示正文和工具调用；写操作会收到“要做什么、影响哪个任务/清单”的确认；用户上滑查看历史时不被拉回，点“回到最新”回到流式尾部；从“更多”进入历史、设置、提示词和工具管理，返回后对话、草稿和位置不变。

### 4.2 入口、层级与返回

- 主入口：底栏第 5 项“助手”（`MainSection.Assistant`）。不新增第二个入口。
- 主对话页是主分区，不在顶部提供返回。
- 历史、助手设置、自定义提示词、自定义系统提示词、工具管理都是**覆盖底栏的窗口级整屏页**，与现有助手设置一致。
- 进入子页时清除输入焦点并收起键盘；返回后恢复对话页原有滚动位置、输入草稿和展开状态。
- 系统返回：审批面板打开时先关闭面板并保持工具为“待确认”；子页打开时先关闭子页；否则按主分区返回规则处理。
- 模型菜单、更多菜单是锚定菜单；窄屏或底部菜单布局时使用底部面板。菜单关闭后焦点回到触发控件。

### 4.3 页面总览

| 页面 | 入口 | 呈现 | 返回落点 |
| --- | --- | --- | --- |
| 主对话页 | 底栏“助手” | 主分区 | 主分区规则 |
| 模型菜单 | 顶栏模型名 | 锚定菜单/底部面板 | 主对话页，焦点回模型名 |
| 更多菜单 | 顶栏更多 | 锚定菜单/底部面板 | 主对话页，焦点回更多 |
| 会话历史 | 更多 → 历史记录 | 整屏子页 | 主对话页 |
| 助手设置 | 更多 → 助手设置；模型菜单底部 | 整屏子页 | 主对话页 |
| 自定义提示词 | 更多 → 自定义提示词管理；空态“添加提示词” | 整屏子页 | 来源页 |
| 新建/编辑提示词 | 提示词页右上“+”/行菜单 | 居中表单 | 提示词页 |
| 自定义系统提示词 | 更多 → 自定义系统提示词 | 整屏子页 | 主对话页 |
| 工具管理 | 更多 → 工具管理 | 整屏子页 | 主对话页 |
| 审批面板 | 写工具执行前 | 底部面板 | 主对话页 |

### 4.4 状态模型

页面至少覆盖以下状态：

- 默认、按下、焦点、禁用。
- 加载中（模型目录、会话历史、工具执行）。
- 空态（无会话、无提示词、无模型、搜索无结果）。
- 成功、失败、取消、拒绝。
- 离线、401、限流。
- 键盘升起、键盘收起、输入焦点。
- 200% 字体、深色主题、横屏/窄屏。

## 5. 主对话页

### 5.1 顶栏

布局从左到右：

```text
[助手图标] [当前模型名] [下箭头]                    [+] [更多]
```

- 左侧不显示返回。
- 模型名使用 `titleLarge` 或 `headlineSmall` 中与现有页面一致的层级；长名称单行省略，不换行挤压按钮。
- 模型名是按钮：点击打开模型菜单；未配置时显示“未配置模型”，点击直接打开助手设置。
- 新建会话按钮保留现有行为：清除当前会话、创建新会话；流式中点击先停止当前运行，再新建。
- 更多按钮打开更多菜单。
- 顶栏点击空白区域清除输入焦点并收起键盘。
- 未配置模型时，新建会话和历史记录禁用；更多菜单中的设置、提示词、系统提示词、工具管理仍可用。

### 5.2 模型菜单

触发：顶栏模型名。

结构：

```text
┌──────────────────────────────┐
│  [搜索模型                    ] │
│  OpenCode Go                  │
│  ✓ deepseek-v4.1-flash        │
│    deepseek-v4-pro            │
│  ─────────────────────────    │
│  助手设置                      │
└──────────────────────────────┘
```

- 搜索框：按模型 ID 和显示名做不区分大小写过滤；有内容时显示清除按钮。
- 分组标题：当前提供商显示名，例如 `OpenCode Go`、`DeepSeek`。
- 模型行：模型显示名（优先）或 ID；当前模型显示勾选；右侧可显示协议短标签（如“聊天”）。
- 只展示与当前 `api`（接口协议）一致的模型；切换协议在助手设置里完成。
- 菜单底部固定“助手设置”入口，点击打开助手设置页并关闭菜单。
- 空结果：“没有匹配的模型”。
- 模型目录未加载：显示加载状态；加载失败显示“模型列表暂不可用”，保留当前模型一项。
- 选择模型：
  - 立即更新顶栏显示；
  - 保存 `model` 到本机配置；
  - 下一条消息生效，不重建 WebView；
  - 菜单关闭，焦点回到模型名。
- 当前模型不在目录中（例如旧配置里的自定义模型）：在列表中补一项“当前模型”，允许继续使用。

交互形态：

- 宽屏/锚定布局：从模型名下方展开，宽度不超过 `QhControl.menuWidth`，高度受安全区限制。
- 窄屏/底部布局：使用底部面板，搜索框固定在面板顶部，列表内部滚动。
- 打开时请求一次模型目录；目录在 5 分钟内不重复请求。
- 关闭方式：点菜单外、系统返回、再点模型名、选择模型、进入助手设置。

### 5.3 更多菜单

触发：顶栏更多。

菜单项与顺序：

| 顺序 | 文案 | 图标语义 | 行为 |
| --- | --- | --- | --- |
| 1 | 历史记录 | list | 打开会话历史页 |
| 2 | 助手设置 | settings | 打开助手设置页 |
| 3 | 自定义提示词管理 | edit/list | 打开提示词管理页 |
| 4 | 自定义系统提示词 | settings_suggest | 打开系统提示词页 |
| 5 | 工具管理 | tune | 打开工具管理页 |

- 历史记录在未配置模型时禁用。
- 其余入口始终可用。
- 打开任一入口前清除输入焦点并收起键盘。
- 菜单支持键盘焦点和系统返回；关闭后焦点回到更多按钮。

### 5.4 空态

未配置模型：

```text
[助手图标]
清辉助手
模型尚未配置。填写提供商、接口地址、模型和 API Key 后开始。
[配置模型]
```

已配置模型：

```text
[助手图标]
清辉助手
可以直接创建、整理和查询任务。
[交周报] [本周未完成] [移动任务] ...
```

- 提示词标签来自自定义提示词库，按创建顺序排列，自动换行。
- 点击标签：
  - 输入框为空：填入提示词内容；
  - 输入框已有内容：在末尾换行后追加提示词内容；
  - 不自动发送，焦点移到输入框。
- 提示词库为空：显示“还没有自定义提示词”，并提供文字按钮“添加提示词”，打开提示词管理页。
- 连接中：显示加载指示和“正在连接助手”。
- 会话有内容时不再显示空态。

### 5.5 消息流

- 用户消息右对齐，最大宽度 86%，使用 `primarySoft` 气泡。
- 助手消息左对齐，最大宽度 86%，使用 `surface` 气泡。
- 助手消息内部按以下顺序渲染：
  1. 思考过程（有则显示）；
  2. Markdown 正文（有则显示）；
  3. 工具调用行（按调用顺序）；
  4. 业务结果卡（工具结果带任务时）。
- 只有工具调用、没有正文的助手消息仍然显示，不因正文为空被丢弃。
- 流式消息作为列表最后一项，包含思考、正文和正在执行的工具。
- 等待首包时继续使用现有三点“正在回复”占位。
- 长按消息打开复制/选择菜单，沿用现有行为。
- 业务卡点击打开任务详情，返回后回到会话原位置。

### 5.6 思考过程

显示条件：助手消息或流式消息的 thinking 文本非空。

折叠态：

```text
[思考图标] 思考过程                          [下箭头]
```

- 流式思考中：`正在思考…`，可带加载指示；默认折叠，不逐字闪烁。
- 思考结束且有可用时长：`已思考 N 秒`；无法获得时长时显示 `思考过程`。
- 恢复的历史会话通常没有时长，显示 `思考过程`。
- 默认折叠；点击整行展开/收起，箭头旋转。
- 展开后在一个 `controlSurface` 或 `surface` 的浅色块中显示思考文本，使用 `bodySmall` / `mutedStrong`，可滚动、可选择。
- 思考文本不进入 Markdown 渲染管线，不做代码块/表格解析；按纯文本展示。
- 思考内容为空或 only-redacted 时不显示该行。
- 读屏：折叠时“思考过程，已折叠”；展开时“思考过程，已展开”；流式时只播报“助手正在思考”，不逐字播报。

### 5.7 工具调用行

工具行位于助手消息内、正文之后，按 `toolCalls` 顺序排列。

结构：

```text
[状态图标] 创建任务
           交周报 · 12月10日 15:00 · 工作              [已完成] [下箭头]
```

- 工具名使用中文动作，映射见下表。
- 摘要只显示用户能理解的字段：任务标题、日期、时间、清单名、查询范围、结果数量。
- 状态：
  - `等待确认`：写工具等待审批，黄色/强调色；点击行重新打开审批。
  - `执行中`：加载指示，禁止重复触发。
  - `已完成`：勾选图标，显示结果摘要。
  - `失败`：错误图标，显示可操作错误，不显示堆栈。
  - `已拒绝`：中性图标，显示“已拒绝”。
- 详情展开：
  - 读取类：显示查询条件、结果数量、可打开的任务。
  - 写入类：显示任务、清单、日期、时间、提醒、变更字段；原始 JSON 收在“原始参数”折叠区。
  - 主视图不显示 operationId、taskId；任务标题可用时优先显示标题。
- 工具结果带任务时，在工具行下方显示业务结果卡；点击打开现有任务详情。
- 工具行不提供“永久允许”；审批只对本次调用有效。

工具映射与摘要：

| 工具 | 中文名 | 主要摘要 | 结果摘要 |
| --- | --- | --- | --- |
| `current_time` | 获取当前时间 | 无 | “2026-12-09 10:00（星期三）” |
| `metadata_list` | 读取清单与分类 | 无 | “3 个清单、5 个分类” |
| `task_list` | 查询任务 | 关键词/日期范围/清单 | “共 N 条任务” |
| `task_get` | 查看任务 | 任务标题（可用时） | “已读取任务” |
| `task_create` | 创建任务 | 标题、日期时间、清单 | 业务卡 |
| `task_update` | 修改任务 | 任务标题、变更字段 | 业务卡 |
| `task_complete` | 完成任务 / 恢复任务 | 任务标题 | 业务卡 |
| `task_move` | 移动任务 | 任务标题 → 目标清单 | 业务卡 |
| `task_delete` | 删除任务 | 任务标题、风险提示 | “已移到最近删除” |

#### 5.7.1 工具字段（2026-12-09）

`task_create` 与 `task_update.patch` 同时开放六个本地 Repository 已有字段，Android 与 HarmonyOS 使用同一套校验和输出：

- `checklistItems`：`{id?, title, completed?}` 数组。读取时从本地清单项解码并随 `task_get`/`task_list` 返回真实内容；写入时整体替换，`[]` 清空。最多 100 项，`title` 去空格后非空且不超过 500 字，重复 `id` 拒绝，缺省 `id` 生成稳定值。
- `parentId`：父任务完整 ID，可传 `null` 清除。父任务必须存在且未删除，不能指向自身；沿父链最多检查 32 层并拒绝循环。
- `kanbanStatus`：本地看板状态值；非空时 trim 且不超过 64 字，空字符串清除。只保存已有值，不创建看板列。工具结果同时以 `kanbanColumnId` 别名输出同一值，空值输出 `null`，与服务端字段保持一致。
- `sortOrder`：手动排序，非负整数。
- `timezone`：IANA 时区；空字符串回退设备时区，非法时区拒绝。新建默认设备时区，编辑保留原时区。
- `allDay`：是否全天。新建省略时按是否有时间推导；更新 `dueTime`/`endTime` 且未显式传 `allDay` 时自动重算。

`task_list` 的 `query` 从标题和备注扩展到描述、URL、清单项标题、标签名、清单名、分类名和看板状态值。工具行摘要新增“清单项 N 项”和“清单项 已完成/总数”；审批面板用“清单项”“看板”字段说明本次修改。

### 5.8 业务结果卡

沿用现有 `AgentResultCard` 语义：

- 标题、日期/时间、清单。
- 删除卡显示“任务已移到最近删除”。
- 失败卡使用错误色，不显示堆栈。
- 点击打开任务详情；返回后回到会话原位置。
- 业务卡不是新数据源，显示内容来自工具结果，点击后读取本地任务。

### 5.9 审批面板

触发：写工具（`task_create`、`task_update`、`task_complete`、`task_move`、`task_delete`）即将执行。

呈现：底部面板，覆盖底栏，最大高度受安全区和键盘影响，内部可滚动。

结构：

```text
允许执行这个操作？

创建任务
交周报
清单：工作
日期：2026-12-10
时间：15:00
提醒：15:00

[详情]                         [取消] [允许一次]
```

- 标题固定“允许执行这个操作？”。
- 动作标题：中文动作 + 目标任务，例如“修改「交周报」”“把「交周报」移到「生活」”。
- 字段：只显示本次相关的用户可理解字段；不显示 operationId、taskId、version。
- 风险提示：
  - 移动：“任务会从当前清单移到目标清单。”
  - 删除：“任务会移到最近删除，可在历史记录中恢复。”
- 详情：折叠显示原始参数 JSON，使用两空格缩进；默认收起。
- 按钮：
  - `取消`：拒绝本次调用；
  - `允许一次`：主操作色；
  - 删除类操作在面板内先点“继续”，再弹出二次确认“删除任务？任务会移到最近删除。”，危险色按钮“删除”。
- 关闭/系统返回 = 拒绝；工具行显示“已拒绝”；助手继续用文字解释。
- 审批超时（5 分钟）= 拒绝；面板关闭，工具行显示“已拒绝”。
- 审批期间切换页面/重建页面：面板关闭，工具保持“等待确认”，不自动执行；用户点工具行可重新打开。
- 读工具不弹审批，直接执行并显示“执行中/已完成”。

### 5.10 输入区

结构：

```text
┌────────────────────────────────────┐
│ 输入任务或问题…                     │
│                                    │
│ [思考·中]                    [发送] │
└────────────────────────────────────┘
```

- 多行输入，1–5 行后内部滚动。
- 空输入不可发送；流式中或等待首包时发送按钮变为停止。
- 键盘发送键与发送按钮执行同一动作。
- 草稿按会话保存；切 Tab、页面重建、从子页返回不丢。
- IME 由最外层消费 inset；键盘升起时输入区可见，消息列表滚到最新（如果处于跟随状态）。
- 点击输入框以外的对话、空白或顶栏区域清除焦点并收起键盘。
- 思考程度 chip：
  - 仅当前模型 `reasoning=true` 时显示。
  - 文案：`思考·关闭/最小/低/中/高/极高/最大`。
  - 点击打开菜单，只列当前模型支持的档位加“关闭”；当前档位勾选。
  - 选择后保存并立即更新 chip；下一条消息生效。
  - 默认“中”；如果当前模型不支持“中”，按 `off < minimal < low < medium < high < xhigh < max` 就近夹取，并显示夹取后的档位。
- 不显示“+”“联网”等未接入入口。

### 5.11 滚动跟随

状态：`followLatest`，默认 `true`。

规则：

| 事件 | 行为 |
| --- | --- |
| 进入页面 / 切换会话 / 冷启动恢复 | `followLatest=true`，布局完成后滚到底部 |
| 点击发送 | `followLatest=true`，先滚到用户消息，再持续跟随流式 |
| 流式文本增长 | `followLatest=true` 时滚到列表底部；用户消息不重复跳 |
| 新工具行/业务卡/错误行 | `followLatest=true` 时滚到底部 |
| 用户手指上滑 | 立即 `followLatest=false`，不强行拉回 |
| 用户滑回底部 | `followLatest=true`，隐藏“回到最新” |
| 点击“回到最新” | 停下惯性滚动，立即定位到底部并恢复跟随 |
| 输入框获得焦点 | 仍有后续历史内容时不重新开启跟随；Android 仅在视口已完整露出尾部时保留尾端判定，鸿蒙聚焦本身不改跟随 |
| 键盘或输入区改变视口高度 | 跟随时紧贴消息末尾，浏览历史时保持当前阅读位置 |
| 系统返回收起键盘 | 留在同一会话，结束输入焦点，保留草稿和阅读位置 |
| 从子页返回原会话 | 进入子页时停下尚在滚动的列表，返回首帧显示该位置和原草稿 |
| 流式结束 | 不改变 `followLatest`；如果仍在底部则保持 |

- “回到最新”是消息区右下角的紧凑圆形浮出按钮，只显示下箭头；不占独立布局行，不显示整行横幅。
- 仅在 `followLatest=false` 且列表非空时显示。
- 判定“在底部”使用 8dp 阈值；共享规则登记到 `design/parity/interaction-rules.json`。
- 滚动使用 `scrollToItem(lastIndex, largeOffset)` 或平台等价能力，确保长流式消息的尾部可见，而不是只对齐消息顶部。
- 用户拖动期间不执行自动滚动；松手后按 `followLatest` 决定是否贴底。
- 减少动态效果开启时，自动跟随不做动画，直接定位。

键盘和底栏造成的视口变化可能使列表到达底部。双端复用共享跟随规则，视口变化沿用当前阅读选择。阅读历史时不因重新聚焦输入框跳到底部；发送、新会话、用户滚回尾端或主动点击“回到最新”恢复贴底。Android 在视口扩容后已完整露出尾部时仍沿用既有尾端判定，鸿蒙的聚焦事件不修改跟随状态。

鸿蒙历史态以消息 ID 和相对视口顶部的偏移保存阅读锚点；列表高度变化后仅在非跟随、非手势态恢复该偏移。历史态关闭 `stackFromEnd`，避免尾部布局和锚点恢复同时改变滚动位置。

子页呈现期间保留会话列表实例、滚动位置和输入草稿。此前只保留页面数据，返回时仍需重建 Markdown 行和原生列表。缓存绝对滚动量也无法消除首帧重建，消息高度变化后还会让恢复点偏移。

鸿蒙会话以单一内部 inset 消费键盘高度，底栏在键盘期间保持挂载并在关闭后自然露出，页面与顶栏不参与键盘重排。`KeyboardInfo.config` 提供系统曲线、时长与参数，显示帧逐帧写入实际高度，不再用 `animateTo` 补间列表布局；键盘动画期间暂停程序化滚尾。仅在跟随最新消息时用 `stackFromEnd` 保持尾部，短会话也贴底显示；阅读历史时关闭尾部锚定，由消息锚点单独维持顶部偏移。系统返回与输入法折叠键优先从 `keyboardWillHide` 进入同一关闭流程；设备不支持生命周期事件时回退到 `keyboardHeightChange`。返回事件只请求收起输入法，动画结束后再清理焦点。

### 5.12 错误、离线、401 与取消

| 状态 | 可见表现 | 操作 |
| --- | --- | --- |
| 离线 | 输入区上方提示“网络不可用，恢复连接后可继续。” | 发送禁用或提示后重试 |
| 401 | “登录已失效，请重新登录。” | 保留草稿，去登录 |
| 限流 | “请求过于频繁，请稍后再试。” | 重试 |
| 发送失败 | 错误行 + 重试 | 重试上一条用户消息 |
| 工具失败 | 工具行失败状态 + 中文错误 | 重试/继续对话 |
| 取消 | “已停止” | 可重试 |
| 会话恢复失败 | “会话恢复失败” + 新会话/重试 | 不静默清空 |

- 错误文案中文、可操作；不显示 token、Cookie、内部 URL、堆栈。
- 错误行不进入 Markdown；不占用消息 ID。

## 6. 会话历史页

入口：更多 → 历史记录。

结构：

```text
[返回] 会话历史

┌────────────────────────────────────┐
│ 交周报                        当前 │
│ 13 分钟前                    [更多] │
└────────────────────────────────────┘
┌────────────────────────────────────┐
│ 本周任务整理                       │
│ 2026年12月8日                [更多] │
└────────────────────────────────────┘
```

- 顶部栏：返回、标题“会话历史”；不显示新建会话。
- 列表按 `updatedAt` 倒序。
- 每行：
  - 标题，最多两行，超出省略；
  - 时间；
  - 当前会话标记“当前”；
  - 行尾更多按钮，打开行菜单“重命名/删除”。
- 点击行：打开该会话，关闭历史页，回到对话页；滚动跟随状态重置为 `true`。
- 重命名：居中表单，标题“重命名会话”，字段“会话名称”，1–40 字符，取消/保存。
- 删除：确认弹窗“删除会话？删除后从历史中移除，当前会话会切换到新会话。”，按钮“取消/删除”；删除当前会话后自动新建会话并回到对话页。
- 空态：“暂无会话”。
- 加载态：骨架或进度；失败显示“会话列表加载失败”和重试。
- 时间格式：
  - `updatedAt <= 0` 或缺失：`未知时间`；
  - 0–60 秒：`刚刚`；
  - 1–59 分钟：`N 分钟前`；
  - 60 分钟及以上：`YYYY年M月D日`；
  - 未来时间按“刚刚”处理。
- 时间格式函数在两端共享同一组测试样例；Android 放在纯 Kotlin 文件，Harmony 放在纯 ArkTS 文件。

## 7. 助手设置页

入口：更多 → 助手设置；模型菜单底部“助手设置”。

顶部栏：取消、标题“助手设置”、保存。系统返回等同取消，不保留未保存改动。

页面分组：

```text
提供商
  OpenCode Go                         >
接口协议
  Completions                         >
API 地址
  https://...                          [清除]
API KEY
  ••••••••                             [显示]
模型
  搜索  刷新  添加
  ✓ deepseek-v4.1-flash   聊天
    deepseek-v4-pro       聊天
```

### 7.1 提供商

- 行显示当前提供商名称和右箭头。
- 点击打开“选择提供商”居中面板，列出：
  - OpenCode Go
  - DeepSeek
  - OpenAI
  - Anthropic
  - Google
  - 自定义
- 切换提供商：
  - 协议重置为该提供商支持的第一项；
  - API 地址重置为该提供商/协议的默认地址；
  - 模型重置为该提供商/协议目录中的第一项；
  - 如果已保存的 Key 属于其他提供商，Key 字段清空并要求重新填写；
  - 搜索词清空；
  - 不立即保存，点“保存”后生效。

### 7.2 接口协议

- 行显示协议短名：
  - `openai-completions` → `Completions`
  - `openai-responses` → `Responses`
  - `anthropic-messages` → `Messages`
  - `google-generative-ai` → `Gemini`
- 点击打开“选择接口协议”，只列当前提供商支持的协议。
- 切换协议：
  - API 地址重置为该提供商/协议默认地址；
  - 模型重置为该协议目录第一项；
  - Key 保留（同一提供商）。

提供商与协议矩阵：

| 提供商 | 支持协议 | 默认地址 |
| --- | --- | --- |
| OpenCode Go | Completions、Responses、Messages、Gemini | 按协议取 `https://opencode.ai/inference/go/...` |
| DeepSeek | Completions | `https://api.deepseek.com` |
| OpenAI | Responses | `https://api.openai.com/v1` |
| Anthropic | Messages | `https://api.anthropic.com` |
| Google | Gemini | `https://generativelanguage.googleapis.com/v1beta` |
| 自定义 | Completions、Responses、Messages、Gemini | 用户填写 |

### 7.3 API 地址与 API Key

- API 地址：单行输入，必填，必须以 `http://` 或 `https://` 开头；保存时去除首尾空白。
- API Key：密码输入，尾随显示/隐藏按钮。
  - 已保存且属于当前提供商：占位“留空表示不修改”；
  - 未保存或属于其他提供商：占位“必填”。
- Key 只保存在本机加密存储；不进入 WebView JS、不写日志、不写入测试夹具。
- Android 使用 Keystore AES/GCM；HarmonyOS 使用 Asset Store/HUKS。
- 保存时 Key 绑定到当前提供商；切换提供商后旧 Key 不会被误用。

### 7.4 模型列表

- 目录来源：Pi Runtime 的 `agentModels` 事件。
- 当前提供商 + 协议下的模型列表，按目录顺序。
- 行内容：
  - 显示名（优先）或模型 ID；
  - 协议短标签；
  - 当前模型勾选。
- 点击行：设为草稿模型，更新勾选，不立即保存。
- 搜索：按 ID/显示名过滤，大小写不敏感。
- 刷新：重新请求目录，显示加载指示；失败保留旧列表并显示“模型列表刷新失败”。
- 添加：
  - 居中表单“添加模型”；
  - 字段“模型 ID”（必填）、“显示名称”（可选）；
  - 协议固定为当前设置；
  - ID 与现有模型重复时提示“模型已存在”；
  - 保存后加入自定义模型列表并选中。
- 自定义模型：
  - 行尾更多菜单“删除”；
  - 删除当前模型时，自动选择该协议目录第一项；
  - 自定义模型随配置保存在本机。
- 空列表/无搜索结果：“没有匹配的模型”。

### 7.5 保存与生效

- 校验：提供商、协议、API 地址、模型必填；无可用 Key 时提示。
- 保存成功后关闭页面并回到对话页。
- 生效规则：
  - 只改模型或思考程度：下一条消息生效，不重建 WebView；
  - 改提供商、协议、API 地址或 Key：保存后重建运行时，Durable 会话恢复；清空等待态；
  - 重建期间显示“正在连接助手”。
- 取消：不保存任何改动；再次打开重新读取已保存值；API Key 输入不保留。
- 图片生成地址、高级采样选项本期不显示。

## 8. 自定义提示词

### 8.1 数据

每条提示词：

```text
id          稳定 ID
label       标签，1–20 字符，显示在空态
content     内容，1–2000 字符，点击后填入输入框
createdAt   创建时间
updatedAt   更新时间
```

- 仅保存在本机，不同步。
- 首次访问提示词库时写入三条默认提示词；写入后设置 seeded 标记，用户删空后不再自动恢复。

默认提示词：

| 标签 | 内容 |
| --- | --- |
| 交周报 | 明天下午三点提醒我交周报 |
| 本周未完成 | 这周还有哪些没完成的任务 |
| 移动任务 | 把「整理书桌」移到生活清单 |

### 8.2 管理页

入口：更多 → 自定义提示词管理；空态“添加提示词”。

```text
[返回] 自定义提示词                         [+]

交周报
明天下午三点提醒我交周报              [更多]

本周未完成
这周还有哪些没完成的任务              [更多]
```

- 顶部栏：返回、标题、右侧“+”。
- 列表按创建顺序。
- 行内容：标签、内容预览（单行省略）、行尾更多菜单“编辑/删除”。
- 空态：“暂无提示词”，提供“新建提示词”按钮。
- 删除：确认弹窗“删除提示词？删除后不会再显示在助手空态。”，按钮“取消/删除”。
- 返回后主对话页空态立即更新。

### 8.3 新建/编辑表单

```text
新建提示词

标签
[请输入提示词标签]

内容
[请输入提示词内容                    ]
[                                    ]

[取消]                        [保存]
```

- 居中表单；内容多行，3–8 行可见，超出内部滚动。
- 标签 1–20 字符；内容 1–2000 字符；为空或超限时在字段下方提示，不关闭表单。
- 保存只执行一次；保存后回管理页。
- 编辑时预填现有标签和内容；取消不修改原值。
- 键盘弹起时表单内部滚动，保存按钮保持在键盘上方。

## 9. 自定义系统提示词

入口：更多 → 自定义系统提示词。

- 顶部栏：取消、标题“自定义系统提示词”、保存。
- 说明文案：“追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。”
- 多行输入，最多 2000 字符，显示字数。
- 支持变量 chips：`{{time}}`、`{{date}}`、`{{datetime}}`、`{{timezone}}`、`{{weekday}}`。
- 点击变量：追加到光标/末尾，遵守长度上限。
- 保存校验：未知变量、未闭合 `{{`、超长均拒绝并提示。
- 保存后下一条消息生效，不重建运行时。
- 取消不保存。

## 10. 工具管理

入口：更多 → 工具管理。

```text
[返回] 工具管理

读取类工具自动执行；写入类工具每次执行前都会请求确认。
已开启 24/24                 [全部开启] [全部关闭]

获取当前时间
读取当前日期、时间、星期和时区。        [开关]
读取清单与分类
读取清单、分类、标签和筛选器。          [开关]
查询任务
按日期、清单或关键词查询任务。          [开关]
...
最近删除恢复、批量改期/移动、清单/分类/标签/筛选器写入
按目录分组展示。                        [开关]
```

- 顶部栏：返回、标题“工具管理”。
- 说明文案固定。
- 汇总“已开启 N/M”和“全部开启/全部关闭”。
- 每个工具一行：中文名、说明、开关；不显示内部工具名作为主标题（可在说明末尾以弱化文字展示）。
- 读取类工具标注“读取”，写入类工具标注“写入前确认”。
- 开关立即保存，不设底部保存按钮；返回即离开。
- 关闭的工具不进入模型可用工具列表；原生兜底返回 `TOOL_DISABLED`。
- 工具改动下一条消息生效，不重启运行时。

## 11. 数据与存储

### 11.1 模型配置

Android `AgentModelConfigStore` 与 Harmony `AgentModelConfigStore` 扩展为：

```text
provider         String   opencode-go | deepseek | openai | anthropic | google | custom
api              String   openai-completions | openai-responses | anthropic-messages | google-generative-ai
baseUrl          String
model            String
apiKey           String   加密存储
keyProvider      String   Key 绑定的提供商
thinkingLevel    String   off | minimal | low | medium | high | xhigh | max
customModels     JSON     [{provider, api, id, name}]
enabledTools     JSON     string[]
promptTemplate   String
sessionId        String
```

默认值：

```text
provider = opencode-go
api = openai-completions
baseUrl = https://opencode.ai/inference/go/openai/v1
model = deepseek-v4.1-flash
thinkingLevel = medium
customModels = []
```

### 11.2 迁移

读取旧配置时：

1. 缺少 `provider`：按 `baseUrl` 推断：
   - 包含 `opencode.ai` → `opencode-go`
   - 包含 `api.deepseek.com` → `deepseek`
   - 包含 `api.openai.com` → `openai`
   - 包含 `api.anthropic.com` → `anthropic`
   - 包含 `generativelanguage.googleapis.com` → `google`
   - 其他 → `custom`
2. 缺少 `api`：按提供商默认协议；`custom` 默认 `openai-completions`。
3. 缺少 `keyProvider`：视为当前推断出的提供商。
4. 缺少 `thinkingLevel`：`medium`。
5. 当前 `model` 不在目录中：自动加入 `customModels`，保证旧模型仍可用。
6. 旧版本不写 `customModels`、`provider`、`api` 时，不得丢失现有 `baseUrl`、`model`、`apiKey`。

### 11.3 模型目录

- 目录由 Pi Runtime 生成，不硬编码在页面。
- 内置提供商使用 Pi 1.8.0 的 provider 工厂和模型目录。
- `custom` 提供商使用用户填写的地址、协议和模型；用户添加的模型追加到对应提供商的模型列表。
- 目录事件只包含聊天模型，不包含图片/分类器模型。
- 目录事件包含每个模型的 `reasoning` 和 `thinkingLevels`，供思考程度 UI 使用。

### 11.4 提示词库

- Android：`SharedPreferences("agent_prompts")`，JSON 数组 + `seeded` 标记。
- Harmony：`Preferences("agent_prompts")`，同一 JSON 结构。
- 不进入服务器、不进入同步 outbox、不写入任务表。

### 11.5 会话索引

- 现有 localStorage 索引继续使用；新增只读展示 `updatedAt`。
- 标题、当前标记、删除标记行为不变。
- 删除会话仍是历史移除 + Durable `reset`；本期不改变底层语义。

## 12. Pi 运行时协议

### 12.1 配置读取

`QhHost.getConfig()` 返回：

```json
{
  "provider": "opencode-go",
  "providerName": "OpenCode Go",
  "api": "openai-completions",
  "baseUrl": "https://opencode.ai/inference/go/openai/v1",
  "model": "deepseek-v4.1-flash",
  "apiKey": "sk-...",
  "keyProvider": "opencode-go",
  "thinkingLevel": "medium",
  "customModels": [],
  "sessionId": "uuid",
  "timezone": "Asia/Shanghai",
  "now": "2026-12-09T10:00:00Z",
  "enabledTools": ["metadata_list", "..."],
  "promptTemplate": ""
}
```

- 每次 `send()` 前重新读取，模型、思考程度和工具过滤都使用最新值；固定系统提示只携带稳定时区（用户自定义时间变量除外），当前日期、时间和星期由 `current_time` 工具在需要时读取。
- `providerName` 只用于展示，可由运行时补全。

### 12.2 Provider 构建

运行时维护内置 provider 工厂表：

```text
opencode-go -> opencodeGoProvider()
deepseek    -> deepseekProvider()
openai      -> openaiProvider()
anthropic   -> anthropicProvider()
google      -> googleProvider()
custom      -> createProvider(...) 按 api 选择适配器
```

构建规则：

1. 选择配置的 provider；未知 id 按 `custom` 处理。
2. 过滤 `model.api === config.api` 的模型。
3. 把 `customModels` 中 provider/api 匹配的模型追加到列表。
4. 覆盖 `baseUrl` 为配置值；模型列表中的每个模型使用同一地址。
5. 凭据写入 `InMemoryCredentialStore`，key 为 provider id。
6. 当前模型不在列表时，构造一个最小模型对象，保证旧配置可启动。
7. `agentChange()` 使用 `{ provider: config.provider, modelId: config.model }`。

### 12.3 思考程度

- `agentChange()` 增加 `thinkingLevel`。
- 使用 Pi 的 `getSupportedThinkingLevels(model)` 计算可用档位；使用 `clampThinkingLevel(model, config.thinkingLevel)` 夹取。
- 模型 `reasoning=false` 时统一 `off`。
- 默认 `medium`；夹取顺序 `off < minimal < low < medium < high < xhigh < max`。
- 运行时负责最终夹取，原生 UI 只做展示和预夹取。

### 12.4 `agentModels` 事件

请求：`QhAgent.models()`。

响应：

```json
{
  "type": "agentModels",
  "v": 1,
  "providers": [
    {
      "id": "opencode-go",
      "name": "OpenCode Go",
      "baseUrls": {
        "openai-completions": "https://opencode.ai/inference/go/openai/v1",
        "anthropic-messages": "https://opencode.ai/inference/go/anthropic"
      },
      "apis": ["openai-completions", "openai-responses", "anthropic-messages", "google-generative-ai"],
      "models": [
        {
          "id": "deepseek-v4.1-flash",
          "name": "DeepSeek V4.1 Flash",
          "api": "openai-completions",
          "reasoning": true,
          "thinkingLevels": ["off", "low", "high", "max"],
          "contextWindow": 1000000,
          "maxTokens": 384000
        }
      ]
    }
  ],
  "customModels": [
    {"provider": "opencode-go", "api": "openai-completions", "id": "my-model", "name": "My Model"}
  ]
}
```

- 目录不依赖 API Key；未配置 Key 也能返回静态目录。
- 自定义模型并入对应 provider 的 `models`，同时在 `customModels` 中保留原始记录。
- 页面缓存目录；5 分钟内刷新不重复请求网络（静态目录本身不发网络请求）。

### 12.5 `agentSnapshot` v2

```json
{
  "type": "agentSnapshot",
  "v": 2,
  "conversationId": "12",
  "status": "idle",
  "messages": [
    {
      "id": "101",
      "role": "user",
      "text": "明天下午三点提醒我交周报"
    },
    {
      "id": "102",
      "role": "assistant",
      "text": "已经帮你创建好了。",
      "thinking": "用户要创建任务，需要标题、日期和时间。",
      "toolCalls": [
        {
          "callId": "call_1",
          "name": "task_create",
          "arguments": {"title": "交周报", "dueDate": "2026-12-10", "dueTime": "15:00"},
          "status": "done",
          "result": {
            "task": {"id": "task_1", "title": "交周报", "dueDate": "2026-12-10", "dueTime": "15:00", "projectId": "work"},
            "deleted": false,
            "isError": false
          }
        }
      ]
    }
  ],
  "streaming": {
    "id": "streaming",
    "text": "正在为你",
    "thinking": "先确认任务标题",
    "toolCalls": []
  },
  "streamingText": "正在为你",
  "streamingThinking": "先确认任务标题",
  "results": []
}
```

规则：

- 用户消息：`role=user`，只有 `text`。
- 助手消息：`role=assistant`，`text`、`thinking` 可为空；`toolCalls` 按 assistant content block 顺序排列。
- 工具调用：来自 assistant message 的 `toolCall` block；`arguments` 为对象。
- 工具结果：来自 `pi.tool-result` entry，按 `callId` 附着到对应工具调用；`status` 为 `done` 或 `failed`。
- 运行中的工具：来自 `live.tools`，`status` 为 `pending/running/sleeping/waiting`，附着到流式项或对应消息。
- 没有结果的调用：`status` 为 `unknown`，UI 显示“未完成”。
- 正文为空但有 thinking/toolCalls 的助手消息不得丢弃。
- `streaming` 为当前流式消息；没有流式内容时为 null。
- 保留 `streamingText` 兼容旧字段，但新 UI 读 `streaming`。
- `results` 保留业务卡兼容字段；新 UI 优先读工具调用上的 `result`。
- thinking 只取非 redacted 的 `thinking` block，按顺序拼接。
- 单条消息文本截断规则沿用现有 64 KiB 限制。

### 12.6 `agentApproval` 事件

```json
{
  "type": "agentApproval",
  "v": 1,
  "operationId": "op_1",
  "name": "task_update",
  "label": "修改任务",
  "title": "修改「交周报」",
  "summary": "把截止时间改到 2026-12-10 15:00",
  "fields": [
    {"label": "任务", "value": "交周报"},
    {"label": "清单", "value": "工作"},
    {"label": "日期", "value": "2026-12-10"},
    {"label": "时间", "value": "15:00"}
  ],
  "warning": "",
  "details": {"arguments": {"taskId": "task_1", "patch": {"dueDate": "2026-12-10"}}}
}
```

- 运行时在发审批事件前，用只读工具补全展示信息：
  - `task_get` 获取任务标题、日期、清单；
  - `metadata_list` 获取清单名称；
  - 读取失败时退回参数摘要，不阻塞审批。
- 主视图不展示 `operationId`、`taskId`、`version`；`details.arguments` 只在“详情”中展示。
- `warning` 用于移动/删除风险提示。
- 原生审批通过后调用 `QhAgent.approve(operationId, true)`；拒绝同理。

### 12.7 `agentHistory` 事件

在现有字段上补充：

```json
{
  "type": "agentHistory",
  "conversations": [
    {"id": "12", "title": "交周报", "updatedAt": 1765300000000, "current": true}
  ]
}
```

- `updatedAt` 为 epoch milliseconds。
- 排序保持 `updatedAt` 倒序。

### 12.8 版本与兼容

- `agentSnapshot` 升级为 `v:2`；原生同时兼容缺少 `v` 的旧字段。
- `agentModels` 新增 `v:1`。
- `agentApproval` 新增 `v:1`，旧字段 `arguments` 保留。
- Runtime 与两端资源同包发布；不承诺跨版本协议互操作。
- 会话持久化格式不变；升级后旧会话仍可恢复。

## 13. Android 实现

### 13.1 文件拆分

`AgentPage.kt` 控制在 800 行以内，拆为：

```text
app/src/main/java/com/qinghui/tasks/
  AgentPage.kt                    主对话页、状态、事件分发、滚动
  AgentHistoryPage.kt             会话历史整屏页
  AgentAssistantSettingsPage.kt   提供商/协议/地址/Key/模型
  AgentPromptPages.kt             提示词管理 + 新建/编辑表单
  AgentSystemPromptPage.kt        自定义系统提示词
  AgentToolSettingsPage.kt        工具管理
  AgentMessageContent.kt          思考行、工具行、结果卡、消息容器
  AgentApprovalSheet.kt           友好审批面板
  AgentTimeFormat.kt              纯时间格式化
app/src/main/java/com/qinghui/tasks/agent/
  AgentModelConfigStore.kt        扩展配置、迁移、Key 绑定
  AgentPromptStore.kt             提示词库
  AgentRuntimeHost.kt             目录请求、配置应用、审批事件缓存
  AgentModelCatalog.kt            目录模型（纯数据）
app/src/main/java/com/qinghui/tasks/design/
  QhAgentModelMenu.kt             模型菜单（锚定 + 底部）
  QhAgentThinkingRow.kt           思考折叠行
  QhAgentToolRow.kt               工具调用行
```

- 页面层只持有 UI 状态；配置、目录、提示词分别由 Store 持有。
- 不在 `MainActivity.kt` 增加逻辑；`AgentPage` 签名保持兼容。
- 子页使用现有整屏 `Dialog` 模式（`usePlatformDefaultWidth=false`, `decorFitsSystemWindows=false`），与 `AgentSettingsPage` 一致；返回由 `onDismissRequest` 处理。

### 13.2 状态

`AgentPage` 新增：

```text
subPage: AgentSubPage?            历史/设置/提示词/系统提示词/工具
modelMenuOpen: Boolean
modelCatalog: AgentModelCatalog?
modelCatalogLoading: Boolean
catalogError: String
thinkingExpanded: Set<String>
toolExpanded: Set<String>
followLatest: Boolean
promptItems: List<AgentPrompt>
approvalPreview: AgentApprovalView?
```

- `followLatest` 由 `snapshotFlow` 监听 `listState` 的滚动状态和底部距离维护。
- 内容变化使用 `LaunchedEffect(messages.size, lastContentRevision, followLatest)` 触发贴底；流式文本长度纳入 `lastContentRevision`。
- 上滑打断：`snapshotFlow { listState.isScrollInProgress }` 在滚动结束时检查是否在底部；不在底部则 `followLatest=false`。
- 发送时 `followLatest=true`，先 `scrollToItem(lastIndex, scrollOffset=Int.MAX_VALUE)`。
- “回到最新”按钮放在 `Box` 底部、输入区上方，使用 `QhButton` 或图标按钮。

### 13.3 渲染

- `AgentMessageContent` 读取 `thinking`、`toolCalls`、`result`；Markdown 渲染保持现有 `QhMarkdownMessage`。
- 思考行默认折叠；`thinkingExpanded` 按消息 ID 保存。
- 工具行按 `callId` 展开；结果卡复用现有 `AgentResultCard`。
- 审批面板使用 `QhSheetSurface`，内容滚动，按钮固定在底部；删除走二次 `QhConfirmDialog`。
- 顶栏模型名使用 `QhAgentModelMenu`；更多菜单使用 `QhMenu`。
- 历史页、设置页、提示词页、系统提示词页、工具页使用 `QhTopAppBar` 和 `QhSettingsSurface`。

### 13.4 测试

- `AgentTimeFormatTest`：刚刚、分钟、跨小时、跨年、缺失、未来。
- `AgentModelConfigTest`：旧配置推断、Key 绑定、自定义模型、思考夹取。
- `AgentPromptStoreTest`：默认种子、增删改、空库、长度校验。
- `AgentModelCatalogTest`：按协议过滤、当前模型兜底、搜索。
- `AgentThinkLevelTest`：支持级别、夹取顺序。
- 如新增 Compose 测试，至少覆盖“上滑打断后不自动贴底”和“点回到最新恢复”。

## 14. HarmonyOS 实现

### 14.1 文件拆分

```text
harmony/entry/src/main/ets/
  components/AgentPage.ets                 主对话页；目标 < 800 行
  components/AgentHistoryPage.ets          会话历史
  components/AgentAssistantSettingsPage.ets 设置
  components/AgentPromptPages.ets          提示词管理/表单
  components/AgentSystemPromptPage.ets     系统提示词
  components/AgentToolSettingsPage.ets     工具管理
  components/AgentMessageContent.ets       思考行、工具行、结果卡
  components/AgentApprovalSheet.ets        审批面板
  components/QhAgentModelMenu.ets          模型菜单
  agent/AgentModelConfigStore.ets          扩展配置
  agent/AgentPromptStore.ets               提示词库
  agent/AgentRuntimeHost.ets               目录请求、审批缓存
  agent/AgentTimeFormat.ets                纯时间格式化
```

- 整屏子页使用 `QhDialogWindow` 的 `fullScreen` 形式，与现有助手设置一致。
- 模型菜单使用 `bindPopup`（锚定）和 `bindSheet`（底部），搜索框固定在顶部。
- 思考行/工具行使用 `@ComponentV2`，状态按消息 ID/调用 ID 保存。
- 滚动使用 `Scroller.isAtEnd()`、`onReachEnd`、`onScrollStop` 维护 `followLatest`；“回到最新”按钮浮在输入区上方。
- 输入区继续由最外层消费 IME inset；键盘弹起时底栏按现有规则移出。

### 14.2 测试

- `AgentSessionTime.test.ets`：与 Android 同一组时间样例。
- `AgentModelConfig.test.ets`：迁移、Key 绑定、自定义模型、思考夹取。
- `AgentPromptStore.test.ets`：种子、增删改、校验。
- `AgentModelCatalog.test.ets`：协议过滤、搜索、当前模型兜底。
- 现有 `AgentToolBridgeTest`、`AgentToolExecutorTest` 继续通过。

## 15. 组件、页面与设计登记

新增/修改的共享层：

| 组件 | 用途 | 平台 |
| --- | --- | --- |
| `QhAgentModelMenu` | 模型名触发、搜索、模型列表、设置入口 | Android + Harmony |
| `QhAgentThinkingRow`（源码 `AgentThinkingRow`） | 思考折叠行 | Android + Harmony |
| `QhAgentToolRow`（源码 `AgentToolCallRow`） | 工具调用行、状态、详情 | Android + Harmony |
| `QhAgentApprovalSheet`（源码 `AgentApprovalSheet`） | 友好审批面板 | Android + Harmony |
| `QhAgentPromptChip` | 空态提示词标签（可复用 QhChip） | Android + Harmony |
| `QhAgentSessionRow` | 历史会话行（标题/时间/更多） | Android + Harmony |

需要更新的登记文件：

- `design/parity/components.json`：新增组件及角色。
- `design/parity/presentations.json`：历史、设置、提示词、系统提示词、工具管理、模型菜单、更多菜单。
- `design/parity/actions.json`：模型切换、更多菜单、提示词点击、历史行操作、审批操作。
- `design/layout-v2.json`：新页面所属分区与可移动区块。
- `design/parity/interaction-rules.json`：滚动跟随底部阈值、提示词长度等共享数值。
- `design/parity/ANATOMY.md`：新增流程说明。
- `docs/android/COMPONENTS.md`、`docs/harmony/COMPONENTS.md`：实现入口与差异。
- `docs/AGENT_PAGE_UX.md`：更新为本次共同契约。
- `docs/AGENT_PAGE_GOAL.md`：更新里程碑。

设计令牌：

- 不新增裸颜色、裸圆角、裸动效；使用现有 `QhSpacing`、`QhRadius`、`QhControl`、`QhType`。
- 思考块、工具行使用 `controlSurface` / `surface`；审批警告使用现有 `Amber`/`HighRed` 语义。
- 图标优先复用现有语义：`assistant`、`settings`、`settings_suggest`、`list`、`edit`、`tune`、`search`、`refresh`、`add`、`more_vertical`、`chevron_down`。不新增图标；如确需新增，按 `design/icons/icons.json` 流程补 SVG、Android、Harmony。

## 16. 无障碍、主题、字体与 IME

- 顶栏模型名读屏：“当前模型，DeepSeek V4.1 Flash，双击切换模型”。
- 更多菜单、模型菜单、历史行菜单均有 content description。
- 思考行读屏：折叠/展开状态；流式不逐字播报。
- 工具行读屏：工具中文名、状态、结果摘要；详情展开后补充字段。
- 审批面板打开时焦点进入面板；关闭后回到触发工具行或输入框。
- 200% 字体：
  - 顶栏模型名省略而不是挤压按钮；
  - 模型行、工具行、审批字段可换行；
  - 设置页、提示词表单内部滚动；
  - 输入区不遮挡最后一条消息。
- 深色/浅色主题使用现有令牌；思考块和工具行在暗色下保持可见。
- 键盘：子页表单 `imePadding`；键盘收起后不保留焦点；模型菜单搜索框键盘不遮挡列表。
- 状态栏：整屏子页由顶部 Surface 填充；输入区避让导航栏/IME；底栏在键盘弹起时按现有助手页规则处理。

## 17. 性能

- 模型目录只在打开模型菜单/设置页时请求；静态目录不发网络请求；缓存 5 分钟。
- 快照新增 thinking/toolCalls 字段；单条文本上限沿用 64 KiB；工具参数和结果只保留展示所需字段，原始大结果截断。
- Markdown 流式解析继续 120ms 合批；thinking 纯文本不进 Markdown 管线。
- 滚动跟随不逐字动画；使用直接定位或短动画，减少重排。
- 提示词库、配置读取在页面首帧前完成；不做网络阻塞。
- 避免在 `AgentPage` 内创建第二个 Runtime；目录请求走现有 Host。

## 18. 测试与验收

### 18.1 自动门禁

- `cd tools/agent-runtime && npm test`
- `cd tools/agent-runtime && npm run build && npm run sync`
- `./gradlew :app:testDebugUnitTest`
- `./gradlew :app:assembleDebug`
- 影响 UI 时 `./gradlew :app:lintDebug` 无 error。
- Harmony 按 `docs/harmony/BUILD.md` 执行 `hvigorw` 构建与 `npm`/Hypium 测试（环境可用时）。
- 新增 instrumentation 时至少 `assembleDebugAndroidTest` 编译；未执行写“已编译，未执行”。

### 18.2 验收清单

- [ ] 顶栏显示当前模型；点击可搜索、切换模型；菜单底部可进设置。
- [ ] 新建会话保留；更多菜单 5 项齐全；历史/设置旧图标移除。
- [ ] 历史整屏页显示标题、时间、当前标记；进入、改名、删除可用。
- [ ] 时间格式：13 分钟前 / 2026年12月8日 / 刚刚 / 未知时间。
- [ ] 助手设置可切换 5 家提供商 + 自定义；协议联动；地址/Key 保存；模型搜索、刷新、手动添加。
- [ ] 旧配置升级后 provider/api 推断正确，Key 不丢，旧模型仍可用。
- [ ] 提示词库默认 3 条；空态标签点击填入输入框；新增/编辑/删除生效。
- [ ] 系统提示词独立页；变量校验；保存后下一条消息生效。
- [ ] 工具管理独立页；开关立即保存；读/写标注正确。
- [ ] 思考默认“中”并按模型夹取；思考内容默认折叠，可展开。
- [ ] 工具调用按消息顺序显示；读工具自动执行；写工具审批。
- [ ] 审批面板显示动作、任务/清单、风险；主视图无 operationId/taskId；详情可展开。
- [ ] 发送后持续跟随流式；上滑打断；出现“回到最新”；点按恢复跟随。
- [ ] 切 Tab、进子页、返回、冷启动后会话、草稿、滚动位置符合契约。
- [ ] 深色主题、200% 字体、键盘、横屏/窄屏检查通过。
- [ ] 两端可见结构、文案、状态一致。

### 18.3 设备验收

- 默认不做设备验收；未做时明确写“未做设备验收”。
- 只有需求方当轮明确要求时，才在指定独立设备上按同一组数据走主路径，并记录设备、安装包和结果。

## 19. 里程碑

| 阶段 | 内容 | 产物 |
| --- | --- | --- |
| M1 | 文档与共同契约 | 本文档、`AGENT_PAGE_UX.md` 更新 |
| M2 | Runtime 与配置 | provider 目录、thinking、snapshot v2、审批预览、配置迁移、JS 测试 |
| M3 | Android | 顶栏/菜单、五个子页、思考/工具/审批、滚动、提示词库、单测/构建 |
| M4 | HarmonyOS | 同一体验的 ArkUI 实现、单测/构建 |
| M5 | 收口 | 设计登记、组件文档、全量测试、交付记录 |

## 20. 风险与待办

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| 模型目录体积增大 | WebView bundle 变大 | 只内置 5 家 provider；OpenRouter 等大目录不引入 |
| Provider 协议差异 | 自定义地址/协议组合可能不兼容 | 设置页按 provider 限制协议；保存前校验 URL；错误映射中文 |
| Key 与 provider 绑定 | 切换后旧 Key 不可用 | `keyProvider` 记录；切换提示重新填写 |
| 思考时长无法持久化 | 历史会话只显示“思考过程” | 文案允许无时长；不伪造秒数 |
| 工具参数/结果过大 | 快照卡顿 | 截断原始 JSON；主视图只保留字段摘要 |
| 滚动跟随抖动 | 流式体验差 | 底部阈值 + 用户滚动优先级 + 直接定位 |
| 两端实现偏差 | 体验不一致 | 同一契约、同一时间/夹取测试样例、同一状态矩阵 |
| 旧会话兼容 | 升级后打不开 | 配置迁移 + 最小模型兜底 + 旧 snapshot 字段兼容 |

## 附录 A：页面线框

### A.1 主对话页

```text
┌────────────────────────────────────┐
│ [◈] deepseek-v4.1-flash ▾   [+] [⋯] │
├────────────────────────────────────┤
│                                    │
│                    明天下午三点提醒我 │
│                    ┌──────────────┐ │
│                    │ 交周报        │ │
│                    └──────────────┘ │
│                                    │
│ ┌────────────────────────────────┐ │
│ │ ⌄ 思考过程                      │ │
│ │ 已经帮你创建好了。              │ │
│ │ ✓ 创建任务                      │ │
│ │   交周报 · 12月10日 15:00 · 工作 │ │
│ │ ┌────────────────────────────┐ │ │
│ │ │ 交周报                      │ │ │
│ │ │ 2026-12-10 15:00  清单：工作 │ │ │
│ │ └────────────────────────────┘ │ │
│ └────────────────────────────────┘ │
│                                    │
│                        [↓ 回到最新] │
├────────────────────────────────────┤
│ 继续追问…                          │
│ [思考·中]                   [发送] │
└────────────────────────────────────┘
```

### A.2 会话历史

```text
┌────────────────────────────────────┐
│ [←] 会话历史                        │
├────────────────────────────────────┤
│ 交周报                        当前 │
│ 13 分钟前                    [⋯]   │
│ ────────────────────────────────── │
│ 本周任务整理                       │
│ 2026年12月8日                [⋯]   │
└────────────────────────────────────┘
```

### A.3 助手设置

```text
┌────────────────────────────────────┐
│ [取消] 助手设置              [保存] │
├────────────────────────────────────┤
│ 提供商                              │
│  OpenCode Go                    >  │
│ 接口协议                            │
│  Completions                    >  │
│ API 地址                            │
│  [https://....................]    │
│ API KEY                             │
│  [••••••••••••••••••••]      [显示] │
│ 模型                    搜索 刷新 + │
│  ✓ deepseek-v4.1-flash   聊天      │
│    deepseek-v4-pro       聊天      │
└────────────────────────────────────┘
```

## 附录 B：文案表

| 场景 | 文案 |
| --- | --- |
| 未配置模型顶栏 | 未配置模型 |
| 模型菜单搜索 | 搜索模型 |
| 模型菜单无结果 | 没有匹配的模型 |
| 模型菜单设置入口 | 助手设置 |
| 更多菜单 | 历史记录 / 助手设置 / 自定义提示词管理 / 自定义系统提示词 / 工具管理 |
| 空态标题 | 清辉助手 |
| 空态已配置说明 | 可以直接创建、整理和查询任务。 |
| 空态未配置说明 | 模型尚未配置。填写提供商、接口地址、模型和 API Key 后开始。 |
| 空态无提示词 | 还没有自定义提示词 |
| 添加提示词 | 添加提示词 |
| 思考中 | 正在思考… |
| 思考完成 | 已思考 N 秒 / 思考过程 |
| 工具等待确认 | 等待确认 |
| 工具执行中 | 执行中 |
| 工具完成 | 已完成 |
| 工具失败 | 失败 |
| 工具拒绝 | 已拒绝 |
| 回到最新 | 回到最新 |
| 审批标题 | 允许执行这个操作？ |
| 审批允许 | 允许一次 |
| 审批取消 | 取消 |
| 审批详情 | 详情 |
| 历史空态 | 暂无会话 |
| 历史删除 | 删除会话？删除后从历史中移除，当前会话会切换到新会话。 |
| 设置提供商 | 选择提供商 |
| 设置协议 | 选择接口协议 |
| 添加模型 | 添加模型 |
| 模型已存在 | 模型已存在 |
| 提示词删除 | 删除提示词？删除后不会再显示在助手空态。 |
| 系统提示词说明 | 追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。 |
| 工具管理说明 | 读取类工具自动执行；写入类工具每次执行前都会请求确认。 |
| 离线 | 网络不可用，恢复连接后可继续。 |
| 401 | 登录已失效，请重新登录。 |
| 限流 | 请求过于频繁，请稍后再试。 |
| 会话恢复失败 | 会话恢复失败 |

## 附录 C：状态矩阵

### C.1 顶栏

| 状态 | 模型名 | 新建 | 更多 |
| --- | --- | --- | --- |
| 未配置 | 未配置模型 | 禁用 | 可用 |
| 连接中 | 当前模型 | 禁用 | 可用 |
| 空闲 | 当前模型 | 可用 | 可用 |
| 流式中 | 当前模型 | 可用（先停止） | 可用 |

### C.2 思考行

| 状态 | 文案 | 展开 |
| --- | --- | --- |
| 无 thinking | 不显示 | - |
| 流式思考 | 正在思考… | 可展开 |
| 完成有秒数 | 已思考 N 秒 | 可展开 |
| 完成无秒数 | 思考过程 | 可展开 |

### C.3 工具行

| 状态 | 图标 | 文案 | 操作 |
| --- | --- | --- | --- |
| pending | 时钟 | 等待确认 | 点击重新审批 |
| running | 进度 | 执行中 | 无 |
| done | 勾选 | 已完成 | 展开详情/打开任务 |
| failed | 错误 | 失败 | 展开错误 |
| rejected | 中性 | 已拒绝 | 展开详情 |

### C.4 审批

| 事件 | 结果 |
| --- | --- |
| 允许一次 | 执行工具，面板关闭，工具行进入执行中 |
| 取消 | 拒绝，面板关闭，工具行已拒绝 |
| 系统返回 | 拒绝 |
| 点面板外 | 拒绝 |
| 5 分钟超时 | 拒绝，面板关闭 |
| 切换页面 | 面板关闭，工具保持等待确认，不自动执行 |

## 附录 D：文件变更清单

### Android

- `app/src/main/java/com/qinghui/tasks/AgentPage.kt`：顶栏、菜单、滚动、子页路由。
- `AgentHistoryPage.kt`、`AgentAssistantSettingsPage.kt`、`AgentPromptPages.kt`、`AgentSystemPromptPage.kt`、`AgentToolSettingsPage.kt`、`AgentMessageContent.kt`、`AgentApprovalSheet.kt`、`AgentTimeFormat.kt`：新增。
- `agent/AgentModelConfigStore.kt`：provider/api/keyProvider/thinkingLevel/customModels/迁移。
- `agent/AgentPromptStore.kt`：新增。
- `agent/AgentRuntimeHost.kt`：目录请求、配置应用、审批缓存。
- `agent/AgentModelCatalog.kt`：新增。
- `design/QhAgentModelMenu.kt`、`QhAgentThinkingRow.kt`、`QhAgentToolRow.kt`：新增。
- 测试：`AgentTimeFormatTest`、`AgentModelConfigTest`、`AgentPromptStoreTest`、`AgentModelCatalogTest`、`AgentThinkLevelTest`。

### HarmonyOS

- `harmony/entry/src/main/ets/components/AgentPage.ets`：顶栏、菜单、滚动、子页路由。
- `AgentHistoryPage.ets`、`AgentAssistantSettingsPage.ets`、`AgentPromptPages.ets`、`AgentSystemPromptPage.ets`、`AgentToolSettingsPage.ets`、`AgentMessageContent.ets`、`AgentApprovalSheet.ets`、`QhAgentModelMenu.ets`：新增。
- `agent/AgentModelConfigStore.ets`：迁移与扩展。
- `agent/AgentPromptStore.ets`：新增。
- `agent/AgentRuntimeHost.ets`：目录请求、审批缓存。
- `agent/AgentTimeFormat.ets`：新增。
- 测试：`AgentSessionTime.test.ets`、`AgentModelConfig.test.ets`、`AgentPromptStore.test.ets`、`AgentModelCatalog.test.ets`。

### 共享

- `tools/agent-runtime/src/main.mjs`：provider、thinking、snapshot v2、审批预览、history。
- `tools/agent-runtime/src/instructions.mjs`：如需调整系统提示词，保持工具规则不变。
- `tools/agent-runtime/test/*`：新增目录、快照、审批、思考夹取测试。
- `app/src/main/assets/agent/index.html`、`harmony/entry/src/main/resources/rawfile/agent/index.html`：`npm run build && npm run sync` 生成。
- `docs/AGENT_PAGE_UX.md`、`docs/AGENT_PAGE_GOAL.md`、`docs/android/COMPONENTS.md`、`docs/harmony/COMPONENTS.md`、`design/parity/*`、`design/layout-v2.json`、`design/parity/ANATOMY.md`。

## 附录 E：待实现时确认的细节

以下细节不阻塞开工，但实现时需要在提交说明或交付记录中写明：

- 思考时长：仅当前运行可测时显示秒数；恢复会话显示“思考过程”。不伪造时长。
- 模型目录刷新：静态目录不发网络请求；“刷新”只重新读取 Pi 目录和自定义模型。
- 自定义提供商：协议适配器只支持 Completions、Responses、Messages、Gemini 四种；其他协议不提供。
- 删除审批：按现有契约保留二次确认。
- 提示词点击：输入框已有内容时追加而不是覆盖。
- 设备验收：未在需求方指定设备上执行时，统一写“未做设备验收”。
