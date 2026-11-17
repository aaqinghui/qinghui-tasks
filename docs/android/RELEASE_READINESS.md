# Android 发布就绪审计

审计日期：2026-11-17
分支：`android`
原始发布审计基线：`035ec91 Merge branch 'main' into android`
P0 主壳拆分复核基线：`86526ba`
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
| `./gradlew :app:testDebugUnitTest` | 96/96 通过 |
| `./gradlew :app:assembleDebug` | 通过 |
| `./gradlew :app:lintDebug` | 0 error，83 warning，4 hints |
| `./gradlew :app:assembleDebugAndroidTest` | 通过 |
| `./gradlew :app:assembleRelease` | 通过 |
| `./gradlew :device-tests:assembleDebug` | 通过 |
| `InteractionRegressionTest` | 45/45，82.393 秒 |
| `DevicePerformanceTest` | 清理数据后 2/2 通过，10.422 秒；帧 P95 未达红线 |
| `BehaviorVectorsTest` | 7 个测试方法 / 25 个共享向量全部通过 |
| `tools/android_main_activity_audit.sh` | 通过，`MainActivity.kt` 2367/2500 行 |
| `tools/qh_usage_audit.sh --strict` | 退出码 0，全部欠账为 0 |
| `tools/qh_page_goldens.sh` | 退出码 0，390×844 页面金标已重生成 |
| `tools/qh_parity_goldens.sh` | 退出码 0，QhGlyph 语义映射 5 项 |
| `emulator-5556` 走查 | 今天 → 矩阵 → 日历 → 抽屉 → 设置 → 返回恢复日历，正常 |

500 条 Release 设备用例至少有一次 2/2 通过，但帧指标仍高于 `docs/PERFORMANCE.md`
的 P95 `<=25ms` 红线，不能据此宣告完整性能门禁通过。复测明细见第 9 节。

## 4. 发布产物

| 项目 | 值 |
| --- | --- |
| versionName | `1.2.0` |
| versionCode | `20` |
| APK | `app-release.apk` |
| 大小 | `2,128,068` bytes |
| SHA-256 | `73fb47a4296df6b5663505829e83c3cc9397f18a8e7ca225015fd9862b0b0efe` |
| 签名 | Android Debug 证书，`CN=Android Debug` |
| 证书 SHA-256 | `0037e95b83935cd4e70093f1099ecb8a68e9f2935db0d21f901cf95ff0e6767d` |
| 冷启动 | `COLD`，约 1107ms（`emulator-5556`，SyncController 复核） |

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
- [ ] 对真实清辉服务器验证登录、401、冲突、断网重试和外部日历。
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

本阶段仍冻结 `1.2.0 (20)`，未改数据库 schema、备份 JSON、HTTP/思源/S3 协议、
任务命令、通知、主分区和返回层级。

结构边界：

| 文件 | 行数 | 职责 |
| --- | ---: | --- |
| `MainActivity.kt` | 2367 | Activity、主题、主壳编排、抽屉、页面状态、ActivityResult launcher 和 UI 回调 |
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
- `tools/android_main_activity_audit.sh`：2367/2500 行；同步客户端和备份编解码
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
