# HarmonyOS 外部日历只读订阅

## 1. 范围

M10 在 HarmonyOS 设置页提供单一“外部日历”入口，支持服务器端 ICS / WebCal
和 CalDAV 订阅。客户端只消费服务器展开后的标准化事件，不直接访问订阅地址，
不解析 ICS、RRULE、RDATE 或 EXDATE。

外部日程是独立只读领域：

- 不写入 `qinghui_tasks.db` 的 `tasks`；
- 不进入任务完成、逾期、今天统计、矩阵或任务同步 oplog；
- 不进入任务备份和任务编辑流程；
- 不使用任务 checkbox、滑动完成或矩阵入口。

## 2. 文件

| 路径 | 职责 |
| --- | --- |
| `entry/src/main/ets/data/ExternalCalendarModels.ets` | 订阅、子日历、事件、窗口和表单 DTO |
| `entry/src/main/ets/data/ExternalCalendarLogic.ets` | 映射、校验、去重、窗口、Agenda 投影和错误文本 |
| `entry/src/main/ets/data/ExternalCalendarHttp.ets` | 会话读取、NetworkKit HTTP 和稳定错误分类 |
| `entry/src/main/ets/data/ExternalCalendarCache.ets` | 独立 RelationalStore 缓存 |
| `entry/src/main/ets/data/ExternalCalendarChangeBus.ets` | 设置页变更后通知主日历刷新 |
| `entry/src/main/ets/data/ColorPalettes.ets` | 订阅、清单和分类共用的来源色选项与默认值 |
| `entry/src/main/ets/pages/ExternalCalendarPage.ets` | 订阅列表、空态、错误、确认和保存编排 |
| `entry/src/main/ets/components/ExternalCalendarCreateDialog.ets` | 新增订阅表单、内嵌字段标签、密码安全输入和 IME 贴合；草稿和提交状态由订阅页持有 |
| `entry/src/main/ets/components/ExternalCalendarSubscriptionCard.ets` | 来源颜色编辑、立即刷新、删除和子日历状态 |
| `entry/src/main/ets/components/QhExternalCalendar.ets` | 只读事件行、状态条及 `QhExternalEventDialog`。月历和搜索统一经 `Index` 打开 |
| `scripts/verify-external-calendar.py` | 临时服务器、合成 ICS 和 `emulator-5556` 端到端验收 |

## 3. API

使用 `docs/API.md` §7：

- `GET/POST /v1/external-calendars`
- `PATCH/DELETE /v1/external-calendars/{id}`
- `POST /v1/external-calendars/{id}/refresh`
- `PATCH /v1/external-calendars/{id}/calendars/{calendarID}`
- `GET /v1/external-events?from=YYYY-MM-DD&to=YYYY-MM-DD`

会话令牌和服务器地址复用 `SecureSessionStore` 与 `HttpSettingsStore`。客户端
不另建登录态，URL、用户名和密码不会写入日志。

响应映射规则：

- 未知 `kind` 降级为 ICS，未知状态降级为等待同步；
- ID/来源相同的事件只保留一次；
- 缺失日期、非法时间或缺失 ID/UID 的事件被忽略；
- 字段长度、单个窗口事件数和子日历数都有上限；
- 服务器错误文本先转换为稳定中文提示，不直接展示上游 URL 或英文 HTTP 错误。

## 4. 独立缓存

数据库文件为 `qinghui_external_calendar.db`，与任务数据库完全分离：

| 表 | 内容 |
| --- | --- |
| `external_subscriptions` | 订阅元数据和子日历 JSON；不保存 URL、用户名或密码 |
| `external_events` | 标准化只读事件和来源色 |
| `external_cache_windows` | 已成功拉取的日期窗口与时间戳 |
| `external_cache_meta` | 当前缓存所属工作区 |

工作区变化时会在首次访问前清空整个外部缓存。退出、账号切换和 401 会话失效由
`SyncEngine` 调用同一清理入口；任务与外部事件不会互相清理或混写。

0.2.2 打开 v1 独立缓存时检查 `external_events.source_url`，在同一事务中补列并迁至 v2；新列的空串默认值兼容旧事件。服务器明确返回 `events: null` 时按旧版空窗口处理，缺少 `events` 或结构有误仍进入错误状态。实际覆盖保留了原缓存窗口和已有订阅，刷新后读到 5 条合成日程。

