# 清辉清单服务器

单用户、个人工作区的 Go 后端。Android 客户端、CLI 和 Agent 共用同一套
REST/sync API。默认部署使用 Go + MySQL 8.4，开发和测试可使用 SQLite。

## 能力

- Bearer Token 鉴权、任务 CRUD、完成、移动、软删除、检查项、提醒、标签和重复规则。
- `/v1/sync/pull`、`/v1/sync/push` 增量同步与 mutation 幂等。
- `/v1/agent/commands` 自然语言快速录入。
- 项目、分类、文件夹、看板列和筛选器元数据。
- ICS / WebCal 与通用 CalDAV 外部日历订阅。
- 外部日程只读存储、RRULE/RDATE/EXDATE/例外日程按查询窗口动态展开。
- MySQL/SQLite 自动建表与 `schema_migrations` 版本记录。

## 环境变量

| 变量 | 说明 |
| --- | --- |
| `QINGHUI_API_TOKEN` | 必填，至少使用 32 字节随机值 |
| `QINGHUI_SECRET_KEY` | 外部日历凭据加密密钥；未设置时回退到 API Token |
| `QINGHUI_DATABASE_URL` | `mysql://user:pass@host/db` 或 `sqlite:///./data/qinghui.db` |
| `QINGHUI_WORKSPACE_ID` | 默认 `ws_default` |
| `QINGHUI_TIMEZONE` | 默认 `Asia/Shanghai` |
| `QINGHUI_EXTERNAL_SYNC_SECONDS` | 外部日历后台刷新间隔，默认 900 秒 |
| `QINGHUI_EXTERNAL_SYNC_ON_BOOT` | 启动时是否立即刷新外部日历 |

`.env` 由程序在 `server/` 目录启动时读取；Docker Compose 通过 `env_file` 注入。

## Docker 启动

```bash
cd server
cp .env.example .env
# 修改两个数据库密码、API Token 和 SECRET_KEY
docker compose up -d --build
curl http://127.0.0.1:8080/health
```

## 本地 SQLite

```bash
cd server
export QINGHUI_DATABASE_URL="sqlite:///./data/qinghui.db"
export QINGHUI_API_TOKEN="dev-only-long-random-token"
export QINGHUI_SECRET_KEY="dev-only-secret-key"
go run ./cmd/qinghui
```

## 测试与检查

```bash
cd server
go test ./...
go vet ./...
```

测试覆盖鉴权、任务生命周期、父子循环、版本冲突、同步幂等、筛选器、自然语言录入，
以及 ICS 订阅、重复日程改期和全天日程展开。

## 外部日历

新增订阅：

```bash
curl -X POST \
  -H "Authorization: Bearer $QINGHUI_API_TOKEN" \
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
curl -H "Authorization: Bearer $QINGHUI_API_TOKEN" \
  "http://127.0.0.1:8080/v1/external-events?from=2026-11-01&to=2026-11-30"
```

## 安全与运维

- 生产环境必须放在 HTTPS 反向代理之后，只暴露 API，不直接暴露 MySQL。
- API Token 和 `QINGHUI_SECRET_KEY` 使用不同的随机值。
- 定期备份 MySQL volume，并在另一台机器演练恢复。
- 从旧 Python 服务迁移前先完整备份数据库；Go 服务会补齐 `schema_migrations` 和
  外部日历表，但不会自动回滚旧服务写入的数据。
- 外部日历可能包含私人日程。服务器日志不记录原始 URL、用户名、密码或日程正文。
- CalDAV/ICS 请求限制响应体大小、连接时间和总超时，并支持 HTTP 基本认证。
