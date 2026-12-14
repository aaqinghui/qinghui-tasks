# Agent 工具能力审计

助手的键盘、工具状态与长按规则以[助手体验](AGENT_PAGE_UX.md)为准。真机反馈修正与未验证项见[交付记录](DELIVERY.md)。

- 状态（2026-12-10）：当前运行时 24 个工具；`task_list`/`task_get` 合并读取外部只读日程，CLI 已补齐任务字段、restore/purge、批量、清单/分类/标签/筛选器写入和外部日程合并查询；本文第 1–8 节保留 2026-12-07 的第一版决策历史，当前契约以第 9 节和 `tools/agent-runtime/src/main.mjs` 的 `QINGHUI_TOOLS` 为准。
- 日期：2026-12-07（历史决策）；2026-12-10 更新当前状态
- 范围：`tools/qinghui-cli`、`.agents/skills/qinghui-tasks/SKILL.md`、`server/internal/httpapi`、`docs/API.md`、Android `TaskRepository`、Harmony `TaskRepository`
- 结论：CLI 能覆盖第一版任务读写，但不能把每条 CLI 命令直接暴露成 Agent 工具。需要固定 schema、项目/分类校验、变更操作幂等、审批边界，并明确哪些能力走本地 Repository、哪些走服务端。

助手写入本地数据后，任务主页与手动编辑共用[刷新规则](USER_SYSTEM.md#3-工作区隔离)。主页回读结果不能替代工具写入回执，工具参数、审批和同步协议沿用第 9 节。

## 1. 这次审计要回答什么

CLI 对人可用，不代表它能直接作为 Agent 工具。Agent 需要的是可判定的机器契约：

- 成功输出的 JSON 是否稳定，能否被 schema 校验；
- 失败时是否有稳定 code、退出码和 requestId；
- 写操作是否有幂等键、版本号和重试语义；
- 哪些操作必须先展示 diff 或二次确认；
- 项目、分类、标签、工作区是否会因为拼写或歧义被静默改变；
- CLI、服务端 API、Android/Harmony 本地 Repository 的能力是否一致；
- 哪些能力 CLI 没有，Agent 页面是否真的需要。

这次审计不是 CLI 回归测试，也不重写 CLI。审计产出是工具契约和边界；发现缺口后再决定补 CLI、走服务端 API，还是走本地 Repository。

## 2. 审计材料

| 层 | 文件 | 用途 |
| --- | --- | --- |
| CLI 命令 | `tools/qinghui-cli/internal/cli/*.go` | 命令、flag、JSON、退出码 |
| CLI HTTP | `tools/qinghui-cli/internal/api/*.go` | 请求头、错误 envelope、DTO |
| Skill | `.agents/skills/qinghui-tasks/SKILL.md` | Agent 当前被要求怎么用 CLI |
| 服务端路由 | `server/internal/httpapi/server.go` | `/v1/*` 能力边界 |
| 任务 API | `server/internal/httpapi/tasks.go` | create/patch/complete/move/delete、version、幂等 |
| Agent API | `server/internal/httpapi/agent.go` | 自然语言创建 |
| 元数据 | `server/internal/httpapi/metadata.go`、`projects.go`、`organizer.go` | 清单、分类、标签、筛选器 |
| 自然语言 | `server/internal/quickadd/parser.go` | `@清单`、`#标签`、`!优先级`、日期和提醒 |
| 本地能力 | `app/src/main/java/com/qinghui/tasks/data/TaskRepository.kt`、`harmony/entry/src/main/ets/data/TaskRepository.ets` | 离线/本地优先能力 |
| API 文档 | `docs/API.md` | 对外承诺，需与代码对照 |

## 3. 命令与能力清单

### 3.1 CLI 命令

| 命令 | 作用 | 成功 JSON | 写操作 | 审批 | 幂等/版本 |
| --- | --- | --- | --- | --- | --- |
| `auth login/register` | 密码登录/注册 | `{authenticated,expiresAt,user,workspace}` | 是 | 不涉及 | 无 |
| `auth login begin/finish` | 设备登录 | `{status,verificationUri,userCode,...}` / 登录结果 | 是 | 用户浏览器授权 | 一次性 deviceCode |
| `auth status/whoami` | 会话检查 | 状态对象 / `Me` | 否 | 自动 | 只读 |
| `auth logout/change-password` | 退出/改密 | `{authenticated:false}` / `{changed,reloginRequired}` | 是 | 用户主动 | 无 |
| `task add` | 新建（自然语言或结构化） | `TaskResponse` / `AgentResponse` | 是 | 建议预览/确认 | `Idempotency-Key` / body `idempotencyKey` |
| `task list` | 查询任务 | `{tasks,revision}` | 否 | 自动 | 只读 |
| `task show` | 单任务 | `Task` | 否 | 自动 | 只读 |
| `task edit` | 部分更新 | `TaskResponse` | 是 | 展示 diff | `version` |
| `task done` | 完成/撤销完成 | `TaskResponse` | 是 | 用户明确要求 | `version` |
| `task move` | 移动到清单 | `TaskResponse` | 是 | 确认目标清单 | `version` |
| `task delete` | 软删除 | `{deleted}` | 是 | `--yes` + 用户明确要求 | `version` |
| `metadata list/projects/categories/tags/filters` | 读取元数据 | 原始 map 或列表 | 否 | 自动 | 只读 |
| `config path/show` | 本地配置 | 配置对象（token 脱敏） | 否 | 自动 | 只读 |
| `doctor` | 连接/登录诊断 | 检查列表 | 否 | 自动 | 只读 |
| `version` | 版本 | `{version,client}` | 否 | 自动 | 只读 |

### 3.2 服务端有、CLI 没有

| 能力 | 服务端入口 | 说明 |
| --- | --- | --- |
| 清单创建/改名/归档 | `POST /v1/projects`、`PATCH /v1/projects/{id}` | 带 `mutationId`、`baseVersion` |
| 分类/标签/文件夹/看板列/日计划/模板 | `PUT /v1/organizer/{kind}/{id}` | 统一 organizer 写接口 |
| 命名筛选器同步 | `POST /v1/filters/sync` | 按 `updatedAt`/`version` 合并 |
| 任务清单项/父子任务/看板列 | `taskCreate`/`taskPatch` 字段 | CLI 未暴露 |
| 增量同步 | `POST /v1/sync/pull`、`/push` | 客户端本地优先路线 |
| 外部日历订阅/事件 | `/v1/external-calendars`、`/v1/external-events` | 独立存储/写入域；读取可由 `task_list` 合并并带 `readOnly` 标识（见 9.5），不混入任务写工具 |
| 管理后台 | `/admin/api/v1/*` | 非 Agent 业务工具 |

### 3.3 Android/Harmony 本地 Repository 有、CLI 没有

本地 Repository 支持而 CLI 未暴露的能力包括：

- 清单项 `checklistItems`、父子任务 `parentId`、看板列 `kanbanColumnId`；
- 本地任务批量操作、批量撤销、拖拽排序；
- 最近删除、恢复、彻底移除、保留期清理；
- 清单/分类/标签/筛选器本地 CRUD 与 organizer 同步；
- 日计划、清单模板、备份导入导出；
- 提醒、重复规则、完成时间、dirty/conflict/serverVersion/serverRevision 同步状态。

注意：本地模型不保存任务级时区，HTTP 映射使用设备时区；`allDay` 由 `scheduleTime` 是否为空推导，不是独立字段。服务端支持任务级 `timezone`/`allDay`，因此这是服务端、CLI、本地模型三层需要对齐的差异。（2026-12-09 已补齐本地字段与同步映射，见 9.3。）

这些不等于都要变成 Agent 工具。审计结论是：Agent 页面第一版不需要把本地 Repository 的全部能力开放给模型；但工具契约不能假设“CLI 没有 = 产品没有”。

## 4. 任务字段覆盖矩阵

`✓` 表示该层可直接设置；`—` 表示未暴露；`*` 表示有兼容或高级入口。

| 字段 | 服务端 create | 服务端 patch | CLI add | CLI edit | 本地 Repository |
| --- | --- | --- | --- | --- | --- |
| `title` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `note` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `url` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `priority` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `pinned` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `status` / `completed` | ✓ | ✓ | — | —（`done` 单独） | `completed` ✓；`cancelled` 通过 `kanbanStatus=abandoned` |
| `dueDate` / `dueTime` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `endDate` / `endTime` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `deadlineDate` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `allDay` | ✓ | ✓ | — | — | `*`（由 `scheduleTime` 推导） |
| `timezone` | ✓ | ✓ | —（自然语言请求体有） | — | —（使用设备时区） |
| `projectId` / `projectName` | ✓ | ✓ | ✓（仅 ID） | ✓（仅 ID） | ✓ |
| `categoryId` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `parentId` | ✓ | ✓ | — | — | ✓ |
| `kanbanColumnId` | ✓ | ✓ | — | — | ✓ |
| `sortOrder` | ✓ | ✓ | — | — | ✓ |
| `checklistItems` | ✓ | ✓ | — | — | ✓ |
| `reminderTimes` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `tagIds` / `tagNames` | ✓ | ✓ | ✓（仅名称） | ✓（仅名称） | ✓ |
| `repeat` | ✓ | ✓ | — | `--repeat-json` / `--repeat-lunar` | ✓ |
| `version` | — | ✓（必填） | — | ✓（自动取当前） | ✓ |

关键差异：

- CLI 结构化 `task add` 不发送 `timezone`，服务端使用默认时区；自然语言路径才发送 CLI 的 `--timezone`。
- CLI 不能创建带清单项、父子关系、看板列或 `allDay` 的任务。
- CLI 不能设置 `cancelled` 状态；`done` 只在 open/completed 之间切换。
- CLI 的 `task edit` 没有 `--dry-run`，也没有 diff 输出；审批展示必须由宿主自己做。

## 5. 机器契约发现

### 5.1 成功输出

- 任务写操作返回 `TaskResponse = {task, revision, replayed}`；列表返回 `{tasks, revision}`；自然语言创建返回 `AgentResponse = {command, confirmation, task, parsed, replayed, warnings}`。
- JSON 写 stdout；提示和错误写 stderr。`--json` 是持久 flag，也可用 `QINGHUI_OUTPUT=json`。
- `task show` 直接输出 `Task`，不带 `revision`；`task add/edit/done/move` 带 `revision`。工具 schema 不能假设统一 envelope。
- `metadata projects/categories/tags/filters --json` 输出的是 CLI 重新组装的列表，不带 `revision`；`metadata list --json` 输出服务端原始 map，带 `revision`。两种形状不一致。
- `task add --dry-run --json` 输出的是客户端预览 `{dryRun,request,message}`，不是 `TaskResponse`。

### 5.2 错误与退出码

`tools/qinghui-cli/internal/cli/errors.go` 定义了稳定映射：

| 退出码 | 含义 |
| --- | --- |
| 0 | 成功 |
| 2 | 参数/用法错误，包括任务前缀歧义 |
| 3 | 未登录/无权限（401/403） |
| 4 | 不存在（404） |
| 5 | 版本或幂等冲突（409） |
| 6 | 限流（429） |
| 7 | 网络或超时 |
| 8 | 服务端校验失败（400/422） |
| 1 | 未知内部错误 |

JSON 模式错误写 stderr：

```json
{"ok":false,"error":{"code":"CONFLICT","message":"数据版本冲突，请重新查询后再试","requestId":"req_..."}}
```

`requestId` 只在服务端返回时出现。工具层必须同时读取退出码和 stderr JSON，不能只看 stdout。

### 5.3 幂等与并发

- 创建：CLI 支持 `--idempotency-key`；服务端用 `sha256(workspaceID:key)[:12]` 生成稳定任务 ID，重放返回 `replayed=true`。自然语言路径把 key 放在请求体，同时也可以带 `Idempotency-Key` 头；服务端实际读取 body。
- 更新/完成/移动/删除：没有 `idempotencyKey`，只有 `version` 乐观并发。网络超时后重试：
  - `edit`/`done`/`move` 会重新读取当前任务再写，效果通常可重放，但会再次增加版本；
  - `delete` 成功后重试会得到 404，调用方必须把“已删除”与“真的不存在”区分开；
  - 两个 Agent 同时改同一任务会得到 409，不能静默覆盖。
- 结论：工具层需要自己的 `operationId = conversationId:callId`，在业务写入前持久化操作意图；重放时通过重新读取任务（版本、状态、清单、deletedAt）对账。服务端的唯一约束只在创建路径提供。

### 5.4 认证、工作区与审批

- 所有业务接口绑定会话工作区；跨工作区返回 404，不泄露资源是否存在。
- token 与服务器 origin 绑定；换服务器不会把旧 token 发到新地址。
- CLI 配置文件权限 0600；`config show` 脱敏 token；`auth login` 不打印 token。
- `task delete` 强制 `--yes`；但 `--yes` 是 CLI 参数，不是用户审批。Agent 工具必须由宿主弹出审批，不能把 `--yes` 交给模型。
- Skill 已要求 `done`/`edit`/`move` 只在用户明确要求时执行，`delete` 必须用户明确指令。这个规则应写进工具 schema 的 `requiresApproval`，不能只靠提示词。

## 6. 高风险发现

### 6.1 `/agent/commands` 文档与代码不一致

`docs/API.md` 的 Agent 命令示例声称支持结构化字段（`title`、`dueDate`、`dueTime`、`priority`、`pinned`、`projectId`、`tagIds`、`idempotencyKey`）。实际 `server/internal/httpapi/types.go` 的 `agentRequest` 只有：

```go
Text, Timezone, DryRun, IdempotencyKey
```

`agent.go` 也只解析 `payload.Text`。结构化创建实际由 CLI 走 `/v1/tasks`，不是 `/agent/commands`。

影响：工具层如果按文档调用 `/agent/commands` 传结构化字段，字段会被忽略，可能导致空标题或错误创建。必须二选一：修文档，或实现结构化 Agent 端点；在决定前，结构化创建只走 `/v1/tasks`。

### 6.2 未知清单会静默创建或静默落到收集箱

- 结构化 `/v1/tasks` 的 `resolveProject`（`tasks.go`）在清单 ID 不存在时会**自动创建**一个 ID/名称都为该值的清单。`task add --project work`、`task edit --project work`、`task move <id> work` 都可能因为拼写错误创建一个新清单。
- 自然语言 `/v1/agent/commands` 的 `@清单` 找不到时不会报错，而是**静默使用 inbox**，`warnings` 仍为空。

影响：Agent 说“放到工作清单”，结果可能进收集箱或创建 `工作`/`work` 两个清单。工具层必须先读 metadata 校验清单 ID；找不到时返回候选或要求用户确认，不能自动创建。

### 6.3 分类没有校验，自然语言不能设置分类

- `taskCreate`/`taskPatch` 直接保存 `categoryId`，没有验证分类存在。
- 自然语言解析器没有分类语法；`#` 是标签，`@` 是清单。Skill 里的“公司/工作使用 work”只能通过结构化 `--category`，自然语言 `#工作` 会被当成标签。
- 工具层需要先读 metadata 校验 `categoryId`；否则会写入 UI 无法解释的分类引用。

### 6.4 变更类操作缺少幂等键

`task edit`、`task done`、`task move`、`task delete` 只带 `version`，没有 `idempotencyKey`。超时重试和崩溃恢复需要工具层自己的操作记录与对账逻辑。特别是删除：成功后重试是 404，不能简单当作失败。

### 6.5 元数据没有单一稳定 schema

`GET /v1/metadata` 返回 `projects[].tags` 嵌套结构；CLI `metadata projects` 输出重组的项目列表；`metadata tags` 又把标签拍平并加 `projectId`；`metadata filters` 输出筛选器列表。工具层如果依赖其中一个形状，换命令就会丢字段或丢 `revision`。需要宿主统一成一套 `MetadataSnapshot`，不要按 CLI 命令分别建模。

### 6.6 列表没有游标，截断只能靠约定

`task list` 的 `limit` 最大 1000；服务端返回 `revision`（工作区 revision，不是查询游标），没有 `hasMore`/`nextCursor`。CLI 只在 `len(tasks)==limit` 时向 stderr 打警告。工具层必须自己返回 `truncated`，并提示用更精确的日期范围；不能声称“已列出全部”。

### 6.7 CLI 与本地 Repository 能力不对等（2026-12-07 历史，已被 2026-12-09 的补齐取代）

> 本节记录当时的 CLI 缺口。2026-12-09 起 CLI 已支持清单项、父子、看板列、排序、时区/全天、restore/purge、批量改期/移动和清单/分类/标签/筛选器 CRUD；当前能力以 `tools/qinghui-cli/README.md` 和第 9.4 节为准。

CLI 当时没有清单项、父子任务、看板列、批量操作、最近删除恢复、清单/分类/标签 CRUD、日计划、模板、备份。Android/Harmony 本地 Repository 有这些能力。服务端支持 `allDay`、任务级时区和 `cancelled` 状态，但 CLI 未暴露；本地模型又只用设备时区、由 `scheduleTime` 推导 `allDay`、用 `kanbanStatus=abandoned` 表达放弃。这是服务端、CLI、本地模型三层的不一致，不能假设“CLI 有 = 本地有”。（2026-12-09：本地字段、cancelled 映射和 Agent 工具已补齐，见 9.2/9.3；CLI 仍未暴露这些字段。）

影响：Agent 页面如果承诺“管理任务”但只接 CLI 能力，用户会遇到“为什么手机上能做的，助手不能做”。第一版必须明确范围；不要把 CLI 当成产品能力全集。

### 6.8 自然语言与结构化创建的提醒数据不同

`quickadd.Parse` 在任务有时间时，默认把 `ReminderTime` 设为 `DueTime`（或按“提前 30 分钟”计算）；结构化 `task add --time 15:00` 不传 `--reminder` 时不会写 `reminderTimes`。

但 Android `NotificationScheduler` 和 Harmony `ReminderPlan.effectiveReminderTimes` 都把 `scheduleTime` 当作默认提醒时间，所以两端在开始时间仍会提醒；差异在服务端数据，其他只读 `reminderTimes` 的客户端可能表现不同。

已确认策略：**有时间就在开始时间提醒**。工具层在 `dueTime` 存在且用户未显式给 `reminderTimes` 时，把 `[dueTime]` 写入提醒数据，保证跨客户端一致；schema 明确这个默认值。

### 6.9 Agent 归因不稳定

`docs/API.md` 的任务创建示例包含 `"source": "agent"`，但 `taskCreate` 没有 `Source` 字段；服务端的 `updatedBy` 对 `/v1/tasks` 是 `"api"`，对 `/v1/agent/commands` 是 `"agent"`。CLI 结构化创建走 `/v1/tasks`，任务归因会是 `"api"`。

如果 Agent 操作需要在任务历史/管理后台里区分，必须补 `source` 或统一的 `updatedBy` 规则；不能依赖文档里不存在的字段。

### 6.10 前缀 ID 解析受 1000 条上限影响

`resolveTask` 对长度小于 16 的输入会拉取最多 1000 条任务做前缀匹配；任务超过 1000 条时可能找不到。工具层应只接受从 `task list`/`task show` 拿到的完整 ID，避免让模型猜短 ID。

### 6.11 删除重试与恢复

`task delete` 是软删除，CLI 没有恢复命令；本地 Repository 有恢复/彻底移除/保留期逻辑。如果 Agent 页面提供“撤销删除”，不能只依赖 CLI。第一版要么不提供删除撤销，要么明确走本地 Repository 的恢复路径。

## 7. 第一版工具契约建议（历史草案，已被第 9、10 节取代）

第一版建议保持 8 个工具，不按 CLI 命令一一映射。工具执行层在移动端走本地 Repository + 服务端同步；CLI 是桌面 Skill 和语义参照，不是移动端 shell。

| 工具 | 输入 | 输出 | 执行 | 审批 | 幂等/版本 |
| --- | --- | --- | --- | --- | --- |
| `metadata_list` | 可选 kind | `MetadataSnapshot` | 本地/服务端 | 自动 | 只读 |
| `task_list` | 日期、清单、分类、状态、关键词、limit | `{tasks, revision, truncated}` | 本地优先 | 自动 | 只读 |
| `task_get` | 完整 `taskId` | `Task` | 本地/服务端 | 自动 | 只读 |
| `task_create` | 结构化字段；可选自然语言文本 | `{task, replayed, warnings}` | 本地优先 + 同步 | 预览/确认 | `operationId` + `idempotencyKey` |
| `task_update` | `taskId`、`expectedVersion`、patch 字段 | `{task, revision}` | 本地优先 + 同步 | diff 审批 | `operationId` + version |
| `task_complete` | `taskId`、`completed`、`expectedVersion` | `{task, revision}` | 本地优先 + 同步 | 用户明确要求 | `operationId` + version |
| `task_move` | `taskId`、目标清单、`expectedVersion` | `{task, revision}` | 本地优先 + 同步 | 确认目标 | `operationId` + version |
| `task_delete` | `taskId`、`expectedVersion` | `{deleted, revision}` | 本地优先 + 同步 | 二次确认 | `operationId` + version + 对账 |

约束：

- `task_create` 的结构化字段优先；自然语言只用于中文相对日期/时间，且返回 `parsed` 供用户确认。
- `task_create`/`task_update` 必须先校验清单和分类存在；不得自动创建清单，不得静默落到 inbox。
- `task_update` 只开放第一版需要的字段：`title`、`note`、`url`、`priority`、`pinned`、`dueDate`、`dueTime`、`endDate`、`endTime`、`deadlineDate`、`projectId`、`categoryId`、`tagNames`、`reminderTimes`、`repeat`。清单项/父子/看板/`allDay`/任务级时区是否进入第一版待确认。
- `task_list` 必须返回 `truncated`；日期过滤语义按服务端 `COALESCE(end_date,due_date)`/`COALESCE(due_date,end_date)` 明确写进 schema。
- `task_delete` 不把 `--yes` 交给模型；审批由宿主 UI 完成。删除后重试按 `deletedAt`/当前版本对账。
- 所有写工具返回 `replayed`/`reconciled` 状态；失败返回稳定 code 和 `requestId`。

## 8. 明确不在第一版

- 账号注册/密码登录/改密/退出：宿主负责，不暴露给模型；设备登录可作为设置页流程。
- `config`/`doctor`/`version`：宿主诊断，不是业务工具。
- 清单/分类/标签/筛选器写入：第一版只读 metadata；如用户需要“新建清单”，再单独评审。
- 清单项、父子任务、看板列、日计划、模板、批量操作：本地 Repository 有能力，但第一版工具契约先不开放。
- 最近删除恢复/彻底移除：第一版删除后不承诺在 Agent 页面撤销；恢复留在历史记录页。
- 外部日历、同步协议、备份、管理后台：不属于任务写工具。外部日历在 2026-12-10 产品确认后由 `task_list`/`task_get` 只读合并（见 9.5）；仍不写入任务表，也不参与任务写工具的版本、审批和幂等流程。

## 9. 已确认的决策（2026-12-07）

1. **结构化创建走 `/v1/tasks`**；`/agent/commands` 只做自然语言创建。先修 `docs/API.md` 中“支持结构化字段”的错误描述，不新增结构化 Agent 端点。
2. **变更类操作不等待服务端补全幂等键**：宿主用 `operationId = conversationId:callId` 持久化操作意图，重试时重新读取任务并按版本/状态/清单/`deletedAt` 对账；服务端 `version` 冲突仍是最后防线。
3. **第一版只开放 8 个工具**：`metadata_list`、`task_list`、`task_get`、`task_create`、`task_update`、`task_complete`、`task_move`、`task_delete`。不开放清单项、父子任务、看板列、`allDay`、任务级时区、批量操作、元数据写入、最近删除恢复和重复任务 occurrence 级操作；`repeat` 只作为任务级规则字段。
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
