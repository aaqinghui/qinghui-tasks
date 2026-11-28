# Android 发布就绪审计

> 历史快照：本文记录迁移前 `android` 长分支上的发布审计。当前 `main` 是唯一主干和发布来源；
> 文中分支、提交数和“尚未合入 main”等状态仅用于保留当时的审计背景。

审计日期：2026-11-17（最终集成复核：2026-11-18）
历史分支：`android`
原始发布审计基线：`035ec91 Merge branch 'main' into android`
P0 主壳拆分复核基线：`86526ba`
P0 设置/外部日历复核基线：`d2b5bc6`
版本仍冻结在 `1.2.0 (20)`

## 1. 功能摘要

本分支冻结在 `1.2.0 (20)`，覆盖 Android 主线交付能力：

- 任务、矩阵、日历三个主分区，抽屉、底栏顺序、返回栈和安全区。
- 今天/收集箱/清单/搜索/已完成归档和任务编辑器。
- 重复任务、检查项、提醒、通知动作和本地 JSON 备份。
- 清辉服务器登录/同步/冲突，思源和 S3 兼容同步。
- 外部 ICS/WebCal/CalDAV 只读日历。
- Qh 组件基线、46 个统一 SVG、debug Gallery、fixture 页面金标和 390×844
  参考证据。

本次 P0 复核不新增功能，只做行为冻结的等价重构、验证和发布就绪审计。

## 2. 分支与合并审计

- `git status --short --branch`：`## android`，工作树 clean。
- 审计基线时 `main..android` 为 48 个提交（39 个非合并提交）；审计元数据提交
  单独计数，分支总数最终以 `git rev-list --count main..android` 为准。
- 文件变化：`app/` 61、`docs/android/` 108、`tools/` 5，共 174 个文件。
- 审计基线共享文件变化：**无**。第十四波按技术负责人授权新增
  `design/parity/behavior-vectors.json` 和 `docs/parity/BEHAVIOR_VECTORS.md`；
  未修改 `design/tokens.json`、现有 token/图标或其他共享文档。
- `app/build.gradle.kts` 只移除了 `material-icons-extended` 依赖，版本号和签名
  配置未改。
- `git merge-tree --write-tree android harmony` 退出码 0；
  `main..android` 与 `main..harmony` 没有同名文件交集，预计无文件级冲突。
- 合并后仍需重跑双端并排金标，确认共享契约没有语义漂移。

## 3. 验证矩阵

| 检查 | 结果 |
| --- | --- |
| `./gradlew :app:testDebugUnitTest` | 105/105 通过 |
| `./gradlew :app:assembleDebug` | 通过 |
| `./gradlew :app:lintDebug` | 0 error，83 warning，4 hints |
| `./gradlew :app:assembleDebugAndroidTest` | 通过 |
| `./gradlew :app:assembleRelease` | 通过 |
| `./gradlew :device-tests:assembleDebug` | 通过 |
| `InteractionRegressionTest` | 46/46，182.779 秒 |
| `DevicePerformanceTest` | 清理数据后 2/2 通过，12.727 秒；帧 P95 未达红线 |
| `BehaviorVectorsTest` | 7 个测试方法 / 25 个共享向量全部通过 |
| `tools/android_main_activity_audit.sh` | 通过，`MainActivity.kt` 1994/2000 行 |
| `tools/qh_usage_audit.sh --strict` | 退出码 0，全部欠账为 0 |
| `tools/qh_page_goldens.sh` | 退出码 0，390×844 页面金标已重生成 |
| `tools/qh_parity_goldens.sh` | 退出码 0，QhGlyph 语义映射 5 项 |
| `tools/verify-android-external-calendar.sh` | 8/8 场景通过，9 张截图和脱敏报告 |
| `emulator-5556` 走查 | 设置逐级返回、launcher、外部日历、通知完成和提醒授权路径正常 |

