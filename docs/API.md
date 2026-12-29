# 清辉清单 HTTP API 设计

- Base URL：`https://<host>/v1`
- Content-Type：`application/json`
- 鉴权：`Authorization: Bearer <session-token>`
- 设备：`X-Device-Id: <stable-device-id>`
- Schema：`X-Schema-Version: 1` 为保留请求头；当前客户端尚未强制发送。

V1 是多用户 API。每个账号拥有独立工作区；除注册、登录和健康检查外，所有接口都必须
携带登录会话，并且只能读写会话所属工作区的数据。工作区成员表为后续共享清单和邀请
能力预留，当前每个用户只有一个自动创建的个人工作区。

### 可选昵称

客户端在元数据请求中声明 `profile-nickname-v1`，服务端回传同名能力后才启用该组。资料按已认证用户与工作区分别保存，独立于账号 displayName、任务修订和订阅会话。读写请求均须声明此能力。未声明返回 403，未授权客户端不发昵称请求。

- `POST /v1/preferences/profile/pull` 请求体为空对象。响应含 `schema=1`、`id`、`version`、`value`。版本 0 表示从未设置，非零版本的空串表示明确清空。
- `POST /v1/preferences/profile/push` 提交 `schema=1`、稳定的操作 UUID `id`、上次读到的非负修订 `base` 及单行 `value`。客户端与服务端均限制 32 个字素簇、1024 个 UTF-8 字节，拒绝控制字符和换行。成功返回 schema、同一 id 和新 version。重复相同请求返回原版本。版本过期或同一 ID 正文不一致返回 409，重新取回当前值再核对。无效输入返回 422。
- 服务端在工作区事务中保留最新值和幂等回执，不在旧回执保存历史昵称。操作不进入任务增量流。旧服务端不支持时只提示本分组不可用。

### 任务动态与可选原文

支持动态的客户端在请求 `GET /v1/metadata` 时，在 `X-Qinghui-Capabilities` 中声明 `task-history-v1` 和 `task-history-text-v1`。服务端按请求返回能力。没有协商成功时沿用旧任务请求，保留本地历史并提示尚未同步。服务端从会话确定工作区，客户端不能通过指定个人、设备或工作区字段扩大范围。

- 支持旧版重复系列凭据的客户端在历史请求中另声明 `task-history-series-v1`。当 `POST /v1/history/pull` 返回 `seriesBaselines=true` 时，才补传 `seriesBaseline` 元数据。旧端拉取时跳过该类型并正常前移游标。服务端不支持时，本机保留待补传记录，其他事实和文字照常同步。
- `seriesBaseline` 只兼容旧开发库。它将原始和标准规则标识、精确创建时刻及旧规则未写出的默认字段关联起来。`seriesGeneration` 是原标识，`to` 是标准标识，`from` 只能包含 enabled、type、interval、until 中原先缺省的键名。该记录不携带正文，不计入用户操作，也不作为后续编辑的前序。恢复时必须从当前任务重新算出两个匹配标识，存在换代证据就拒绝。
- `POST /v1/sync/push` 的每项任务变更可带 `history` 数组，和实体及 mutation 回执同事务写入。数组中的 taskId 与 mutationId 必须匹配外层请求。新端传空数组表示没有新的结构事实，省略则走旧端兼容路径。直接写入和旧客户端只记可证明的差异，来源未知，标识服务端记录时间，不推断原始用户操作时间。
- 当单项任务可以在 4 MiB 内提交、附加结构事件后超限时，新客户端先向 `POST /v1/history/stage` 发送按 512 KiB 原始字节切出的分片。每片包含 mutationId、原事件数组 UTF-8 字节的 SHA-256 十六进制摘要 digest、从 0 起的 index、总数 count 和 Base64 编码的 data，最多 32 片。最终向 `/v1/sync/push` 发送一项不含 history 的原任务，并带 `X-Qinghui-History-Stage` 摘要头。服务端在同一工作区写事务内校验完整分片、摘要和任务关联，确认实体与事件后再消费分片。缺片返回 409，任务请求本身超限返回 413，客户端保留待发送数据。暂存内容不参与历史拉取，超过 24 小时的分片在后续暂存请求时清理。
- 清单直写记录创建、改名和归档变更。携带 `X-Qinghui-Project-History: follow` 的新端另行补传同一操作的事实，避免生成两组记录。新端按远端已确认的任务或清单筛选补传，原文按目标确认状态逐页读取。任务先到或历史先到都不会重建业务实体。
- `POST /v1/history/push` 增量补传 `events`、`texts` 或 `redactions`。每次合计至多 500 行，客户端实际按 100 行和编码后约 3 MiB 切批。响应的 `accepted` 为本次确认数，含幂等重放。工作区内相同事件 ID 的内容不一致时返回 409 HISTORY_CONFLICT。原文行包含 id、before、after、expires，时间为 UTC 毫秒或空。独立授权才发送，清除标记优先于重放。任务彻底清除与历史文字清理分别使用 task 和 text 两种标记。
- `POST /v1/history/pull` 请求包含非负 `since` 和 `includeText`。首轮从 0 开始。响应包含 version 1、上述三组数组、cursor 和 hasMore。使用按工作区过滤的递增序号，每页最多 64 行，按响应内容量提前截页。业务任务与历史游标相互独立，含文字和不含文字两个范围分别提交游标。客户端在整页落库及身份复核完成后才推进。
- 所有事实含 eventId、operationId、ordinal、kind、source、actorRef、mutationId、committedAtUtc 和 occurredAtUtc。可选 taskId、originalDate、itemId、projectBefore、projectAfter 确定对象。文字内容单独保存，空字符串、未知和已清理分别表达。选择同步保留期限后，retention 事实携带 0、7、30 或 90 天。0 表示永久。此偏好不授权传输原文。工作区按已明确同步的策略版本更新已接收文字的截止日，对同一版本的晚到原文同样执行该策略。已经清理或在策略修改前就已到期的文字不再恢复。

