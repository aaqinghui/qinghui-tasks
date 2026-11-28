# 清辉清单服务器

多用户、个人工作区的 Go 后端。Android 客户端、CLI 和 Agent 通过账号会话共用
同一套 REST/sync API；每个用户的数据隔离在独立工作区。默认部署使用 Go + MySQL 8.4，
开发和测试可使用 SQLite。

## 能力

- 会话 Bearer 鉴权、任务 CRUD、完成、移动、软删除、检查项、提醒、标签和重复规则。
- 邮箱注册/登录、bcrypt 密码、可撤销的 30 天会话 Token、修改密码和登录限流。
- `/v1/sync/pull`、`/v1/sync/push` 增量同步与 mutation 幂等。
- `/v1/agent/commands` 自然语言快速录入。
- 项目、分类、文件夹、看板列和筛选器元数据；支持清单颜色/归档状态、分类与标签
  tombstone、每日计划、清单模板和自定义看板列同步。
- ICS / WebCal 与通用 CalDAV 外部日历订阅。
- 外部日程只读存储、RRULE/RDATE/EXDATE/例外日程按查询窗口动态展开。
- MySQL/SQLite 自动建表与 `schema_migrations` 版本记录。

## 环境变量

| 变量 | 说明 |
| --- | --- |
| `QINGHUI_SECRET_KEY` | 必填，外部日历 URL/凭据加密密钥 |
| `QINGHUI_DATABASE_URL` | `mysql://user:pass@host/db` 或 `sqlite:///./data/qinghui.db` |
| `QINGHUI_WORKSPACE_ID` | 默认 `ws_default` |
| `QINGHUI_TIMEZONE` | 默认 `Asia/Shanghai` |
| `QINGHUI_ALLOW_REGISTRATION` | 是否允许已有服务器继续开放注册；首次注册始终可接管默认工作区 |
| `QINGHUI_SESSION_DAYS` | 登录会话有效期，默认 30 天 |
| `QINGHUI_EXTERNAL_SYNC_SECONDS` | 外部日历后台刷新间隔，默认 900 秒 |
| `QINGHUI_EXTERNAL_SYNC_ON_BOOT` | 启动时是否立即刷新外部日历 |

`.env` 由程序在 `server/` 目录启动时读取；Docker Compose 通过 `env_file` 注入。

## Docker 启动

```bash
cd server
cp .env.example .env
# 修改两个数据库密码和 QINGHUI_SECRET_KEY
docker compose up -d --build
curl http://127.0.0.1:8080/health
```

## 本地 SQLite

```bash
cd server
export QINGHUI_DATABASE_URL="sqlite:///./data/qinghui.db"
export QINGHUI_SECRET_KEY="dev-only-secret-key"
export QINGHUI_ALLOW_REGISTRATION=true
go run ./cmd/qinghui
```

## 测试与检查

```bash
cd server
go test ./...
go vet ./...
```

测试覆盖鉴权、任务生命周期、父子循环、版本冲突、同步幂等、筛选器、清单状态、
分类/标签 tombstone、自然语言录入，以及 ICS 订阅、重复日程改期和全天日程展开。

## 外部日历

首次使用先注册。响应中的 `token` 是登录会话令牌，只在注册/登录响应中返回一次：

```bash
TOKEN="$(
  curl -sS -X POST \
  -H "Content-Type: application/json" \
  -d '{"email":"owner@example.com","password":"a-long-password","displayName":"Owner"}' \
  http://127.0.0.1:8080/v1/auth/register |
  python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])'
)"

curl -X POST \
  -H "Content-Type: application/json" \
  -d '{"email":"owner@example.com","password":"a-long-password"}' \
  http://127.0.0.1:8080/v1/auth/login
```

新增订阅：

```bash
curl -X POST \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"kind":"ics","name":"项目日历","url":"https://example.com/feed.ics"}' \
  http://127.0.0.1:8080/v1/external-calendars
```

CalDAV 使用同一入口，`kind` 改为 `caldav`，并提供 `url`、`username`、`password`。
服务器加密保存订阅 URL 和应用专用密码；密码不返回给客户端，URL 只在已鉴权响应中解密。
连接器先通过 `calendar-query` 枚举对象，再用 `calendar-multiget` 分批读取 ICS，
可兼容飞书 CalDAV 不支持在 query 中返回 `calendar-data`、以及 ETag 格式不规范的实现。

查询某个时间窗口内的展开日程：

```bash
curl -H "Authorization: Bearer $TOKEN" \
  "http://127.0.0.1:8080/v1/external-events?from=2026-11-01&to=2026-11-30"
```

## 安全与运维

- 生产环境必须放在 HTTPS 反向代理之后，只暴露 API，不直接暴露 MySQL。
- `QINGHUI_SECRET_KEY` 使用独立的随机值；会话 Token 只保存 SHA-256 哈希。
- 对公网开放注册时，应在反向代理增加 IP/速率限制；不需要新用户时关闭 `QINGHUI_ALLOW_REGISTRATION`。
- 从 0.11.x 升级会先把四个元数据表的单列 `id` 主键迁移为 `(workspace_id, id)`，再启动服务；升级前先备份数据库。
- 定期备份 MySQL volume，并在另一台机器演练恢复。
- 从旧 Python 服务迁移前先完整备份数据库；Go 服务会补齐 `schema_migrations` 和
  外部日历表，但不会自动回滚旧服务写入的数据。
- 外部日历可能包含私人日程。服务器日志不记录原始 URL、用户名、密码或日程正文。
- CalDAV/ICS 请求限制响应体大小、连接时间和总超时，并支持 HTTP 基本认证。