500 条 Release 设备用例至少有一次 2/2 通过，但帧指标仍高于 `docs/PERFORMANCE.md`
的 P95 `<=25ms` 红线，不能据此宣告完整性能门禁通过。复测明细见第 9 节。

## 4. 发布产物

| 项目 | 值 |
| --- | --- |
| versionName | `1.2.0` |
| versionCode | `20` |
| APK | `app-release.apk` |
| 大小 | `2,128,068` bytes |
| SHA-256 | `2c4ebefc1667ca9c5e1d843ffc51ba60960aaf4011801ba65c742a75c5f113be` |
| 签名 | Android Debug 证书，`CN=Android Debug` |
| 证书 SHA-256 | `0037e95b83935cd4e70093f1099ecb8a68e9f2935db0d21f901cf95ff0e6767d` |
| 冷启动 | `COLD`，约 1560ms（`emulator-5556`，设置/外部日历复核） |

release Manifest 不包含 `QhGalleryActivity`/`QhGoldenSeedActivity`，APK 内也不
包含 `qh_gallery`、`qh_parity` 或 fixture asset。

## 5. 提交列表

以下为审计基线 `035ec91` 的完整业务提交列表；`85184ab`、`3b8a341` 及本文件的
修正提交是发布审计元数据，不计入功能提交。

```text
035ec91 Merge branch 'main' into android
6e99c15 测试：确认主页面拆分无行为回归
45b4519 重构：抽取任务、矩阵与日历页面内容
1f17783 文档：记录第十一波设备回归结果
a0b8391 文档：更新 Harmony 对照参考索引
d88922f 测试：补充 Android 剩余功能参考金标
17e6491 测试：补充同步设置与管理弹窗回归
30dd5d4 重构：抽取项目分类标签管理弹窗
7cc815e 重构：抽取同步设置与冲突弹窗
fd4e69d Merge branch 'main' into android
439fe41 测试：补充 R8 与日历页面回归
ca7b3c5 重构：抽取选中日期任务列表
e75a17d 重构：抽取日历页头与溢出菜单
cb87513 Merge branch 'main' into android
91e05d0 测试：更新日历筛选/分页/年视图金标
4fcd0b0 重构：抽取年视图组件
c0bc76f 重构：抽取月份分页容器
8193f8c 重构：抽取日历筛选条
930cda9 Merge branch 'main' into android
39d41c9 文档：校正任务编辑器拆分行数
90b0d67 测试：重生成 fixture 页面金标
1bf7408 重构：拆分任务编辑器顶部栏与高级面板
7cfdf52 测试：接入双端共享页面夹具
aa15178 Merge branch 'main' into android
1fc942c 文档：记录双端页面差异与修正建议
3d14a91 测试：新增 Android 与 Harmony 并排金标
7967034 修复：统一并排审计发现的 Android 基线
427b08b Merge branch 'main' into android
4c99140 测试：更新时间轴与编辑器金标
d25da1c 界面：清理第一批页面语义色
ccd6c7d 重构：抽取任务编辑器页面组件
ebe187a 重构：抽取日历时间轴组件
d553046 Merge branch 'main' into android
5ceab71 测试：更新图标与页面金标
c71ece8 重构：抽取月历日期格组件
3e96216 重构：抽取矩阵象限组件
f209597 界面：补齐三端 SVG 图标源
5d995ba Merge branch 'main' into android
d44a354 文档：记录图标清单与剩余欠账
a65ff4f 界面：迁移高频图标到 QhIcon
21ff4bb 界面：建立三端统一 SVG 图标源
611e329 测试：补充 Android 页面金标与参考文档
e841eab 重构：抽取抽屉、页头与图标入口
f4e27ed 界面：修正 Gallery 尺寸与深色对比度
e0be06c Merge branch 'main' into android
a36e399 文档：补充 Android 组件欠账清单
101520b 界面：新增 Android Qh 组件 Gallery
0bc366b 重构：抽取任务行并收口高频页面组件
```

本轮外部日历验收追加：

