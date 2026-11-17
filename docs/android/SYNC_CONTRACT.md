# Android 双设备 HTTP 同步契约

审计日期：2026-11-17
分支：`android`
基线：`49c0724`

本文件记录 Android 侧维护的可重复 HTTP 同步验收夹具。它不是 Android UI 功能，
也不改变任务、通知、备份或 SQLite schema；用途是给 Harmony M9、Android 后续同步
回归和服务器联调提供同一套可执行的协议样本。

## 1. 产出

| 文件 | 作用 |
| --- | --- |
| `tools/testdata/sync-contract/v1.json` | 版本化契约：合成 fixture、请求步骤、断言、已知差异 |
| `tools/sync-contract-runner/` | Go 测试执行器，启动真实 `httpapi.New`、临时 SQLite 和随机端口 |
| `docs/android/evidence/sync-contract/report.json` | 第二次干净运行的脱敏证据 |
| `docs/android/evidence/sync-contract/report-run-1.json` | 第一次干净运行的脱敏证据 |

契约只包含合成账号、固定 deviceId、合成任务/筛选器 ID 和中文夹具文案。运行时账号、
密码、token、session 和临时数据库均由执行器生成或创建；报告会脱敏 token、密码、
session 和邮箱，不写入 Authorization 头或服务器日志。

## 2. 运行方式

执行器是独立 Go 模块，不需要生产 MySQL、真实 token 或开发者私人服务器：

```bash
cd tools/sync-contract-runner
go test -count=1 -run TestSyncContract -v
```

执行器模块路径必须保留 `github.com/qinghui/tasks-server/...` 前缀，否则 Go 的
`internal` 包导入规则会拒绝访问仓库内服务端实现；不要把模块改名为独立组织路径。

默认报告写到：

```text
../../docs/android/evidence/sync-contract/report.json
```

第二次干净运行可用不同报告名保留两次证据：

```bash
go test -count=1 -run TestSyncContract -v \
  -args -report ../../docs/android/evidence/sync-contract/report-run-1.json
go test -count=1 -run TestSyncContract -v
```

失败清理回归：

```bash
go test -count=1 -run TestRunContractCleansUpAfterFailure -v
```

服务端门禁仍按仓库约定执行：

```bash
(cd server && go test ./... && go vet ./...)
```

## 3. 隔离与清理

- 服务：`httptest.NewServer(httpapi.New(...))`，监听 `127.0.0.1` 随机端口。
- 数据库：`os.MkdirTemp` 下的临时 SQLite 文件，每次运行重新迁移。
- 账号：每次运行生成两个合成账号，邮箱域名为 `example.invalid`。
- 设备：`android_contract_a`、`android_contract_b` 固定不变。
- 结束：关闭 HTTP server、关闭 SQLite handle、删除临时目录，并检查数据库文件和目录
  均不存在。
- 失败：`RunContract` 使用 `defer` 执行同一套清理；`TestRunContractCleansUpAfterFailure`
  专门验证失败路径也会关闭服务并删除临时数据。
- 证据：不保存原始服务器日志；请求体中的密码和响应中的 token/session/email 统一脱敏。

## 4. 契约结构

`v1.json` 顶层字段：

| 字段 | 说明 |
| --- | --- |
| `schemaVersion` / `contractVersion` | 契约结构和业务版本，当前均为 `1` |
| `apiVersion` | HTTP API 版本，当前为 `v1` |
| `runtime` | 执行环境声明：临时 SQLite、随机端口、合成账号、清理方式 |
| `fixtures` | 合成任务、筛选器、deviceId 和 mutationId |
| `scenarios` | 按顺序执行的 HTTP 步骤 |
| `knownDeviations` | 文档与当前实现仍有差异、但已被明确记录的行为 |
| `implementationNotes` | Harmony 实现时必须知道的当前语义 |

步骤字段：

