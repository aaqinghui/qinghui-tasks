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
- [DONE] 拆分 `MainActivity.kt` 的页面与领域逻辑，新增代码不继续堆入；
  当前 1994 行、结构门禁 2000 行；同步/备份、设置导航、文件 launcher 和
  外部日历页面均已拆出。后续继续拆编辑器草稿状态和最终数据刷新接线。

验收：P0 功能在 `emulator-5556` 完整走通；`testDebugUnitTest`、
`assembleDebug`、`lintDebug` 全部通过。

## P1：后端与多端同步

- [DONE] Go/关系型数据库后端骨架、初始建表和从 Python 服务的迁移。
- [DONE] token 鉴权、任务 CRUD、标签与元数据读取。
- [DONE] revision + mutation 同步、幂等、版本冲突处理。
- [DONE] Android HTTP transport、Keystore 配置和前台/后台同步。
- [DONE] Docker Compose；TLS/反向代理与备份仍需按部署环境完成。
- [DONE] 通用外部日历订阅：ICS/WebCal、CalDAV、后台刷新和只读日历层。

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
- [DONE] 已完成策略（展开/折叠/隐藏）与全屏归档视图。
- [DOING] Android 和 HarmonyOS 任务多选、批量改期、批量移动清单和清单内拖拽排序。
- [TODO] 专注时长/番茄钟（若不影响核心任务流）。
- [TODO] 日历拖拽改期、冲突时间可视化。
- [DONE] 主题、字号、品牌配色、动态取色与底栏显示/隐藏/排序设置。
- [DONE] 单 Tab 根页返回、月历展开返回和系统导航栏安全区。
- [DONE] 通知品牌图标与任务名优先展示。
- [DONE] 主分区保留组合、未选中页面零绘制，切换不再整页重建。
- [DONE] 矩阵改为左对齐独立任务卡，移除所有完成入口和误触路径。
- [DONE] 快速录入标题/描述/多行输入均与 IME 保持 0px 缝隙。
- [DOING] 月历日期投影缓存与固定尺寸展开布局已完成；500 条任务性能门禁仍需在实体机重建基线。
- [DONE] R8 优化包、独立黑盒设备验收 APK 与窗口帧基线。
- [DONE] 鸿蒙端 Stage 工程、任务核心、六种日历视图和矩阵已完成设备验收；
  提醒、HTTP 同步和桌面卡片仍待补，实施状态见 `docs/PARITY.md`。
- [TODO] iOS 模拟器构建验证；未验证前保持非交付状态。

## P4：鸿蒙端

- [DONE] Android 品牌组件层完成：按钮、输入、弹层、导航、选择器、日期/时间、底栏、进度和 Snackbar 已接入 `Qh*` 组件。
- [DOING] 三端共享设计令牌和 `Qh*` 组件契约已定义；iOS 迁移待做，图标 SVG 统一导出待做。
- [DONE] 调研 DevEco/SDK 版本、ArkTS/ArkUI、Navigation、状态管理 V2、HTTP、RelationalStore、提醒、后台任务、Form Kit、测试与签名。
- [DONE] Command Line Tools 26、SDK API 26、调试签名、模拟器和设备验收链路。
- [DONE] `harmony/` Stage 工程骨架、Navigation、三个主分区、主题与安全区。
- [DONE] RelationalStore 本地任务闭环和任务编辑器。
- [BLOCKED] `reminderAgentManager` 代理提醒、完成/延后动作和重排对账：
  代码、纯逻辑测试和深链已完成；当前模拟器 `valid=0`，需进入平台控制名单的
  HarmonyOS 真机做实际通知与动作验收。
- [DONE] 登录/注册、Asset Store 会话、HTTP revision pull/push、冲突和账号切换。
- [TODO] WorkSchedulerExtensionAbility 后台定时同步与系统唤醒对账。
- [DONE] 列表/日/三日/周/月/年六种日历视图、重复任务动态投影和四象限矩阵。
- [DONE] 未来 7 天、已完成展开/折叠/隐藏、独立归档页和 200% 字体证据。
- [DONE] 清单新建/归档/恢复、分类颜色/emoji、标签分组与安全删除。
- [DONE] 任务页组合筛选、自定义筛选器 tombstone 和当前视图范围内搜索。
- [DOING] 外部日历 ICS/WebCal/CalDAV 只读订阅与独立缓存；
  ICS 设备端到端通过，CalDAV 共用同一 DTO/UI，但真实 CalDAV 服务端到端待补。
- [DONE] 系统分享文本进入快速录入，覆盖纯文本、链接和超长文本；系统分享面板、
  预填、保存和普通启动/通知深链隔离已设备验收。
- [DONE] 本地 JSON 备份导出与合并恢复，兼容任务、重复、提醒、检查项、标签、
  清单、分类和筛选器；只补缺失 ID，不覆盖本机数据。
- [DONE] Form Kit 今日任务卡片，2×2/4×4、深色、空态、接下来、200% 字体和
  卡片深链已在 API 26 模拟器验收；平台 30 分钟定时刷新和真机恢复待补测。
- [DONE] Hypium 纯逻辑与组件测试、390×844 视觉证据和模拟器设备验收。
- [TODO] 真机通知/后台/卡片验收和正式发布签名。

## 已知风险

- `MainActivity.kt` 已降至 1994 行；编辑器草稿状态和最终数据刷新接线仍在应用壳，
  禁止把新功能继续堆入。
- `SharedPreferences` 元数据与任务表不在同一事务，HTTP 同步前需迁移。
- 默认 Android 镜像的系统导航条可能覆盖底栏；必须使用 WindowInsets 验收。
- 真实思源服务器和 S3 环境未纳入自动测试，需保留 mock 与手工验收说明。
- 自然语言日期解析容易受“下周一”“月底”“工作日”等语义影响，必须有边界测试。
- HarmonyOS 普通应用的代理提醒数量由平台管控；当前模拟器返回 `1700002` 且
  `valid=0`，不能把代码通过当成真实通知已交付。