- `c89290c`：修复刷新失败后的缓存状态、中文提示和 JVM 回归；
- `aeb1e18`：新增真实 Go 服务、合成 ICS、设备 UI/SQLite 断言和脱敏报告脚本。

## 6. 与 Harmony 的合并建议

1. 先把 `harmony` 合入 `main`，构建 Harmony 包并重跑其设备验收。
2. 再把 `android` 合入 `main`；当前 `android` 已包含最新 `main`（`db1d72d`），
   预计无冲突。
3. 两端进入同一 `main` 后，用当前 fixture 重跑 `tools/qh_parity_goldens.sh`，
   确认并排图不是旧证据。
4. 合并后重新生成 release APK，因为提交号、签名和构建时间会变化。

## 7. 发布前必须人工确认

- [ ] 配置正式签名 keystore，不再使用 Android Debug 证书。
- [ ] 按发布策略递增 `versionCode`，确认 `versionName` 与商店文案。
- [ ] 在正式签名包上重跑 release 构建、冷启动、任务/矩阵/日历/设置和通知授权。
- [ ] 对真实清辉服务器验证登录、401、冲突和断网重试；外部日历 ICS
  增删刷新成功路径已用仓库内 Go 服务、临时 SQLite 和合成 ICS 完成设备验收。
- [ ] 在 Android 8/12/16 或至少两台真机检查状态栏、导航栏、IME、200% 字体。
- [ ] 跑完 500 条 Release 性能门禁，记录帧 P95 和点击延迟。
- [ ] 确认正式包不含 debug Activity、fixture asset 和测试数据。
- [ ] 归档 ProGuard/R8 mapping、APK SHA-256 和 release notes。
- [ ] 合并 Harmony 后完成双端同状态金标和手势录屏。

## 8. 已知风险

- 500 条性能用例虽然有一次 2/2 通过，但帧 P95 仍超过红线，不能作为完整性能验收结论。
- release 仍使用 debug 签名，不能作为正式分发包。
- Harmony 分支尚未合入 `main`，双端一致性尚无最终合并后证据。
- `DevicePerformanceTest` 的快速录入用例依赖 IME 窗口状态；运行前必须
  `pm clear com.qinghui.tasks`，否则偶发失败。
- 模拟器冷启动和性能数据波动较大，正式发布前需在目标真机复测。

## 9. MainActivity P0 行为冻结复核

以下保留上一阶段审计记录；当前行数、测试数量和 R8 结果以第 10 节为准。

提交：

- `102c4ea`：拆分主壳状态与任务命令副作用。
- `86526ba`：建立 `MainActivity.kt` 结构门禁。

结构边界：

| 文件 | 行数 | 职责 |
| --- | ---: | --- |
| `MainActivity.kt` | 2777 | Activity、主题、主壳编排、抽屉、同步设置入口和页面回调 |
| `MainShellState.kt` | 73 | 分区恢复、可见性、根分区和返回层级决策 |
| `commands/TaskCommandPlanner.kt` | 135 | 完成、跳过、删除、顺延的纯任务变换规划 |
| `commands/TaskCommandCoordinator.kt` | 100 | 数据库、提醒调度和命令结果协调 |
| `TaskRepeatAndReminder.kt` | 94 | 重复规则与提醒时间解析/序列化 |
| `TaskPageComponents.kt` | 297 | 跨页面 Qh 页段、chip、快捷日期和重复范围弹窗 |

自动化结果：

- JVM：89/89；新增主壳 4 条、命令规划 6 条、重复/提醒 3 条。
- Debug、Lint、AndroidTest、Release、device-tests：全部构建通过。
- `InteractionRegressionTest`：44/44，83.794 秒。
- `tools/android_main_activity_audit.sh`：通过，2777/2800 行。
- `tools/qh_usage_audit.sh --strict`：通过，现有组件欠账仍为 0。

R8 设备复测：