每个历史拉取响应附带两个兼容字段。客户端不应把用户上传的本地版本号当作服务器确认依据。

| 字段 | 语义 |
| --- | --- |
| `effectiveRetention` | 该工作区当前生效的保留策略事件，未设置时为空。与同页历史在同一个读取事务中查得。已授权期限同步的客户端只采用生效策略。兼容旧端时把每页的候选策略保存至末页后统一应用，避免用较早的短期限永久清除仍有效的内容 |
| `confirmedVersions` | 当前页事件 ID 到该事件随任务写入事务实际确认的任务版本的映射。只对对应的 HTTP 服务地址、工作区和任务生效。服务端直写和任务同步确认时绑定。独立补传、S3 或备份行中的 resultVersion 不能替代它 |

验证入口为 `server/internal/httpapi/history_test.go` 和 `history_flutter_test.go`。后者由 `./scripts/check-all.sh integration` 启动回环地址上的临时服务，使用两个 Flutter SQLite 数据集交叉验证。

## 习惯打卡 V1

metadata 声明 habits-v1、habit-journal-v1 和 habit-preferences-v1。选定目标后分别授权 core、journal、preferences。客户端通过 X-Qinghui-Capabilities 携带当前组的能力。所有路径均要求会话，服务端从会话取工作区，不接受请求体指定另一个工作区。

- POST /habits/{group}/push 接受 groupId 和非空 changes 数组。每项含 before（新建时为 null）和 after，业务行由 type、id、owner、day、value、stamp 组成。stamp 为创建本版本的操作组 ID。核心数据和偏好以完整前像核对前置条件，组内每个 type/id 唯一。检查集合及已撤 ID 分别并集，其他异值并发返回 409。事务内写当前行、按组递增的 revision 和持久回执。返回原组、实际合并结果和 revision。相同 ID 不同正文拒绝。单次至多 4096 行、请求 4 MiB，超限不拆组。
- journal 一组只含同一习惯同一天的当前值或清除标记。before 固定为 null。可选 parents 是已知祖先版本 ID 的数组，不能附带历史正文。已有不同值时只允许基于当前远端版本的修改。服务端拒绝带旧正文的 journal 写入。已获授权并发出的旧版本可能仍在原位置，本次改动不自动擦除远端存档。需将服务端与客户端一起升级。
- core 在全部行写入同一事务后再验证跳过、有效数量、有效勾选、星期规则及起止日。任一记录落在不允许的日期或与跳过并存时返回 409 并回滚整组。允许在同组恢复计划或撤销所见进度。
- POST /habits/{group}/pull 接受整数 cursor、limit 和可选 upperRevision。首次 cursor=0，下一页沿用首个 upperRevision。响应 groups、upperRevision、nextCursor、hasMore，不拆分事务组。每页最多 200 组。旧任务流游标和内容不变。
- 操作组 ID 与组内业务键共同标记行的唯一变更。相对技术方案中的示意请求，实际传输以原子组、稳定行键和获准的版本依据表达逐笔变更、基线与操作依赖。授权和导入批次信息仅留本机。详情见[产品规则](HABIT_TRACKING_PRD.md)与[实现记录](HABIT_TRACKING_PROGRESS.md)。

## 1. 错误格式

```json
{
  "error": {
    "code": "CONFLICT",
    "message": "任务已在其他设备更新",
    "requestId": "req_01J..."
  }
}
```

稳定错误码：

当前实现会返回 `VALIDATION`、`UNAUTHORIZED`、`REGISTRATION_CLOSED`、`EMAIL_EXISTS`、
`ACCOUNT_DISABLED`、`RATE_LIMITED`、`NOT_FOUND`、`CONFLICT`、`INVARIANT`、`UPSTREAM`、
`INTERNAL`、`CSRF_INVALID`、`DEVICE_CODE_NOT_FOUND`、`DEVICE_CODE_APPROVED`、
`DEVICE_CODE_CONSUMED`、`DEVICE_CODE_EXPIRED`、`TASK_PURGED`、`TASK_NOT_DELETED` 和
`CATEGORY_IN_USE`。服务端同时返回 `X-Request-Id`，错误体中也包含 `requestId`。

HTTP 状态：400/401/403/404/409/429/500。客户端不得根据 `message` 做逻辑判断。

## 2. 认证

### 注册

`POST /auth/register`

```json
{
  "email": "owner@example.com",
  "password": "at-least-8-characters",
  "displayName": "Owner",
  "deviceName": "Pixel 9"
}
```

首个注册用户接管现有默认工作区；之后注册的用户各自获得独立工作区。服务器配置
`QINGHUI_ALLOW_REGISTRATION=false` 时，已有用户后不再允许自助注册。

### 登录

`POST /auth/login`

```json
{
  "email": "owner@example.com",
  "password": "at-least-8-characters",
  "deviceName": "Pixel 9"
}
```

注册和登录都返回：

