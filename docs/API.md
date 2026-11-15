# 清辉清单 HTTP API 设计

Base URL：`https://<host>/v1`  
Content-Type：`application/json`  
鉴权：`Authorization: Bearer <token>`  
设备：`X-Device-Id: <stable-device-id>`  
Schema：`X-Schema-Version: 1`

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

`VALIDATION`、`UNAUTHORIZED`、`FORBIDDEN`、`NOT_FOUND`、`CONFLICT`、
`REVISION_MISMATCH`、`RATE_LIMITED`、`INTERNAL`。

HTTP 状态：400/401/403/404/409/429/500。客户端不得根据 `message` 做逻辑判断。

## 2. 认证

### POST `/auth/token`

用于生成个人 token（密码只用于首次登录，不用于每次 CLI 调用）。

```json
{
  "username": "liuyahui",
  "password": "***",
  "tokenName": "codex-cli",
  "scopes": ["tasks:read", "tasks:write", "sync"]
}
```

```json
{
  "token": "qh_pat_...",
  "tokenId": "pat_...",
  "expiresAt": "2027-01-01T00:00:00Z"
}
```

生产环境必须 TLS；密码/token 不写日志。

### GET `/me`

返回用户、workspace、设备列表和 scopes。

### DELETE `/auth/token/{tokenId}`

吊销 token。

## 3. CRUD

### 任务

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/tasks` | `projectId`, `from`, `to`, `completed`, `q`, `limit`, `cursor` |
| GET | `/tasks/{id}` | 单任务详情 |
| POST | `/tasks` | 新建 |
| PATCH | `/tasks/{id}` | 部分更新，必须带 `If-Match` 或 `version` |
| POST | `/tasks/{id}/complete` | `{ "completed": true }` |
| POST | `/tasks/{id}/move` | `{ "projectId": "..." }` |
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
| GET/POST | `/projects` |
| GET/PATCH/DELETE | `/projects/{id}` |
| GET/POST | `/folders` |
| GET/PATCH/DELETE | `/folders/{id}` |
| GET/POST | `/categories` |
| GET/PATCH/DELETE | `/categories/{id}` |
| GET/POST | `/projects/{id}/tags` |
| GET/PATCH/DELETE | `/projects/{id}/tags/{tagId}` |
| GET/PUT | `/projects/{id}/kanban-columns` |
| POST | `/v1/filters/sync`（按 `updatedAt`/`version` 合并命名筛选器，返回 tombstone 状态） |

### 查询

`GET /tasks?from=2026-11-01&to=2026-11-30&includeCompleted=true`
返回 `occurrences`，重复任务按查询区间展开；每个 occurrence 带
`taskId`、`occurrenceDate`、`isRepeated`。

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

`sinceRevision=0` 返回全量快照或分页快照；响应大小有上限，`hasMore=true`
时客户端带 `nextCursor` 继续拉取。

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
- `baseVersion` 不等于服务端 `version` 时冲突。
- 服务端在单事务中写实体、oplog、mutation receipt 和 workspace revision。
- 删除写 tombstone，`entity.version` 递增。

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
- `GET /version`：需鉴权，返回 schema 和 server build。
- `GET /openapi.json`：只在开发环境公开；生产可按需关闭。

## 7. 兼容策略

- URL 主版本升级才允许破坏性变更；新增字段向后兼容。
- 客户端忽略未知字段，未知枚举值降级为默认并记录一次警告。
- 旧客户端至少兼容一个大版本；弃用字段先标记，再发布移除版本。
- 任何字段语义变化必须更新本文、客户端 DTO 和服务端迁移。
