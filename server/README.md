# 清辉清单服务器

单用户、个人工作区的清辉清单后端。Android 客户端和 Agent CLI 共用这一套
REST/sync API；Web 管理端仍是后续能力。默认部署使用 FastAPI + MySQL 8.4，测试使用
内存 SQLite。

## 能力

- Bearer token 鉴权；token 只从服务端环境变量读取，不写入仓库。
- 任务 CRUD、完成、移动、软删除、检查项、提醒、标签、重复规则。
- `/v1/sync/pull`、`/v1/sync/push` 增量同步；mutation 幂等。
- `/v1/agent/commands` 接收自然语言，供 CLI 和 Agent 使用。
- 项目、分类、文件夹、看板列的只读元数据与默认种子；独立 CRUD 仍是后续接口。
- Healthcheck 和 Docker Compose 部署说明。

## 本地启动

```bash
cd server
cp .env.example .env
# 修改 .env 中两个密码和 QINGHUI_API_TOKEN
docker compose up -d --build
curl http://127.0.0.1:8080/health
```

不要把 `server/.env` 提交到 Git。

不通过 Docker 的 SQLite 开发模式：

```bash
cd server
export QINGHUI_DATABASE_URL="sqlite:///./data/qinghui.db"
export QINGHUI_API_TOKEN="dev-only-long-random-token"
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
PYTHONPATH=. .venv/bin/uvicorn app.main:create_app --factory --reload
```

## 测试

```bash
PYTHONPATH=server python3 -m unittest discover -s server/tests -v
```

测试覆盖鉴权、任务 CRUD、版本冲突、标签复用、同步幂等、pull 和 Agent 快速录入。

## API

完整契约见 [`docs/API.md`](../docs/API.md)。最小调用：

```bash
TOKEN="你的 QINGHUI_API_TOKEN"
curl -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"title":"交周报","dueDate":"2026-11-14","dueTime":"15:00"}' \
  http://127.0.0.1:8080/v1/tasks
```

## 安全与运维

- 生产环境必须放在 HTTPS 反向代理之后，只暴露 API，不直接暴露 MySQL。
- `QINGHUI_API_TOKEN` 应至少 32 字节随机值，例如 `openssl rand -hex 32`。
- 定期备份 MySQL volume，并在另一台机器演练恢复。
- 当前 API 是单用户模型；`workspaceId` 已保留，多用户/共享清单需后续迁移。
- 当前首次启动由 SQLAlchemy 建表。修改既有表结构前必须新增版本化迁移，
  不要依赖 `create_all` 自动改表；当前启动会创建 `schema_migrations` 并执行
  `pinned` 的首条迁移。
