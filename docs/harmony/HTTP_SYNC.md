# HarmonyOS 清辉服务器同步

## 1. 范围

M9 在 HarmonyOS 客户端接入清辉服务器账号、会话、HTTP revision 同步、筛选器和冲突处理。
M16 增加 `WorkSchedulerExtensionAbility` 后台增量同步；它复用同一账号、会话、
revision、冲突规则和 `SyncEngine`，不改变任务、重复、提醒和外部日历协议。
外部日历使用同一会话与服务器，但数据落在独立缓存；代理提醒的系统真实触发仍以
设备控制名单为准。

## 2. 模块

| 模块 | 职责 |
| --- | --- |
| `data/AuthFormLogic.ets` | 服务器 URL、邮箱、密码字节长度、注册显示名称和错误文案 |
| `data/HttpSettingsStore.ets` | 服务器、稳定设备 ID、设备名、账号展示信息、revision、最近同步时间和可读摘要 |
| `data/SecureSessionStore.ets` | 通过 `@kit.AssetStoreKit` 保存和读取会话令牌 |
| `data/HttpSyncClient.ets` | `@kit.NetworkKit` 请求、超时、401/409 和协议错误分类 |
| `data/TaskHttpMapper.ets` | 本地 `Task` 与服务器 Task DTO 双向映射 |
| `data/SyncCursorLogic.ets` | pull 游标、变更去重、稳定 mutationId 和 dirty 判定 |
| `data/SyncConflictLogic.ets` | 远端应用决策、冲突快照、字段差异和本机/远端选择 |
| `data/SyncEngine.ets` | metadata → pull → push → filters → metadata 编排及账号切换 |
| `data/BackgroundSyncPolicy.ets` | 稳定 workId、2 小时周期、网络与注册/取消决策 |
| `data/SyncProcessLock.ets` | 前后台跨进程同步文件锁 |
| `data/SyncRunCoordinator.ets` | 进程内并发同步合并 |
| `data/ExternalCalendarCache.ets` | 外部日历独立 RDB；账号清理由 SyncEngine 调用 |
| `workscheduler/BackgroundSyncAbility.ets` | 延迟任务回调、无页面同步与执行槽释放 |
| `workscheduler/BackgroundSyncScheduler.ets` | WorkScheduler 注册、取消和状态查询 |
| `pages/SyncSettingsPage.ets` | 登录/注册、账号卡片、同步状态和冲突面板 |

## 3. 安全会话

- 会话令牌只写入 `@kit.AssetStoreKit`，别名固定为 `qinghui_http_session_v1`。
- 令牌不写入 Preferences、SQLite、日志、测试夹具或截图。
- Preferences 只保存服务器地址、稳定 `deviceId`、设备名、账号展示信息、认证标记和
  `lastRevision`。
- Asset Store 读取失败返回可恢复错误，不清本地任务；401 才清除安全会话。
- 账号资料和偏好文件可在设备上检查，但不应包含 Bearer Token。

## 4. Schema v4

任务表新增：

```text
server_version INTEGER NOT NULL DEFAULT 0
server_revision INTEGER NOT NULL DEFAULT 0
updated_by TEXT NOT NULL DEFAULT ''
conflict_json TEXT NOT NULL DEFAULT ''
```

筛选器表新增本地推送脏标记：

```text
dirty INTEGER NOT NULL DEFAULT 1
```

迁移支持全新安装、v1→v4、v2→v4 和 v3→v4。旧任务、筛选器、提醒、检查项、重复规则、
结束时间、URL、项目和分类均保留。服务端版本保存在 `server_version`，本地编辑继续递增
`version`；push 的 `baseVersion` 使用 `server_version`，不会用远端版本覆盖尚未推送的
本地编辑。

## 5. 同步协议

一次手动或前台同步按以下顺序执行：

1. `GET /v1/metadata` 合并项目、分类、标签和筛选器。
2. `POST /v1/sync/pull` 从 `lastRevision` 开始循环，直到 `hasMore=false`。
3. 逐条应用 task change；按 revision + entityType + entityId 去重。
4. `POST /v1/sync/push` 只推 `dirty=1 AND conflict_json=''` 的任务。
5. `POST /v1/filters/sync` 只推本机 `dirty=1` 的筛选器，并合并返回 tombstone。
6. 再取一次 metadata，确保项目和标签最终一致。

push 成功后会立即采用响应 revision 推进本地游标，避免下一次同步重复处理自己的
写回回声。

决定性约束：