1. 首次直接运行：导航/展开用例等待日历日期节点超时；随后 `pm clear` 复测。
2. 清理后第二次：导航断言发现一次点击等待超过 500ms；保留失败堆栈。
3. 再次清理后完整运行：2/2 通过，15 次点击中位/最大
   `211.41 / 263.89ms`，Tab 帧 P95 `51.15ms`，展开帧 P95 `56.23ms`，
   IME 三个焦点位置均为 `0px`。
4. 第四次完整运行：导航/展开用例通过，最大点击 `274.46ms`；快速录入用例
   捕获到一次 `MAX_VALUE` IME 间隙，单独清理数据复测 1/1 通过且三个焦点
   位置均为 `0px`。据此判定为模拟器 IME/窗口状态波动，但未忽略或改写测试。

完整设备走查和通知动作证据见 `docs/android/DEVICE_ACCEPTANCE.md`。

## 10. SyncController 与备份接线复核

以下为上一阶段历史记录，当前设置、launcher 和外部日历边界以第 11 节为准。

本阶段仍冻结 `1.2.0 (20)`，未改数据库 schema、备份 JSON、HTTP/思源/S3 协议、
任务命令、通知、主分区和返回层级。

结构边界：

| 文件 | 行数 | 职责 |
| --- | ---: | --- |
| `MainActivity.kt` | 2367（上一阶段） | Activity、主题、主壳编排、抽屉、页面状态、ActivityResult launcher 和 UI 回调 |
| `sync/SyncController.kt` | 737 | 同步重入排队、账号、连接测试、S3/思源设置、备份读写、冲突、会话失效清理 |
| `sync/SyncPresentation.kt` | 167 | 纯 UI 状态、同步请求决策、错误/成功文案、备份摘要 |
| `design/QhBackupMergeDialog.kt` | 49 | 原有备份摘要弹窗，布局与按钮文案不变 |
| `MainShellState.kt` | 73 | 分区恢复、可见性、根分区和返回层级决策 |
| `commands/TaskCommandPlanner.kt` | 135 | 完成、跳过、删除、顺延的纯任务变换规划 |
| `commands/TaskCommandCoordinator.kt` | 100 | 数据库、提醒调度和命令结果协调 |

控制器通过共享 repository、元数据 Store 和设置 Store 保持单一数据源；
`SyncUiState` 负责跨页面加载/状态/账号，`SyncEvent` 只用一次性事件传递 Toast、
数据刷新、备份摘要、提醒授权、登录成功返回和冲突队列清空。文件选择器仍由
ActivityResult launcher 启动，`SyncController` 只消费选中 URI 并通过
`ContentResolver` 完成读写；没有把权限、导航或 Compose 状态塞入平台控制器。

自动化结果：

- JVM：96/96；新增同步决策/文案/备份摘要 7 条。
- Debug、Lint（0 error）、AndroidTest、Release、device-tests：全部构建通过。
- `InteractionRegressionTest`：45/45，82.393 秒；新增备份弹窗摘要/确认回归。
- `DevicePerformanceTest`：先安装 Release 并 `pm clear`，最终 2/2 通过，10.422 秒。
- `tools/android_main_activity_audit.sh`：2367/2500 行（上一阶段）；同步客户端和备份编解码
  已加入 `MainActivity` 禁止项。
- `tools/qh_usage_audit.sh --strict`：退出码 0。

500 条 Release 指标：

| 指标 | 本轮结果 |
| --- | --- |
| 15 次点击到辅助内容 | 中位 `141.82ms`，最大 `253.01ms` |
| Tab 窗口帧 P95 | `61.78ms` |
| 月历展开帧 P95 | `51.11ms` |
| 快速录入三个焦点 IME 间隙 | `0px` |

点击延迟满足单次最大 `<300ms`，但 Tab/展开帧 P95 仍高于 `<=25ms` 红线，
因此本轮只能声明功能与 R8 黑盒回归通过，不能声明完整性能门禁通过。

