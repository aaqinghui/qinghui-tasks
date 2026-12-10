# 清辉清单管理后台与 CLI 可观测性

本文是已实现版本的使用、开发和接手说明。完整调研和边界分析见
[`archive/ADMIN_CONSOLE_PLAN.md`](archive/ADMIN_CONSOLE_PLAN.md)。

## 1. 交付形态

生产环境只有一个 Go 服务、一个数据库、一个监听端口和一个部署包：

```text
qinghui-server
  ├── /v1/*                  App / CLI API
  ├── /admin/api/v1/*        管理 JSON API
  ├── /admin/*               React 管理后台
  ├── /device                CLI 设备授权页
  └── 同一个数据库
```

React 源码在 `web/admin/`，构建产物输出到 `server/internal/adminui/dist/`，
通过 `go:embed` 进入 Go 二进制。生产环境不需要 Node，也不运行第二个 Go 服务。

服务端二进制原名 `qinghui`，与 CLI 同名。现在构建产物使用 `qinghui-server`，
CLI 保持 `qinghui`，避免同机部署冲突。

## 2. 功能

管理后台第一版是只读运行监控：

- 总览：注册总数、新增、活跃、禁用、CLI 调用、成功率、P50/P95、活跃设备。
- 注册趋势和 CLI 调用趋势。
- 用户列表：邮箱、名称、角色、状态、工作区、注册时间、最后登录、任务数、调用数。
- 用户详情：最近会话、最近 CLI 调用。
- CLI 调用审计：用户、设备、命令、客户端版本、状态码、错误码、耗时、request ID。
- 按日期、用户、设备、命令、状态和错误码筛选，服务端分页。
- `/device` 设备授权页：邮箱密码登录成功即批准 CLI 设备，不需要额外确认按钮。

第一版没有禁用账号、撤销会话、改角色和删除审计的写接口。后续增加这些动作时，
必须新增操作审计、二次确认和最后一个管理员保护，不能直接开放无审计写操作。

## 3. 数据库

主分支当前 schema 为 6；本功能在最新主干上新增 schema 7，所有变更为加法：

### users

新增：

```text
instance_role VARCHAR(16) NOT NULL DEFAULT 'user'  -- user | admin
```

- 全新安装的首个注册用户为 `admin`。
- 已有实例启动时如果没有管理员，优先提升默认工作区 owner，否则提升最早用户。
- `workspace_members.role` 语义不变，仍然只表示工作区成员角色。
- 服务端拒绝普通用户使用管理员接口；注册请求不能自行指定管理员角色。

### admin_sessions

```text
id, user_id, token_hash, csrf_token_hash, expires_at, last_used_at,
revoked_at, created_at, user_agent
```

Cookie 名 `qh_admin_session`，HttpOnly、SameSite=Strict、Path=/admin，
HTTPS 时 Secure。管理 Cookie 不能访问 `/v1/*`。

### audit_events

```text
id, request_id, occurred_at, occurred_date, user_id, workspace_id,
session_id, client_kind, client_version, command, method, route,
status_code, error_code, duration_ms, device_id, idempotency_key_hash
```

- `route` 保存路由模板，例如 `POST /v1/agent/commands`，不保存真实任务 ID。
- 不保存任务标题、备注、自然语言原文、请求体、查询串、密码、token、Cookie 或原始 IP。
- 幂等键只保存 SHA-256 哈希。
- 默认保留 30 天，后台每小时分批清理过期记录。
- 审计写库失败只记录服务端错误，不改变业务响应。

### device_auth_requests

```text
id, device_code_hash, user_code_hash, client_kind, device_id, device_name,
created_at, expires_at, approved_at, approved_user_id, consumed_at,
last_polled_at, poll_interval_seconds
```

设备码和用户码使用服务端密钥 HMAC-SHA-256 保存；默认 10 分钟过期、单次消费。
登录成功后 CLI 创建普通 `auth_sessions` 会话。

迁移必须覆盖全新 SQLite、版本 4→7、版本 6→7、MySQL 8 升级和重复启动。

## 4. 设备授权登录

```text
AI 读取 Skill
  → qinghui auth status --json
  → 无服务器地址时询问用户
  → qinghui auth login begin --server https://tasks.example.com --json
  → AI 把 verificationUri 发给用户
  → 用户手机浏览器登录
  → qinghui auth login finish --json
  → token 原子写入 0600 配置文件
```

接口：

```text
POST /v1/auth/device/start
POST /v1/auth/device/approve
POST /v1/auth/device/token
GET  /device
```

`approve` 使用现有邮箱密码登录；登录成功就是授权，不额外增加确认动作。token
只在 CLI 的 `token` 轮询响应中返回一次，不进入 URL、日志或浏览器本地存储。

## 5. 管理 API

所有管理接口位于 `/admin/api/v1`，使用独立管理 Cookie：

