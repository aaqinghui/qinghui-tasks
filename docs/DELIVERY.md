# 清辉清单交付说明

## 1. 本次交付

- 推荐安装包（R8 优化，1.2.0 / versionCode 20）：`app/build/outputs/apk/release/app-release.apk`
- Release 大小：`2,128,068` 字节（约 2.0 MiB）
- Release SHA-256：`8a773c297bc0b147d21efa4fab38ddfdb81c004ed2ce3e90f02f07e6c1dec93a`
- 调试 APK：`app/build/outputs/apk/debug/app-debug.apk`
- Debug SHA-256：`36bb109e9183e0e4494c9659e0501cb18f251a41abe448439d87d2497c800b65`
- Harmony 调试 HAP：`4,100,215` 字节，SHA-256
  `4897f64b978feca41f18dc61a125e5aabc58ed2d1ab6117db14a1b9110da9543`；
  仅用于模拟器验收，正式签名尚未配置。
- 服务器：`server/`，Go 1.24 + GORM，生产 MySQL 8.4 / 开发 SQLite
- 外部日历：ICS / WebCal 与通用 CalDAV 连接器
- 主工程说明：`README.md`
- Agent 开发规范：`AGENTS.md`
- 用户系统设计：`docs/USER_SYSTEM.md`
- 性能红线：`docs/PERFORMANCE.md`
- 数据模型与 API：`docs/DATA_MODEL.md`、`docs/API.md`

## 2. 本次功能

- Android 品牌组件层完成全量接入：`QhButton`、`QhTextButton`、`QhIconButton`、`QhOutlinedTextField`、`QhCheckbox`、`QhSwitch`、`QhRadioButton`、`QhFilterChip`、`QhAlertDialog`、`QhDropdownMenu`、`QhTopAppBar`、`QhBottomBar`、`QhFloatingActionButton`、`QhCircularProgressIndicator`、`QhHorizontalDivider`、`QhSnackbarHost`、`QhDatePickerDialog`、`QhTimePickerDialog`。
- 主底栏、分类/筛选/日期 chip、任务完成框、设置页、快速录入、任务编辑器、重复设置、同步设置、外部日历和管理页均已迁移到自有组件。
- 原生 `DatePickerDialog`/`TimePickerDialog` 已从可达界面移除，日期和时间统一使用项目滚轮/月历选择器。
- 顶栏、弹窗、菜单、Snackbar、开关、单选和输入框不再直接显示 Material 默认皮肤；Material 只作为行为和组合底层。
- 设置页版本号改为从安装包读取，不再硬编码。
- 底栏、chip、checkbox、switch、radio、输入框、日期选择器和时间选择器均有设备回归；
  当前 Compose 交互回归 44 项，独立 R8 设备用例 2 项。
- Android 主壳已拆至 1994 行，新增 `MainShellState`、任务命令规划/协调器、
  重复提醒序列化边界、`SyncController`、设置导航/文件 launcher、外部日历页面
  和 2000 行结构门禁；视觉、数据字段和同步语义未变。
- HarmonyOS 已提供独立 Stage 客户端，覆盖任务、快速录入、编辑器、未来视图、
  已完成策略/归档、清单/分类/标签管理、组合筛选、自定义筛选器、范围搜索、
  六种日历、矩阵、共享行为向量、代理提醒代码，以及账号/安全会话、HTTP revision
  同步、冲突、账号切换、外部日历只读层、系统分享、JSON 备份和 Form Kit 今日任务
  卡片；后台定时同步和 CalDAV 真实服务端验收仍待接入。
- 新增双设备 HTTP 同步契约与临时 SQLite/httptest 执行器，固定 mutationId 幂等、
  revision pull、409 冲突信封、tombstone、metadata/filters 和跨工作区隔离语义。
- Harmony 已接入账号登录/注册、Asset Store 会话、schema v4 同步字段、
  metadata/pull/push/filters、409 冲突保留/解决、401 回登录和账号切换前同步。
- Harmony 已接入外部日历订阅、只读事件和独立缓存数据库；外部日程不进入任务、
  Today 或矩阵统计，退出/切换账号会清理旧缓存。
- Harmony 已接入系统分享接收扩展：纯文本、链接和 HTML 分享会打开快速录入并预填，
  保存前不自动建任务；通知深链、普通启动和分享启动使用独立队列。
- Harmony 本地 JSON 备份与 Android 格式兼容，合并导入只补入缺失 ID，并保留
  `dirty`/服务器版本重置和提醒重排语义；备份不含 Token、密码或外部日历凭据。
- Harmony 已接入 Form Kit 今日任务卡片：2×2/4×4、浅色/深色、空态、接下来、
  200% 字体和卡片深链均已设备验证；定时刷新与真机恢复仍待补测。

## 3. 验证结果