最终全量复测前出现过一次导航最大点击 `307.73ms`；清理数据后定向导航复测
最大 `287.29ms` 通过。随后还遇到一次 IME 窗口未暴露，清理数据后定向复测
三个焦点均为 `0px`，再跑完整 2/2 通过。失败堆栈和阈值均保留，未改测试。

残余耦合：

- `showSettings`、设置子页显隐和返回恢复仍是 `QinghuiApp` 的 Compose 状态。
- `CreateDocument`/`OpenDocument` launcher 仍由 Compose 创建，控制器只接收 URI。
- 外部日历增删刷新仍直接留在 `MainActivity`，不属于本轮同步/备份控制器。
- 控制器 737 行接近建议上限，后续应按账号、备份、冲突拆分协作者，而不是继续加分支。

## 11. 设置导航、文件 launcher 与外部日历接线复核

本阶段仍冻结 `1.2.0 (20)`，未改视觉、文案、数据库 schema、备份 JSON、同步协议、
外部日历协议、任务命令、通知、筛选和 inset 语义。

提交：

- `e4fca20`：抽取设置导航与文件选择协调。
- `cdf22dc`：收口外部日历页面接线。
- `d2b5bc6`：补充设置返回与外部日历回归，并把结构门禁收紧到 2000 行。

结构边界：

| 文件 | 行数 | 职责 |
| --- | ---: | --- |
| `MainActivity.kt` | 1994 | Activity、主题、主分区/任务页状态、抽屉、数据刷新和页面编排 |
| `SettingsNavigationState.kt` | 126 | 设置页面栈、子层进入/退回、一次性登录/冲突事件和恢复路径 |
| `SettingsShellHost.kt` | 282 | 设置全屏页、同步与备份弹层、服务器/S3/冲突、备份 launcher 和摘要弹窗 |
| `ExternalCalendarController.kt` | 163 | 订阅/事件缓存读取、添加、刷新、删除、只读详情选择和错误反馈 |
| `ExternalCalendarPageHost.kt` | 32 | 外部日历页面、只读详情和页面级动作接线 |
| `PageTransition.kt` | 26 | 设置/外部日历/管理/已完成页共用的既有转场参数 |
| `TaskViewModels.kt` | 31 | 任务页、日历视图、月历样式和排序模式枚举 |
| `sync/SyncController.kt` | 737 | 同步/账号/备份/冲突副作用；不持有 Compose 状态或 ActivityResult |

返回与事件：

- 设置栈固定为 `Root → SyncAndBackup → HttpServer/S3/Conflicts`，或
  `Root → ExternalCalendars`；系统返回逐级弹栈，根页返回关闭设置并恢复原主分区。
- 登录完成只关闭服务器子页，冲突队列清空只关闭冲突子页；两者都回到同步与备份，
  不重置主分区或任务页。
- 设置打开时抽屉手势和底层主分区交互关闭；关闭设置后恢复原主分区和页面状态。
- `CreateDocument`/`OpenDocument` 与备份摘要弹窗位于 `SettingsShellHost`，
  `SyncController` 仍只消费 URI 和读写内容。
- 外部日历仍是独立 SQLite 缓存和只读领域，不写任务表，不进入今天/逾期/矩阵/
  完成统计。

自动化与设备结果：

- JVM：103/103；新增设置栈、恢复、一次性事件和外部事件映射测试。
- Debug、Lint（0 error）、AndroidTest、Release、device-tests：全部构建通过。
- `InteractionRegressionTest`：46/46，84.346 秒。
- `DevicePerformanceTest`：清理数据后最终 2/2 通过，11.463 秒。
- `tools/android_main_activity_audit.sh`：1994/2000 行；禁止应用壳重新持有设置
  弹层、文件 launcher、外部日历 store/client 或同步客户端。
- `tools/qh_usage_audit.sh --strict`：退出码 0，页面层组件/图标/语义色欠账为 0。

500 条 Release 指标：