```json
{
  "token": "随机会话令牌，仅此一次返回",
  "expiresAt": "2026-12-16T15:42:49Z",
  "user": {
    "id": "user_...",
    "email": "owner@example.com",
    "displayName": "Owner"
  },
  "workspace": {
    "id": "ws_default",
    "name": "Owner 的清辉清单",
    "revision": 0
  }
}
```

服务器只保存令牌的 SHA-256 哈希。默认会话有效期为 30 天，可用
`QINGHUI_SESSION_DAYS` 调整。密码使用 bcrypt cost 12 保存。

### 同步目标身份

新版清辉客户端访问私有网盘时不经过 Go 服务。本节约束清辉 HTTP 账号的安全绑定和切换。

注册、登录、设备换取令牌以及 `GET /v1/me` 额外返回持久化的 `instanceId`。登录的 `user.id` 与 `workspace.id` 必须匹配当前会话的 `userId` 和 `workspaceId`。`/v1/me` 还提供 `capabilities` 中的 `sync-target-v1`、`final-purge-v1`，以及工作区的 `purgeBoundary` 和原会话是否早于实例迁移的 `legacySession`。旧令牌失效且无法证明原绑定时，客户端停止复用旧游标与队列。

新客户端在每轮前核对身份，并在请求中携带 `X-Qinghui-Instance`、`X-Qinghui-User`、`X-Qinghui-Workspace` 三个预期值。提供任一项时三者必须与数据库和当前会话完全一致，否则返回 `409 SYNC_TARGET_CHANGED`。旧客户端不带三项时继续走原鉴权。升级服务时先迁移数据库并保留会话，再更新客户端。单实例的多个副本共用同一数据库。克隆到独立实例或恢复到不同的历史时，在隔离环境启动前使用 `store.RotateSyncInstance` 轮换标识并撤销旧用户会话，不能在日常重启时轮换。

### 会话

除公开接口外，请求带：

```bash
Authorization: Bearer <session-token>
```

缺少、过期或已撤销的会话返回 401 `UNAUTHORIZED` 和 `WWW-Authenticate: Bearer`。
客户端收到 401 后应清除本机会话；Android 会在下一次启动或刷新时清理旧账号本地数据。

`GET /me` 返回当前用户、工作区、revision、scope 和会话到期时间：

```json
{
  "userId": "user_...",
  "email": "owner@example.com",
  "displayName": "Owner",
  "workspaceId": "ws_default",
  "workspaceName": "Owner 的清辉清单",
  "revision": 0,
  "scopes": ["tasks:read", "tasks:write", "sync", "calendars:read"],
  "session": {
    "id": "session_...",
    "expiresAt": "2026-12-16T15:42:49Z"
  }
}
```

### 退出和修改密码

- `POST /auth/logout`：撤销当前会话，返回 204。
- `POST /auth/change-password`：请求体为
  `{"currentPassword":"...","newPassword":"..."}`，成功后撤销该用户的全部会话，
  返回 204；客户端必须重新登录。

登录失败按“邮箱 + 来源 IP”限流：5 分钟内最多 8 次失败，超过返回 429
`RATE_LIMITED`。生产环境仍必须使用 TLS、反向代理限流，并保证日志不记录密码和令牌。

### 设备授权登录

CLI 首次登录使用设备授权，不需要在对话或命令行中传递密码：

```text
POST /v1/auth/device/start
POST /v1/auth/device/approve
POST /v1/auth/device/token
GET  /device
```

`start` 返回高熵 `deviceCode`、面向用户的 `userCode` 和一次性
`verificationUri`；`deviceCode` 只由 CLI 保存在本地。用户在 `/device` 登录成功后
即批准设备，CLI 轮询 `token` 获取普通会话令牌，令牌只返回一次。

设备码默认 10 分钟过期、单次消费。`approve` 和 `token` 都限流；数据库只保存
HMAC 后的设备码和用户码。

## 3. CRUD

下面所有路径都相对于 `/v1`，并自动绑定当前会话的工作区。跨工作区访问按不存在处理，
返回 404，避免泄露其他账号的资源是否存在。

