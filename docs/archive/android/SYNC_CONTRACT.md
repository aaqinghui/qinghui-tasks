# Android 双设备 HTTP 同步契约

审计日期：2026-11-17
当前主线：`main`（历史审计记录来自迁移前的 `android` 分支）
基线：`cea3a12`（双设备夹具），服务端冲突修复：`c10dc93`

本文件记录 Android 侧维护的可重复 HTTP 同步验收夹具。它不是 Android UI 功能，
也不改变任务、通知、备份或 SQLite schema；用途是给 Harmony M9、Android 后续同步
回归和服务器联调提供同一套可执行的协议样本。

## 分类的跨端同步（1.7.8）

`HttpSyncClient` 读取工作区 metadata。服务端声明 `categoryWrites` 时，`HttpCategorySync` 使用稳定分类 ID、服务端版本和幂等写入标识同步名称、颜色、图标及删除时间。收到回执后只更新与发送时相同的本地记录，期间的新编辑留给下一次同步。旧服务端继续提供可读取的分类。本机保存的主题、字号和上次打开的主页按设备生效。协议及删除记录格式见[共享 API](../../API.md)。

1.7.8（41）在独立安卓模拟器中将已有分类改名，鸿蒙 0.2.2（4）拉取后显示新名称和相同 ID。鸿蒙管理页新建另一分类，安卓同步后显示在管理页。两端使用同一隔离工作区，安卓控件树留在本包归档的 `evidence/category-from-harmony.xml`。

## 清单状态与标签 tombstone（2026-11-29）

清单名称、颜色和归档状态共用 `POST /v1/projects`、`PATCH /v1/projects/{id}` 和 organizer 回执。
Android 的归档入口不再只写本机 `SharedPreferences`，而是通过 `OrganizerRepository.saveProject`
写 organizer 快照并保存展示状态；远端 organizer 变更通过 `projectOverlay` 回填颜色和归档。