```text
POST /auth/login
GET  /auth/session
POST /auth/logout
GET  /overview?from=YYYY-MM-DD&to=YYYY-MM-DD
GET  /users?query=&status=&role=&page=&pageSize=
GET  /users/{id}
GET  /cli-invocations?from=&to=&userId=&deviceId=&command=&status=&errorCode=&page=&pageSize=
GET  /meta/filters
```

- 分页参数为 `page` / `pageSize`，默认 `1/20`，最大 `100`。
- 总览日期最多 90 天，日期按实例时区解释。
- 普通用户访问管理接口返回 403。
- 管理写请求要求 `X-CSRF-Token`，登录除外的非 GET 操作由同源 Cookie 会话保护。
- 管理 API 响应带 `X-Request-Id`，错误体包含稳定 `code`、`message` 和 `requestId`。

## 6. CLI 请求契约

CLI 使用 Go + Cobra，命令按命名空间组织：

```text
auth:     login / register / status / whoami / logout / change-password
task:     add / list / show / edit / done / move / delete
metadata: list / projects / categories / tags / filters
config:   show / path
doctor
version
completion
```

每次请求带：

```text
User-Agent: qinghui-cli/<version>
X-Qinghui-Client: cli
X-Qinghui-Version: <version>
X-Qinghui-Command: task.add
X-Request-Id: req_...
X-Device-Id: feishu-agent-prod
```

当前主干新增的 `deadlineDate` 已同步到 CLI 的 `Task` DTO，`task add/edit`
支持 `--deadline` 和编辑时的 `--clear-deadline`；主干新增的项目、分类、标签
tombstone 与计划同步接口不需要改变现有任务 CLI 命令语义。

`task add` 的自然语言模式和结构化模式不能混用；结构化模式必须带 `--title`。
`--dry-run` 在结构化模式只做客户端预览，不写入。`--idempotency-key` 同时用于自然语言
请求体和服务端创建头，重放返回同一任务并标记 `replayed: true`。

JSON 成功结果写 stdout，提示和诊断写 stderr。错误退出码：

```text
0 成功  1 未知  2 参数  3 未登录  4 不存在
5 冲突  6 限流  7 网络/超时  8 服务端校验
```

配置最小只需 `QINGHUI_API_URL`；token 由设备登录自动保存。支持显式
`--env-file`，不自动读取当前目录 `.env`。配置文件权限 0600，token 与 origin 绑定。

## 7. 构建与运行

```bash
# CLI
cd tools/qinghui-cli
go test ./...
go build -trimpath -ldflags="-s -w -X main.version=0.3.1" -o bin/qinghui ./cmd/qinghui

# 前端
cd web/admin
pnpm install --frozen-lockfile
pnpm typecheck
pnpm test
pnpm build:embed

# 服务端（构建前先完成前端 build）
cd server
go test ./...
go vet ./...
go build -trimpath -ldflags="-s -w" -o bin/qinghui-server ./cmd/qinghui
```

Docker 从仓库根目录使用根级 `Dockerfile` 构建：Node 阶段构建 React，Go 阶段嵌入
前端并编译 `qinghui-server`，运行阶段只复制服务端二进制。

可选服务端变量：

```text
QINGHUI_ADMIN_SESSION_HOURS=12    管理后台会话时长
QINGHUI_AUDIT_RETENTION_DAYS=30   审计保留天数
QINGHUI_PUBLIC_URL=...            反向代理下设备登录链接的公开根地址
```

## 8. 验收

已执行的真实链路：

```text
临时 SQLite + 真实 Go 服务
  → 首个用户注册为管理员
  → CLI 设备登录 begin/approve/finish
  → CLI task add（自然语言和结构化预览）
  → audit_events 记录 task.add / task.list / auth.*
  → 管理后台登录、总览、用户列表、CLI 调用列表
  → Playwright 登录与页面切换
```

Go、CLI、前端单测和前端生产构建是提交门禁的一部分。本批还执行了
`go test -race ./...`、macOS 本地构建和 Linux/amd64 静态交叉构建。
管理后台的真实浏览器验收需要
独立服务端和测试管理员账号；不能把源码接线或单测通过当成设备验收。

## 9. 已知边界

- 管理后台只审计已到达服务端的请求；完全断网的 CLI 调用不可见。
- Android/HarmonyOS/iOS 目前还没有发送 `X-Qinghui-*` 客户端标签，客户端筛选首期只
  准确覆盖新 CLI。
- 管理后台第一版没有 2FA；部署时必须使用 HTTPS、强密码、登录限流和反向代理保护。
- 设备登录链接适合公网 HTTPS 或用户可访问的实例地址；纯内网场景需要 VPN 或隧道。
- 服务端二进制改名会影响旧运维脚本，但不更改 API 路径和客户端服务器地址。