### 任务

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/tasks` | `projectId`, `categoryId`, `from`, `to`, `completed`, `q`, `limit` |
| GET | `/tasks/{id}` | 单任务详情 |
| POST | `/tasks` | 新建 |
| PATCH | `/tasks/{id}` | 部分更新，必须带 `version` |
| POST | `/tasks/{id}/complete` | 必须带 `version`，更新完成状态 |
| POST | `/tasks/{id}/move` | 必须带 `version`，更新清单 |
| POST | `/tasks/{id}/restore` | 恢复最近删除；`version` 可选 |
| POST | `/tasks/{id}/purge` | 彻底删除最近删除；`version` 可选 |
| DELETE | `/tasks/{id}` | 软删，保留 tombstone |

创建请求示例：

```json
{
  "title": "交周报",
  "note": "汇总本周进度",
  "projectId": "work",
  "categoryId": "office",
  "priority": "high",
  "pinned": true,
  "dueDate": "2026-11-14",
  "dueTime": "15:00",
  "timezone": "Asia/Shanghai",
  "reminderTimes": ["14:30"],
  "tagIds": ["weekly"]
}
```

服务端生成 `id`、`version=1`、`revision`。客户端可用
`Idempotency-Key` 或 `mutationId` 防止重复创建。

任务 DTO 的 `sortOrder` 是清单内的手动顺序。新建时默认值为 0，移动至另一清单时默认回到
0。一次写入同时指定新清单和有效顺序时，新值适用于目标清单。`PATCH /tasks/{id}`
可显式写入 0。比较规则和备份映射见 `docs/reference/legacy/DATA_MODEL.md` 的“清单内手动排序”。

任务 DTO 同时返回 `deletedAt` 和 `purgedAt`。`deletedAt` 非空表示进入最近删除；
`purgedAt` 非空表示用户已从最近删除中移除或保留期到期，任务记录仍保留。同步删除
mutation 的 `entity.purgedAt` 更新该隐藏状态，传显式 `null` 可撤销“从最近删除移除”。
旧服务端不返回 `purgedAt` 时，客户端把本地隐藏状态视为本机兼容状态，不因字段缺失
永久保持 dirty；新服务端会将该状态同步到同一工作区的其他设备。
独立截止日、当日手选计划、个人模板、标签写入和软删除恢复的新增兼容协议见[个人计划与清单整理](reference/legacy/adr/0002-personal-planning.md)。

#### 受保护的最终清除

上述显式 null 撤销只适用于旧隐藏状态。新客户端确认能力后，推送 `op=delete` 时传递 `entity.purgeFinal=true`、非空的 `entity.purgedAt`、当前软删版本和稳定 `mutationId`。单条 `POST /tasks/{id}/purge` 也接受 `purgeFinal: true`、`version` 与 `mutationId` 或 `Idempotency-Key`。服务端把清除标记、修订、实体与回执一并提交。任务 DTO 增加布尔值 `purgeFinal` 和首次生效的 `purgeRevision`。

已受保护的记录不允许旧删除请求的遗漏字段或空值使其退回回收站。冲突回写返回 `409 TASK_PURGED`，同请求同意图的重复提交不新增修订。复用请求 ID 改变清除意图返回 `409 MUTATION_REUSED`。旧版三次操作「软删除 → 隐藏 → 撤销隐藏」仍应得到回收站中的原任务。旧历史不能据单页非空的 `purgedAt` 推断最终清除。

#### 最近删除、恢复和彻底删除

- `GET /tasks?deleted=true` 只返回已软删除且未彻底移除的任务（`deletedAt` 非空、
  `purgedAt` 为空），按 `updatedAt` 倒序。普通列表仍只返回未删除任务。
- `GET /tasks/{id}?includeDeleted=true` 可读取单个已软删除任务；不带该参数时返回 404。
- `POST /tasks/{id}/restore` 把任务从最近删除移回普通列表，保留检查项、提醒和父任务关系。
  请求体可为空或 `{"version":3}`；版本不匹配返回 409 `CONFLICT`。已恢复的任务再次调用
  返回 200 和当前任务，不增加版本。已彻底删除的任务返回 409 `TASK_PURGED`。
- `POST /tasks/{id}/purge` 把已软删除任务标记为彻底删除（`purgedAt` 非空）。请求体可为空
  或带 `version`。已彻底删除的任务再次调用返回 200，不增加版本。未软删的任务返回
  409 `TASK_NOT_DELETED`。
- 两个接口都绑定当前会话工作区；跨工作区任务按不存在返回 404。成功回执与其它任务写操作
  一致：`{"task": { ... }, "revision": 7}`。

### 元数据

| 方法 | 路径 | 用途 |
| --- | --- | --- |
| GET | `/metadata` | 读取项目、分类、文件夹、看板列和筛选器 |
| POST | `/filters/sync` | 按 `updatedAt`/`version` 合并命名筛选器，返回 tombstone 状态 |
| POST | `/projects` | 用客户端稳定 ID 创建个人清单，可无任务 |
| PATCH | `/projects/{id}` | 按版本更新名称、颜色、归档状态、文件夹归属和排序 |
| PUT | `/organizer/projectFolder/{id}` | 建立、编辑、软删除或恢复文件夹 |
| GET | `/organizer/changes` | 按游标拉取组织器变更和删除记录 |

#### 保留历史任务的未知完成时间

客户端在读取 `GET /v1/metadata` 时通过 `X-Qinghui-Capabilities` 声明 `task-time-unknown-v1`，可与 `project-folder-sync` 一起用逗号分隔。支持的服务端在 `capabilities` 中回传该能力。客户端在 `POST /v1/sync/push` 中继续声明它。

- 协商成功后，任务同步的完整 upsert 必须同时携带 `createdAt` 和 `completedAt`。创建时间为 RFC3339，未知创建日用纪元占位。完成时间为 RFC3339 或显式 JSON null。缺键或时间格式错误时整批拒绝，返回 HTTP 400，不能把服务器收件日记作创建或完成日。未协商的旧请求及独立任务操作保留兼容行为。
- 同步已完成任务时，已知的 `completedAt` 发送 RFC3339 时刻。双方支持上述能力时，显式 JSON null 代表完成时刻未知，创建及更新均保持未知。重新打开任务会清空时刻，之后实际完成写入新的完成时间。
- 普通任务命令省略完成时间，由服务端为新完成动作计时。已完成且完成时刻未知的旧行，仅改标题并带回原完成状态时，不再补入当前时间。旧备份中无法还原的创建日期使用既有纪元占位，统计不把该占位计为创建动作。
- 旧服务器未声明能力时，Flutter 暂留未知完成时间的相关变更及该任务之后的修改，提示升级。尚未确认创建的父任务及其依赖项按层级等待确认，子任务保留原有变更标识，升级后随父级确认继续补传。其他可同步任务照常处理。清单归档导致的拒绝保留待发送记录，恢复清单后重试。重复任务只按可确认的实例状态计算排期进度，不使用同步或导入时刻作为完成日。
- 拉取、回执、冲突与拒绝处理均校验会话，并在任务状态提交后刷新。损坏的重复规则不能以空规则覆盖已有任务，整页校验失败不推进游标。结构可读的未知规则类型保留原始值和只读状态，以便接受后续修复。
- 待发送的子任务会引用整条上级链。即使中间层的创建已在前一批确认，Flutter 仍从该子任务引用的父 ID 沿本机层级向上检查。此前序写入尚未确认时，后面的任一级上级删除都要等待。重启与能力升级后继续使用原变更标识。无关任务仍可发送。
- 单次覆盖的 `reminderTimes` 省略时继承系列提醒，显式空数组仅清空本次。列表每项必须为小时 0–23、分钟 00–59 的时间字符串，允许 `9:30` 和 `09:30`。任何一项无效时拒绝该写入，不丢弃错误值后保存其余提醒。旧非法变更沿用下述只读隔离路径。
- Go 对创建、修改及同步写入执行重复语义校验，覆盖计次、截止、农历、月度星期和单次嵌套结构。非法规则不得写入任务和变更日志。Flutter 在 `POST /v1/sync/pull` 的 `X-Qinghui-Capabilities` 声明 `task-repeat-quarantine-v1`。支持该标志的服务端只在回传旧日志的异常规则时将其标为 `type=unsupported_legacy_rule`，并在 `originalRule` 中保留原数据。原始日志、变更 ID、顺序、版本和游标均不改变。该项在客户端只读，相关统计不冒充完整结果，后续合法版本按原流程替换。普通损坏响应仍拒绝整页，旧服务器如已存在这类日志需配套升级。
- 统计结果和临时筛选均为本地派生信息，无上传接口。S3 快照和个人备份继续使用现有格式，保留已关闭系列中显式重新打开的单次覆盖。

#### 文件夹与清单归属

当 `GET /v1/metadata` 的 `capabilities` 包含 `project-folder-sync` 时，客户端可以同步文件夹。写入和增量读取带上 `X-Qinghui-Capabilities: project-folder-sync`。没有该声明的客户端读取增量时不会收到文件夹实体，直接写文件夹返回 400。所有读写都使用当前会话的工作区。

```json
{"mutationId":"folder-create-001","baseVersion":0,"updatedAt":1790000000000,"updatedBy":"device-A","data":{"name":"工作","icon":"📂","parentId":null,"sort":10,"collapsed":false,"deleted":false}}
```

- 文件夹名称去除两端空白后允许 1–120 个字符，Flutter 创建上限 80。图标最多 16 个字符，排序为非负整数。父文件夹必须存在、有效且不能形成环。根目录使用 `null`。
- 新建使用版本 0，后续使用最近确认的版本。成功返回 `revision` 和带 `kind/id/version/modifiedAt/data` 的 `entity`。重放同一命令返回首次结果，换内容复用键返回 409 `MUTATION_REUSED`，基版本过期返回 409 `CONFLICT` 和服务端实体。
- 删除发送完整文档和 `deleted:true`。服务端在同一事务内把直接子文件夹和清单移至根目录，逐一推进版本、写入变更，不删除任务。元数据只列出活跃文件夹，删除依据为增量中的墓碑。
- 创建或更新清单可带 `folderId` 和 `sort`。省略字段保留原值，`folderId:null` 或空字符串移回根目录。目标必须是本工作区的活跃文件夹。旧版服务端未声明能力时客户端省略这两个字段，本地保留归属并在升级后补传。

#### 空清单的创建和改名

两条写接口均使用登录会话的工作区。客户端在首次本地编辑时生成稳定的清单 ID 和 `mutationId`，记录编辑时间（epoch 毫秒）和基版本，重试沿用原命令。下例将一份空清单从“读书”改名为“阅读计划”。

```json
{"id":"list_123","name":"读书","color":"#123456","archived":false,"mutationId":"project-create-001","baseVersion":0,"updatedAt":1790000000000,"updatedBy":"device-A"}
```

```json
{"name":"阅读计划","color":"#654321","archived":true,"mutationId":"project-rename-002","baseVersion":1,"updatedAt":1790000001000,"updatedBy":"device-A"}
```

- 创建时提供 `id` 和基版本 0，成功返回 201。更新的 ID 在路径中，基版本必须等于当前正版本，成功返回 200。`name` 去首尾空白后为 1–120 个字符；`color` 可选，使用 `#RRGGBB` 或 `#RRGGBBAA`；`archived` 可选；ID 为 1–64 个字符，不含斜杠、控制字符或单独的路径点段。`mutationId` 为 8–128 字节。设备来源可通过 `updatedBy` 或 `X-Device-Id` 指定。
- 省略 `color` 或 `archived` 的旧客户端保持服务端当前值；新建时分别默认 `#4772FA` 和 `false`。
- 两种回执均为 `{"revision":7,"project":{"id":"list_123","name":"阅读计划","color":"#654321","archived":true,"folderId":null,"sort":0,"version":2,"modifiedAt":1790000001000}}`，其中 `modifiedAt` 来自服务端。相同工作区、相同幂等键和同一操作意图返回首次状态码与回执；复用键更换目标、名称、颜色、归档状态或基版本返回 409 `MUTATION_REUSED`。
- 同 ID 再创建或旧版本更新返回 409 `CONFLICT`，附当前清单快照。名称、颜色、归档状态、文件夹归属和排序都相同且基版本正确时保留版本与 revision。普通清单缺失或已删除返回 404 `NOT_FOUND`，收集箱 `inbox` 保留系统名称。
- 有效写入在同一事务更新清单、工作区 revision、变更日志及回执。空清单出现在 `GET /metadata` 的 `projects`。新客户端可在 `POST /sync/pull` 传 `"includeProjects":true`，按同一游标收到 `entityType:"project"`、`operation:"upsert"` 的完整展示快照。旧同步快照缺少颜色或归档字段时，服务端以当前清单值补齐。默认拉取沿用旧端任务流。首次从旧版升级应先获取元数据快照，再以其 revision 接续清单变更；保留原有任务拉取进度。