| 验收项 | 结果 |
| --- | --- |
| Android Debug / R8 Release 构建 | 通过 |
| Kotlin JVM 测试 | 105 个通过 |
| Compose UI 设备测试 | 46 个通过；R8 独立设备用例 2/2，清理数据后通过 |
| Harmony Hypium | 156 个通过 |
| 双端行为向量 | 25/25 通过；字段错误、缺 id、多 id 三个负样例均能阻断 |
| HTTP 同步契约 | 两次干净运行均 9/9 场景、32/32 步骤；失败清理通过 |
| Harmony 真实 HTTP 验收 | 临时服务/合成账号：推送、拉取、离线、双冲突、401、筛选器 tombstone、账号切换、重启恢复 |
| Harmony 外部日历验收 | 合成 ICS 端到端 13/13；五种日历视图只读、错误缓存、重启恢复和退出清理通过 |
| Harmony 分享与备份验收 | 系统分享面板可见、文本/链接预填和保存通过；JSON 备份导出、合并、重复导入跳过和 RDB dirty 检查通过 |
| Harmony Form Kit 验收 | 2×2/4×4、浅色/深色、空态、接下来、200% 字体、深链和任务计数刷新通过 |
| Android 外部日历真实链路 | Go 服务/临时 SQLite/合成 ICS 的 8/8 设备场景通过；任务/矩阵隔离、错误缓存和重启恢复通过 |
| Go 测试 | 14 个通过（含旧库复合主键迁移） |
| Go race detector / vet | `go test -race ./...`、`go vet ./...` 通过 |
| Go Linux 交叉编译 | `CGO_ENABLED=0 GOOS=linux GOARCH=amd64` 构建通过 |
| Android lint | 0 error，83 warning，5 hint |
| Release 设备安装 | `emulator-5556` 实际版本 `1.2.0 (20)`，冷启动正常 |
| 多用户隔离 | 通过：用户 A/B 不同工作区；B 访问 A 的任务 404；B 的收集箱和今天为空 |
| 注册与登录策略 | 通过：首个账号接管 `ws_default`；重复邮箱冲突；错误密码 401；邮箱大小写不敏感；关闭注册返回 403 |
| 会话生命周期 | 通过：退出撤销当前会话；修改密码后旧会话和旧密码失效，新密码可登录 |
| 登录限流 | 通过：同一邮箱连续 8 次失败后第 9 次返回 429 |
| CLI | 通过：`login → whoami → list → logout` 连接真实 MySQL 服务 |
| Android ↔ MySQL 同步 | 通过：登录后拉取元数据与任务，账号卡片显示正确工作区和同步结果 |
| 测试数据清理 | 通过：最终数据库 `users=0 sessions=0 tasks=0`，默认工作区未认领 |

### 3.1 500 条任务 Release 性能

设备为 `emulator-5556`（`qinghui_visual_api36`）。本轮主壳拆分不改任务列表热路径，
但重新执行了 500 条 Release 设备用例，结果为：

| 指标 | 结果 |
| --- | --- |
| 15 次 Tab 切换，点击到辅助内容 | 中位 `168.29ms`，最大 `295.43ms` |
| Tab 窗口帧 P95 | `50.65ms` |
| 月历展开帧 P95 | `49.96ms` |
| 快速录入 IME 间隙 | `0px` |

门禁要求点击最大 `<300ms`、Tab/展开 P95 `<=25ms`，本轮未通过。同一模拟器复测
旧基线 `b05ad14 (0.8.1)` 也未通过：点击中位/最大 `258.32 / 331.37ms`，
Tab P95 `61.69ms`，展开 P95 `44.84ms`。当前 `emulator-5556` / SwiftShader
环境不能作为通过证据，需要在实体机或稳定硬件加速环境重建基线。

## 4. 部署与限制

- 生产环境必须使用 HTTPS 反向代理，数据库不要暴露公网。
- `QINGHUI_SECRET_KEY` 必须是独立随机值，用于外部日历凭据加密；不再有全局 `QINGHUI_API_TOKEN`。
- 首次部署后立即注册自己的账号；不开放新用户时设置 `QINGHUI_ALLOW_REGISTRATION=false`。
- 当前没有邮箱验证、找回密码、2FA、设备会话列表、邀请和多人工作区 UI。
- 修改密码接口已实现，但当前 Android 设置页尚未提供修改密码入口。
- iOS 仍大量使用系统默认 `TabView`、`List`、`DatePicker` 和 SF Symbols；三端一致性迁移仍在进行。
- Android 当前仍把 Material 图标作为临时图标源；接入 iOS/鸿蒙前要导出为同一套 SVG，不能改用 SF Symbols/SymbolGlyph。
- 外部日历服务端日志不记录订阅 URL 查询参数、用户名、密码或日程正文。
- 从 0.11.x 升级会先把四个元数据表的单列主键迁移为 `(workspace_id, id)`，再启动服务；升级前仍应先备份数据库。
- 从旧 Python 服务迁移前必须先备份 MySQL；Go 服务会补齐 `schema_migrations` 和外部日历表，不自动回滚旧库。
- 当前外部日历是只读；不支持从清辉清单 RSVP、修改或删除远端日程。
- `MainActivity.kt` 已降至 1994 行；编辑器草稿状态和最终数据刷新接线仍是架构债。
- Release 仍使用本地 debug 签名；正式分发前应配置长期签名。
- iOS 客户端未完成三端一致 UI；Harmony 客户端仍缺后台定时同步和 CalDAV 真实验收，
  Form Kit 的 30 分钟定时刷新与真机恢复也待补测。
- HarmonyOS 模拟器的代理提醒控制名额为 0，通知实际触发和系统动作待获批设备验收。
- Harmony M7 的全链路 UI 自动脚本未稳定收敛；核心路径已手工走查和截图，
  但不能把整条脚本标为通过。
- Harmony M8 的整轮 UI 自动脚本仍偶发被 HDC 布局转储阻塞；分阶段设备断言、
  数据库迁移和截图已通过，完整单轮自动门禁尚不稳定。

## 5. 数据与安全

- 任务继续以 Android SQLite 为本地事实源；配置清辉服务器后 revision 同步为主链路。
- 外部订阅与日程保存在 Go 服务端和独立 Android 缓存库，不写入任务表。
- CalDAV/ICS 订阅 URL 与凭据在服务端加密保存；客户端请求中只在新增或修改订阅时提交一次密码。
- 登录会话令牌在 Android 使用 Keystore 加密保存；密码不落盘。
- 删除订阅会删除服务端缓存的子日历、日程和本机外部日历缓存，不修改远端日历。