- pull 页最多 50 页；revision 不前进时立即停止，避免无限循环。
- 网络错误只得到一次可重试失败，不自动无限重试。
- 任务 mutationId 由任务 ID、本地版本、更新时间和服务器版本确定；同一待推送状态重启后
  保持稳定，网络超时后重试可触发服务端幂等。
- push 成功要求服务端返回 entity 版本；缺少版本时保留 dirty，不静默清理。
- push 响应丢失后，pull 到 `updatedBy=deviceId` 且版本不高于本地版本的回声时按自身确认
  处理；若期间又有本地编辑，则保留 dirty。
- 409 保存当前 revision 和 `serverEntity` 到 `conflict_json`，本地 dirty 不清理。
- 401 清除安全会话并显示重新登录，本地任务、筛选器和冲突快照不删除。
- 401 同时取消 WorkScheduler 工作，避免继续以失效会话唤醒。
- 跨工作区 404 按不存在处理，不把资源存在性暴露给用户。

### 跨设备的任务分类

`SyncEngine` 从 `/v1/metadata` 读取 `categoryWrites`，服务器声明支持后，`CategorySync` 按稳定 ID 比较活动分类、删除记录和本地修改，用 organizer 版本及幂等键写回，核对回执后合并。再次编辑或切换账号时，旧回执不能清掉新修改。旧服务端继续走兼容读取，未上传的自定义分类保存在本机。外观、字号、最后打开的任务主页由设备偏好保存。

