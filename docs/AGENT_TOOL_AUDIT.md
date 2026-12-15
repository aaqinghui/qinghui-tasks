# 助手工具能力与审批

运行时声明见 [main.mjs](../tools/agent-runtime/src/main.mjs)，写操作名单见 [tools.mjs](../tools/agent-runtime/src/tools.mjs)。客户端和运行时的核对方法见第 10 节。CLI 能力查 [CLI 说明](../tools/qinghui-cli/README.md)。早期第 1–8 节和八工具草案已被第 9–11 节取代，原审计可从 `68359056` 查阅。

## 9. 已确认的决策（2026-12-07）

1. **结构化创建走 `/v1/tasks`**；`/agent/commands` 只做自然语言创建。见 [API](API.md)。
2. **变更类操作不等待服务端补全幂等键**：宿主用 `operationId = conversationId:callId` 持久化操作意图，重试时重新读取任务并按版本/状态/清单/`deletedAt` 对账；服务端 `version` 冲突仍是最后防线。
3. 当前工具范围见第 9.3–9.5 节，未开放能力见第 10 节。
4. **默认提醒策略为“有时间就在开始时间提醒”**。工具层在 `dueTime` 存在、用户未显式给 `reminderTimes` 时写入 `[dueTime]`，避免不同客户端只读 `reminderTimes` 时表现不一致。
5. **清单/分类必须先校验**。找不到时返回候选并要求用户确认，不自动创建清单，不静默落到 inbox。
6. **第一版不新增 `source` 字段**。Agent 操作审计使用 `operationId`、`X-Device-Id` 和 `X-Qinghui-Client`；如果后续任务历史需要区分 Agent，再加服务端字段。
7. **移动端工具执行走本地 Repository + 同步**；CLI 只作为桌面 Skill 的执行器和语义参照，不在 Android/Harmony 上启动 CLI 进程。

## 9.1 工具开关与提示词（2026-12-08）

- 助手设置按工具名开关；未开启的工具不进入 Pi 的会话级 `tools` allowlist，模型的工具列表不再出现该工具。
- native 任务工具由宿主 `callTool` 在执行前再次校验开关，关闭时返回稳定错误 `TOOL_DISABLED`，防止绕过 UI 或提示词；`current_time` 在共享运行时执行，关闭后由 Pi 会话 allowlist 移除。
- 缺失 `enabledTools` 视为全部开启；显式空数组表示全部关闭，两者不能合并。
- 自定义指令只追加在固定的时间、安全、审批和工具规则之后，不能替换核心提示；支持 `{{time}}`、`{{date}}`、`{{datetime}}`、`{{timezone}}`、`{{weekday}}`，未知变量在保存时拒绝。
- 2026-12-08 版本每次发送前重新渲染系统提示，时间精确到分钟并带 IANA 时区和星期；2026-12-09 起改为固定提示只保留时区，具体时间按需调用 `current_time`（见 9.2）。

### 9.2 只读时间工具（2026-12-09）

- 新增 `current_time` 只读工具，返回调用时刻的日期、时间、星期、IANA 时区、ISO 时刻和 epoch 毫秒。
- 工具在共享 Pi 运行时内执行，不经过业务 Repository、不写任务表、不需要审批，也不属于 `docs/agent-tools.schema.json` 的 8 个任务工具契约。
- 固定系统提示只保留稳定时区（用户自定义指令中的 `{{time}}` 等变量仍按发送时渲染）；具体日期、时间和星期由模型按需调用 `current_time`，避免长会话继续使用首次注入的时刻。关闭该工具后提示词明确说明无法确认当前时间。
- 两端工具管理按同一工具名开关；旧版本已启用部分工具的选择在升级后一次性补入 `current_time`，显式全部关闭保持关闭，用户之后关闭也会稳定保留。

### 9.3 任务字段扩展（2026-12-09）

第一版冻结后，`task_get`/`task_list`/`task_create`/`task_update` 补齐了本地 Repository 已有、但先前只返回空值的任务字段。两端工具执行器和共享运行时 schema 同步：