### 查询

`GET /tasks?from=2026-11-01&to=2026-11-30&completed=false`
返回原始任务列表 `{ "tasks": [...] }`。服务端当前不生成 occurrence；
Android 客户端在本地根据 `repeat` 规则做日期投影。需要跨端 occurrence 的
查询接口仍是后续扩展。

## 4. 增量同步

### POST `/sync/pull`

```json
{
  "sinceRevision": 41,
  "deviceId": "android_..."
}
```

```json
{
  "revision": 44,
  "changes": [
    {
      "revision": 42,
      "entityType": "task",
      "entityId": "task_01",
      "operation": "upsert",
      "entity": { "...": "Task DTO" }
    }
  ],
  "hasMore": false
}
```

`sinceRevision=0` 返回当前可用的变更页；响应大小有上限，`hasMore=true`
时客户端使用最新 revision 继续拉取。`nextCursor` 字段保留，但当前不是必需的
第二套游标协议。

任务拉取遇到本机同时编辑、存储失败或不完整的响应时，两端保留本地编辑并报告同步失败，下次从上一个成功页重读。返回或取消不跳过未处理的页。游标仅在整页成功后保存，已落库的变更可按版本重放。任务流的 revision 允许因其他实体而跳号，页内严格递增且不超过页末 revision，空末页也可前进。禁止回退或在 hasMore 为真时原地循环。任务快照须有正版本，实体 ID 与外层一致。旧删除记录可仅含版本和删除信息，未见过的无标题墓碑无需生成空任务。此约束不改变 S3 备份或 organizer 游标。

