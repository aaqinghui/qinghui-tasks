# 清辉清单交付说明

## 1. 本次交付

- 推荐安装包（R8 优化，1.0.0 / versionCode 18）：`app/build/outputs/apk/release/app-release.apk`
- Release 大小：`2,160,572` 字节（约 2.1 MiB）
- Release SHA-256：`bf7946df74c5df88db960f002453ce1babd95beff30c3674718ac9cfc922dbad`
- 调试 APK：`app/build/outputs/apk/debug/app-debug.apk`
- Debug SHA-256：`e2d26e32cf42b7cd9dc4208389786866f6d961df2575994601e80426960bbfff`
- 服务器：`server/`，Go 1.24 + GORM，生产 MySQL 8.4 / 开发 SQLite
- 外部日历：ICS / WebCal 与通用 CalDAV 连接器
- 主工程说明：`README.md`
- Agent 开发规范：`AGENTS.md`
- 用户系统设计：`docs/USER_SYSTEM.md`
- 性能红线：`docs/PERFORMANCE.md`
- 数据模型与 API：`docs/DATA_MODEL.md`、`docs/API.md`

## 2. 本次功能

- 新增用户系统：邮箱注册、登录、退出、修改密码 API；Android 设置页提供登录/注册、账号卡片、切换账号和退出登录。
- 密码使用 bcrypt cost 12；会话令牌为 32 字节随机值，数据库只保存 SHA-256 哈希，默认 30 天有效并可撤销。
- 首个注册账号接管既有默认工作区；后续账号自动创建独立工作区。项目、分类、文件夹和看板列改为 `(workspace_id, id)` 复合主键。
- 所有任务、元数据、同步、Agent 和外部日历接口按会话工作区隔离；跨工作区访问返回 404。
- 登录失败按邮箱和来源 IP 限流；修改密码撤销该用户全部会话；`QINGHUI_ALLOW_REGISTRATION` 可关闭自助注册。
- Android 切换账号前强制同步，成功后清空本机任务、外部日历缓存、元数据、界面状态和旧账号本地通知；同步失败拒绝切换。
- CLI 新增 `qinghui login/register/logout`，会话写入权限为 `600` 的配置文件；Agent Skill 同步更新。
- 保留 0.11.x 的 Go 后端、MySQL 同步、外部日历、分类图标和原有任务功能。

## 3. 验证结果

| 验收项 | 结果 |
| --- | --- |
| Android Debug / R8 Release 构建 | 通过 |
| Kotlin JVM 测试 | 59 个通过 |
| Compose UI 设备测试 | 15 个通过（含登录/注册表单） |
| Go 测试 | 14 个通过（含旧库复合主键迁移） |
| Go race detector / vet | `go test -race ./...`、`go vet ./...` 通过 |
| Go Linux 交叉编译 | `CGO_ENABLED=0 GOOS=linux GOARCH=amd64` 构建通过 |
| Android lint | 0 error，84 warning，3 hint |
| Release 设备安装 | `emulator-5556` 实际版本 `1.0.0 (18)`，冷启动正常 |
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
- 修改密码接口已实现，但 Android 1.0.0 设置页尚未提供修改密码入口。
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