- `checklistItems`：`{id?, title, completed?}`。读取返回本地真实清单项；写入整体替换，`[]` 清空。最多 100 项，标题去空格后非空且不超过 500 字，重复 `id` 拒绝，缺省 `id` 生成稳定值。
- `parentId`：父任务完整 ID。父任务必须存在且未删除，不能指向自身；沿父链最多 32 层并拒绝循环。
- `kanbanStatus`：本地看板状态值。非空时 trim 且不超过 64 字，空字符串清除；只保存已有值，不创建看板列。读取结果同时以 `kanbanColumnId` 输出同一值，空值输出 `null`，与服务端 HTTP 任务字段一致。
- `sortOrder`：非负整数，映射本地手动排序。
- `timezone`：IANA 时区；空字符串回退设备时区，非法时区拒绝。新建默认设备时区，编辑保留原时区。
- `allDay`：是否全天；新建省略时按是否有时间推导，更新 `dueTime`/`endTime` 且未显式传 `allDay` 时自动重算。
- `task_list.query` 的匹配范围扩展到 URL、清单项标题、标签名、清单名、分类名和看板状态值；标题和备注保持原有行为。

这四项仍以本地 Repository 为事实源，不改变服务端协议；工具行摘要和审批面板只展示用户可理解的字段，不暴露 `taskId`、`operationId` 或内部 JSON。

### 9.4 剩余 AI 可操作能力（2026-12-09）

在 9.3 的任务字段扩展之后，补充审计确认的剩余能力，移动端工具目录共 24 个。共享运行时 `QINGHUI_TOOLS`、Android `AgentToolCatalog`、鸿蒙 `AgentToolSettingsModels` 使用同一组名称与中文说明；写工具逐次审批，工具管理页按现有目录自动展示。

- 最近删除与批量：`task_list.status` 增加 `deleted`，`task_get.includeDeleted` 读取最近删除；`task_restore`、`task_purge` 只处理软删除任务，彻底删除后不可恢复。`task_batch_reschedule`、`task_batch_move` 接受 `tasks: [{taskId, expectedVersion}]`，一次审批逐项执行，返回 `updated` 和 `failed`，允许部分成功。
- 元数据写入：`project_create/update`、`category_create/update/delete`、`tag_create/update/delete`、`filter_create/update/delete`。项目写入复用 organizer 项目路径；分类和筛选器复用各自 Store 的脏标记；标签删除同时清理任务上的引用。分类仍有任务使用时返回 `CATEGORY_IN_USE`，保持端上现有删除语义。
- 版本语义：项目和分类以 `modifiedAt`/`updatedAt` 作为不透明版本；标签在 Android 使用 organizer 行的 `editedAt`/同步版本，在鸿蒙使用 `tags.updated_at`；筛选器使用自身 `version`。版本不一致返回 `VERSION_CONFLICT`，不静默覆盖。
- 幂等：所有写工具沿用 `operationId` + `AgentOperation`；单任务工具按当前状态对账，批量工具对已符合目标状态的任务记入 `updated` 而不重复写入。
- 协议限制：`project_create/update` 的 `icon` 参数会返回 `UNSUPPORTED_FIELD`。本地 `TaskProject`、organizer 项目和 `/v1/projects` 都不保存项目图标；不新增服务端字段。
- 共享运行时的工具行、审批字段和结果摘要同步更新；批量结果摘要为“已更新 N 个，失败 M 个”，彻底删除审批明确标注“不可恢复”。

### 9.5 外部日程合并读取（2026-12-10，产品确认）

产品确认：用户询问“最近的日程”“这周安排”或会议时，外部日程和清辉任务是同一份用户日程，不应要求用户或模型记住两个工具。读取合并、结果分域、写入隔离：