标签删除使用 organizer `tag` 数据中的 `deleted: true`，保留稳定 ID、版本和所属清单。
`OrganizerRepository.hideTag` 不再只设置本地 hidden，`HttpOrganizerSync` 会发送 tombstone；
远端 tombstone 会从任务和侧栏标签中消失。协议见[共享接口](../../API.md#标签同步与删除)。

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
| `knownDeviations` | 文档与当前实现仍有差异、但已被明确记录的行为；当前为空 |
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
| `4-stale-base-version-conflict` | 4 | 设备 B 基于 version 更新；设备 A 旧 `baseVersion` 得到 `409 CONFLICT`，响应含 revision、首个冲突和服务端 Task DTO；远端版本保留；冲突不推进 revision |
| `5-delete-tombstone` | 3 | 设备 B 删除写 tombstone；设备 A pull 收到 `delete` 和 `deletedAt`；普通详情 404 |
| `6-metadata-shape` | 2 | 项目、分类、嵌套标签、筛选器字段形状；看板列实际字段名为 `kanbanStatuses` |
| `7-filter-merge-and-tombstone` | 5 | 新 `updatedAt` 合并、旧写入忽略、删除 tombstone、旧恢复不能复活、metadata 隐藏 tombstone |
| `8-revoke-and-workspace-isolation` | 5 | 第二个账号独立工作区；跨工作区任务 404；退出后 401；Bearer challenge |
| `9-failure-paths` | 6 | 错误密码 401、无会话 401、跨工作区 404、账号 B metadata/pull 不含账号 A 数据 |

## 6. 已收敛差异与当前语义

### 409 冲突信封

`POST /v1/sync/push` 在版本冲突时保持 `409 + error.code=CONFLICT`，并返回当前
工作区 revision、触发冲突的 mutation 和服务端当前任务：

```json
{
  "error": { "code": "CONFLICT", "message": "Task version is stale" },
  "revision": 45,
  "conflicts": [
    {
      "mutationId": "mutation_contract_stale_a_0001",
      "entityType": "task",
      "entityId": "task_contract_0001",
      "serverEntity": {
        "id": "task_contract_0001",
        "workspaceId": "ws_default",
        "version": 2,
        "updatedBy": "android_contract_b",
        "...": "与正常 push/pull 相同的 Task DTO"
      }
    }
  ]
}
```

- `revision` 是冲突请求回滚后的当前工作区 revision；冲突不推进它。
- 当前批内遇到第一个冲突即停止，`conflicts` 固定只含这一项，长度不会为 0；
  同一请求中冲突点之后的 mutation 没有执行。客户端应重新 pull 后再合并/重放。
- 冲突在事务中返回，不写任务、oplog、mutation receipt，也不静默覆盖本地。
- `serverEntity` 与正常 push 的 `entities[]`、pull 的 `changes[].entity` 使用同一
  Task DTO 生成逻辑，且只来自当前工作区；客户端不要用 `error.message` 做判断。

### updatedBy

sync push 成功写入任务时，`task.updatedBy` 按以下顺序取值：

1. `payload.deviceId`；
2. 若为空，使用 `X-Device-Id`；
3. 两者都为空时使用稳定占位值 `unknown`。

设备 ID 会 trim，最长 64 字节；超长时返回 `400 VALIDATION`。`updatedBy` 只表示
最近写入来源，不是鉴权凭据。普通任务 CRUD 和 Agent 写入行为不变。

### baseRevision

`sync/push` 的 `baseRevision` 当前仍只作为请求元数据，不参与冲突判定，也不构成
workspace revision 乐观锁。冲突只按每个 mutation 的 `baseVersion` 与服务端实体
`version` 比较。客户端不能因为 `baseRevision` 较新就跳过 pull，也不能把它当
“整批任务已被服务端接受”的证明。

### 当前实现语义提示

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
   `mutationId`。收到 409 后保留本地 dirty 数据；可用 `conflicts[0].serverEntity`
   和 `revision` 辅助合并，但当前只返回第一个冲突，仍必须重新 pull 覆盖批内后续
   变更，再决定重试或提示冲突。
4. 删除只应用 tombstone，不物理删除；保留 `deletedAt` 和递增后的 version。
5. metadata 按当前字段名解析，尤其使用 `kanbanStatuses` 和项目下嵌套的 `tags`。
6. filters 同步保留客户端 `updatedAt`；旧写入不能覆盖新记录，删除后旧恢复不能复活
   tombstone。
7. 401 清除本机会话；跨工作区 404 与不存在资源统一处理，不根据错误 message 做逻辑。
8. 当前契约 `knownDeviations` 为空；后续新增差异必须继续作为客户端兼容策略输入，
   不能靠修改错误文案或临时放宽测试通过。

## 8. 残余缺口

- 执行器使用真实 HTTP handler，但不启动 `cmd/qinghui` 独立进程，因此没有覆盖
  `.env` 加载、信号关闭、HTTP server 超时和操作系统端口冲突恢复。
- 只使用临时 SQLite，不覆盖生产 MySQL 的连接池、迁移锁和大小写差异。
- 未注入网络超时、断网、服务端 500、重复请求跨进程崩溃等故障；这些属于后续
  Harmony/Android 客户端同步重试测试。
- 冲突信封一次只返回批内第一个冲突，未提供批内后续冲突的定位信息；客户端仍需
  重新 pull。`baseRevision` 尚未升级为 workspace revision 乐观锁。
- 契约验证的是协议和服务器状态，不替代 Android/Harmony 真机上的 UI、通知和后台
  调度验收。
- 未使用真实 TLS、反向代理、限流或生产账号；生产部署仍需单独安全验收。

## 9. 验收记录

- `server/go test ./...`：通过。
- `server/go vet ./...`：通过。
- 新增 `TestSyncPushConflictEnvelopeAndDeviceSource`：覆盖 409 信封、Task DTO 全量
  形状、payload 优先于 header、冲突不推进 revision/oplog/receipt；同时覆盖
  `TestSyncPushDeviceFallback` 的 `unknown` 回退。
- `tools/sync-contract-runner/go test -count=1 -run TestSyncContract -v`：第一次通过，
  `9/9` 场景、`32/32` 步骤。
- 同一命令第二次通过，报告覆盖 `report.json`；第一次报告保留为
  `report-run-1.json`。
- `TestRunContractCleansUpAfterFailure`：通过，失败路径同样关闭 server、关闭数据库、
  删除临时数据库和目录。
- 报告脱敏检查：不含 token 变量、Bearer Authorization 值、真实邮箱、开发机绝对路径
  或 loopback 地址。