设备验收从两端的「管理 → 分类」进入，在同一工作区验证了安卓改名后鸿蒙读回、鸿蒙新建后安卓读回。两次写入及管理页的实际结果见[鸿蒙 0.2.2 集中验证记录](ARKUI_INTERACTIONS.md#022-集中验证记录)。

### 标签 tombstone 与清单状态

标签删除不再从 `organizer_entities` 物理删除。`TaskRepository.deleteTag` 保留
`{projectId,name,color,deleted:true}` 快照和待发送 mutation，同时清理任务引用；
服务器回执后保留 tombstone，`OrganizerStore.writeMetadata` 会移除本地活动标签。
远端 tombstone 到达时，任务和侧栏都不再显示该标签。

清单 `ProjectOrganizerData` 可携带 `name`、`color` 和 `archived`。归档/恢复、改名和
改色都通过同一项目快照写入；旧客户端只发送名称时，服务端保留颜色和归档状态。
`upsertSyncProject` 与 `OrganizerStore.writeMetadata` 把回执状态写回本地 `projects` 表。
metadata 构造项目时直接保留 `color`，不能使用默认色回填服务端颜色。若本地项目仍有
待同步 organizer mutation，metadata 的颜色和归档只作为冲突快照保存，不覆盖本地展示状态。

## 6. 冲突

冲突状态显示任务标题、本机/远端版本和字段差异。

- 保留本机：采用冲突快照的服务器版本作为新的 `serverVersion`，本地版本继续递增，随后
  重新 push。
- 采用远端：用冲突快照替换本机任务，清除 dirty 和 conflict，随后继续同步。
- 未解决冲突不参与 push，也不会被后续 pull 静默覆盖。

## 7. 账号切换与退出

- 切换账号前先尝试同步旧账号。
- 风险确认使用共享 `accountSync` 规则：网络失败、冲突、dirty 任务或 organizer
  待发队列任一存在时，两端进入同一确认层；文案、按钮和进度提示也读取同一版本。
- 旧账号同步失败、仍有 dirty 或存在未解决冲突时，先返回风险确认，本机数据保持不变。
  用户取消则结束操作；用户确认“仍然切换”后才清理本机旧账号数据并启用新账号。
- 同步完成且无冲突后，才登录新账号、清理旧账号本机任务/筛选器/元数据和外部日历缓存，
  取消旧账号后台工作，重置 revision，并为新账号重新登记后台工作。
- 会话已失效时无法同步旧账号，但仍允许用户确认风险后切换，避免旧服务器永久下线时死锁。
- 退出登录同样先尝试同步；成功后清理本机旧账号任务、外部日历缓存和会话。同步失败时
  显示“旧账号无法同步”确认，确认后才强制退出并清空本机旧账号数据。
- 清理本机旧账号后立即对代理提醒执行一次对账，避免旧账号提醒残留到新账号或退出后。
- 登录或重启后先恢复账号卡片、成功摘要和 `lastRevision`，再从保存的 revision 继续增量拉取。
- 账号身份卡、切换/退出动作行、服务器与自动同步卡、同步摘要分区显示。两个账号动作都从左侧开始。
- `SyncCursorLogic.syncSummaryText` 从终态、拉取数、推送数和冲突数生成持久摘要，统一显示“同步完成：服务器拉取 N、推送 N”。页面不再用 revision 文案代替用户可理解的同步结果。

## 8. 自动同步与后台工作

同步设置新增“自动同步”开关，默认开启。开启后，登录成功、应用重启恢复账号或用户
重新开启开关时登记 WorkScheduler；关闭开关、退出、401 或工作区切换时取消。

调度参数：

- workId `91001`；
- ability `QinghuiBackgroundSyncAbility`；
- 重复周期 2 小时，API 26 文档要求不少于 2 小时；
- 网络条件 `NETWORK_TYPE_ANY`；
- `isPersisted=true`，重启后可由系统恢复；
- 由系统择机执行，不保证准时。

后台回调不加载页面，直接读取会话与 `lastRevision`，然后调用同一个
`SyncEngine.syncNow(false)`。进程内请求合并，跨进程用文件锁互斥；未取得锁的一方
直接跳过。一次唤醒只尝试一次，失败不立即循环；dirty、outbox 和冲突保留在本机。
正常结束后用 `stopWork(work, false)` 释放执行槽但不删除周期任务。

## 9. 验收

纯逻辑和映射由 Hypium 覆盖：

```bash
cd harmony
./scripts/verify-behavior-vectors.sh
hvigorw test --mode module -p product=default \
  -p module=entry@default --no-daemon
python3 scripts/verify-work-scheduler.py
```

数据库迁移：

```bash
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export QH_HDC_TARGET=127.0.0.1:15556
python3 scripts/verify-database-lifecycle.py
```

构建、签名和安装：

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export DEVECO_SDK_HOME="$HOME/install/command-line-tools/sdk"
export QH_HDC_TARGET=127.0.0.1:15556
./scripts/build-sign-install.sh
```

## 10. 已知限制

- 前台回到应用会尝试一次非阻塞自动同步；后台唤醒由系统延迟调度，不保证准时。
- Form Kit 和桌面卡片不在本波；外部日历见 `EXTERNAL_CALENDAR.md`。
- 当前验收使用临时 SQLite 服务、随机合成账号和模拟器反向端口，不使用生产数据。
- 代理提醒的真实触发仍受模拟器系统控制名单限制，不计为本波完成项。
- WorkScheduler 已在 API 26 模拟器的独立 `:workScheduler` 进程真实触发；厂商真机的
  省电策略和长期配额仍需单独验收。
- JSON 备份导入不调用服务器。导入任务以 `dirty=1`、`serverVersion=0` 写入，
  筛选器以 dirty 写入；下一次前台/手动同步才按 revision、push 和冲突规则处理。

## 清单名称、颜色与归档

在「管理 → 清单 → 编辑」中，名称和所选颜色在一次本地事务中保存；归档/恢复也进入
同一项目 organizer 快照。`ProjectOrganizerData` 可携带 `name`、`color` 和 `archived`，
服务器回执会更新本地 `projects` 表。旧版客户端只发送名称时，服务端保留已有颜色和
归档状态。`GET /v1/metadata` 与 organizer 变更返回同一组展示字段。

RDB v11 给 `projects` 增加 `color` 和 `color_custom`。旧版记录初始使用默认品牌蓝。已有清单的归档状态、更新时间和同步队列保留。升级在同一事务中逐列检查，重试保留已存颜色。备份继续使用现有 `projects[].color`，恢复只补缺失 ID。旧备份缺少颜色时沿用默认色。

## 创建时间与清单排序

RDB v12 为任务增加 `created_at`，单位为 UTC epoch 毫秒。本机新建任务和套用清单模板时记录创建时间。编辑、完成和重复实例投影继承原值。HTTP 按 ISO-8601 交换 `createdAt`；服务器首次接收任务时生成自己的创建时间，鸿蒙收到实体或回执后采用服务端值。

v11 记录升级后，若同一任务有带 `createdAt` 的服务端冲突快照，迁移从该快照恢复。其他旧记录的创建时间记为 0，按创建时间降序时排在已知时间之后，再按日程日期、时间和 ID 排序。备份 v1 需要非空 ISO 字符串，因此用 `1970-01-01T00:00:00.000Z` 表示未知，鸿蒙重新导入时恢复为 0。旧鸿蒙版本曾用更新时间生成备份的创建时间字段，这类已导出的值无法区分来源。

## 统一备份字段

JSON 备份同时输出统一 `organizer: [{kind,id,data}]` 与兼容字段
`dayPlans/listTemplates/boardColumns: [{id,data}]`。导入优先合并 `organizer`，再合并旧字段
并按 `(kind,id)` 去重；S3 合并程序重建统一字段，避免 Android 与 HarmonyOS 互相覆盖。
