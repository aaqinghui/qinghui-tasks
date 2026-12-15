# 清辉清单 HarmonyOS Stage 架构

## 1. 当前范围

`harmony/` 使用 ArkTS、ArkUI、Stage 模型和状态管理 V2，本次组件和导航实现见[鸿蒙 0.2 对照](../archive/harmony/UI_PARITY_0_2.md)，此前的安卓 1.7.7 走查见[历史对齐记录](../archive/harmony/ANDROID_PARITY_1_7_7.md)。当前实现包括：

- `RelationalStore` 任务、清单、分类和标签；
- 今天、收集箱、未来 7 天、所有任务、清单、分类及命名筛选器均可作任务主页；
- 快速录入、任务编辑、完成撤销和软删除；
- 中文日期/时间、标签、清单、优先级和提前提醒的快速录入解析；
- 按正文高度打开、可直接拖动和编辑的任务详情面板；
- 检查项、标签、多提醒、结束时间、父任务、看板、链接和重复实例范围；
- 未保存修改确认；
- 日/周/月/年重复规则动态投影、结束日期/次数、实例改期、完成与跳过；
- 列表、日、三日、周、月、年六种日历视图；
- 月视图日程/简约两种样式、月内任务展开和跟手单月翻页；
- 日/三日/周 24 小时时间轴、当前时间线、自动滚动和空档新建；
- 列表日期分组、年视图月卡片、跨日任务条和三类空态；
- 重要/紧急四象限矩阵、分类筛选和象限独立滚动；
- 任务、矩阵、日历、我的、助手五个底栏分区，按已启用的顺序显示并保留页面状态；
- 跟随系统、浅色、深色三档本地外观偏好。
- `reminderAgentManager` 代理提醒计划、通知授权、完成/稍后动作回调和任务深链；
- 清辉服务器账号登录/注册、Asset Store 安全会话和前台非阻塞同步；
- metadata、任务 revision pull/push、稳定 mutationId、401 和 409 冲突处理；
- 远端筛选器合并、tombstone 和账号切换前的同步保护。
- WorkScheduler 后台增量同步、2 小时重复下限、跨进程同步互斥，以及 HTTP 与 S3 自动同步开关；
- 服务器端 ICS / WebCal 与 CalDAV 外部日历订阅、独立 RelationalStore 缓存；
- 月/周/三日/日和列表视图的只读外部事件、来源色、详情和窗口级去重；
- 订阅页按安卓现行入口提供添加、刷新和删除，卡片显示来源、子日历状态和可操作的错误；
- 退出、账号切换和 401 时的外部日历缓存清理。
- 外部分享纯文本到快速录入、300 字标题边界、完整链接描述和独立启动队列；
- S3 兼容对象存储支持 SigV4 和 ETag 条件写入。存储口令由 Asset Store 按账号与端点分开保存；
  未登录服务器时可开启自动同步，由同一后台调度按系统周期执行。
- Android 兼容 JSON 备份导出、系统文档选择器、校验确认和事务合并恢复；
- 导入只补缺失 ID、引用校正、dirty/outbox 标记和提醒重排。
- Form Kit 今日任务卡片（2×2/4×4）、周历卡片（4×4 五列）、独立深链队列和本地刷新编排。

后台同步详细约束见 `WORK_SCHEDULER.md`。外部日历详细设计见
`EXTERNAL_CALENDAR.md`，分享与备份见 `SHARE_BACKUP.md`。
Form Kit 约束见 `FORM_KIT.md`。

设置、任务编辑器和快速录入的 M15 对齐结果见
`../archive/harmony/M15_SETTINGS_EDITOR_QUICK_ADD.md`。

