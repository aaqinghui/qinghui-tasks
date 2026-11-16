# 清辉清单交付说明

## 1. 本次交付

- 推荐安装包（R8 优化，0.11.1 / versionCode 17）：`app/build/outputs/apk/release/app-release.apk`
- Release 大小：`2,144,192` 字节（约 2.0 MiB）
- Release SHA-256：`aa047e9bf25bd673e5f7ff8d01a2d7054cb5205f7307b3d485c024abeea5fae6`
- 调试 APK：`app/build/outputs/apk/debug/app-debug.apk`
- Debug SHA-256：`7f63e4264d4347f2dca0b836aa142eea70fa2eda8b6bcbd3a6d250213f6ada52`
- 服务器：`server/`，Go 1.24 + GORM，生产 MySQL 8.4 / 开发 SQLite
- 外部日历：ICS / WebCal 与通用 CalDAV 连接器
- 主工程说明：`README.md`
- Agent 开发规范：`AGENTS.md`
- 性能红线：`docs/PERFORMANCE.md`
- 数据模型与 API：`docs/DATA_MODEL.md`、`docs/API.md`

## 2. 本次功能

- 设置页新增“外部日历订阅”，支持 ICS / WebCal 地址和通用 CalDAV。
- 分类新增与编辑支持内置图标面板，按工作、学习、生活、健康、财务等分组提供 56 个 Unicode emoji 图标，也可清除图标。
- 管理分类页改为显示分类自己的图标；只有分类未设置图标时才回退到默认标签图标。
- 订阅由 Go 服务器统一抓取，客户端不上传本地日历权限，也不保存 CalDAV 密码。
- 服务器用 AES-GCM 加密凭据；客户端只接收日历元数据和展开后的只读日程。
- RRULE、RDATE、EXDATE、跨日日程和 `RECURRENCE-ID` 例外按查询窗口动态展开，不预建未来数百周记录。
- 外部日程使用独立数据库 `qinghui_external_calendars.db`，不进入任务表、任务同步 oplog、Today 或矩阵统计。
- 日历月视图、日期展开面板和日程列表显示外部日程；使用日历图标区分，点击只打开只读详情。
- 当前缓存窗口为最近一年、未来一年；切换到更远月份时按可视范围继续拉取。
- Python/FastAPI 服务端已删除，任务 CRUD、revision 同步、筛选器、Agent 快速录入、Docker 和 MySQL/SQLite 支持已迁移到 Go。

## 3. 验证结果

| 验收项 | 结果 |
| --- | --- |
| Android Debug / R8 Release 构建 | 通过 |
| Kotlin JVM 测试 | 59 个通过 |
| Compose UI 设备测试 | 14 个通过 |
| Go 测试 | 10 个通过 |
| Go race detector / vet | `go test -race ./...`、`go vet ./...` 通过 |
| Go Linux 交叉编译 | `CGO_ENABLED=0 GOOS=linux GOARCH=amd64` 构建通过 |
| Android lint | 0 error，79 warning，3 hint |
| iOS 核心检查 | `swift build` 与 `QinghuiCoreCheck` 通过 |
| Release 设备安装 | `emulator-5556` 实际版本 `0.11.1 (17)` |
| ICS 端到端 | App 配置 Go 服务后添加订阅，月历显示 5 个 RRULE 实例，日期面板与只读详情正常 |
| 只读隔离 | 外部日程不能完成、编辑或进入 Today/矩阵；任务接口与外部日程表分离 |
| Docker Compose | `docker compose config` 解析通过 |
| Docker 镜像构建 | 未执行：本机 Docker/OrbStack daemon 未启动 |
| MySQL 实例运行 | 通过：MySQL 8.4.3，`utf8mb4_0900_ai_ci`，Go 服务自动创建 17 张项目表 |
| Android ↔ MySQL 同步 | 通过：服务器创建任务 → App 拉取显示 → App 完成 → 服务器确认 `completed=true`、`version=2` |
| 全路由 API smoke | 通过：health、鉴权、metadata、任务 CRUD/patch/move/complete/delete、sync pull/push、filters、agent、外部日历新增/编辑/刷新/子日历修改/事件查询/删除 |
| CalDAV 实例联调 | 未执行：没有可用 CalDAV 测试账户；使用 `emersion/go-webdav` 客户端实现 |

### 3.1 500 条任务 Release 性能

设备为 `emulator-5556`（`qinghui_visual_api36`）。本次只增加分类图标对话框，未改热路径；
沿用 0.10.0 的 Release 基线：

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
- `QINGHUI_API_TOKEN` 与 `QINGHUI_SECRET_KEY` 使用不同的随机值；后者用于外部日历凭据加密。
- 外部日历服务端日志不记录订阅 URL 查询参数、用户名、密码或日程正文。
- 从旧 Python 服务迁移前必须先备份 MySQL；Go 服务会补齐 `schema_migrations` 和外部日历表，不自动回滚旧库。
- 当前外部日历是只读；不支持从清辉清单 RSVP、修改或删除远端日程。
- `MainActivity.kt` 仍偏大，且仍保留不可达的旧编辑器函数，是后续架构债。
- Release 仍使用本地 debug 签名；正式分发前应配置长期签名。
- iOS/鸿蒙客户端未完成本功能 UI；API 可供后续复用。

## 5. 数据与安全

- 任务继续以 Android SQLite 为本地事实源；配置清辉服务器后 revision 同步为主链路。
- 外部订阅与日程保存在 Go 服务端和独立 Android 缓存库，不写入任务表。
- CalDAV/ICS 订阅 URL 与凭据在服务端加密保存；客户端请求中只在新增或修改订阅时提交一次密码。
- API Token 在 Android 使用 Keystore 加密保存。
- 删除订阅会删除服务端缓存的子日历、日程和本机外部日历缓存，不修改远端日历。