- 不新增 `external_event_list`，工具目录仍为 24 个。`task_list` 一次返回 `tasks`（清辉任务，形状不变）和 `externalEvents`（外部只读日程），并附 `external` 元数据：`status`（`ok`/`syncing`/`not_configured`/`error`/`unsupported`/`cache_miss`/`not_included`）、实际窗口、`truncated`、`readOnly`、`available`、`reason`、`fetchedAt`、`coverageFrom`、`coverageTo`。
- `task_get` 接受 `external::` ID，返回独立的 `externalEvent` 对象，不返回 `task`，因此不会生成任务业务卡或进入任务写语义。
- 外部条目字段：`id`（`external::<server event id>`）、`readOnly: true`、`source: external_calendar`、`sourceName`、`calendarName`、`calendarColor`、`title`、`description`、`location`、`url`、`startDate`/`endDate`/`startTime`/`endTime`、`allDay`、`timezone`、事件 `status`、`recurring`。不提供 `version`、`completed`、`projectId`、`priority` 等任务字段。
- 过滤规则：只有 `status=all`（默认）且未传 `projectId`/`categoryId` 时查询外部日程；`open`/`completed`/`deleted` 和清单/分类筛选不包含外部日程，`external.status=not_included` 说明原因。任务按原顺序返回，外部日程单独按日期/时间/标题排序；任务和外部日程各自按 `limit` 截断，分别返回 `truncated` 和 `external.truncated`。
- 提示词要求模型把 `tasks` 和 `externalEvents` 合并成一条时间线作答，标明外部来源，不把外部日程计入任务完成率；`external.status` 不是 `ok` 时不得断言“没有外部日程”。
- Android 读取独立 SQLite 缓存 `qinghui_external_calendars.db`，按同步成功的日期范围记录覆盖窗口，查询窗口未被覆盖时返回 `external.status=cache_miss`；Harmony 由 `AgentRuntimeHost` 预加载独立 RelationalStore 缓存 `qinghui_external_calendar.db`，助手页打开、外部日历变化和登录/切换账号后刷新，账号切换/退出/401 同时清空内存快照；CLI 在 `task list` 内合并 `GET /v1/tasks` 与 `GET /v1/external-events`，旧服务器 404 时保留任务结果并标记 `external.status=unsupported`，401/403 直接失败，其他读取错误降级为警告。
- 写工具在审批、读取版本和写 `AgentOperation` 之前拒绝 `external::`（含 `task_move`、批量、`parentId`），返回 `READ_ONLY_EXTERNAL_EVENT`；CLI 写命令在 `resolveTask` 前拒绝，不发起网络请求。
- 外部日程仍只存在独立表/独立缓存，不写任务表、备份、矩阵、今天统计或任务同步 oplog；`external::` 只是 Agent 读取层的只读投影 ID，不是任务实体。

## 10. 当前状态与剩余缺口

已完成：

1. `docs/agent-tools.schema.json` 保留第一版 8 工具历史契约；当前 24 工具目录以运行时 `QINGHUI_TOOLS`、Android `AgentToolCatalog`、Harmony `AgentSettingsModels` 为准。
2. CLI 契约测试覆盖 JSON envelope、退出码、幂等重放、版本冲突和删除 `--yes`。
3. `docs/API.md` 已明确 `/agent/commands` 只接受自然语言；结构化创建走 `POST /v1/tasks`。
4. Android/Harmony `AgentRuntimeHost` 已接真实工具执行器，使用本地 Repository + 同步、`operationId` 持久化和状态对账。
5. Qh Agent UI、工具管理、审批和 Markdown 已接入两端。
6. 外部日程已按 9.5 合并进 `task_list`/`task_get`；CLI `task list` 同步合并，写工具和写命令拒绝外部 ID。
7. `tools/agent-runtime/test/tool-contract.test.mjs` 比对运行时声明、写集合、同步触发集合及双端目录。宿主直接读取本端目录。运行时内置产物由 CI 构建后逐字节核对。清单更新及分类、标签、筛选器删除的明确确认要求来自 `agent.explicitMetadataTools`，两端执行器各有拒绝预览级调用的测试。

剩余缺口：

- 工具目录检查读取源码声明，不执行所有工具参数组合，也不验证实际弹窗或审批流程。
- 元数据 update/delete 在“写入成功、DONE 未落盘”后的崩溃重放仍靠版本冲突，不全是状态对账。
- 日计划、清单模板、周回顾和看板列管理尚未开放为 Agent 工具；是否开放需要产品确认。
- Harmony 外部快照只覆盖今天前后约一年；超出覆盖范围时返回 `cache_miss`，后续可补按需刷新。

## 11. 新增或修改工具的工作流

1. 先盘生产能力：CLI 命令/flag、服务端 API、Android/Harmony 本地 Repository、UI 动作；分类只读/写入/破坏性、审批、幂等和版本来源。
2. 明确开放/不开放及理由；不把“本地 Repository 有”自动当成产品范围。外部日历已于 2026-12-10 产品确认为 `task_list` 的只读合并读取（见 9.5）；日计划、模板、周回顾仍需产品确认后再开放。
3. 同一提交修改：`tools/agent-runtime/src/main.mjs` 的 `QINGHUI_TOOLS`、Android `AgentToolCatalog`、Harmony `AgentSettingsModels`、两端执行器/Store、工具管理说明和审批摘要。
4. 增加契约测试：四层名称/数量一致；读工具不进审批；写工具不能绕过审批；关闭后 allowlist 和 `TOOL_DISABLED` 都生效；`operationId` 重放和版本冲突。
5. 重新构建运行时并同步 `app/src/main/assets/agent/index.html` 与 `harmony/entry/src/main/resources/rawfile/agent/index.html`；漏同步资源视为未交付。