### POST `/sync/push`

```json
{
  "baseRevision": 44,
  "deviceId": "android_...",
  "mutations": [
    {
      "mutationId": "01J...",
      "entityType": "task",
      "entityId": "task_01",
      "op": "upsert",
      "baseVersion": 3,
      "entity": { "...": "Task DTO", "version": 4, "updatedBy": "android_..." }
    }
  ]
}
```

成功：

```json
{
  "revision": 45,
  "accepted": ["01J..."],
  "duplicates": [],
  "conflicts": []
}
```

冲突 409：

```json
{
  "error": { "code": "CONFLICT", "message": "部分实体存在更新" },
  "revision": 45,
  "conflicts": [
    { "mutationId": "01J...", "entityType": "task", "entityId": "task_01", "serverEntity": {} }
  ]
}
```

规则：

- 同一 `mutationId` 重试返回第一次结果，不重复写入。
- `baseVersion` 不等于服务端实体 `version` 时返回冲突。
- 冲突为 409，响应同时包含当前 `revision` 和 `conflicts[]`；当前实现单事务遇到
  第一个冲突即停止，因此数组长度为 1，`serverEntity` 使用与 push/pull 相同的
  Task DTO。客户端应保留本地 dirty 数据，并按返回 revision 重新 pull 后再合并；
  不要依赖错误 message 判断冲突类型。
- 服务端在单事务中写实体、oplog、mutation receipt 和 workspace revision。
- 支持手动排序的客户端在 upsert 的 `entity` 中发送 `sortOrder` 和 `sortOrderExplicit: true`。
  旧 Android 即使只改标题也会发送零。收到缺少该标记或标记为 false 的零时，同一清单内
  保留原顺序，清单改变时采用目标清单的默认值。非零顺序仍直接生效。`sortOrderExplicit`
  只用于说明本次写入意图。push 回执、pull 和冲突快照中的正式字段都是 `sortOrder`。
- 删除写 tombstone，`entity.version` 递增。删除 mutation 可带
  `entity.purgedAt`；非空时要求任务已处于删除状态，`null` 表示回到最近删除可见。
- sync push 的 `updatedBy` 优先取请求体 `deviceId`，其次 `X-Device-Id`；
  两者都为空时写 `unknown`，设备 ID 最长 64 字节。

`baseRevision` 当前只作为请求元数据，不参与冲突判定，也不构成 workspace revision
乐观锁；冲突按每个 mutation 的 `baseVersion` 校验。批内遇到第一个冲突时整个事务
回滚，后续 mutation 需要客户端重新 pull 后再重放。

## 5. Agent 命令

### POST `/agent/commands`

面向 CLI/Skill 的稳定入口，只接受自然语言文本；结构化创建走 `POST /v1/tasks`：

```json
{
  "text": "明天下午三点交周报 #工作 !高",
  "timezone": "Asia/Shanghai",
  "dryRun": false
}
```

```json
{
  "command": "create_task",
  "confirmation": "已创建：明天 15:00 交周报",
  "task": { "id": "task_01", "...": "..." },
  "replayed": false,
  "warnings": []
}
```

