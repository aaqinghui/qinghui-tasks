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

- [DONE] 工程规范、产品目标、数据模型和 API 文档。
- [DONE] 修复状态栏/导航栏安全区与底部导航遮挡。
- [DONE] 修复 lint error，建立测试依赖和首个 JVM 测试。
- [DONE] 快速录入解析器 v2：日期、时间、提醒、优先级、项目、标签。
- [DONE] 日历/矩阵分类多选、清单和标签筛选，以及日期/月份切换动效。
- [DONE] 今日待办桌面小组件与通知专项验收。
- [DONE] 任务完成 Snackbar 撤销；任务页保留已完成分区。
- [DONE] 快速录入、编辑、删除、返回层级和重启恢复的模拟器回归。
- [TODO] 拆分 `MainActivity.kt` 的页面与领域逻辑，新增代码不继续堆入。

验收：P0 功能在 `emulator-5556` 完整走通；`testDebugUnitTest`、
`assembleDebug`、`lintDebug` 全部通过。

## P1：后端与多端同步

- [DONE] FastAPI/关系型数据库后端骨架与初始建表。
- [DONE] token 鉴权、任务 CRUD、标签与元数据读取。
- [DONE] revision + mutation 同步、幂等、版本冲突处理。
- [DONE] Android HTTP transport、Keystore 配置和前台/后台同步。
- [DONE] Docker Compose；TLS/反向代理与备份仍需按部署环境完成。

验收：两台客户端/CLI 通过同一后端同步同一任务；断网、重试、冲突均有测试。

## P2：Agent 与自动化

- [DONE] `qinghui` CLI：`add/list/done/move/whoami`，支持 JSON 输出。
- [DONE] 自然语言 `agent add`，输出解析结果和确认文本。
- [DONE] Codex Skill：封装 CLI 使用、权限边界、幂等策略。
- [TODO] Webhook/自动化任务：每日摘要、逾期提醒、周计划草稿。

验收：Agent 能通过 CLI 新增任务且重复执行不产生重复数据，Android 同步可见。

## P3：体验深化

- [DONE] 统一视觉令牌、字体层级、圆角、按钮和底部导航。
- [DONE] 消除日历圆形控件的矩形 ripple，增加圆形按压、任务条和触觉反馈。
- [DONE] 主 Tab 改为底栏点击即时切换；页面状态使用 `SaveableStateHolder`，横滑只用于日期/月历/时间轴。
- [DONE] 建立“弹层 → 搜索 → 抽屉 → 二级设置 → 主分区 → 任务子页 → 桌面”的统一返回契约。
- [DONE] 月视图日期格直接显示任务标题条，月份切换改为跟手分页。
- [DONE] 简约月历与日程月历并存；日程月历占满内容区并在月历内部展开当天任务。
- [DONE] 修复月份页码累积偏移，单次滑动最多跨一个月。
- [DONE] 设置入口收敛到侧边栏；矩阵和日历顶栏移除重复项目。
- [DONE] 任务编辑页按高频信息优先重排，高级字段统一折叠到“更多设置”。
- [DONE] 重做矩阵、任务行、抽屉、快速录入和任务详情的视觉层级。
- [TODO] 已完成/归档/回收站视图。
- [TODO] 任务拖拽排序与批量操作。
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