| 指标 | 本轮结果 |
| --- | --- |
| 15 次点击到辅助内容 | 中位 `168.29ms`，最大 `295.43ms` |
| Tab 窗口帧 P95 | `50.65ms` |
| 月历展开帧 P95 | `49.96ms` |
| 快速录入三个焦点 IME 间隙 | `0px` |

点击最大延迟低于 300ms，但帧 P95 仍高于 25ms 红线，因此本轮只声明功能、返回栈、
launcher、外部日历隔离和 R8 黑盒回归通过，不声明完整性能门禁通过。

外部日历真实链路最终复测的 500 条 Release 指标为：点击中位/最大
`180.03 / 270.46ms`，Tab 帧 P95 `59.67ms`，展开帧 P95 `78.07ms`，
快速录入三个焦点 IME 间隙均为 `0px`。点击最大延迟满足门禁，帧 P95 仍未达标，
阈值未修改。

设备走查：

- 日历 → 抽屉 → 设置 → 同步与备份 → 服务器/S3，逐级返回不跳页；关闭设置恢复
  原日历 `2027年1月`，设置滚动位置保持。
- 设置打开时左缘滑动不打开抽屉；底层任务/矩阵/日历不可交互。
- 备份导出取消、导出成功、导入取消、无效 JSON、有效备份合并恢复均停留在正确子页。
- 外部日历 fixture 显示只读日程和详情；添加弹窗可打开/取消，刷新和删除在不可达
  fixture 服务器下报错且订阅保留；返回先回设置再回日历。
- 今天页仍只显示 3 项任务，矩阵不显示外部日程；通知完成广播使待完成数从 3 降到 2。
- 快速录入 `18:00` 提醒触发通知授权，允许后任务创建并写入 18:00 闹钟。

残余风险：

- 外部日历删除、刷新和添加的远端成功路径已在第 13 节用仓库内 Go 服务、临时
  SQLite 和合成 ICS 完成端到端验收；CalDAV 真实服务端、公网 TLS 和证书错误仍
  需要独立环境验证。
- 本轮模拟器未再次展示精确闹钟系统设置页，精确定时授权需在目标真机复测。
- `SyncController.kt` 仍为 737 行；后续应按账号、备份、冲突继续拆分协作者。
- 帧 P95 仍高于性能红线；发布前仍需在目标真机跑完整 500 条门禁。

## 12. 双设备 HTTP 同步契约

本节记录双设备同步契约基础设施及随后的协议兼容修复；不改 Android UI、SQLite
schema、任务字段、通知或备份语义。契约和执行方式见
`docs/android/SYNC_CONTRACT.md`。

- 契约：`tools/testdata/sync-contract/v1.json`，9 类场景、32 个步骤。
- 执行器：`tools/sync-contract-runner/`，真实 `httpapi.New` + 临时 SQLite +
  `httptest` 随机端口，不依赖生产 MySQL、真实账号或私人服务器。
- 证据：`docs/android/evidence/sync-contract/report.json` 与
  `report-run-1.json`，两次干净运行均 `9/9` 场景、`32/32` 步骤通过。
- 清理：HTTP server、SQLite handle、临时数据库和目录均关闭/删除；失败路径另有
  `TestRunContractCleansUpAfterFailure`。
- 兼容修复：`filters/sync` 更新保留客户端 `updatedAt`，并补
  `TestFilterSyncPreservesUpdatedAtAndTombstone`。
- 冲突修复：`sync/push` 409 现在包含当前 `revision`、首个冲突的
  `mutationId/entityType/entityId` 和完整 `serverEntity` Task DTO；冲突事务回滚，
  不推进 revision、不写 oplog 或 mutation receipt。
- 设备来源：sync push 的 `task.updatedBy` 优先取 `payload.deviceId`，其次
  `X-Device-Id`，两者都为空时固定为 `unknown`；普通 CRUD 行为不变。
- 当前语义：`baseRevision` 仍只是请求元数据，不是 workspace revision 乐观锁；
  冲突只按 `mutation.baseVersion` 判定。当前一次 409 只返回批内第一个冲突，客户端
  仍需重新 pull 覆盖后续变更。