同一 `Idempotency-Key` 重放时返回原任务，`replayed` 为 `true`，确认文案为
`已存在：...`；调用方不能再创建一条。

同一命令当前只接受 `text`、`timezone`、`dryRun`、`idempotencyKey`。结构化创建请使用
`POST /v1/tasks`；不要把 `title`、`dueDate`、`priority` 等结构化字段发给本端点，服务端不会读取它们。

`POST /v1/tasks` 接受可选的 `createdAt`。合法 RFC3339 时间写入任务创建时间；缺失或无法解析
时回退服务端当前时间。回执 `task.createdAt` 始终返回最终保存值，客户端据此校正本地时间。

## 6. 运维端点

- `GET /health`：仅返回 `{ "status": "ok" }`，不泄露版本/数据库信息。
- `GET /v1/me`：需鉴权，返回用户、工作区、revision 和会话到期时间。

## 6.1 管理后台 API

管理后台与业务 API 共用 Go 服务和数据库，但使用独立的 HttpOnly 管理 Cookie
`qh_admin_session`。除登录外，管理接口要求管理员会话；非 GET 写请求还需要
`X-CSRF-Token`。

```text
POST /admin/api/v1/auth/login
GET  /admin/api/v1/auth/session
POST /admin/api/v1/auth/logout
GET  /admin/api/v1/overview?from=YYYY-MM-DD&to=YYYY-MM-DD
GET  /admin/api/v1/users?query=&status=&role=&page=&pageSize=
GET  /admin/api/v1/users/{id}
GET  /admin/api/v1/cli-invocations?from=&to=&userId=&deviceId=&command=&status=&errorCode=&page=&pageSize=
GET  /admin/api/v1/meta/filters
```

`overview` 的日期范围最多 90 天；分页默认 `1/20`，最大 `100`。普通用户返回 403。

### CLI 观测请求头

CLI 请求带稳定元数据：

```text
X-Qinghui-Client: cli
X-Qinghui-Version: 0.3.1
X-Qinghui-Command: task.add
X-Request-Id: req_...
X-Device-Id: feishu-agent-prod
```

服务端将调用元数据写入 `audit_events`，但不保存任务正文、备注、请求体、查询串、
密码、token、Cookie 或原始 IP。审计默认保留 30 天。

## 7. 外部日历订阅

外部日历由服务器连接，客户端不直接访问 CalDAV/ICS，也不在本地解析 RRULE。

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/external-calendars` | 列出订阅与日历 |
| POST | `/external-calendars` | 新增 ICS/WebCal 或 CalDAV 订阅 |
| PATCH | `/external-calendars/{id}` | 修改名称、地址、凭据、颜色或启用状态 |
| DELETE | `/external-calendars/{id}` | 删除订阅与缓存 |
| POST | `/external-calendars/{id}/refresh` | 立即刷新 |
| PATCH | `/external-calendars/{id}/calendars/{calendarID}` | 修改子日历名称、颜色或可见性 |
| GET | `/external-events?from=YYYY-MM-DD&to=YYYY-MM-DD` | 返回窗口内展开后的只读日程 |

`PATCH /external-calendars/{id}` 带 `color` 时，订阅色成为该来源的显示色覆盖值：
服务器同步同一事务更新订阅下的子日历颜色，`/external-events` 立即使用该颜色；
后续刷新继续以订阅色覆盖上游日历声明的颜色。`color` 必须为 `#RRGGBB`，
非法值回退默认色。客户端随后重新拉取当前窗口，不修改任务表。

新增 ICS：

```json
{
  "kind": "ics",
  "name": "项目日历",
  "url": "https://example.com/calendar.ics",
  "username": "",
  "password": "",
  "color": "#5479D4",
  "enabled": true
}
```

新增 CalDAV：

```json
{
  "kind": "caldav",
  "name": "日历账户",
  "url": "https://dav.example.com",
  "username": "owner",
  "password": "app-specific-password",
  "color": "#5479D4",
  "enabled": true
}
```

响应中的密码永不为空值返回。服务器使用 `QINGHUI_SECRET_KEY` 派生 AES-GCM 密钥加密
订阅 URL 和凭据；URL 只在已鉴权响应中解密，日志不记录凭据和日程正文。

查询窗口最多 3660 天，返回字段：

```json
{
  "events": [
    {
      "id": "evt_...@20261116T010000Z",
      "subscriptionId": "sub_...",
      "calendarId": "cal_...",
      "calendarName": "项目日历",
      "calendarColor": "#5479D4",
      "uid": "meeting-1",
      "title": "评审",
      "description": "",
      "location": "会议室 A",
      "startDate": "2026-11-16",
      "endDate": "2026-11-16",
      "startTime": "09:00",
      "endTime": "10:00",
      "allDay": false,
      "timezone": "Asia/Shanghai",
      "status": "confirmed",
      "sourceName": "项目日历",
      "recurring": true
    }
  ],
  "from": "2026-11-01",
  "to": "2026-11-30"
}
```

外部日程是只读数据，不属于任务实体，不能通过任务更新、完成或删除接口修改。

### 7.1 文件日历和日程时间

文件日历由用户主动选取，是与外部订阅、任务日志分开的静态集合。所有请求都由服务端会话确定工作区。对象的 id 和 writer 是随机 UUID。列表不会下发日历名称、事件正文、原文件路径或系统日历标识。

