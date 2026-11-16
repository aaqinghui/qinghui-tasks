# 清辉清单交付说明

## 1. 本次交付

- 推荐安装包（R8 优化，1.2.0 / versionCode 20）：`app/build/outputs/apk/release/app-release.apk`
- Release 大小：`2,124,544` 字节（约 2.0 MiB）
- Release SHA-256：`06e747d94b6a6b9d66c1593524ade4b7925207ce2a8588982d7a973c6f8dfcfa`
- 调试 APK：`app/build/outputs/apk/debug/app-debug.apk`
- Debug SHA-256：`b8d53657262dfb6226559706e3d187612955828b8fd4663362bed829c77a156c`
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
- 新增底栏、chip、checkbox、switch、radio、输入框、日期选择器和时间选择器设备测试，设备测试总数 22。
- 保留 1.0.0 的用户系统、Go 多用户后端、MySQL 同步、外部日历和原有任务功能；iOS/鸿蒙尚未按该契约迁移。

## 3. 验证结果

| 验收项 | 结果 |
| --- | --- |
| Android Debug / R8 Release 构建 | 通过 |
| Kotlin JVM 测试 | 59 个通过 |
| Compose UI 设备测试 | 22 个通过（含登录/注册表单、Qh 组件与日期/时间选择器） |
| Go 测试 | 14 个通过（含旧库复合主键迁移） |
| Go race detector / vet | `go test -race ./...`、`go vet ./...` 通过 |
| Go Linux 交叉编译 | `CGO_ENABLED=0 GOOS=linux GOARCH=amd64` 构建通过 |
| Android lint | 0 error，86 warning，5 hint |
| Release 设备安装 | `emulator-5556` 实际版本 `1.2.0 (20)`，冷启动正常 |
| 多用户隔离 | 通过：用户 A/B 不同工作区；B 访问 A 的任务 404；B 的收集箱和今天为空 |
| 注册与登录策略 | 通过：首个账号接管 `ws_default`；重复邮箱冲突；错误密码 401；邮箱大小写不敏感；关闭注册返回 403 |
| 会话生命周期 | 通过：退出撤销当前会话；修改密码后旧会话和旧密码失效，新密码可登录 |
| 登录限流 | 通过：同一邮箱连续 8 次失败后第 9 次返回 429 |
| CLI | 通过：`login → whoami → list → logout` 连接真实 MySQL 服务 |
| Android ↔ MySQL 同步 | 通过：登录后拉取元数据与任务，账号卡片显示正确工作区和同步结果 |
| 测试数据清理 | 通过：最终数据库 `users=0 sessions=0 tasks=0`，默认工作区未认领 |

### 3.1 500 条任务 Release 性能

设备为 `emulator-5556`（`qinghui_visual_api36`）。本轮改动集中在账号、同步入口和设置页，
未改任务列表热路径；未重新采集性能基线，沿用 0.10.0 数据：

| 指标 | 结果 |
| --- | --- |
| 15 次 Tab 切换，点击到辅助内容 | 中位 `283.09ms`，最大 `306.58ms` |
| Tab 窗口帧 P50 / P95 / 最大 | `32.10 / 61.56 / 71.37ms` |
| 月历展开帧 P50 / P95 / 最大 | `25.40 / 45.76 / 50.43ms` |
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
- `MainActivity.kt` 仍偏大，且仍保留不可达的旧编辑器函数，是后续架构债。
- Release 仍使用本地 debug 签名；正式分发前应配置长期签名。
- iOS/鸿蒙客户端未完成本功能 UI；API 可供后续复用。

## 5. 数据与安全

- 任务继续以 Android SQLite 为本地事实源；配置清辉服务器后 revision 同步为主链路。
- 外部订阅与日程保存在 Go 服务端和独立 Android 缓存库，不写入任务表。
- CalDAV/ICS 订阅 URL 与凭据在服务端加密保存；客户端请求中只在新增或修改订阅时提交一次密码。
- 登录会话令牌在 Android 使用 Keystore 加密保存；密码不落盘。
- 删除订阅会删除服务端缓存的子日历、日程和本机外部日历缓存，不修改远端日历。