- 契约 `knownDeviations` 已清空；Go 回归覆盖 409 信封、Task DTO 形状、设备优先级
  与 `unknown` 回退。

## 13. 外部日历真实 Go 服务链路

本节记录 P0 外部日历端到端验收；版本仍冻结在 `1.2.0 (20)`，未修改 API、SQLite
schema、备份 JSON、同步协议或正式签名配置。

基础设施：

- `tools/verify-android-external-calendar.sh`：临时服务、合成 ICS、账号准备、
  设备安装/清理、UI 驱动、数据库断言、截图和报告汇总；
- `tools/external-calendar-e2e-server/`：直接加载仓库内 `httpapi.New` 和临时
  SQLite，在随机回环端口运行，不读取真实 `.env`；
- 临时数据库、服务二进制、UI XML、账号凭据和中间截图均在退出时清理；
  服务二进制与 `.work/` 已加入 `.gitignore`。

覆盖：

- 8/8 场景通过；
- 登录、订阅新增、成功刷新、日历只读展示、详情、错误缓存、删除和重启恢复；
- 合成 ICS 覆盖每日重复、单次改期例外、全天事件、地点和说明；
- 客户端外部事件 11 条、任务表 0 条；服务端任务表 0 条；
- 错误前后客户端外部事件缓存均为 11 条；
- 删除后服务端订阅、客户端订阅和客户端事件缓存均归零；
- 重启后外部事件缓存恢复且任务表仍为 0。

修复：

- 刷新失败后仍回拉订阅/事件状态，使订阅卡片进入 `error`；
- 订阅卡片和 Toast 改为中文可操作提示，隐藏上游英文异常和地址细节；
- 登录失效保留重新登录提示；
- 新增 JVM 测试覆盖错误文案和缓存保留策略。

证据：

- `docs/android/evidence/external-calendar/verification.json`
- `docs/android/evidence/external-calendar/01-subscription-list.png` 至
  `09-restart-recovered.png`
- 390×844 逻辑视口，原始截图 1170×2532
- 完整运行方式与限制见 `docs/android/EXTERNAL_CALENDAR_E2E.md`

## 12. 2026-11-18 最终集成复核

集成树：`main`，包含 Android 性能重构合并提交 `1e6dd51`。

| 检查 | 结果 |
| --- | --- |
| `./gradlew :app:testDebugUnitTest` | 105/105，0 failure / 0 error |
| `./gradlew :app:lintDebug` | 0 error，83 warning，4 hint |
| Debug / Release / AndroidTest / device-tests 构建 | 全部通过 |
| `InteractionRegressionTest` | 46/46，89.192 秒 |
| `DevicePerformanceTest` 导航/展开 | 未通过：点击最大 326.25ms，Tab P95 63.78ms，展开 P95 66.25ms |
| `DevicePerformanceTest` 快速录入 | 单独运行通过，三个焦点位置 IME 间隙均为 0px；整套运行偶发窗口状态失败 |
| 外部日历真实链路 | 8/8 场景通过，9 张截图 |
| 页面金标 | 390×844 重新生成并通过结构检查 |
| `android_main_activity_audit.sh` | 通过，`MainActivity.kt` 1994/2000 行 |
| `qh_usage_audit.sh --strict` | 通过，组件欠账全部为 0 |

性能逐帧结果：Compose layout P95 `0.09ms`、draw P95 `15.89ms`、GPU P95
`26.62ms`。GPU 单阶段已超过 25ms，当前模拟器的 guest EGL 为 `emulation`，
不能作为实体机结论；完整证据见
`docs/android/evidence/performance/500-task-2026-11-18/`。

最终 Release APK：`2,128,068` bytes，SHA-256
`2c4ebefc1667ca9c5e1d843ffc51ba60960aaf4011801ba65c742a75c5f113be`。
仍使用 Android Debug 证书，只能作为装机试用包，不能作为正式商店分发包。
