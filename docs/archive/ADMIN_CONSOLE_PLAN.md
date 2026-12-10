# 清辉清单管理后台与 CLI 可观测性实施计划

- 状态：已实施，待完整 MySQL/真实部署与设备回归
- 日期：2026-11-28
- 范围：Go 服务端、Go/Cobra CLI、React 管理后台、设备授权登录
- 首个交付目标：只读管理后台 + CLI 调用审计 + 用户注册概览
- 实现与接手说明：`docs/ADMIN_CONSOLE.md`

## 1. 结论摘要

管理后台应当作为现有 Go 服务的一部分交付，但前端必须是独立、可持续维护的工程：

- 一个 Go 进程、一个数据库、一个生产部署包。
- React + TypeScript + Vite 构建为静态资源，通过 `go:embed` 进入服务端二进制。
- 生产环境不需要 Node，不增加第二个 Go 服务，不增加第二个数据库。
- 管理后台第一版只读：总览、用户和 CLI 调用查询。
- CLI 重构为 Go + Cobra，并按 `auth`、`task`、`metadata`、`config` 分组。
- CLI 从第一版开始发送稳定命令、版本、设备、客户端类型和 request id。
- 服务端记录“到达服务端”的调用元数据，不记录任务标题、备注、请求体、查询串、密码或 token。
- 服务端增加实例级管理员角色和独立的管理后台 Web 会话。
- 首次管理员由首个注册用户自动获得；已有实例升级时优先提升默认工作区 owner，
  不存在 owner 时提升最早用户。
- CLI 首次登录使用设备授权链接；用户在手机浏览器确认，CLI 自动写入会话配置。

整体工程量为 **XL**。建议拆成六个可独立审核的阶段，不能把 CLI、审计、后台 UI 和设备授权一次性堆入同一个不可回滚提交。

## 2. 当前实现事实

### 2.1 服务端

- 服务端入口是 `server/cmd/qinghui/main.go`，HTTP 路由在 `server/internal/httpapi/server.go`。
- 当前是单进程 Go 服务，使用 GORM，支持 MySQL 8 和 SQLite。
- 鉴权使用 Bearer 会话，令牌只保存 SHA-256 哈希，见 `server/internal/httpapi/auth.go`。
- `users` 只有账号状态 `status`，没有实例级管理员角色，见 `server/internal/store/models.go`。
- `workspace_members.role` 表示工作区成员角色，不能直接当作实例管理员权限。
- 请求日志只写进程 stdout，不写数据库，也不关联用户、工作区、设备和命令：
  `server/internal/httpapi/server.go` 的 `requestLogMiddleware`。
- 错误响应没有 `requestId`，`docs/API.md` 已明确当前未实现。
- 路由由 Go 1.22+ `http.ServeMux` 注册，可直接使用 `r.Pattern` 获得稳定的路由模板。
- 原 `store.Migrate` 先执行复合主键迁移，再 `AutoMigrate`；主干已追加 5/6 版本。
  本批继续追加 7，并使用可重复的版本记录：
  `server/internal/store/database.go`。
- 修改密码会撤销用户的 Bearer 会话，但还没有管理后台 Web 会话需要同步撤销。
- 用户注册后会创建个人工作区；首个用户占用默认工作区，见
  `server/internal/httpapi/auth.go` 的 `register`。

### 2.2 CLI

- 重构前 CLI 是 Python；本批已替换为 `tools/qinghui-cli/cmd/qinghui` 的 Go + Cobra 实现。
- 命令按 `auth`、`task`、`metadata`、`config` 分组。
- 已加入稳定的客户端、版本、request id、设备 ID 和命令请求头。
- 配置读取 `~/.config/qinghui/config.json`，支持设备授权登录、显式 `--env-file` 和
  最小 `QINGHUI_API_URL` 环境变量。
- Skill 已迁移到 Go/Cobra 命令和设备登录流程。

### 2.3 前端和构建

- 仓库当前没有 `package.json`、前端工程或 Node 构建链。
- 本机已有 Node `26.13.1` 和 pnpm `11.25.0`，可以支持独立前端工程。
- 服务端 Dockerfile 原先把可执行文件命名为 `qinghui`；本批已改为根目录 Dockerfile，
  先构建 React，再输出 `qinghui-server`。
- CLI 目标命令名也是 `qinghui`，同一台服务器部署时会产生二进制名称冲突。

### 2.4 现有约束

- 所有业务查询必须绑定会话中的 `workspace_id`。
- 不把 token、密码、Cookie、`.env` 或真实用户数据写入源码、测试夹具或 Git。
- 常规功能交付要覆盖构建、测试和真实入口验证；不能把计划或推断写成已完成。
- 管理后台是新的 Web 运维面，不适用 Android/HarmonyOS 的 `Qh*` 组件规则；
  但仍应复用品牌色、中文文案和可访问性标准。

## 3. 目标、用户与非目标

### 3.1 目标用户

- 自托管清辉清单服务器的所有者或管理员。
- 需要确认 Agent 是否在调用 CLI、调用是否成功、哪个设备在调用的运维人员。
- 需要查看注册增长和账号状态的实例管理员。

### 3.2 目标用户旅程

#### 管理员首次进入

管理员打开 `https://tasks.example.com/admin`，使用实例账号登录。只有
`instance_role=admin` 的账号能进入；普通账号看到 403，不泄露后台数据。

#### 查看运行概况

管理员看到：

- 注册用户总数、24 小时/7 天/30 天新增。
- 活跃用户数。
- CLI 调用量、成功率、P50/P95 耗时、活跃 Agent 设备数。
- 注册趋势和 CLI 调用趋势。
- 最近失败调用。

#### 查看用户

