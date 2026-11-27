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
| `entry/src/main/ets/pages/ExternalCalendarPage.ets` | 订阅列表、空态、错误、确认和保存编排 |
| `entry/src/main/ets/components/ExternalCalendarCreateDialog.ets` | 新增订阅表单、内嵌字段标签、密码安全输入和 IME 贴合 |
| `entry/src/main/ets/components/ExternalCalendarSubscriptionCard.ets` | 订阅卡片、颜色编辑、立即刷新、删除和子日历状态 |
| `entry/src/main/ets/components/QhExternalCalendar.ets` | 只读事件行、状态条和详情 Sheet |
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
- 加载、空态、登录失效、网络失败和单订阅刷新失败；
- 删除/停用二次确认，并明确不会删除远端日历。

月、周、三日、日和列表视图读取 `ExternalCalendarEvent[]`，使用来源色和“只读”
标识。页头待完成数量和列表日期计数都包含同一筛选窗口内的外部日程。点击事件只
打开只读详情，展示日期、时间、来源、地点、状态和说明。年视图按全年有界窗口读取
并计入外部日程，不把外部日程写入任务统计或任务数据库。

## 6. 验收

```bash
cd harmony
node scripts/check-gallery.mjs
./scripts/verify-behavior-vectors.sh
hvigorw test --mode module -p product=default \
  -p module=entry@default --no-daemon
./scripts/build-sign-install.sh
python3 scripts/verify-external-calendar.py
python3 scripts/verify-external-calendar-caldav.py
python3 scripts/assemble-caldav-evidence.py
```

`verify-external-calendar.py` 会：

1. 在隔离端口启动 SQLite 临时服务器和本地合成 ICS；
2. 在 `emulator-5556` 登录临时账号，新增订阅并刷新；
3. 验证月/日/三日/周/列表和只读详情；
4. 验证今天/矩阵计数保持 0；
5. 制造不可达 URL，确认中文可操作错误和旧缓存保留；
6. 修改颜色、删除错误订阅；
7. 停止服务器并重启客户端，确认缓存恢复；
8. 退出账号并确认外部缓存表清空、任务表未混入外部事件；
9. 保存浅色/深色 390×844 截图和 `verification.json`。

证据目录为 `docs/harmony/evidence/external-calendar/`。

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

- 当前提供来源级颜色编辑；子日历级重命名/改色仍由服务器 API 支持但未做独立 UI；
- 后台定时外部日历刷新仍依赖服务器周期任务与客户端前台窗口读取；
- 不提供 CalDAV 写入、邀请回复或提醒；
- 真机、HarmonyOS 版本差异和后台刷新策略仍需后续单独验收。