页面的具体调用点登记在[两端呈现目录](../../design/parity/presentations.json)。`Index` 保存任务或外部日程的稳定身份，列表和搜索共用一次详情呈现。系统导航管理整屏页面的返回，`QhModalFrame` 管居中弹层的遮罩和返回顺序，`QhSystemBarScrim` 把当前遮罩合成到系统状态栏/导航栏，`QhProgressMotion` 管取消与接续。月历自己决定选哪一天，抽屉自己决定停在哪一侧。新页面可按操作查[组件入口](COMPONENTS.md)和[ArkUI 接入实例](ARKUI_INTERACTIONS.md#dialog-ownership)。

## 2. 目录

| 路径 | 职责 |
| --- | --- |
| `entry/src/main/ets/entryability/` | Stage `UIAbility` 生命周期和页面装载 |
| `entry/src/main/ets/pages/Index.ets` | 应用壳、四个底栏分区、任务主页恢复、原页搜索、抽屉和路由 |
| `entry/src/main/ets/pages/TaskEditorPage.ets` | 底部 Sheet、系列任务和单次实例编辑 |
| `entry/src/main/ets/pages/TaskSearchPage.ets` | 原页结果列表、范围查询、结果位置恢复及只读外部日程详情 |
| `entry/src/main/ets/pages/SettingsPlaceholderPage.ets` | 设置详情宿主，连接外观与已完成策略等设置 |
| `entry/src/main/ets/pages/SyncSettingsPage.ets` | 清辉服务器账号、同步状态和冲突处理 |
| `entry/src/main/ets/pages/ExternalCalendarPage.ets` | 外部日历订阅、错误状态和 CRUD 编排 |
| `entry/src/main/ets/data/HttpSyncClient.ets` | NetworkKit HTTP 客户端与错误分类 |
| `entry/src/main/ets/data/SyncEngine.ets` | metadata/pull/push/filter 同步编排 |
| `entry/src/main/ets/data/BackgroundSyncPolicy.ets` | 稳定 workId、周期/联网条件与注册取消决策 |
| `entry/src/main/ets/data/SyncProcessLock.ets` | 前后台跨进程同步文件锁 |
| `entry/src/main/ets/data/SyncRunCoordinator.ets` | 进程内同步请求合并 |
| `entry/src/main/ets/data/SecureSessionStore.ets` | Asset Store 会话令牌 |
| `entry/src/main/ets/workscheduler/BackgroundSyncAbility.ets` | `WorkSchedulerExtensionAbility` 回调 |
| `entry/src/main/ets/workscheduler/BackgroundSyncScheduler.ets` | WorkScheduler 注册、取消和状态 |
| `entry/src/main/ets/data/ExternalCalendarHttp.ets` | 外部日历 NetworkKit 客户端和中文错误映射 |
| `entry/src/main/ets/data/ExternalCalendarCache.ets` | 独立外部日历 RelationalStore 缓存 |
| `entry/src/main/ets/data/ExternalCalendarLogic.ets` | 事件 DTO、窗口、去重和 Agenda 纯逻辑 |
| `entry/src/main/ets/data/TaskModels.ets` | 任务、项目、分类、标签和派生实例字段 |
| `entry/src/main/ets/data/TaskLogic.ets` | 任务视图、排序、完成和软删除纯逻辑 |
| `entry/src/main/ets/data/QuickAddParser.ets` | 快速录入自然语言解析 |
| `entry/src/main/ets/data/TaskJson.ets` | 检查项和提醒 JSON 编解码 |
| `entry/src/main/ets/data/RepeatProjection.ets` | 重复规则解析、窗口投影和实例覆盖 |
| `entry/src/main/ets/data/CalendarMatrixLogic.ets` | 月网格、任务投影和矩阵分组 |
| `entry/src/main/ets/data/CalendarViewLogic.ets` | 六视图范围、时间轴/列表/年数据、视图切换和计数 |
| `entry/src/main/ets/data/GlobalSearchLogic.ets` | 本机工作区全局匹配、当前页面投影和外部日程筛选 |
| `entry/src/main/ets/data/TaskRepository.ets` | `RelationalStore` 读写 |
| `entry/src/main/ets/data/ReminderPlan.ets` | 多提醒、重复实例、固定时钟和数量上限纯逻辑 |
| `entry/src/main/ets/data/ReminderRegistry.ets` | 系统 reminderId 到任务实例的持久映射 |
| `entry/src/main/ets/reminders/ReminderService.ets` | 代理提醒登记、取消、权限和动作回调 |
| `entry/src/main/ets/data/AppPreferences.ets` | Preferences 外观和日历状态 |
| `entry/src/main/ets/data/ShareLaunchLogic.ets` | 分享文本归一化、URL 和截断规则 |
| `entry/src/main/ets/data/ShareLaunchIntents.ets` | Share Kit Want 解析和独立待处理队列 |
| `entry/src/main/ets/share/ShareReceiverAbility.ets` | `ShareExtensionAbility` 接收、解析和显式启动主应用 |
| `entry/src/main/ets/data/TaskBackup.ets` | Android 兼容备份编解码、合并计划和引用校正 |
| `entry/src/main/ets/data/BackupFileService.ets` | 系统文档选择器和有界文件读写 |
| `entry/src/main/ets/data/FormLaunchIntents.ets` | 卡片深链解析和独立待处理队列 |
| `entry/src/main/ets/entryformability/EntryFormAbility.ets` | FormExtensionAbility 生命周期和卡片数据刷新 |
| `entry/src/main/ets/forms/TaskFormProjection.ets` | 卡片投影、布局上限、快照编解码和账号范围 |
| `entry/src/main/ets/forms/WeekFormProjection.ets` | 今天起五列周历投影、日期文案和快照编解码 |
| `entry/src/main/ets/forms/TaskFormData.ets` | 当前账号下的本地卡片快照读取 |
| `entry/src/main/ets/forms/TaskFormPublisher.ets` | 应用进程中的今日/周历卡片串行刷新 |
| `entry/src/main/ets/widgets/TodayTasksCard.ets` | 2×2/4×4 只读 ArkTS 卡片布局 |
| `entry/src/main/ets/widgets/WeekTasksCard.ets` | 4×4 五列只读周历卡片布局 |
| `entry/src/main/ets/components/` | 自有 `Qh*`、任务、日历和矩阵组件 |
| `entry/src/main/ets/theme/` | 共享设计 token 的鸿蒙语义映射 |
| `entry/src/test/` | Hypium 纯逻辑测试 |
| `scripts/` | 构建签名、fixture seeder、行为向量导出、任务闭环和截图脚本 |
| `docs/harmony/evidence/` | Gallery、任务、日历、同步和外部日历截图 |

## 3. 页面栈与状态

`Index` 持有 `Navigation` 与 `NavPathStack`。新增入口时按用户从哪里打开、返回应落到哪里来选择宿主。

- 底栏承载任务、矩阵、日历、我的、助手。任务分区的当前主页由侧栏选择。`TaskHome` 恢复工作区对应的视图、清单、分类或命名筛选器；来源已删除、清单已归档或首次使用时回到今天。
- `QhDrawerHost` 在一条水平容器里常驻侧栏和正文。拖动只修改这条容器的位移，遮罩与同一进度相连。任务首页允许从正文起拖，日历时间轴保留自己的横向翻页。进入、返回和手势取消的接线见[鸿蒙交互手册](ARKUI_INTERACTIONS.md)。
- 侧栏关闭后，从任务主页按系统返回交还手机桌面。侧栏展开时，返回只收起侧栏。已完成、最近删除、管理和设置通过子页返回实际来源。
- 设置首页和「我的」共用 `QhSettingsHome`。标准 `NavDestination` 用系统推入与返回转场，页面声明 `onBackPressed` 只处理正打开的本地浮层或未应用的草稿，普通子页返回沿用 `NavPathStack`。键盘和屏幕边缘提示交给系统处理。
- 搜索属于来源页。`Index` 保留原页头、底栏、查询、范围及结果位置。输入与范围选择用 `QhInlineSearchBar`，命中列表用 `TaskSearchPage`。从结果打开详情或清单再返回时恢复这次搜索。「我的」保留设置页头，通过侧栏唤起原页搜索。
- 日历保留日期、视图和展开状态；矩阵保留分类和象限滚动。编辑器使用单独的透明目的地承载 `QhTaskDetailSheet`。

## 4. 快速录入

`QuickAddParser.ets` 是不依赖 UI 和数据库的纯函数：

- 日期：今天、明天、后天、今晚、下周/周末、月底、下月日期和具体月日；
- 时间：上午/下午/晚上、中文时刻、`HH:mm`；
- 属性：`#标签`、`@清单`、`!高/中/低`、`!p1/p2/p3`；
- 提醒：“提前 30 分钟 / 2 小时”，输出到期时间前的提醒时刻；
- 标题返回净文本，描述保持独立输入。

`TaskQuickAddSheet` 用有效值 chip 回显日期、时间、提醒、优先级、清单和标签。
每个 chip 可单独编辑或清除。清除只建立本页抑制状态，不改写原始标题；保存时写
净标题、排期、提醒、清单、标签和优先级。主加号、矩阵/日历新建、桌面快捷入口和
应用「新任务」不再打开该面板，而是进入 `TaskEditorPage` 创建态；快速捕获只保留给
外部分享等带原文的入口。

外部分享由 `ShareReceiverAbility`（`type: "share"` 的
`ShareExtensionAbility`）接收，声明 `general.text`、`general.hyperlink` 和
`general.html`。扩展优先读取链接，其次读取文本，并把归一化结果通过显式 Want
参数启动 `EntryAbility`。分享队列与通知深链队列分离；根页先消费分享，再消费通知。
超长文本把完整原文放入描述，标题最多 300 字；短链接完整进入标题，超长链接完整
进入描述。分享只打开快速录入，不自动保存。

## 5. 任务编辑 Sheet

`TaskEditorPage` 管理阅读、编辑与字段草稿。`QhTaskDetailSheet` 用实际正文、页头和工具栏高度算出起始位置；长内容为阅读留出展开空间。拖动中直接更新面板位置，释放后吸附。全屏阅读时正文滚动，到顶后可拖回。

新建任务以 `draftTask` 和 `requiresDiscard=false` 进入同一页面，采用内容长高的草稿面板，
复用编辑页的页头、标题、描述、属性工具和保存动作；空标题关闭不要求确认，开始输入后
按编辑页的脏检查处理。

标题和描述持续挂载 `QhCaretDocument`。进入编辑时原生输入控件保留光标，面板依窗口可用高度和系统键盘事件展开。日期、待办、标签从工具栏进入；清单、优先级和更多属性在各自入口修改。保存动作服从当前布局的操作栏位置。

快速录入和编辑共用 `QuickAddDateTimeSheet`、`QhChecklistSheet`。排期校验同时比较起止日期和时刻；修改主提醒时保留其余提醒。重复实例沿用「仅本次 / 整个系列」。离开编辑前依次处理当前选择器、确认和未保存修改。

## 6. 重复任务

`RepeatProjection.ets` 支持：

- `daily`、`weekly`、`monthly`、`yearly` 和旧数据 `custom`；
- `interval`、`weekDays`、`monthDays`、`months`、结束日期和结束次数；
- 短月份月末、闰日、跨月和跨年；
- 查询窗口内动态投影，不预生成未来任务；
- `excludeDates` 跳过单次，`instances` 覆盖标题、日期、时间、结束时间、链接、
  提醒、检查项、标签、优先级、分类和完成；
- 派生 `repeatSeriesId` / `repeatInstanceDate` 仅存在于内存。

## 7. 日历

`CalendarWorkspace` 负责六视图选择、分类筛选和常驻视图容器。六个视图都保持挂载，
只切换可见性，因此列表/时间轴滚动位置不会因切视图或切 Tab 重建。

`CalendarViewLogic.ets`：

- 定义视图模式、日期范围和视图分页步长；
- 生成时间轴全天/定时任务、列表日期分组和 12 个月年视图数据；
- 计算当前视图任务计数；
- 处理选中日期跨月收敛和视图偏好校验。

`QhCalendarAgenda`：

- 24 小时 × 64vp 时间轴，当前日期显示红色时间线；
- 首次出现自动滚动到当前时间前 3 小时；
- 日、三日、周共享一个组件；
- 空白小时点击回传日期和时刻，跨日任务使用连续全天条；
- 手势单次只切一页，取消回弹。

`QhCalendarListView` 按日期分组并复用 `QhTaskRow`；`QhCalendarYearView` 使用
12 个月点阵卡，点月进入月视图并保留选中日。月视图保留日程/简约两种样式。

视图、选中日期、分类和月历样式由 `AppPreferences` 保存，应用重启后恢复。

## 8. 矩阵

象限规则：

- 重要：高/中优先级；
- 紧急：有日期且不晚于今天 + 3 天，已逾期也属于紧急。

四个 `MatrixQuadrantView` 是独立 V2 子组件，各自持有 `Scroll`。卡片左对齐、
左侧色条、整卡进入编辑器，不提供完成框或滑动完成。

## 9. 数据层

数据库文件为 `qinghui_tasks.db`，`securityLevel = S2`，schema 版本为 `9`。个人计划与墓碑迁移见第 16 节。

- `tasks`；
- `projects`；
- `categories`；
- `tags`。
- `task_filters`（M8 命名筛选器、criteria JSON、tombstone 和 M9 dirty 标记）。

索引覆盖 `deleted`、`schedule_date`、`project_id` 和
`project_id + deleted`。写入更新 `updated_at`、`version`、`dirty`；
删除写 `deleted = 1`。

v1→v2 使用兼容迁移增加 `end_time` 和 `url`，默认空字符串，与 Android 已有字段
对应；检查项、提醒、标签和重复规则继续使用既有 JSON 字段。

`v2 -> v3` 只新增 `task_filters` 表，不重写任务行。

`v3 -> v4` 为任务增加 `server_version`、`server_revision`、`updated_by` 和
`conflict_json`，并为筛选器增加 `dirty`。v1/v2 直升 v4 同样保留旧数据；全新安装和
旧数据保留由
`scripts/verify-database-lifecycle.py` 覆盖。

M11 不修改数据库 schema。JSON 导入在单个事务内只插入缺失 ID，导入任务统一
`dirty=1`、服务器版本归零，导入筛选器 dirty，随后由任务变更事件刷新全部主区并
重排代理提醒。导入不触发服务器写入。

当前标签表以标签 ID 为主键，fixture 中同一共享标签出现在多个项目时，本轮只保存
首次出现的元数据；任务 `tagIds` 完整保留。未知标签暂不自动创建元数据。

外部日历使用独立的 `qinghui_external_calendar.db`（`S2`，schema v1）：

- `external_subscriptions`：不含 URL 和凭据的订阅元数据；
- `external_events`：服务器展开后的只读事件；
- `external_cache_windows`：已成功拉取的窗口和时间戳；
- `external_cache_meta`：缓存所属工作区。

外部事件不得写入 `tasks`、任务 JSON、备份、矩阵或 Today 统计。窗口最多 3660 天，
单窗口最多保留 5000 项；5 分钟内覆盖相同范围的窗口直接读取缓存。

## 10. 视觉同步

- 今天区段头和任务体共享一张连续 Surface，区段间距 12；
- 页头标题 21/27，副标题 13/18 且使用 `mutedStrong`；
- 任务分类 badge 使用分类色浅 tint 填充、无描边；
- 日历 FAB 和矩阵 FAB 均保留底部空白，不遮挡可点击内容；
- `AppPreferences` 保存跟随系统/浅色/深色，以及日历视图、日期、分类和月历样式；
- `app.json5` 通过 `configuration.json` 声明 `fontSizeScale=followSystem`、
  `fontSizeMaxScale=2`；
- 200% 字体下顶栏使用自适应副标题和动态高度，日期/时间 pill 使用自适应字号，
  保存按钮始终可见；
- 页面图标统一走 `QhIcon`，49 个共享 SVG 由生成器同步到 media 资源；
- Gallery 使用独立 `GalleryAbility`，只承担组件目录、图标总览和主题切换。

## 10.1 提醒与通知

`ReminderPlan.ets` 是不依赖系统 API 的计划层：

- 把 `scheduleTime` 与 `remindersJson` 合并去重，一个任务可有多个提醒；
- 非重复任务按日期时间筛选未来提醒，过期槽位跳过；
- 重复任务只在共享策略的 366 天查询窗口内动态投影，最多 32 条/任务、128 条/全局；
- 已完成、已跳过、软删除和无效日期不生成计划；
- 实例标题、日期、时间和提醒覆盖复用 `RepeatProjection`；
- `localTimestamp`、`timestampAtOffset` 和固定 `nowEpoch` 支持确定性的时区/时钟测试。

`ReminderService.ets` 负责平台边界：

- 使用 `reminderAgentManager.ReminderRequestCalendar` 登记代理提醒；
- 使用 API 26 的 `TimeZoneType.SYSTEM_TIME_ZONE` 保留本地墙钟语义；
- `WantAgent.parameters` 携带原始任务 ID 和重复实例日期，点击后由
  `ReminderLaunchIntents` 恢复对应任务编辑器；
- 系统只提供“关闭/稍后”按钮类型，因此“完成”映射为关闭按钮，并通过
  `subscribeReminderState` 把关闭动作解释为任务完成；
- “稍后 10 分钟”由应用取消原 reminderId 后重新登记未来提醒，动作和计划同步落盘；
- 任务写入通过 `TaskRepository` 发事件，服务对受影响提醒执行全量对账；
- 启动、回前台、系统时间/时区变化均触发对账；
- 任务、完成与跳过变更通过进程内事件让当前页面重新查询，避免陈旧 UI。

首次保存带提醒的任务才请求通知授权。拒绝、1700001、1700002 或 801 不进入重试循环，
只保存任务与提醒 JSON，并通过中文 Snackbar 说明状态。

## 10.2 后台同步

`BackgroundSyncPolicy.ets` 定义稳定 workId `91001`、2 小时重复周期和
`NETWORK_TYPE_ANY`。自动同步开启且账号、会话可用时，登录、启动恢复或重新开启
开关会登记 `QinghuiBackgroundSyncAbility`；关闭开关、退出、401 和工作区切换会
取消工作。

自动同步只有一个 transport：HTTP 已登录且开关开启时优先走 HTTP；否则若 S3 已配置
（Endpoint、Bucket、Access Key 和加密密钥齐全）且 S3 自动同步开启，则走 S3。
两者都不满足时取消任务，S3 配置不完整不会登记。已登录但会话缺失时不回退 S3，
而是按会话失效取消；避免账号绑定后混用本地 S3 范围。

后台扩展不装载页面，直接初始化现有数据层并读取会话与 `lastRevision`。HTTP 路径调用
`SyncEngine.shared().syncNow(false)`；S3 路径调用 `runS3Exclusive`，经 `exchangeS3`
先拉取远端对象、合并本机与远端后再按 ETag 条件写回，不是只上传或只下载。
`SyncRunCoordinator` 合并进程内并发请求，`SyncProcessLock` 用应用沙箱文件锁阻止前后台
跨进程并发构造客户端或重复推送；手动 S3 同步也使用同一把锁。
一次唤醒只尝试一次；失败保留 dirty/outbox，冲突留本机，401 清会话并取消工作。

正常结束后以 `stopWork(work, false)` 释放执行槽，不删除周期任务。系统可能将扩展
运行在独立进程，详细设备证据见 `evidence/work-scheduler/`。

## 11. 验收

统一 fixture：`design/parity/fixtures.json`。

共享行为向量：`design/parity/behavior-vectors.json`。

`scripts/export-behavior-vectors.mjs` 把 ArkTS 生产模块复制到临时 TypeScript
工作目录，由 Node 的类型擦除能力直接调用 `QuickAddParser`、
`RepeatProjection`、`CalendarMatrixLogic`、`TaskLogic` 和
`CalendarViewLogic`，不维护第二份期望逻辑。输出为
`docs/harmony/evidence/behavior-vectors.json`，同时生成 Hypium 专用的共享输入
adapter `entry/src/test/generated/BehaviorVectorsData.ets`。

校验命令：

```bash
cd harmony
node scripts/check-gallery.mjs
./scripts/verify-behavior-vectors.sh
python3 scripts/verify-external-calendar.py
```

当前 quickAdd 5、repeat 6、matrix 6、views 2、dateLabels 6，合计 25 条；
comparator 为 25/25，三个仓库负样例分别验证字段错误、缺少 id 和多余 id。

外部日历端到端脚本会启动隔离服务器与合成 ICS，覆盖订阅 CRUD、只读日历、
错误 URL、离线缓存恢复、账号清理和浅/深色截图，并写出
`docs/harmony/evidence/external-calendar/verification.json`。

`scripts/seed-parity-fixture.py` 按 `today / quickAdd / editor / calendar /
matrix` 页面子集重建任务。截图实例为：

- 物理分辨率：`1170 × 2532`；
- density：`480`，即 `3.0 px/vp`；
- 逻辑视口：`390 × 844 vp`；
- 原始图：`1170 × 2532`；
- 归一化图：`390 × 844`。

Hypium 共 173 个用例，覆盖任务、重复、日历矩阵、六视图投影、时间轴/列表/年数据、
快速录入解析、JSON 编解码、编辑器签名/日期 pill、49 图标目录/语义映射和
共享行为向量、提醒计划/动作、外部日历 DTO/窗口/去重/错误映射和任务统计隔离。
Form Kit 新增今日/周历投影、未来回退、空态、重复实例、尺寸、账号快照和深链参数测试。
后台同步新增注册/取消决策、周期下限、联网条件、无会话退出、401、单次失败、
进程内互斥和 dirty 落库绑定一致性测试。
详细结果见 `../archive/harmony/PARITY_FIX.md`、`TASKS.md`、`CALENDAR_MATRIX.md`。

## 12. 已知限制

- 当前 `qinghui_parity_390` 模拟器未进入代理提醒系统控制名单：授权成功后首次
  `publishReminder` 仍返回 1700002，且 `getAllValidReminders()` 为 0；
- 因此通知按时触发、通知中心按钮、表单取消和重复任务下一次提醒仍需在获批设备验证；
- 系统代理提醒按钮只有关闭/稍后两种类型，无法提供独立的自定义“完成”动作类型；
- 应用进程完全退出时按钮状态回调只能由系统缓存并在下次启动时补发；
- 快速录入遇到未知标签只保留在标题 chip，不自动创建标签元数据；
- WorkScheduler 已在 API 26 模拟器真实触发；厂商真机的后台配额和省电策略仍需验收。
- 外部 CalDAV 写入尚未接入。
- Form Kit 的 30 分钟定时刷新、删除/改期设备回放、服务器双账号切换和设备重启
  恢复仍需补测；当前只标记代码、构建、Hypium 和有限设备路径通过。
- 新增「清辉周历」尚未在桌面实际挂载，五列布局、`+N`、日期/空白区深链和右下
  加号仍需在 HDC 可用后补设备验收。
- 系统分享面板把第三方应用放在“全部 → 全部分享方式”，首屏不会直接展示；
- 其他应用的富 HTML 分享记录仍需抽样验收。
- 周时间轴窄列仍会按行数截断长标题，重叠任务暂不并排分栏。

## 13. M7 任务视图与元数据边界（历史记录）

- 未来 7 天业务窗口为 `today .. today + 6`；今天仍由今天页负责，因此未来页展示
  `today + 1 .. today + 6` 六个日期组。跨日任务覆盖的每个未来日期各出现一次，
  重复任务复用 `repeatOccurrences` 动态投影，逾期任务不进入未来页。
- `TaskViewLogic.ets` 负责窗口、分组和已完成策略纯逻辑；顶部与抽屉未完成数按实例 ID
  去重，不按同一跨日任务的多日期展示重复计数。
- 已完成策略为展开 / 折叠 / 隐藏，保存在 Preferences。隐藏只影响今天、清单和未来页，
  不删除数据，也不进入未完成数；日历和矩阵保持各自既有语义。
- M7 时归档从设置进入，管理页返回抽屉。当前归档也可从「历史记录」进入；返回关系见第 3 节。
- M7 不新增数据库列，schema 保持 v2。标签删除在同一事务内删除元数据，并清理任务
  `tagIds` 及重复实例覆盖中的引用，同时递增 version、更新时间和 dirty。
- 未来页通过任务数据 revision 刷新列表内容，不重建任务页 `Scroll`；跨主 Tab、搜索、
  编辑器、管理和归档返回后保留未来视图滚动位置。

## 14. 任务批量编辑

任务列表按稳定任务 ID 维护选择，重复实例通过系列 ID 和原始日期定位。选中系列行后，
日期或清单选择会先进入范围确认。确认对话框保存该批请求和系列 ID，取消直接丢弃请求。
事务根据当前数据核对系列范围，防止已有任务改为重复任务后被其他系列的确认覆盖。
`TaskBatchLogic` 复用任务编辑的日期跨度、清单标签和看板规则。
实例变更只写入对应的日期或清单覆盖，多个实例共享一条系列记录时只递增一次版本。
`TaskRepository` 在同一个 RDB 写事务中重新读取目标、写入有效变更并标记 dirty。
HTTP pull 用本地快照条件更新，遇到并发编辑会重新判定冲突。

提交后通过任务变更事件刷新列表、桌面卡片和提醒。撤销使用当前账号代次和写后快照，
逐条核对任务内容、时间和冲突状态，保留同步回执中的服务端版本。账号切换会清空
内存里的选择和撤销记录。外部日历沿用独立只读数据链路。

## 15. 清单内手动排序

`TaskOrderLogic` 先分开未完成与已完成任务，各区先显示置顶组。父子层级只在同一
清单、完成状态和置顶状态内展开。跨分组的子任务保留 `parentId`，在自己的分组中作为根展示。
每个同组的非零值升序，同值及末尾的零值按任务 ID 的 UTF-16 码元顺序排列。例如 `a=2048, b=0, c=1024`
显示为 `c, a, b`。手柄拖动只缓存同组的行几何和当前落点，松手后由 RDB 事务验证
清单与分组。有可用间隙时只写被拖动的任务。重新分配时以 1024 为间距，只写变化行。
纯排序变更更新任务版本及 dirty，继续沿用 HTTP 冲突处理。改期与移动仍触发提醒对账。

v4→v5 新增 `tasks.sort_order INTEGER NOT NULL DEFAULT 0`，启动时可重试已加列的迁移。
本地 JSON 备份优先读取 `sortOrder`，兼容旧 `sort`。HTTP 读取 DTO 的 `sortOrder`，
上传 upsert 同时发送 `sortOrderExplicit: true`，因此清单内的有意归零可以同步。
账号切换移除旧工作区的任务和内存撤销记录。排序方式是按工作区、清单保存的设备偏好。

任务列表属于 Tier A 热路径。复用现有滚动容器，拖动过程中仅更新落点指示。
设备验收覆盖该列表的新交互和原长按入口。数据库生命周期脚本用独立模拟器检查全新安装、
v1 至 v4 升级和已提交加列时的迁移重试。

## 16. 个人计划、组织流与任务生命周期

[个人计划与清单整理](PERSONAL_PLANNING.md)记录正常入口、离线交互和 HTTP 兼容行为。

- RDB v6 增加任务截止日。v7 增加组织实体、独立游标和标签颜色。v8 增加任务实际完成时间。v9 增加删除时间、远端墓碑状态和持久还原意图。v12 增加任务创建时间，v13 增加回收站隐藏时间 `purged_at`。升级按列检查和 RDB 事务执行，任务与组织数据同账号清理。
- `OrganizerStore` 存储本机编辑、已确认版本、待确认请求和冲突快照。`OrganizerSync` 通过现有前后台同步互斥路径处理组织页与写入。任务和组织拉取各自维护消费位置。
- 日周排期的事务只更新时段与实例局部覆盖。撤销只在当前时段仍匹配上次提交时恢复旧时段。看板的移动与撤销采用同样的字段范围，额外保留真实完成时间。
- 周回顾通过任务快照、实例实际完成时间和当周计划条目进行本地投影。最近删除基于软删除行读取可恢复快照。服务器墓碑还原首先确认已冻结的请求，再刷新任务快照并推送保留的本机编辑。

## 17. 全局外观与布局 v2

入口为侧栏 → 设置 → 外观。`AppearancePage` 的草稿、预览场景和导入文本属于此页面。`AppearanceDraftPreview` 使用合成数据和生产端相同的排布判断，直接绘制 ArkUI 控件。应用成功后，`Index.applyAppearanceRules` 才更新已应用快照。返回或取消会退出草稿。

`AppearanceCatalog` 由 `design/layout-v2.json` 和 `design/tokens.json` 生成。`AppearanceRules` 对未知字段、取值范围、UTF-8 长度及场景区块排列做完整校验。v1 只接受评审稿的六项 `:root` 声明。导出的 v2 规则保留用户明确指定的模式和品牌。只带布局的文件应用后，首选模式和品牌沿用设备偏好，导出规则仍省略这两项。`AppearancePreferences` 在独立的 GSKV Preferences 中一次写入规则及设备显示回退。升级时，原 `qinghui_settings` 的模式、品牌、动态取色、字号和底栏偏好可继续读取。[HarmonyOS Preferences](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/js-apis-data-preferences/)

`AppearanceTheme` 的已应用快照负责 ArkUI V2 订阅。页和独立浮层以 `qhAppearancePage` 提供作用域，共用 Qh 控件以空作用域作为全局回退。规则允许分别继承圆角、间距和强调色。应用时使页面、角色颜色和场景顺序缓存失效一次。列表任务行消费已解析的角色数据。已访问的主分区保留原持有方式，主题切换只更新相关属性和发生排布变化的子树。新增场景在共享目录登记后可以复用已有角色，页面专属作用域在生产入口提供。

编辑保存、搜索范围、月历、矩阵、看板和短菜单切换 ArkUI 结构。日、三日和周时间网格用同一小时高度换算绘制、滚动位置、点击、拖动目标和当前时间线。分组调整只处理可移动区块，区块内部继续使用现有任务顺序。复杂筛选保持底部面板。系统 IME、权限、分享和桌面卡片宿主继续使用系统界面。

Form Kit 由 `TaskFormData` 读取同一外观快照，`TaskFormPublisher` 在应用与系统色彩变化后请求刷新所有已发布的今日和周历卡片。`EntryFormAbility` 按 form 名在系统刷新、尺寸和配置变化时读取持久化值。`TodayTasksCard` 与 `WeekTasksCard` 只消费正文使用的颜色、圆角、间距和固定位置的快速入口。卡片本身的尺寸、裁剪和桌面行为由 Form Kit 与桌面宿主管理。

页面与角色入口见[组件文档](COMPONENTS.md#全局外观-v2-生产入口)。设备、对照及验证范围见[本批证据](evidence/appearance-v2/README.md)。

## 平台参考资料

来自早期技术调研，版本和命令以[构建说明](BUILD.md)与项目配置为准。

- [版本总览](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-allversion/)
- [26.0.0 发布说明](https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/overview-2600/)
- [Stage 模型工程结构参考](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides-V5/ide-project-structure-V5/)
- [官方导航文档](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/arkts-navigation-architecture)
- [组件总表可从官方组件参考进入](https://developer.huawei.com/consumer/cn/doc/harmonyos-references-V2/ts-components-summary-0000001478181369-V2/)
- [V1 到 V2 的迁移和约束以官方指南为准](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-v1-v2-migration)
- [HTTP 指南](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/http-request/)
- [数据管理总览](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/data-mgmt-overview/)
- [HUKS 简介](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/huks-overview/)
- [关键资产保护建议](https://developer.huawei.com/consumer/cn/doc/best-practices-V5/bpta-app-asset-protection-design-V5/)
- [官方 API](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-reminderagentmanager/)
- [延迟任务文档](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/work-scheduler)
- [Form Kit 概览](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides-V13/formkit-overview-V13/)
- [OHPM 安装文档](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-ohpm-install/)
- [测试指南](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/unittest-guidelines/)
- [签名文档](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/ide-signing-manual/)
