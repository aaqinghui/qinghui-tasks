# 清辉清单路线图

状态说明：`DONE` 已设备验收；`DOING` 正在开发；`TODO` 未开始；
`BLOCKED` 缺外部条件。未经真实设备验证的项目不得标 `DONE`。

## 已完成基础

- [x] Android Kotlin/Compose、SQLite、通知、小组件、分享入口。
- [x] 收集箱/今天/未来/清单/矩阵/六种日历视图。
- [x] 父子任务、检查清单、标签、项目/分类、重复实例、多提醒。
- [x] 思源 JSON、S3、WorkManager、备份导入导出和冲突记录。
- [x] HTML 交互原型与移动端日历/动效细化。
- [x] `qinghui_visual_api36` 默认镜像可在 `emulator-5556` 截图验收。

## P0：可交付质量

- [DOING] 工程规范、产品目标、数据模型和 API 文档。
- [DOING] 修复状态栏/导航栏安全区与底部导航遮挡。
- [TODO] 修复 lint error，建立测试依赖和首个 JVM 测试。
- [TODO] 快速录入解析器 v2：日期、时间、提醒、优先级、项目、标签。
- [TODO] 任务完成后撤消/已完成视图，避免误触后不可恢复。
- [TODO] 快速录入、编辑、删除、重启恢复的模拟器回归。
- [TODO] 拆分 `MainActivity.kt` 的页面与领域逻辑，新增代码不继续堆入。

验收：P0 功能在 `emulator-5556` 完整走通；`testDebugUnitTest`、
`assembleDebug`、`lintDebug` 全部通过。

## P1：后端与多端同步

- [TODO] FastAPI/关系型数据库后端骨架与迁移。
- [TODO] token 鉴权、任务 CRUD、元数据 CRUD。
- [TODO] revision + mutation 同步、幂等、冲突处理。
- [TODO] Android HTTP transport 与设置页。
- [TODO] Docker Compose、TLS/反向代理说明、备份恢复。

验收：两台客户端/CLI 通过同一后端同步同一任务；断网、重试、冲突均有测试。

## P2：Agent 与自动化

- [TODO] `qinghui` CLI：`add/list/done/move/whoami`，支持 JSON 输出。
- [TODO] 自然语言 `agent add`，输出解析结果和确认文本。
- [TODO] Codex Skill：封装 CLI 使用、权限边界、幂等策略。
- [TODO] Webhook/自动化任务：每日摘要、逾期提醒、周计划草稿。

验收：Agent 能通过 CLI 新增任务且重复执行不产生重复数据，Android 同步可见。

## P3：体验深化

- [TODO] 已完成/归档/回收站视图。
- [TODO] 任务拖拽排序、批量操作、撤销 Snackbar。
- [TODO] 专注时长/番茄钟（若不影响核心任务流）。
- [TODO] 日历拖拽改期、冲突时间可视化。
- [TODO] 主题与底栏顺序设置真正落到 Android。
- [TODO] iOS 模拟器和鸿蒙端构建验证；未验证前保持非交付状态。

## 已知风险

- `MainActivity.kt` 过大，新增功能前先抽取纯逻辑和页面。
- `SharedPreferences` 元数据与任务表不在同一事务，HTTP 同步前需迁移。
- 默认 Android 镜像的系统导航条可能覆盖底栏；必须使用 WindowInsets 验收。
- 真实思源服务器和 S3 环境未纳入自动测试，需保留 mock 与手工验收说明。
- 自然语言日期解析容易受“下周一”“月底”“工作日”等语义影响，必须有边界测试。