管理员按邮箱、显示名称、状态、注册时间或角色筛选用户，并能查看单个用户的工作区、
注册时间、最近登录、会话数、任务数和调用次数。

#### 查看 CLI 调用

管理员按时间、用户、设备、客户端版本、命令、状态码筛选调用，看到：

- 发生时间。
- 用户和工作区。
- 设备 ID、客户端类型、客户端版本。
- 稳定命令名，例如 `task.add`。
- HTTP 状态、错误码、耗时、request id。

管理员不能从审计列表看到任务标题、备注、自然语言原文、邮箱正文或任何凭据。

#### Agent 首次登录

```text
AI 读取 Skill
  → qinghui auth status --json
  → 未登录且没有服务器地址
  → 询问用户服务器根地址
  → qinghui auth login begin --server https://tasks.example.com --json
  → AI 把一次性链接发给用户
  → 用户在手机打开 /device 页面并登录确认
  → qinghui auth login finish --json
  → token 自动写入 0600 配置文件
  → AI 继续执行用户原本的建日程请求
```

### 3.3 非目标

- 不建立第二个 Go 管理服务。
- 不让浏览器直接访问数据库。
- 第一版不做修改用户、禁用账号、撤销会话、改角色等管理动作。
- 不在审计中保存任务正文、搜索内容、自然语言请求体或完整 URL。
- 不做跨实例联邦、SaaS 多租户后台或 BI 仓库。
- 不把管理后台做成 Android/HarmonyOS 的页面。
- 不承诺 CLI 在服务端不可达时仍能上报调用；第一期审计只覆盖到达服务器的请求。

## 4. 总体架构

```text
浏览器
  │
  ▼
https://tasks.example.com:8080
  │
  └── 同一个 qinghui-server 进程
        ├── /v1/*              App / CLI API
        ├── /admin/api/v1/*    管理后台 JSON API
        ├── /admin/*           内嵌 React 管理后台
        ├── /device            CLI 设备授权确认页
        └── 同一个数据库
```

源码结构建议：

```text
web/admin/                         React + TypeScript + Vite 源码
  package.json
  pnpm-lock.yaml
  vite.config.ts
  src/
    api/
    app/
    features/
      auth/
      overview/
      users/
      cli-invocations/
      device-auth/
    components/
    styles/
  tests/
  e2e/

server/
  internal/adminui/                go:embed React 构建产物
  internal/httpapi/admin_*.go      管理 API、认证、审计和设备授权
  internal/store/                  新表、迁移、查询

tools/qinghui-cli/                Go + Cobra CLI
```

## 5. 数据模型与迁移

### 5.1 实例管理员

不修改 `workspace_members.role` 的语义。给 `users` 增加实例级角色：

```text
users.instance_role VARCHAR(16) NOT NULL DEFAULT 'user'
values: user | admin
```

规则：

- 首个注册用户自动设为 `admin`。
- 已有实例升级后，如果没有任何管理员，提升默认工作区 owner；没有 owner 时提升最早创建的用户。
- 普通业务 API 不新增管理员权限绕过工作区隔离。
- 管理后台只能读取实例内数据，不能修改普通业务数据。
- 后续做管理动作时，必须防止移除最后一个管理员。

### 5.2 管理后台 Web 会话

新增 `admin_sessions`，与 CLI/App 的 Bearer 会话分开：

```text
id            VARCHAR(64) PRIMARY KEY        -- session_...
user_id       VARCHAR(64) NOT NULL
token_hash    CHAR(64) NOT NULL UNIQUE       -- Cookie token 的 SHA-256
csrf_token    VARCHAR(64) NOT NULL           -- 会话绑定的 CSRF token，不是鉴权令牌
expires_at    DATETIME(3) NOT NULL
last_used_at  DATETIME(3) NULL
revoked_at    DATETIME(3) NULL
created_at    DATETIME(3) NOT NULL
user_agent    VARCHAR(255) NOT NULL DEFAULT ''
```

索引：

- `user_id`
- `expires_at`
- `revoked_at`

Cookie：

```text
qh_admin_session
HttpOnly
SameSite=Strict
Path=/admin
Secure（HTTPS 时）
```

CSRF：

- 管理登录和 `GET /admin/api/v1/auth/session` 都返回当前会话的 CSRF token。
- 所有管理写请求必须带 `X-CSRF-Token`。
- 服务端用常量时间比较 CSRF token；它单独不能访问任何接口，不作为鉴权令牌使用。
- 管理后台第一版写操作只有退出登录；后续管理动作沿用同一 CSRF 机制。

管理员登录失败仍按“邮箱 + 来源 IP”限流，使用独立的限流状态，不与普通 App 登录共享窗口。

### 5.3 审计事件

新增 `audit_events`，记录 API 元数据：

```text
id                    VARCHAR(64) PRIMARY KEY       -- audit_...
request_id            VARCHAR(96) NOT NULL
occurred_at           DATETIME(3) NOT NULL          -- UTC
occurred_date         VARCHAR(10) NOT NULL          -- 服务端时区 YYYY-MM-DD
user_id               VARCHAR(64) NULL
workspace_id          VARCHAR(64) NULL
session_id            VARCHAR(64) NULL
client_kind           VARCHAR(24) NOT NULL DEFAULT 'unknown'
client_version        VARCHAR(32) NOT NULL DEFAULT ''
command               VARCHAR(48) NOT NULL DEFAULT ''
method                VARCHAR(8) NOT NULL
route                 VARCHAR(160) NOT NULL
status_code           INTEGER NOT NULL
error_code            VARCHAR(32) NOT NULL DEFAULT ''
duration_ms           INTEGER NOT NULL
device_id             VARCHAR(128) NOT NULL DEFAULT ''
idempotency_key_hash  CHAR(64) NULL
```

