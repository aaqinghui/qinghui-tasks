# 清辉清单 HTTP API 设计

Base URL：`https://<host>/v1`  
Content-Type：`application/json`  
鉴权：`Authorization: Bearer <token>`  
设备：`X-Device-Id: <stable-device-id>`  
Schema：`X-Schema-Version: 1` 为保留请求头；当前客户端尚未强制发送。

V1 是单用户/个人工作区 API，但数据模型保留 `workspaceId`，为后续共享清单留扩展点。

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

当前实现会返回 `VALIDATION`、`UNAUTHORIZED`、`NOT_FOUND`、`CONFLICT`、
`INVARIANT`、`INTERNAL`；`FORBIDDEN`、`REVISION_MISMATCH`、`RATE_LIMITED`
和请求级 `requestId` 是后续扩展字段，当前不能假设已经存在。

HTTP 状态：400/401/403/404/409/429/500。客户端不得根据 `message` 做逻辑判断。

## 2. 认证

当前仓库中的 FastAPI 服务使用单个服务端环境变量 Token：

```bash
QINGHUI_API_TOKEN=...
```

请求带 `Authorization: Bearer <token>`；`GET /v1/me` 返回当前 workspace、
revision 和 scope。当前还没有 `/auth/token`、多用户设备列表或 token 吊销接口，
这些是后续个人 token 数据模型落地后的能力。生产环境仍必须使用 TLS；token 不写日志。

## 3. CRUD

### 任务

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/tasks` | `projectId`, `categoryId`, `from`, `to`, `completed`, `q`, `limit` |
| GET | `/tasks/{id}` | 单任务详情 |
| POST | `/tasks` | 新建 |
| PATCH | `/tasks/{id}` | 部分更新，必须带 `version` |
| POST | `/tasks/{id}/complete` | 必须带 `version`，更新完成状态 |
| POST | `/tasks/{id}/move` | 必须带 `version`，更新清单 |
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
  "tagIds": ["weekly"],
  "source": "agent"
}
```

服务端生成 `id`、`version=1`、`revision`。客户端可用
`Idempotency-Key` 或 `mutationId` 防止重复创建。

### 元数据

| 方法 | 路径 |
| --- | --- |
| GET | `/metadata` | 读取项目、分类、文件夹、看板列和筛选器 |
| POST | `/filters/sync` | 按 `updatedAt`/`version` 合并命名筛选器，返回 tombstone 状态 |

项目、文件夹、分类、标签和看板列的独立 CRUD 接口仍是后续扩展点；当前由
`/metadata` 读取，项目/标签在创建任务时按 `projectId/tagIds/tagNames` 自动补齐。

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
- 服务端在单事务中写实体、oplog、mutation receipt 和 workspace revision。
- 删除写 tombstone，`entity.version` 递增。

当前 `/sync/push` 仍以单次请求的实体版本校验为主，`conflicts` 数组的逐条
冲突回传是下一步待完善的协议能力；客户端收到 409 时应保留本地 dirty 状态，
不要直接丢弃本地修改。

## 5. Agent 命令

### POST `/agent/commands`

面向 CLI/Skill 的稳定入口，输入自然语言或结构化命令：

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
  "warnings": []
}
```

同一命令支持结构化参数，Agent 不应依赖中文文本解析作为唯一接口：

```json
{
  "command": "create_task",
  "title": "交周报",
  "dueDate": "2026-11-14",
  "dueTime": "15:00",
  "priority": "high",
  "pinned": true,
  "projectId": "work",
  "tagIds": ["weekly"],
  "idempotencyKey": "codex-run-..."
}
```

## 6. 运维端点

- `GET /health`：仅返回 `{ "status": "ok" }`，不泄露版本/数据库信息。
- `GET /v1/me`：需鉴权，返回 workspace 与 revision。
- `GET /openapi.json`：FastAPI 默认生成；生产环境应由反向代理限制访问。

## 7. 兼容策略

- URL 主版本升级才允许破坏性变更；新增字段向后兼容。
- 客户端忽略未知字段，未知枚举值降级为默认并记录一次警告。
- 旧客户端至少兼容一个大版本；弃用字段先标记，再发布移除版本。
- 任何字段语义变化必须更新本文、客户端 DTO 和服务端迁移。