缓存策略：

- 请求窗口只覆盖当前月、周、三日或日视图，最多 3660 天；
- 相同或更小的已覆盖窗口在 5 分钟内直接命中缓存；
- 同一窗口同时只发一个请求，切页和重复点击会合并；
- 网络失败不删除旧事件；
- 订阅新增不清空其他来源的缓存，订阅更新/刷新只清理该订阅的事件；
- 删除订阅只删除该订阅缓存，保留其他来源；
- 单个窗口最多保留 5000 个事件，超出时提示缩小视图范围。

## 5. 页面与日历

设置页只保留一个“外部日历”入口。订阅页显示：

- 名称、ICS / WebCal 或 CalDAV 类型、日历数量；
- 最近成功同步时间和同步状态；
- 启用开关、子日历显隐、立即刷新、编辑和删除；
- 每行编辑入口修改来源色；保存后更新订阅、子日历、窗口事件和月/列表/年视图；
- 子日历的只读或隐藏状态，以及添加订阅的悬浮按钮；
- 加载、空态、登录失效、网络失败和单订阅刷新失败；
- 删除前二次确认，说明只移除订阅和本机缓存。

月、周、三日、日和列表视图读取 `ExternalCalendarEvent[]`，使用来源色和“只读”
标识。页头待完成数量和列表日期计数都包含同一筛选窗口内的外部日程。点击事件只
打开只读详情，展示日期、时间、来源、地点、状态和说明。年视图按全年有界窗口读取
并计入外部日程，不把外部日程写入任务统计或任务数据库。来源有可打开的网页链接时
显示「打开来源」。

## 6. 验收

0.2.2 使用独立 API 26 模拟器和临时工作区。由真实 HTTP 服务拉取本地 ICS，点来源行刷新，核对服务器的刷新时间前移。打开添加表单再取消，原订阅仍显示。月历展开和日历搜索分别打开同一条事件，关闭后仍然定位在当日或原查询。保存两份 `uitest dumpLayout` 结果后，在 `harmony/` 下复用这项检查：

```bash
python3 scripts/check-external-detail-sources.py \
  build/parity-022/device/external-calendar-detail.json \
  build/parity-022/device/external-search-detail.json
```

旧版 M10 的独立测试服务器和 ICS 夹具在 `scripts/verify-external-calendar.py`。它的完整设备脚本依赖当时的颜色编辑等旧入口。历史设备结果在 `docs/harmony/evidence/external-calendar/`。

### CalDAV 真实服务端验收

`verify-external-calendar-caldav.py` 使用仓库内 `tools/caldav-e2e-server/`
启动隔离 CalDAV 夹具，并用 `tools/external-calendar-e2e-server/` 加载真实
清辉 HTTP handler。夹具随机账号、随机端口、临时 SQLite，覆盖：

- Basic Auth、current-user-principal、calendar-home-set；
- PROPFIND、calendar-query、calendar-multiget、GET；
- ETag、If-None-Match、ctag 变化；
- 两个子日历、全天事件、每日重复、单次改期；
- 月/日/3 日/周/列表只读展示与只读详情；
- 任务表、Today、矩阵、任务备份隔离；
- 刷新更新缓存、认证/URL 失败保留旧缓存、删除清缓存、重启恢复、401 清理。

2026-11-18 结果：主 UI 运行 37/37，账号清理续跑 5/5，夹具自测 9/9；
初始缓存 7 条事件，刷新后 8 条，401/删除/切换账号/退出登录后订阅与事件均归零。
证据见 `docs/harmony/evidence/external-calendar-caldav/`。

未覆盖真实第三方 CalDAV、公网 TLS/反向代理、`VTIMEZONE` 展开和 CalDAV 写入。

## 7. 边界与后续

- 助手读取层可以在 `task_list` 的 `externalEvents` 和 `task_get` 的 `externalEvent`
  中只读展示外部日程；该投影不写 `tasks`、不产生任务版本或审批，账号切换、退出和
  401 时同时清空 Agent 内存快照；
- 当前提供来源级颜色编辑；子日历级重命名/改色仍由服务器 API 支持但未做独立 UI；
- 后台定时外部日历刷新仍依赖服务器周期任务与客户端前台窗口读取；
- 不提供 CalDAV 写入、邀请回复或提醒；
- 真机、HarmonyOS 版本差异和后台刷新策略仍需后续单独验收。