必选索引：

- `(occurred_at)`
- `(user_id, occurred_at)`
- `(workspace_id, occurred_at)`
- `(client_kind, occurred_at)`
- `(command, occurred_at)`
- `(device_id, occurred_at)`

`occurred_date` 用于按天聚合，避免 MySQL/SQLite 时区函数差异。日期按
`QINGHUI_TIMEZONE` 计算，时间戳仍保存 UTC。

字段规则：

- `route` 使用 `r.Pattern`，例如 `GET /v1/tasks/{id}`，不保存真实 ID 和查询串。
- `client_kind` 只接受 `cli`、`android`、`harmony`、`ios`、`admin`、`web`、`unknown`。
- `client_version`、`device_id` 和命令头都是客户端自报值，限制长度和字符集，不能用于权限判断。
- `command` 只接受稳定命令标识，例如 `task.add`；不合法值记为 `unknown`。
- 只有创建幂等请求保存幂等键哈希；不保存原始幂等键。
- 不保存 Authorization、Cookie、密码、请求体、查询串、任务标题、备注、外部日历 URL 或 IP。

### 5.4 设备授权登录

新增 `device_auth_requests`：

```text
id                    VARCHAR(64) PRIMARY KEY       -- dvauth_...
device_code_hash      CHAR(64) NOT NULL UNIQUE
user_code_hash        CHAR(64) NOT NULL
client_kind           VARCHAR(24) NOT NULL DEFAULT 'cli'
device_id             VARCHAR(128) NOT NULL
device_name           VARCHAR(120) NOT NULL
created_at            DATETIME(3) NOT NULL
expires_at            DATETIME(3) NOT NULL
approved_at           DATETIME(3) NULL
approved_user_id      VARCHAR(64) NULL
consumed_at           DATETIME(3) NULL
last_polled_at        DATETIME(3) NULL
poll_interval_seconds INTEGER NOT NULL DEFAULT 2
```

索引：

- `user_code_hash`
- `expires_at`
- `approved_user_id`

规则：

- 设备码只保存哈希，原始设备码只返回给 CLI 一次。
- 设备码和用户确认码使用带 `QINGHUI_SECRET_KEY` 的 HMAC-SHA-256 保存，
  避免低熵用户码在数据库泄露后被离线穷举。
- 用户确认码为 8 位不易混淆字符；页面可通过链接预填，但仍允许手工输入。
- 默认 10 分钟过期，单次消费。
- 批准和轮询都限流。
- 过期、已消费或撤销后不再签发会话。
- 成功轮询时创建普通 `auth_sessions`，令牌只返回一次。

### 5.5 迁移治理

原 `Migrate` 固定写版本 4；主干后续已追加 5/6。本批继续追加 7，并用有序列表和
`FirstOrCreate` 保证重复启动幂等：

1. 保留现有复合主键迁移和 `AutoMigrate`。
2. 建立有序迁移列表；每个迁移有版本、说明和幂等执行函数。
3. 启动时读取 `schema_migrations`，只执行未应用版本。
4. 每个数据回填和索引创建都使用事务；失败时返回启动错误，不半启动。
5. 迁移完成后写入版本与 UTC 时间。

主分支当前已使用版本 6；本功能使用版本 7：

- 增加 `users.instance_role`。
- 创建 `audit_events`、`admin_sessions`、`device_auth_requests`。
- 回填首个管理员。
- 创建审计和后台会话索引。

必须覆盖：

- 全新 SQLite 安装。
- 从版本 4 的 SQLite/MySQL 8 升级。
- 从版本 6 的 SQLite/MySQL 8 升级。
- 重复启动不改变数据和角色。
- 已有多个用户时只提升一个管理员。

## 6. 管理后台 API

### 6.1 通用约定

- 前缀：`/admin/api/v1`
- 请求和响应：JSON，字段 `camelCase`。
- 时间：ISO-8601 UTC；日期筛选按服务器时区解释。
- 错误沿用现有 `{ "error": { "code", "message" } }`，并增加 `requestId`。
- 分页：`page`、`pageSize`，默认 1/20，最大 100。
- 所有 API 响应带 `X-Request-Id`。
- 除 `/admin/api/v1/auth/login` 外，所有已认证的非 GET 管理请求要求 `X-CSRF-Token`。
- 只接受同源请求；不配置管理后台 CORS。

### 6.2 登录、会话和退出

#### `POST /admin/api/v1/auth/login`

```json
{
  "email": "owner@example.com",
  "password": "********"
}
```

成功响应设置 HttpOnly Cookie，并返回：

```json
{
  "user": {
    "id": "user_...",
    "email": "owner@example.com",
    "displayName": "Owner"
  },
  "csrfToken": "会话绑定的 CSRF token",
  "expiresAt": "2026-11-29T11:00:00Z"
}
```

失败：

- 401 `UNAUTHORIZED`：邮箱或密码错误。
- 403 `ACCOUNT_DISABLED`：账号禁用。
- 403 `FORBIDDEN`：账号不是实例管理员。
- 429 `RATE_LIMITED`：登录限流。

#### `GET /admin/api/v1/auth/session`

返回当前管理员和当前会话的 CSRF token；Cookie 无效时返回 401。

#### `POST /admin/api/v1/auth/logout`

要求 CSRF，撤销当前 `admin_sessions` 行并清 Cookie，返回 204。

### 6.3 总览

#### `GET /admin/api/v1/overview?from=2026-11-21&to=2026-11-28`