| 方法与路径 | 请求与结果 |
| --- | --- |
| GET /file-calendars | 返回 ids 数组，仅列出活动集合。客户端只在用户打开接收入口时发现可用集合 |
| GET /file-calendars/{id} | 独立授权后读取 version、metadata、content。未创建返回 version=0。删除保留版本与墓碑，不返回原文 |
| PUT /file-calendars/{id} | 发送 baseVersion、mutationId、metadata 和 content。成功返回新 version。同一工作区使用相同 mutationId 与内容重放返回原版本。变更基线过期、复用标识但内容不同、旧向量及墓碑复活返回 409 |

metadata 包含 id、writer、clock、name、color、visibility、deleted 和 digest。clock 以写入者为键，计数须正向推进。活动集合正文为规范化 VCALENDAR，按 UTF-8 计算摘要，最多 2 MiB，整个 JSON 请求另受 4 MiB 限制。删除时名称、内容和摘要清空。每工作区最多 256 个集合，单集合最多 64 个写入者。授权只在设备端按位置、集合和授权代次保存，服务端仍按工作区鉴权。

GET /external-events 保留 from、to 日期参数。客户端同时发送 startUtc、endUtc 和 viewerZone，以用户可见日的两个本地零点计算瞬时半开区间。新版返回 instants、truncated，定时事件另带 startUtc 与 endUtc，全天带 endDayExclusive。旧日期字段继续用于兼容。客户端遇到截断不覆盖上次完整缓存。手动刷新单源先 POST /external-calendars/{id}/refresh，子日历显示使用 PATCH /external-calendars/{id}/calendars/{calendarID}。

### 7.2 任务迁移的同步能力

- 客户端通过 X-Qinghui-Capabilities 与 /metadata 协商 task-schedule-reminder-v1 和 guarded-import-undo-v1。缺支持时保留受影响的本机变更。普通任务的状态与真实完成时间仍遵守 task-time-unknown-v1。
- scheduleReminderEnabled 字段控制排程时刻产生的自动提醒。单次例外缺键时继承，额外提醒独立使用 reminderTimes 与 reminderAnchors。曾保存静音设置的工作区对不支持该语义的同步拉取及推送返回 426，避免旧客户端错误响铃。
- /sync/push 的撤销删除携带 importUndo 分组键，同一关联组按子项在前的顺序发送。工作区事务内校验版本和活动引用。父项还有活跃子项时保留冲突，离线创建遇到父墓碑不会自动转为顶层任务。超过请求批次上限的关联组暂留本机。

### 7.3 主导航偏好

请求协商 `navigation-preferences-v1`，元数据仅向声明能力的客户端返回该能力。登录验证、工作区归属和实例绑定沿用同步接口。未授权导航不调用下列接口，缺能力保留本机设置。

- `POST /v1/navigation/pull` 请求空对象，返回当前工作区独立的 `heads` 列表，最多 64 个写入者。
- `POST /v1/navigation/push` 请求和成功回执均为 `{body, digest}`。body 是 UTF-8 JSON 字符串，digest 是其 SHA-256 十六进制摘要。正文格式 `qinghui.navigation` v1，带来源指纹、写入者 UUID、正整数序号、values 和 clocks。values 只允许非空无重复的 `shell.main_tabs` 稳定标识数组及 `shell.main_tabs_mode`（more 或 scroll），clocks 为两键各自的版本向量。单份正文至多 32 KiB。
- 同一工作区内写入者和序号标识一次提交，首次序号为 1。相同最新序号同文重试返回原回执，过期、跳号或同序异文返回 409，重新读取比较。未协商返回 403，格式错误返回 422。服务端不更改任务修订号。不同写入者并发由客户端逐键比较，冲突由用户选择。协议见[服务端实现](../server/internal/httpapi/navigation.go)和[双端测试](../test/support/navigation_sync_smoke.dart)。

## 8. 兼容策略

- URL 主版本升级才允许破坏性变更；新增字段向后兼容。
- 客户端忽略未知字段，未知枚举值降级为默认并记录一次警告。
- 旧客户端至少兼容一个大版本；弃用字段先标记，再发布移除版本。
- 任何字段语义变化必须更新本文、客户端 DTO 和服务端迁移。

### 分类同步能力协商

`GET /v1/metadata` 的可选 `categoryWrites: true` 表示服务端支持 `PUT /v1/organizer/category/{id}`。请求沿用 organizer 的 `baseVersion`、`mutationId`、`updatedAt`、`updatedBy`，`data` 包含 `name`、`color`、`icon` 和 `deleted`。活动记录放在 `categories`，已删除记录放在可选 `categoryTombstones`，两组共用稳定 ID 与版本。客户端在账号工作区内合并；旧服务端仍能读取分类，未上传的改动留在本机。外观、字号和上次访问的主页作为本机偏好保留。删除分类时如果仍有未删除任务引用该分类，服务端返回 409 `CATEGORY_IN_USE`；已删除分类的幂等重放不受此限制。

### 标签同步与删除

`GET /v1/metadata` 的 `projects[].tags` 返回活动标签；`GET /v1/organizer/changes` 的 `kind: "tag"` 实体返回标签的稳定 ID、所属清单、名称、颜色、版本和可选 `deleted`。客户端删除标签时发送：

```json
{
  "projectId": "inbox",
  "name": "发票",
  "color": "#123456",
  "deleted": true
}
```

服务端只写 tombstone 并递增版本，不物理清除；活动 metadata 不再返回该标签，任务读取也不会附带已删除标签。旧客户端省略 `deleted` 时按 `false` 处理。