| 字段 | 说明 |
| --- | --- |
| `method` / `path` | HTTP 方法与 `/v1` 路径，可含 `${fixtures.task.id}` 占位符 |
| `auth` | 捕获变量名，例如 `tokenA`；执行器解析为 Bearer token |
| `headers` | 至少带 `X-Device-Id`，值来自 `fixtures.deviceA/deviceB` |
| `body` | 请求体；支持 `${fixtures.*}` 与 `${runtime.*}` 占位符 |
| `capture` | 从响应 JSON 捕获变量，例如 `revision`、`entities[0].version` |
| `expect` | 状态、错误码、字段相等、类型、长度、数组包含、对象 keys、时间非空等断言 |

执行器支持的标准库断言类型：

`status`、`errorCode`、`equals`、`notEquals`、`exists`、`missing`、`null`、
`notNull`、`type`、`length`、`arrayContains`、`arrayItemsHaveKeys`、`keys`、
`nonEmpty`、`greaterThan`、`headerEquals`、`headerExists`。

契约不把动态 token、session、服务器时间戳或服务器生成 revision 写成固定期望值。
请求中的时间戳是合成输入；响应中的 revision/version 先捕获再比较，或只断言
“递增/不变”语义。

## 5. 覆盖矩阵

最近一次干净运行：`9/9` 场景、`32/32` 步骤通过，清理四项均为 `true`。

| 场景 | 步骤 | 覆盖点 |
| --- | ---: | --- |
| `1-register-me-revision` | 2 | 首个合成账号接管 `ws_default`、`GET /v1/me`、scope 和 revision |
| `2-create-and-idempotent-retry` | 2 | 设备 A sync push 创建任务；同 `mutationId` 重试返回 `duplicates` 且 revision 不变 |
| `3-device-b-pull` | 3 | 设备 B 登录、从 `sinceRevision=0` 拉到同一任务字段、游标后无重复变更 |
| `4-stale-base-version-conflict` | 4 | 设备 B 基于 version 更新；设备 A 旧 `baseVersion` 得到 `409 CONFLICT`；远端版本保留；冲突不推进 revision |
| `5-delete-tombstone` | 3 | 设备 B 删除写 tombstone；设备 A pull 收到 `delete` 和 `deletedAt`；普通详情 404 |
| `6-metadata-shape` | 2 | 项目、分类、嵌套标签、筛选器字段形状；看板列实际字段名为 `kanbanStatuses` |
| `7-filter-merge-and-tombstone` | 5 | 新 `updatedAt` 合并、旧写入忽略、删除 tombstone、旧恢复不能复活、metadata 隐藏 tombstone |
| `8-revoke-and-workspace-isolation` | 5 | 第二个账号独立工作区；跨工作区任务 404；退出后 401；Bearer challenge |
| `9-failure-paths` | 6 | 错误密码 401、无会话 401、跨工作区 404、账号 B metadata/pull 不含账号 A 数据 |

## 6. 与 API 文档的差异

### 已记录的未修复差异

1. `POST /v1/sync/push` 的 409 响应：`docs/API.md` 示例包含 `revision` 和
   `conflicts[]`，当前实际只有：

   ```json
   {"error":{"code":"CONFLICT","message":"Task version is stale"}}
   ```

   文档本身已注明逐条 `conflicts` 回传是后续能力，因此契约只强制
   `409 + CONFLICT`，并在 `knownDeviations` 保留实际信封。Harmony M9 不能依赖
   `conflicts[].serverEntity`，收到 409 后应保留本地 dirty entity 并重新 pull。

2. `task.updatedBy`：文档请求示例写成设备 ID，当前 sync push 实际写入 `"api"`；
   deviceId 记录在同步 oplog。契约不把 `updatedBy` 当设备身份，Harmony 也不应
   用它判断来源设备。

### 本轮兼容性修复