```json
{
  "range": {
    "from": "2026-11-21",
    "to": "2026-11-28",
    "timezone": "Asia/Shanghai"
  },
  "users": {
    "total": 42,
    "new": 5,
    "active": 11,
    "disabled": 1
  },
  "cli": {
    "calls": 1234,
    "successRate": 0.987,
    "p50DurationMs": 38,
    "p95DurationMs": 245,
    "activeDevices": 3
  },
  "series": {
    "registrations": [
      { "date": "2026-11-27", "count": 2 }
    ],
    "cliCalls": [
      { "date": "2026-11-27", "count": 312, "errors": 4 }
    ]
  },
  "recentErrors": [
    {
      "occurredAt": "2026-11-28T02:10:00Z",
      "requestId": "req_...",
      "command": "task.add",
      "statusCode": 409,
      "errorCode": "CONFLICT",
      "deviceId": "feishu-agent-prod"
    }
  ]
}
```

口径：

- `users.total`：`users` 总数。
- `users.new`：`created_at` 落在范围内。
- `users.active`：范围内有审计事件的去重用户数。
- `users.disabled`：`status != active`。
- `cli.calls`：`client_kind=cli` 的审计事件数。
- `successRate`：HTTP 状态 `< 400` 的比例。
- `activeDevices`：`client_kind=cli` 的去重 `device_id`。
- P50/P95 从范围内耗时样本计算；第一期可对超大范围设置样本上限并明确显示
  “基于抽样”。后续再增加小时/日聚合表。

### 6.4 用户

#### `GET /admin/api/v1/users`

查询参数：

```text
query
status=active|disabled
role=user|admin
from
to
page
pageSize
```

响应：

```json
{
  "items": [
    {
      "id": "user_...",
      "email": "owner@example.com",
      "displayName": "Owner",
      "status": "active",
      "instanceRole": "admin",
      "workspaceId": "ws_default",
      "workspaceName": "Owner 的清辉清单",
      "createdAt": "2026-11-01T08:00:00Z",
      "lastLoginAt": "2026-11-28T02:00:00Z",
      "lastActiveAt": "2026-11-28T02:10:00Z",
      "taskCount": 27,
      "sessionCount": 2,
      "cliCallCount": 84
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 42
}
```

#### `GET /admin/api/v1/users/{id}`

返回同一用户明细，并增加：

- 最近 10 个会话的设备名、创建时间、最后使用时间、过期时间、是否撤销。
- 最近 10 条审计调用摘要。
- 不返回任务列表和任务正文。

### 6.5 CLI 调用审计

#### `GET /admin/api/v1/cli-invocations`

查询参数：

```text
from
to
userId
deviceId
command
status=success|error
statusCode
errorCode
page
pageSize
```

响应：

```json
{
  "items": [
    {
      "id": "audit_...",
      "occurredAt": "2026-11-28T02:10:00Z",
      "requestId": "req_...",
      "userId": "user_...",
      "userEmail": "owner@example.com",
      "workspaceId": "ws_default",
      "deviceId": "feishu-agent-prod",
      "clientKind": "cli",
      "clientVersion": "0.3.0",
      "command": "task.add",
      "method": "POST",
      "route": "POST /v1/agent/commands",
      "statusCode": 200,
      "errorCode": "",
      "durationMs": 45
    }
  ],
  "page": 1,
  "pageSize": 20,
  "total": 1234
}
```

#### `GET /admin/api/v1/meta/filters`

返回当前可用的命令、设备 ID、客户端版本和状态码，供筛选器使用。选项从有限时间窗口
和当前实例数据中取，不在前端硬编码。

### 6.6 设备授权登录 API

#### `POST /v1/auth/device/start`

公开、限流、无 Bearer：

```json
{
  "clientKind": "cli",
  "deviceId": "feishu-agent-prod",
  "deviceName": "qinghui-cli"
}
```

响应：

```json
{
  "deviceCode": "一次性返回给 CLI 的高熵设备码",
  "userCode": "ABCD-EFGH",
  "verificationUri": "https://tasks.example.com/device?code=ABCD-EFGH",
  "expiresAt": "2026-11-28T02:20:00Z",
  "interval": 2
}
```

`verificationUri` 默认由请求的公开地址推导；反向代理路径与外部域名不一致时，可用可选的
`QINGHUI_PUBLIC_URL` 覆盖。不得接受客户端任意传入用于展示的确认地址。

#### `POST /v1/auth/device/approve`

公开、限流：

```json
{
  "userCode": "ABCD-EFGH",
  "email": "owner@example.com",
  "password": "********"
}
```

成功返回 200 和 `{ "approved": true }`；确认页显示“设备已授权，可以返回飞书”。

#### `POST /v1/auth/device/token`

公开、限流：

```json
{
  "deviceCode": "CLI 保存的设备码"
}
```

状态：

- 202 `{ "status": "pending" }`
- 200：返回与普通登录相同的 token 响应，并标记请求已消费。
- 410 `DEVICE_CODE_EXPIRED`
- 409 `DEVICE_CODE_CONSUMED`

设备登录成功后创建普通 `auth_sessions`，但 `device_id`、`device_name` 来自发起请求的
CLI，便于后台区分 Agent 实例。

## 7. CLI 契约

### 7.1 命令结构

CLI 用 Go + Cobra，保持命名空间扩展能力：

```text
qinghui auth login begin
qinghui auth login finish
qinghui auth status
qinghui auth logout
qinghui auth whoami
qinghui auth change-password

qinghui task add
qinghui task list
qinghui task show
qinghui task edit
qinghui task done
qinghui task move
qinghui task delete

qinghui metadata list
qinghui metadata projects
qinghui metadata categories
qinghui metadata tags

qinghui config show
qinghui config path
qinghui doctor
qinghui version
qinghui completion
```

旧扁平命令不进入正式帮助；如需兼容迁移，只保留隐藏别名一版，并在 README 和 Skill
中全部切换到新命名空间。

