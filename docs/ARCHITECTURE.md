# 清辉清单架构

## 跨端界面的责任边界

[双端界面基础](UI_FOUNDATION.md)定义公共规则、应用与数据、原生宿主及页面组合的职责，列出运行接入和按入口验收方法。

| 层 | 持有的状态与实现 | 消费方 |
| --- | --- | --- |
| 领域和同步 | 工作区、稳定对象标识、可写性、版本和删除。外部事件有独立缓存及只读 DTO。 | 页面将动作交给相应领域入口，服务端和各客户端共用协议。 |
| 应用导航 | 当前日程主页、选中的主分区、子页来源栈、当前只读详情。 | 搜索、列表、日历等入口发布选择，壳层决定展示位置和返回。 |
| 原生组件与动效 | 顶栏、输入、列表、菜单、抽屉、选择器、模态宿主和连续进度。 | 业务内容提供槽位、值与回调。模态宿主管遮罩和最上层返回，拖动适配器负责中断与吸附。 |
| 页面组合 | 当前业务草稿、筛选条件、局部展示和错误恢复。 | 遵循[接线目录](../design/parity/presentations.json)组合，各平台可链接真实调用者。 |

外观目录回答位置与样式，接线目录回答动作落在哪个宿主；运行中的验证回答用户能否从每个来源进入并返回。新增页按[组件指南](UI_BUILD_GUIDE.md#新页面从入口搭起)接入。三者使用同一场景名。


## 1. 设计原则

- 本地 SQLite 是客户端事实源，网络同步是异步增强。
- 领域模型不依赖 Compose、S3 SDK 或具体 HTTP 框架。
- 传输 DTO、数据库行和 UI model 分离，允许各自演进。
- 所有跨设备写入采用 revision/version + tombstone；不以整文件覆盖为主路径。
- 现有 S3 协议保持兼容，新 HTTP 协议独立版本化。

## 2. 当前 Android 分层

```text
MainActivity / MainShellState / Compose UI
        +---- DesignSystem / SettingsHome / SettingsShellHost / CompletedTasksArchiveScreen
        +---- AppPreferences (Preferences DataStore)
        +---- RetainedPageHost / CalendarMonthView / MatrixBoard / QuickAddDialog
        +---- commands/TaskCommandPlanner -> TaskCommandCoordinator
        |
        v
TaskRepository + Metadata stores
        |
        +---- AgentRuntimeHost (Pi runtime / 24 tools)
        +---- SQLite TaskDatabase
        +---- SQLite metadata tables (v22)
        +---- Keystore credential stores
        |
        v
SyncCoordinator
        |
        +---- S3SyncClient (object JSON)
        +---- ExternalCalendarSyncClient (server subscription feed)
        +---- WorkManager background sync

NotificationScheduler -> AlarmManager -> ReminderReceiver
```

安卓底栏「我的」与侧栏「设置」使用同一个 `SettingsHome`。设置子页由 `SettingsNavigationState` 保存来源和返回路径，外观、导航、日历显示等偏好由 `AppPreferences` 写入 DataStore。

### 页面怎样复用界面行为

共享目录提供主题角色和交互约定。各端的原生基础控件负责按压、焦点和触控区域。排期、阅读转编辑、搜索、导航返回等业务操作再组合这些控件，管理本次草稿和来源位置。页面传入任务及当前值，确认后仍通过现有任务命令或数据层写入。安卓可从 `QuickAddDialog` 和 `QhTaskEditor` 对 `QuickDateTimeSheet` 的两个调用入手，鸿蒙和 iOS 的对应进度见[跨端复盘](archive/UI_REVIEW_2026-11-26.md)。新入口的验收例子见[组件组合与交互](../design/parity/ANATOMY.md#shared-flows)。

### 现有优点

- 核心字段已覆盖任务、检查项、标签、重复、冲突和 tombstone。
- S3 同步已有远端快照、条件写入和失败状态。
- Go 后端、revision 同步、Go/Cobra CLI、Agent Skill、实例管理员、CLI 审计和 React
  管理后台已落地；管理后台构建产物嵌入同一个 Go 服务。
- 外观、字号、底栏和已完成策略已通过 DataStore 持久化，主题与正文一起重组。
- Android Keystore 已用于 token/secret。
- 备份格式包含跨端所需的大部分领域数据。

### 当前需要偿还的债

- `MainActivity.kt` 的结构检查入口为 `tools/android_main_activity_audit.sh`。账号、同步、
  S3、备份导入导出和冲突处理已收口到 `sync/SyncController.kt`，
  设置导航、文件 launcher、外部日历页面、同步/提醒生命周期、启动深链、侧栏
  和快捷操作/排序/删除弹层也已拆出。剩余结构债是编辑器草稿状态、快速添加/
  筛选/管理弹层。任务主页的数据发布由 `TaskScreenState`、`TaskScreenRefresh` 协调。
- `TaskDatabase.upsertAll()` 只做增量 upsert；删除标签等批量更新不会清空其它任务。
- 重复规则和自然语言解析覆盖有限，缺少系统边界测试。
- Android JVM 视觉测试覆盖部分场景。交互中间态、设备输入法和真实帧耗时需独立证据，见[测试分层](TEST_AUTOMATION.md)。
- 优化包启用 R8；验收使用独立 device-tests APK，避免目标包为测试关闭压缩。

## 3. 目标模块

```text
app/
  ui/
    shell/        # Scaffold、导航、安全区、主题
    tasks/        # 今天/收集箱/清单/编辑器
    calendar/     # 月/周/日和时间轴
    matrix/       # 四象限
    settings/     # 同步、备份、外观
  domain/
    model/        # Task、Project、Category、Reminder...
    command/      # CreateTask、CompleteTask、MoveTask...
    query/        # TodayQuery、CalendarQuery、SearchQuery
  data/
    local/        # SQLite/Room、DAO、迁移
    remote/       # S3、HTTP transports
    sync/         # outbox、merge、revision
  platform/       # 通知、文件、凭据、小组件

server/
  cmd/qinghui/       # Go 服务入口，构建为 qinghui-server
  internal/httpapi/  # 业务 API、管理 API、审计中间件、设备授权
  internal/adminui/  # React 构建产物 go:embed
  internal/store/    # GORM 模型、SQLite/MySQL 连接与迁移
  internal/external/ # ICS、CalDAV、RRULE 展开

web/admin/                  # React + TypeScript + Vite 管理后台源码
tools/qinghui-cli/          # Go + Cobra Agent/人工命令行
tools/android-device-tests/ # R8 优化包独立黑盒验收
```

## 4. 核心写路径

旧的 `pending_ops` 通用写入示意已被以下生产路径取代。查故障时依次区分本地提交、主页展示、服务器回执和下一轮重放。

| 边界 | 实际入口 | 应保持的结果 |
| --- | --- | --- |
| 保存和展示 | Android `TaskDatabase.save`、`TaskEvents`、`TaskScreenState`，鸿蒙 `TaskRepository`、`TaskChangeBus`、`Index.readTaskScreen` | 本机成功后即可展示，切换工作区后不发布旧读取。刷新失败不能反推写入失败。 |
| 待推送任务 | Android `HttpTaskPush` 在同步时将 dirty 行暂存到 `task_http_outbox`。鸿蒙 `SyncEngine` 读取 dirty 行，按操作生成稳定 mutationId，恢复意图另存。 | 重试保留同一意图，迟到回执不得确认后来的编辑。两端没有共同的 `pending_ops` 表。 |
| 拉取与冲突 | 服务端 `httpapi/sync.go` 按工作区 revision 分页。客户端在解析页后按 `syncPullDecision` 判断忽略、确认、冲突或应用。 | 只在整页成功后保存游标。Android 使用 SQLite 事务，鸿蒙逐行提交、失败重读整页。服务端 push 返回的 revision 不替代 pull 游标。 |
| 元数据 | 分类走 organizer 写入，筛选器走 `/filters/sync`，清单与看板另有 organizer 流。 | 分类与筛选器回执只确认已发送的版本。S3 使用对象 ETag 防止覆盖远端，并须另行保护本地并发编辑。 |
| 助手与 CLI | 移动端助手经本地宿主审批后调用本地存储。CLI 直接访问 HTTP 服务。 | 两条路径共享业务语义。助手操作记录、HTTP mutation 回执、CLI 幂等键分属不同边界，不能互作成功证明。 |

跨模块改动先查[同步集成](SYNC_INTEGRATION.md)、[用户系统](USER_SYSTEM.md)和[接口](API.md)，验证结果集中放在[交付记录](DELIVERY.md)。后续拆分按[路线图](ROADMAP.md)的操作场景推进。

## 5. 同步协议

### 现有

- S3：单对象 JSON + ETag 条件写。
- 外部日历：服务器持有 ICS/CalDAV 凭据；客户端只拉取标准化、只读的展开日程。

### HTTP 主链路

- 鉴权：邮箱注册/登录换取可撤销会话，`Authorization: Bearer <session-token>`。
- 隔离：会话绑定用户和工作区；所有业务查询必须带当前 `workspace_id`。
- 账号：bcrypt 密码哈希；数据库只保存会话令牌的 SHA-256 哈希。
- 标识：`X-Device-Id`，每个待推送 mutation 有 `mutationId`。
- 拉取：`POST /v1/sync/pull`，从服务端 revision 拉增量。
- 推送：`POST /v1/sync/push`，携带 `baseRevision` 和有序 mutations。
- 冲突：409 返回服务端实体；客户端处理冲突后按实体的新 `baseVersion` 提交。`baseRevision` 仅为请求元数据。
- 软删：`deletedAt` 标记进入最近删除，`purgedAt` 控制隐藏。展示保留期与服务端物理清理分开，见[数据模型](DATA_MODEL.md)。

具体字段见 `docs/DATA_MODEL.md` 和 `docs/API.md`。

## 6. 时间语义

- `date`/`endDate` 是用户本地日期，不在时区转换中漂移。
- `time`/`endTime` 是用户本地墙上时间；任务同时保存 IANA `timezone`。
- `createdAt`/`updatedAt`/`completedAt` 是 UTC 时刻，API 使用 ISO-8601。
- 全天任务不因进入另一个时区而提前/延后一天。
- 提醒调度在设备当前时区计算，跨时区旅行时重新调度未来提醒。

## 7. 可观测性

- 同步状态记录：上次尝试、上次成功、pending 数、错误 code、服务端 revision。
- 不记录 token、完整备注、URL query、密码或用户隐私内容。
- 调试日志必须能通过 build variant 关闭。

## 8. 部署建议

- 多用户：Docker Compose + API + MySQL 8 + 反向代理 TLS；每个账号一个独立工作区。
- 首个注册账号接管默认工作区；生产环境完成初始化后建议关闭自助注册或增加代理层限流。
- API 无状态，数据库持久化；每日备份并按保留策略归档。
- 客户端只信任 HTTPS（开发环境可显式允许局域网 HTTP）。
- 服务器时间同步 NTP；数据库统一 UTC。

## 9. HarmonyOS 客户端现状

鸿蒙端是独立 ArkTS/ArkUI 客户端，不复用 Kotlin/SwiftUI 源码，但复用 HTTP API、
数据模型、备份 JSON 和重复任务语义。当前已接入 Stage 工程、由同一个选中值驱动的五个主分区、
`RelationalStore` 任务闭环、快速录入、任务编辑、重复投影、未来 7 天、
已完成策略与归档、清单/分类/标签管理、组合筛选、自定义筛选器、范围搜索、
六种日历视图、四象限矩阵、Qh 组件和共享行为向量，以及账号、安全会话、HTTP
revision 同步和冲突处理。代理提醒计划、重排、深链和系统动作已接入
`reminderAgentManager`，但当前设备未进入平台代理提醒控制名单，实际触发仍待
获批设备验收；外部日历只读订阅已接入并保持独立缓存。系统分享文本、JSON 备份
导出/合并恢复、账号切换清理和 Form Kit 今日任务桌面卡片均已接入。WorkScheduler 已在独立模拟器验证系统唤醒，物理机的长期后台策略仍待核对。
目标分层：

```text
Navigation / QhBottomBar / QhCalendarMonthGrid / List（ArkUI）
        |
        v
UI state（状态管理 V2）
        |
        v
TaskRepository + MetadataStore
        |
        +---- RelationalStore（任务、检查项、提醒、dirty 与恢复意图）
        +---- Preferences（主题、字号、自动同步）
        +---- Asset Store / HUKS（会话令牌）
        |
        +---- TaskChangeBus -> ReminderService
        |         +---- ReminderPlan（共享窗口 366 天、实例覆盖、固定时钟）
        |         +---- ReminderRegistry（系统 reminderId 映射）
        |         +---- reminderAgentManager（CLOSE/SNOOZE、Want 深链）
        |
        v
SyncCoordinator
        |
        +---- NetworkKit http（账号、任务、revision pull/push）
        +---- WorkSchedulerExtensionAbility（延迟同步）
        +---- Form Kit（桌面卡片）
```

详细技术选型、SDK 版本、组件和风险见 `docs/harmony/ARCHITECTURE.md`。
