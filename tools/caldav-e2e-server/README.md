# 本地 CalDAV 验收夹具

该目录提供一个零第三方依赖的 Python CalDAV 测试服务，仅供仓库内端到端验收使用。

## 能力

- Basic Auth，账号和密码由启动参数注入，不写入数据库或日志；
- `current-user-principal` 与 `calendar-home-set` 发现；
- `PROPFIND`、`REPORT calendar-query`、`REPORT calendar-multiget`、`GET`；
- 多子日历、`getetag`、`getctag`、`supported-calendar-component-set`；
- 合成 `VEVENT`、全天事件、每日重复和单次改期；
- SQLite 临时数据库、随机端口和随机事件 UID；
- `/__fixture/*` 管理端用于测试中追加事件和读取计数，需要独立随机管理令牌。

## 启动

```bash
python3 tools/caldav-e2e-server/server.py \
  --db /tmp/qh-caldav-fixture.db \
  --user fixture-user \
  --password fixture-password \
  --admin-token fixture-admin-token \
  --today 2026-11-18 \
  --request-log /tmp/qh-caldav-requests.jsonl
```

服务启动后向 stdout 输出一行 `QH_CALDAV_READY` JSON，包含实际监听地址和日历根路径。
收到 `SIGINT`/`SIGTERM` 后关闭。

## 边界

- 这是协议夹具，不是通用 CalDAV 服务端；不提供写入、ACL、VTIMEZONE 展开或同步令牌。
- 只绑定 `127.0.0.1`，不得用于生产环境或公网。
- 请求日志只记录方法、路径、状态、Depth 和认证是否通过，不记录 Authorization。