### 7.2 稳定请求头

每个 CLI 请求带：

```text
User-Agent: qinghui-cli/0.3.0
X-Qinghui-Client: cli
X-Qinghui-Version: 0.3.0
X-Qinghui-Command: task.add
X-Request-Id: req_...
X-Device-Id: feishu-agent-prod
```

`X-Qinghui-Command` 由 Cobra 命令路径映射生成，例如 `qinghui task add` →
`task.add`；不要在业务代码中手写分散字符串。

### 7.3 输出和错误

- 默认文本输出；Agent 使用 `--json`。
- `--json` 成功结果写 stdout，诊断写 stderr。
- 错误在 JSON 模式下输出可解析错误对象，保留服务端 `code`、`message`、`requestId`。
- 退出码固定：

```text
0 成功
1 未知内部错误
2 参数错误
3 未登录或会话过期
4 资源不存在
5 版本冲突
6 被限流
7 网络或超时
8 服务端校验失败
```

### 7.4 配置和环境变量

默认配置路径：

```text
~/.config/qinghui/config.json
```

服务器部署可用 `QINGHUI_CONFIG` 指定绝对路径。配置文件权限 `0600`，原子写入，token
与服务器 origin 绑定，拒绝把 A 服务器的 token 发送给 B 服务器。

最小服务器配置：

```env
QINGHUI_API_URL=https://tasks.example.com
```

设备登录成功后 token 自动写入配置文件，不需要手工设置 `QINGHUI_SESSION_TOKEN`。

可选覆盖：

```env
QINGHUI_SESSION_TOKEN=...
QINGHUI_TIMEZONE=Asia/Shanghai
QINGHUI_DEVICE_ID=feishu-agent-prod
QINGHUI_OUTPUT=json
QINGHUI_TIMEOUT=20s
```

优先级：

```text
命令行参数 > 进程环境变量 > 显式 --env-file > 配置文件 > 默认值
```

非交互环境不允许因为没有 stdin 而卡在密码提示；登录命令支持
`--password-stdin`，更多时候应直接使用设备授权。

### 7.5 幂等

- `task add` 接受 `--idempotency-key`。
- Agent 使用飞书消息 ID 派生稳定 key，例如 `feishu:${message_id}`。
- 网络超时后复用原 key 重试。
- 服务端审计只保存 key 的哈希，用于诊断重试和重复请求。
- 命令返回明确的首次创建或幂等重放状态；不能把重放误报成新创建。

## 8. Go 集成设计

### 8.1 路由树

```text
/health
/v1/*                         现有 App/CLI API
/admin/api/v1/*               管理后台 API
/admin/*                      React SPA
/device                       设备授权确认页
```

管理 API 与普通 API 共用同一个 Server、DB 和配置，但使用独立中间件和权限检查。

### 8.2 请求状态和审计中间件

当前 `authenticate` 在内部创建带 principal 的新 request context，外层请求日志无法直接读取
principal。为此增加请求级可变状态指针：

```text
requestState
  requestId
  startedAt
  route
  userID
  workspaceID
  sessionID
  clientKind
  clientVersion
  command
  deviceID
```

建议顺序：

```text
recoverMiddleware
  securityHeadersMiddleware
    requestStateMiddleware
      requestLogMiddleware
        mux
          /v1/* -> authenticate -> handler
          /admin/api/v1/* -> adminAuthenticate -> csrf -> handler
          /admin/* -> static
          /device -> static
```

`requestStateMiddleware` 生成/校验 `X-Request-Id` 并放入 context。`authenticate` 和
`adminAuthenticate` 在已有指针上补充 principal。最外层在 handler 返回后读取状态并写审计，
因此不需要重排所有现有路由。

`statusRecorder` 需要记录：

- HTTP 状态。
- 响应字节数。
- `X-Qinghui-Error-Code`。
- 是否已写响应。

`writeError` 在写响应前设置 `X-Qinghui-Error-Code`，并把 `requestId` 加入错误 JSON。

### 8.3 审计写入

1. handler 返回后先完成客户端响应。
2. 从 `requestState` 和 `statusRecorder` 组装 `audit_events`。
3. 用 1 秒超时独立写库；失败只记日志，不改变 API 结果。
4. `/health`、静态资源和 `/device` 页面不写审计。
5. `/v1/*` 和 `/admin/api/v1/*` 写审计。
6. `X-Qinghui-Command` 缺失的旧客户端记为 `unknown`。
7. 读取请求的 `q`、任务 ID 等不进入审计。

第一期优先简单可靠；如果实测写库延迟明显，再换成有界队列批量写入。禁止无界 goroutine。

### 8.4 React 静态资源

- Vite 输出 `index.html` 和带内容哈希的静态文件。
- Go 使用 `go:embed` 嵌入 `server/internal/adminui/dist`。
- `/admin` 重定向到 `/admin/`。
- `/admin/api/*` 不进入 SPA fallback。
- 其余 `/admin/*` 返回 `index.html`。
- `/device` 和 `/device/*` 也返回同一 SPA。
- 带哈希资源使用长期 immutable cache；`index.html` 使用 `no-cache`。
- 未构建前端时返回明确 503 页面，不能 panic。
- `dist/` 保留一个受版本控制的占位文件，保证本地 `go test` 和 `go build` 在未运行
  pnpm 时仍可编译；构建脚本清理并替换为真实产物，不提交构建后的 JS/CSS。

开发时 Vite dev server 运行在独立端口，代理：

```text
/admin/api -> http://127.0.0.1:8080
/v1         -> http://127.0.0.1:8080
```

生产环境不运行 Vite。

### 8.5 构建和二进制

服务端二进制改名为 `qinghui-server`，CLI 保持 `qinghui`：