`POST /v1/filters/sync` 更新已有筛选器时，原实现使用 GORM `Save`，会覆盖客户端
传入的 `updatedAt`，导致“按 updatedAt 合并”和 tombstone 排序失真。本轮改为显式
`UpdateColumns` 写入 `name`、`criteria_json`、`version`、`updated_at` 和
`deleted_at`，保留客户端时间；新增 Go 回归：

`TestFilterSyncPreservesUpdatedAtAndTombstone`。

### 当前实现语义提示

- `sync/push` 的 `baseRevision` 当前不参与冲突判定；冲突只按每个 mutation 的
  `baseVersion` 校验。
- `sync/pull` 的 `revision` 是本次返回最后一页的 revision；`hasMore=true` 时它是
  下一页游标，不应假定等于工作区最新 revision。
- `filters/sync` 在传入 `updatedAt` 早于当前记录时忽略写入；version 高于当前值时
  采用传入值，否则服务端递增。
- `metadata` 的看板列字段名是 `kanbanStatuses`，不是 `kanbanColumns`。
- 软删任务后 `GET /tasks/{id}` 返回 404，但 `sync/pull` 仍返回 `delete` 操作和带
  `deletedAt` 的 entity。

## 7. Harmony M9 接入建议

1. 直接读取 `tools/testdata/sync-contract/v1.json`，把 `fixtures` 映射到测试账号和
   两个稳定 deviceId；每次运行重新生成合成账号，不持久化 token。
2. 实现顺序按 `scenarios` 执行；先 pull `sinceRevision=0`，按 revision 应用 change，
   保存 `revision` 作为下一次游标。
3. push 时保留 `mutationId`、`baseVersion` 和 `deviceId`；重试必须复用同一
   `mutationId`。收到 409 后保留本地 dirty 数据，重新 pull/GET 服务端版本后再合并。
4. 删除只应用 tombstone，不物理删除；保留 `deletedAt` 和递增后的 version。
5. metadata 按当前字段名解析，尤其使用 `kanbanStatuses` 和项目下嵌套的 `tags`。
6. filters 同步保留客户端 `updatedAt`；旧写入不能覆盖新记录，删除后旧恢复不能复活
   tombstone。
7. 401 清除本机会话；跨工作区 404 与不存在资源统一处理，不根据错误 message 做逻辑。
8. 契约中的 `knownDeviations` 要作为客户端兼容策略输入，而不是测试失败后临时放宽。

## 8. 残余缺口

- 执行器使用真实 HTTP handler，但不启动 `cmd/qinghui` 独立进程，因此没有覆盖
  `.env` 加载、信号关闭、HTTP server 超时和操作系统端口冲突恢复。
- 只使用临时 SQLite，不覆盖生产 MySQL 的连接池、迁移锁和大小写差异。
- 未注入网络超时、断网、服务端 500、重复请求跨进程崩溃等故障；这些属于后续
  Harmony/Android 客户端同步重试测试。
- 冲突响应的 `revision`/`conflicts[]` 仍未实现；需要服务器负责人批准后再补兼容性
  响应，不在本夹具中伪造。
- 契约验证的是协议和服务器状态，不替代 Android/Harmony 真机上的 UI、通知和后台
  调度验收。
- 未使用真实 TLS、反向代理、限流或生产账号；生产部署仍需单独安全验收。

## 9. 验收记录

- `server/go test ./...`：通过。
- `server/go vet ./...`：通过。
- `tools/sync-contract-runner/go test -count=1 -run TestSyncContract -v`：第一次通过，
  `9/9` 场景、`32/32` 步骤。
- 同一命令第二次通过，报告覆盖 `report.json`；第一次报告保留为
  `report-run-1.json`。
- `TestRunContractCleansUpAfterFailure`：通过，失败路径同样关闭 server、关闭数据库、
  删除临时数据库和目录。
- 报告脱敏检查：不含 token 变量、Bearer Authorization 值、真实邮箱、开发机绝对路径
  或 loopback 地址。
