# 同步系统集成与收口

## Flutter 文件夹同步

同账号、同工作区的客户端先读取[能力声明](API.md#文件夹与清单归属)，再按父子依赖发送文件夹、清单和任务。离线编辑与待发送记录在同一个 SQLite 事务提交。发生超时会保留已尝试的请求，新编辑另起一条记录。仅移动清单时，旧服务端不接收该变更，也不消耗清单版本。

删除尚未确认时，界面和备份按根目录展示子项，数据库保留原归属。冲突可在同步与备份页选择采用服务端或保留本地。只有本地归属发生变化时，保留本地归属仍会接受对方的清单改名。服务端确认删除后，同步客户端才永久清空本地引用。

联合验证使用 `./scripts/check-all.sh integration`，包括两个数据库的层级、移动、改名、折叠、删除、冲突重传与同时改名。运行 `./scripts/check-all.sh server` 可验证旧端过滤、回执表升级和 HTTP 契约。

## 历史背景

当前 Flutter 同步实现与验证见 [架构](ARCHITECTURE.md) 和 [迁移状态](MIGRATION_STATUS.md)。下文为历史原生协议基线，涉及旧端实现和 S3 的描述不代表 Flutter 已支持。

本文记录清辉清单 2026-11-29 同步专项的范围、现状、协议变更、兼容边界和验收标准。
它是本批实现的共同契约；具体字段以 `docs/API.md` 和 `docs/reference/legacy/DATA_MODEL.md` 为准。

## 回执与并发编辑

同步开始后再次修改分类或筛选器，新编辑仍须保留，未被该次回执确认的修改继续待同步。Android 整表待同步标记只能在确认读取时的快照仍匹配后清理，S3 合并也须先核对。鸿蒙按行合并时在写入语句内复核更新时间和版本。任务拉取的整页进度见 [HTTP 协议](API.md#post-syncpull)。失败后可重试，不改变退出、返回或备份格式。

## 1. 目标与用户经历

同一个账号在多台 Android、HarmonyOS 设备上操作时，应看到同一组任务和可见元数据：

- 从任一设备新建、改名、改色、归档或恢复清单，另一台设备同步后看到相同名称、颜色和归档状态。
- 从任一设备删除标签，另一台设备同步后不再显示该标签；旧设备不能把已删除标签复活。
- 从任一设备创建、改名或删除分类，另一台设备同步后看到相同分类和 tombstone 结果。
- 计划、模板和自定义看板列只在一个独立 `organizer` 协议中表达，手动备份和 S3 不丢这些数据。
- 离线编辑可以重试；冲突保留明确结果，不静默覆盖。
- 外观、字号、通知、完成策略和当前主页仍是设备本地偏好。底栏顺序及模式属于独立的「主导航」分组，默认关闭，授权后与当前目标交换。

允许不同的只有底层机制：Android 任务与元数据使用 SQLite（SharedPreferences 仅保留本地待同步标记和设置），HarmonyOS 使用 `RelationalStore`，服务器使用关系数据库。可见结构、状态和业务结果必须一致。

## 2. 审计结论

| 数据域 | 结论 | 本批动作 |
| --- | --- | --- |
| 任务核心字段、检查项、提醒时间、重复规则、父子任务、置顶、排序 | 已通过 HTTP revision 同步 | 保持并回归 |
| 截止日 `deadlineDate` | 服务端实现已合入 `main` 分支线 | 补能力检查 |
| 最近删除恢复 `restore` | 服务端实现已合入 `main` 分支线 | 补能力检查 |
| 清单创建与改名 | 已同步 | 保持 |
| 清单颜色 | 仅 metadata 读取，缺写协议 | 并入清单状态写入 |
| 清单归档 | 仅本机修改，可能被 metadata 覆盖 | 并入清单状态写入 |
| 分类 | 客户端已接线，依赖 `categoryWrites` | 由服务端能力声明覆盖 |
| 标签新建/改名 | 已同步 | 保持 |
| 标签删除 | 无 tombstone，可能在其他设备复活 | 新增标签 tombstone |
| 命名筛选器 | 已有独立合并与 tombstone | 保持并回归 |
| 看板列、今天计划、清单模板 | organizer 协议已接入 | 保持并回归 |
| 手动 JSON 备份 | 两端统一 `organizer`，兼容旧字段 | 已修复，保持回归 |
| S3 | 已读写统一 organizer，并按 `updatedAt` 合并（2026-12-10 修复） | 保持 S3/HTTP 字段往返测试 |
| 思源（已移除） | 不再参与同步；旧任务/清单/分类/标签数据保留在本机 | 由 S3、HTTP 与本地备份承担完整路径 |
| 外部日历 | 独立只读领域 | 不并入任务或 organizer |
| 底栏显示与顺序 | [主导航独立授权](MAIN_NAVIGATION_PROGRESS.md) | 支持 HTTP、S3、WebDAV，个人备份单独选入 |
| 主题、字号、完成策略、主页 | 设备本地设计 | 不上传 |

## 3. 协议变更

### 3.1 清单状态

`POST /v1/projects` 和 `PATCH /v1/projects/{id}` 继续使用稳定 ID、`baseVersion`、
`mutationId` 和 `updatedAt`。请求可携带：

```json
{
  "name": "阅读计划",
  "color": "#4772FA",
  "archived": false,
  "mutationId": "project-state-001",
  "baseVersion": 2,
  "updatedAt": 1790000000000,
  "updatedBy": "device-A"
}
```

同名、同色、同归档状态且基版本正确时不增加版本。回执和 organizer 变更都返回当前
名称、颜色、归档状态、版本与修改时间。旧客户端只发送名称时，颜色和归档保持服务端现值。

### 3.2 标签删除

organizer 的 `tag` 数据增加可选 `deleted` 布尔值：

```json
{
  "projectId": "inbox",
  "name": "发票",
  "color": "#123456",
  "deleted": true
}
```

删除只更新 tombstone、版本和 `deleted_at`，不物理清理。活动 metadata 不返回已删除标签；
`GET /v1/organizer/changes` 返回删除后的实体供新旧变更游标合并。旧客户端省略
`deleted` 时按 `false` 处理。

### 3.3 备份与 S3

备份 v1 同时写出：

- 统一 `organizer` 数组：`[{kind,id,data}]`。
- 兼容字段 `dayPlans`、`listTemplates`、`boardColumns`：`[{id,data}]`。

读取时合并两组数据并按 `(kind,id)` 去重。S3 必须携带本机 organizer 并保留远端已有
条目，写回后不能抹掉其他设备创建的计划、模板或看板列。S3 判断任务内容是否相同只比较
用户可见字段，`localVersion`、`updatedBy`、server revision 和冲突快照不参与，避免同步
元数据造成假冲突。

### 3.4 S3 自动同步

Android 与 HarmonyOS 的 S3 设置都提供“自动同步”开关，按 remote scope 持久化，默认开启。
自动同步只选一个 transport：HTTP 已登录且 HTTP 自动同步开启时走 HTTP；否则若 S3 配置
完整（Endpoint、Bucket、Access Key 和加密密钥齐全）且 S3 自动同步开启，则走 S3。
两者都不满足时取消后台任务；S3 配置不完整不登记。已登录但会话缺失时不回退 S3。
保留服务器地址但未登录、且 HTTP 会话未配置时，Android 前台与后台都暂停 S3 自动同步，
手动同步仍按设置执行，避免同一个开关在前后台表现不同。

HarmonyOS 的前台启动、回到前台和任务变更复用同一判定；手动保存、清除或切换 S3 开关
会重新登记或取消 WorkScheduler。后台与手动 S3 同步共用跨进程锁，动作都是完整的
拉取、合并和条件写回。

## 4. 兼容与迁移

- 旧服务端未声明 `categoryWrites` 时，分类继续只在本机保留；新服务端声明后自动补传。
- 旧客户端不认识的清单 `color`/`archived` 字段忽略，仅更新名称。
- 旧客户端不认识的标签 `deleted` 字段按未删除处理；新客户端收到 tombstone 后隐藏。
- 旧备份只有一种 organizer 表达时，两端均可读取；新备份同时写两种表达。
- 不新增设备本地可见偏好到服务器。

### 4.1 本批审计补口

- 任务级 `timezone`/`allDay` 进入两端本地库和 HTTP/备份协议。新建任务取设备时区并由时间推导
  `allDay`；编辑保留原时区，改时间时更新 `allDay`；拉取采用服务端值，字段缺失时回退推导。
- 服务端 `status=cancelled` 双向映射为本地放弃状态，`completed` 始终优先，恢复后按服务端状态
  重新计算。
- 切号或退出前的待同步检测除任务和 organizer 外，还检查分类与命名筛选器是否有未确认的本地
  编辑。Android 在 SQLite `metadata_state` 中保存分类/筛选器的最小待同步标记，仅在送出的快照与回执匹配时清除；鸿蒙复用 `categories.dirty` 和 `task_filters.dirty`。
- 鸿蒙清单保留服务端 `sort`、`folderId` 和 `folders`，列表按 `sort` 再名称排序；手机端不提供
  文件夹管理入口，但备份/S3 合并保留这些字段。
- 服务端新建任务接受客户端 `createdAt`，合法 RFC3339 时使用客户端值，否则回退当前时间。

## 5. 实现与验收

### 2026-11-29 历史进度（回执规则已被本文开头的并发编辑约定取代）

- 服务端能力合并提交：`6fd401c`。
- 双端同步收口提交：`bc0d20c`。
- 服务端计划、截止日、恢复、看板列和分类能力已合入当前功能分支线。
- Android 与 HarmonyOS 的清单颜色/归档状态已接入项目同步快照。
- Android 与 HarmonyOS 的标签删除已改为 organizer tombstone。
- Android JSON 备份与 S3 已读写统一 organizer 并兼容 HarmonyOS 旧字段。
- HarmonyOS JSON 备份/S3 合并已同时写统一 organizer 和旧字段。
- 服务端 `go test ./...`、`go vet ./...` 通过；Android JVM 单测与 Debug 构建通过；
  HarmonyOS Hypium 与 HAP 构建通过。
- 待完成：部署同一服务端版本到实际测试服务器，并用 Android/HarmonyOS 两端的
  同一账号完成分类、归档和标签删除的设备端到端验收；真实 S3 服务仍需单独联调。
- 2026-11-29 审查后再修：HarmonyOS metadata 合并保留服务端清单颜色；本地项目有
  待同步 mutation 时，metadata 不覆盖归档/颜色展示状态。

### 服务端

- `server/` 从当前 `main` 合入计划、截止日、恢复、看板列和分类实现。
- 清单状态写入、标签 tombstone 和对应幂等/冲突测试。
- `go test ./...`、`go vet ./...`。

### Android

- 清单归档/改色通过 organizer 项目状态写入。
- 标签删除写入 tombstone；远端 tombstone 不再显示。
- JSON 备份和 S3 同时读写统一 organizer 与兼容字段。
- JVM 单测、Debug 构建、Lint；独立设备验证归档、删标签和备份恢复。

### HarmonyOS

- 与 Android 使用同一清单状态和标签 tombstone 规则。
- 备份导出同时写统一 organizer，导入兼容两组字段。
- Hypium 与 HAP 构建；设备验证归档、删标签和 S3/备份合并。

### 部署

- 合并后从 `main` 构建服务端，部署同一版本。
- 验证 `GET /v1/metadata` 返回 `categoryWrites: true`、清单状态字段和分类 tombstone。
- 用同一账号完成 Android 新建分类、HarmonyOS 拉取，以及反向修改。

## 6. 共享冲突判定

两端拉取任务时都调用 `QhControlPolicy.syncPullDecision`，按以下顺序得到
`ignore`、`acknowledge`、`conflict` 或 `apply`：

1. 变更 revision 不新于本机已应用 revision：忽略。
2. 本机有未推送编辑，但远端 `updatedBy` 是本机设备且远端版本不超过本地编辑计数：
   视为本机回声，直接采用远端版本并清除脏标记。
3. 本机有未推送编辑或已有冲突快照，且远端版本更新：保留冲突快照。
4. 其余情况采用远端。

Android SQLite v22 增加 `tasks.updated_by` 和 `tasks.local_version`，升级时用
`server_version` 回填本地版本；HarmonyOS 已有同义字段。冲突界面按
`control-policy.json` 的 `syncConflictFields` 显示标题、备注、日期、截止日、
优先级、手动顺序、完成状态、检查项、提醒和标签的字段级差异，两端都不静默覆盖。

## 7. 边界

本批不增加项目文件夹的手机端管理入口，不把外部日历写入任务表，不把设备外观偏好上传。
旧版思源同步已移除，不再读写插件文件；任务、清单、分类、标签和看板数据以 HTTP
同步、JSON 备份和 S3 为完整路径。