```text
server/cmd/qinghui -> /out/qinghui-server
```

需要同步更新 Dockerfile、Docker Compose、README、交付说明和运维命令。API 路径不变，
Android、HarmonyOS 和 Agent 不需要改服务器地址。

Docker 多阶段构建：

```text
node/pnpm 阶段
  → pnpm install --frozen-lockfile
  → typecheck / test / build:embed
  → server/internal/adminui/dist

golang 阶段
  → go test ./...
  → go build（包含 go:embed 资源）

runtime 阶段
  → 仅复制 qinghui-server 和 CA/时区数据
```

Docker build context 需要从 `server/` 改为仓库根目录，才能同时读取 `web/admin` 和
`server`。Compose 中只增加同一个 `api` 服务的构建阶段，不增加新服务。

## 9. React 管理后台

### 9.1 技术栈

以 2026-11-28 当前稳定版本为基线，安装时锁定精确版本并提交 `pnpm-lock.yaml`：

- React `19.3`
- TypeScript 严格模式
- Vite `8.4`
- Ant Design `6.7`
- TanStack Query `5.108`
- React Router DOM `7.18`
- ECharts `6.1`
- Zod `4.6`
- Vitest `5.1`
- Testing Library
- Playwright `1.65`

不引入 Redux；服务端状态用 TanStack Query，认证状态用轻量 Context。

### 9.2 页面和路由

```text
/admin/login                 管理员登录
/admin/                      总览
/admin/users                 用户列表
/admin/users/:id             用户详情
/admin/cli-invocations       CLI 调用审计
/device                      设备授权确认（公开）
```

导航：

```text
总览
用户
CLI 调用
系统信息（版本、保留期、当前管理员，可选只读）
```

第一版没有“用户操作”“删除审计”“系统设置”等写操作入口。

### 9.3 数据访问

- 使用同源 `fetch`，`credentials: "include"`。
- `GET /admin/api/v1/auth/session` 获取当前管理员和 CSRF token。
- 已认证的非 GET 管理请求自动带 `X-CSRF-Token`；登录接口单独处理。
- 401 清除前端认证状态并跳转登录，保留 return path。
- 403 显示无权限，不重试。
- 429 显示限流和稍后重试。
- 网络错误使用 Query 的重试策略，最多 2 次，指数退避。
- 筛选条件写入 URL query，刷新和分享后保持。
- 列表使用服务端分页；不一次性拉全量数据。
- API 响应用 Zod 做边界校验，字段缺失或类型错误显示可恢复错误。

### 9.4 页面细节

#### 登录

- 仅邮箱和密码。
- 错误统一为“邮箱或密码错误”，不泄露账号是否存在。
- 提交按钮加载态和防重复提交。
- 不支持 localStorage 保存 token。

#### 总览

- 四组指标卡：用户、注册新增、CLI 调用、错误率/延迟。
- 两张趋势图：注册、CLI 调用与错误。
- 最近错误表，可跳转 CLI 调用筛选结果。
- 时间范围：今天、7 天、30 天、自定义；最大 90 天。

#### 用户

- 表格列：邮箱、显示名称、角色、状态、注册时间、最后活跃、任务数、CLI 调用数。
- 搜索防抖 300ms。
- 服务端分页和排序固定为注册时间倒序。
- 详情抽屉或独立页展示会话和最近调用。
- 第一版不提供禁用、删除、改角色按钮。

#### CLI 调用

- 顶部筛选：时间、用户、设备、命令、成功/失败、版本。
- 表格列：时间、命令、用户、设备、状态、耗时、request id。
- 支持复制 request id。
- 失败状态用文本和颜色双重表达，不只靠颜色。
- 行展开显示 route、client version、workspace、error code；不显示请求体。

#### 设备授权页

- 独立布局，不显示管理后台侧栏。
- 预填用户确认码，允许手工修改。
- 邮箱、密码、确认按钮。
- 成功后展示“设备已授权，可以返回飞书”，不再显示表单。
- 过期或已使用时展示明确原因和重新发起提示。
- 移动端优先。

### 9.5 设计和可访问性

- 使用 Ant Design 主题和 `design/tokens.json` 的品牌主色，不引入第二套视觉体系。
- 支持浅色/深色和跟随系统。
- 表格可横向滚动，侧栏可折叠。
- 所有表单有 label；错误信息与字段关联。
- 键盘可完成筛选、登录和退出。
- 状态同时使用文本和图标，不只依赖颜色。
- 页面标题、空态、加载骨架和错误重试完整。
- 不通过 CDN 加载字体、图表或脚本。

## 10. 安全和隐私

### 10.1 管理后台

- 管理会话 Cookie：HttpOnly、SameSite=Strict、Secure（HTTPS）。
- CSRF token 是会话绑定的低权限防跨站令牌；浏览器只保存在内存，
  服务端仅用于同会话请求校验，不能替代 Cookie 或 Bearer token。
- 管理员登录限流，响应不区分邮箱不存在和密码错误。
- 管理 API 不配置 CORS。
- `X-Frame-Options: DENY`、`Content-Security-Policy`、`X-Content-Type-Options: nosniff`、
  `Referrer-Policy: no-referrer`、`X-Robots-Tag: noindex`。
- CSP 禁止 inline script；Ant Design 所需的样式策略需在构建后实测收紧。
- 生产环境建议在反向代理层增加 IP allowlist、VPN 或组织 SSO。
- 第一版不提供 2FA，作为已知风险记录；后续可接 TOTP。

### 10.2 数据最小化

- 审计不保存任务正文、自然语言原文、搜索词、完整 URL、请求体、Token 和密码。
- 不保存原始 IP；如后续需要安全分析，使用带服务端密钥的 HMAC，并单独评审。
- 客户端自报的 device id、version、command 都是不可信标签，不参与权限判断。
- 用户邮箱只在需要识别账号的管理 API 返回。
- 审计保留默认 30 天；可选配置更长保留期。
- 清理任务按批删除，避免一次大事务锁表。

### 10.3 权限

- 普通 Bearer 会话不能访问 `/admin/api/v1/*`。
- 管理 Cookie 不能访问 `/v1/*` 业务 API。
- 普通用户即使知道管理路径也返回 403 或登录页。
- 修改密码后撤销该用户的普通会话和后台会话。
- 第一版只读；后续管理动作必须单独记录操作者、目标、动作、结果和时间。

## 11. 测试策略

### 11.1 Go 单元和集成测试

- `users.instance_role` 全新安装、版本 4 升级和首个管理员回填。
- 重复迁移幂等。
- 首个注册用户成为管理员；普通用户不能登录后台。
- 管理 Cookie 登录、过期、撤销、CSRF 失败和退出。
- 审计中间件记录 route、status、error code、duration、user/workspace/device/command。
- 审计不包含 title、note、query、Authorization、Cookie、密码。
- `r.Pattern` 写入稳定 route，不写真实任务 ID。
- 总览注册数、活跃用户、CLI 调用数、成功率、时间范围边界。
- 用户列表搜索、状态筛选、分页和统计。
- CLI 调用筛选、分页、命令/设备过滤。
- 设备授权开始、待确认、批准、过期、重复消费、并发消费。
- 审计清理任务按保留期删除，不删除范围内数据。
- MySQL 和 SQLite 的日期、分页、索引和保留期兼容。

### 11.2 前端测试

- Vitest + Testing Library：
  - 登录成功/失败/限流。
  - 401 跳转和 return path。
  - 总览加载、空态、错误态。
  - 用户筛选和分页。
  - CLI 调用筛选写入 URL。
  - 设备授权页过期、成功和重复提交。

### 11.3 Playwright

- 管理员登录、刷新后仍保持会话、退出。
- 普通用户访问后台被拒绝。
- 总览卡片与种子数据一致。
- 新用户注册后用户总数和趋势更新。
- CLI 创建任务后 CLI 调用列表出现 `task.add`。
- 筛选 request id、device id、命令和错误状态。
- 设备授权页从链接到批准，CLI 配置写入，后续 `whoami` 成功。

测试产物不入 Git；截图和 trace 放 CI 外部制品或本地临时目录。

### 11.4 真实端到端

最少一条完整链路：

```text
临时 SQLite + 真实 Go 服务
  → CLI 首次登录链接
  → 批准设备并写入配置
  → CLI task add
  → 审计出现 task.add
  → 管理后台显示调用
  → 新用户注册
  → 总览和用户列表更新
  → Android 同步能读取 CLI 创建的任务
```

## 12. 运维和发布

### 12.1 环境变量

尽量少增加环境变量。默认行为应无需额外配置：

```text
QINGHUI_AUDIT_RETENTION_DAYS=30       可选，默认 30
QINGHUI_ADMIN_SESSION_HOURS=12        可选，默认 12
QINGHUI_PUBLIC_URL=...                仅反向代理无法推导外部地址时需要
```

管理员身份不依赖环境变量，由数据库 `users.instance_role` 决定。

### 12.2 备份和恢复

- 新表与现有业务表在同一数据库，沿用现有备份流程。
- 审计表可以不参与核心业务恢复，但备份时不得导致数据库不一致。
- 恢复旧备份后，首次启动迁移重新创建管理员和审计结构。
- 清理审计只删除超过保留期的行，不影响用户和任务。

### 12.3 日志和指标

- 管理 API 和普通 API 日志都带 request id。
- 不记录 Cookie、Authorization、密码和请求体。
- 审计写库失败必须记录错误并继续处理业务请求。
- 总览接口在自托管目标数据量下 P95 目标低于 500ms；超出时先优化索引/聚合，
  不允许让后台拖慢业务 API。

## 13. 分阶段实施

### 阶段 0：CLI Go/Cobra 基础（L）

依赖：无。

交付：

- 删除 Python CLI。
- Go module、Cobra 命令树、配置、HTTP 客户端、JSON/错误/退出码。
- 稳定请求头和命令标识。
- 旧命令只保留一版隐藏兼容。
- Skill 和 README 更新。

验收：

- `go test ./...`、`go vet ./...`。
- 真实服务器创建、查询、完成、移动、删除通过。
- 服务端能看到 CLI 请求头。

### 阶段 1：服务端可观测性和迁移基础（L）

依赖：阶段 0 的请求头契约。

交付：

- 迁移执行器改造。
- `users.instance_role` 和管理员回填。
- `audit_events`、`admin_sessions`。
- request id、请求状态、错误码响应头。
- 审计中间件和保留期清理。

验收：

- 新旧 SQLite 迁移通过。
- 审计记录有 route/status/error/command/device，无敏感正文。
- 非 CLI 请求兼容。

### 阶段 2：管理后台认证与只读 API（M/L）

依赖：阶段 1。

交付：

- 管理员登录/会话/退出。
- CSRF、Cookie、安全响应头。
- overview、users、user detail、cli-invocations、meta/filters API。
- API 文档和契约测试。

验收：

- 普通用户 403。
- CSRF、限流、过期会话通过。
- 种子数据统计准确。

### 阶段 3：React 管理后台（L）

依赖：阶段 2。

交付：

- Vite/React/TypeScript/pnpm 工程。
- 登录、总览、用户、CLI 调用、用户详情页面。
- 图表、筛选、分页、URL 状态、空态/错误态/加载态。
- `go:embed` 和 Docker 多阶段构建。
- 服务端二进制改名 `qinghui-server`。

验收：

- 单二进制部署，无 Node 运行时。
- Playwright 主路径通过。
- 浏览器刷新、401、403、429 和网络错误可恢复。

### 阶段 4：设备授权登录（L）

依赖：阶段 0、阶段 2 可复用的认证基础。

交付：

- `device_auth_requests` 和三个设备授权 API。
- `/device` 公共确认页。
- CLI `auth login begin/finish/status`。
- Skill 首次使用流程。
- 配置文件原子写入和 origin 绑定。

验收：

- 链接在手机尺寸页面可完成登录。
- token 只返回一次，CLI 自动写配置。
- 过期、重复消费、限流和错误码通过。

### 阶段 5：加固、文档和发布（M）

依赖：阶段 1～4。

交付：

- 全量 Go/React/Playwright 测试。
- Docker 和本地构建文档。
- 安全评审和保留期演练。
- 更新 API、数据模型、用户系统、README、Skill、Roadmap、Delivery。
- 真实服务器和 Android 同步验收记录。

验收：

- 完整 Definition of Done 通过。

## 14. Definition of Done

- 生产发布仍然只有一个 `qinghui-server` 二进制、一个数据库和一个监听端口。
- 管理后台是 React SPA，构建时嵌入 Go，生产不依赖 Node。
- 普通用户不能访问管理 API。
- 管理登录使用安全 Cookie 和 CSRF，不放 token 到 localStorage。
- 总览能显示注册、活跃、CLI 调用、失败率和延迟。
- 用户列表和详情能按真实数据分页、搜索、筛选。
- CLI 调用列表能看到稳定命令、设备、状态、错误码、耗时和 request id。
- 审计不包含任务标题、备注、请求体、查询串、密码或 token。
- 首个管理员和已有实例升级路径可重复验证。
- CLI 首次登录可以通过设备授权链接完成，并自动写入配置。
- CLI 创建的任务能被 Android 同步读取。
- `go test ./...`、`go vet ./...`、前端 lint/typecheck/test/build、Playwright 和 Docker build 通过。
- README、Skill、API、数据模型、用户系统、运维和交付文档同步更新。
- 未完成的动作和平台能力明确列为未验证，不把计划写成已完成。

## 15. 风险与开放决策

| 风险/决策 | 影响 | 建议 |
| --- | --- | --- |
| 首个用户自动成为管理员 | 公网抢注会获得实例管理权 | 沿用现有“首个用户接管默认工作区”的部署信任模型；文档要求初始化后关闭注册或限制入口 |
| 审计写入增加数据库写放大 | 高频 API 可能增加延迟 | 第一阶段同步 best-effort；按实测改成有界批量队列 |
| MySQL/SQLite 聚合差异 | 总览数字不一致 | 保存 `occurred_date`，服务端统一时区；双数据库集成测试 |
| CLI 请求头可伪造 | 统计可被污染 | 只作为观测标签，不参与鉴权；长度和枚举校验 |
| 管理员 Cookie 与 Bearer 并存 | 两套会话撤销路径 | 修改密码同时撤销两套会话；统一测试 |
| 已有实例管理员回填 | 选错管理员会造成权限问题 | 优先默认工作区 owner，其次最早用户；记录迁移日志并提供后续人工改角色能力 |
| 设备授权页链接被转发 | 误批准其他设备 | 短过期、一次性用户码、显示请求设备名、限流、确认页可拒绝 |
| 外部 URL 推导错误 | 手机打不开确认链接 | 默认使用请求公开地址；复杂反代显式设置 `QINGHUI_PUBLIC_URL` |
| 管理后台无 MFA | 管理员账号被盗风险 | 第一版依赖强密码、HTTPS、限流和反向代理；后续补 TOTP |
| 前端依赖升级快 | 构建漂移 | 锁定精确版本、提交 pnpm lockfile、CI 跑 typecheck/test/build |
| 服务端二进制改名 | 旧运维脚本受影响 | 发布说明中单独标注，API 和客户端地址不变 |
| 网络失败未到达服务端 | 后台看不到 | 明确口径；如未来需要，CLI 可上报本地失败事件，但必须做签名/去重/隐私评审 |

需要产品确认的默认值：

1. 第一个注册用户自动成为实例管理员。
2. 审计默认保留 30 天。
3. 管理后台第一版只读，不做禁用用户和撤销会话。
4. `client_kind` 首期只保证新 CLI 准确，Android/HarmonyOS/iOS 后续补请求头。
5. 设备授权登录在阶段 4 交付，不阻塞只读后台第一阶段上线。

## 16. 文档更新清单

- 新增 `docs/ADMIN_CONSOLE.md`：管理员使用说明、页面、筛选和审计口径。
- 新增 `docs/ADMIN_API.md` 或 OpenAPI 文件：管理 API 和设备授权 API。
- 更新 `docs/API.md`：request id、审计请求头、设备授权接口。
- 更新 `docs/DATA_MODEL.md`：管理员、后台会话、审计事件、设备授权请求。
- 更新 `docs/USER_SYSTEM.md`：实例管理员、后台登录、会话撤销。
- 更新 `server/README.md`：二进制改名、构建、数据库迁移、管理后台入口。
- 更新 `README.md`：管理后台能力、运行和部署入口。
- 更新 `.agents/skills/qinghui-tasks/SKILL.md`：Go/Cobra 命令、设备登录、服务器地址询问。
- 更新 `docs/ROADMAP.md` 和 `docs/DELIVERY.md`：实际完成状态、构建、测试和验收证据。
- 更新 `AGENTS.md`：CLI 不再是零第三方依赖的 Python 工具；新增审计/管理后台边界。
