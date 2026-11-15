# 清辉清单性能与响应手册

本文件是 Android 客户端的性能红线。所有新页面和新功能都要考虑性能，但验证成本
必须按风险分级：只有改动热路径或新增大数据/动画路径时才运行完整压力测试。普通
文案、样式和轻量页面不应重复跑整套 500 条任务基准。

## 1. 目标与红线

用户感知优先于“构建成功”。一个交互只有在 Release 包中完成以下门禁才算通过。

| 场景 | 门禁 |
| --- | --- |
| 主 Tab 切换 | 不重建已访问页面；不放置、绘制或命中未选中页面 |
| 主 Tab 首帧 | 500 条任务压力场景，点击到辅助功能可读内容最大 `<300ms` |
| 窗口帧耗时 | 500 条任务压力场景，Tab 与展开动画 P95 `<=25ms` |
| 月历展开 | 动画期间任务面板不逐帧重新测量；固定高度 LazyColumn |
| 快速翻月 | 500 条任务下连续 6 次左右滑动，每次只跨一个月，不累积跳月 |
| 快速录入 | 标题、描述、多行描述之间切焦点时，面板底边与 IME 间隙 `<=3px` |
| Release 包 | R8 优化后必须能安装、启动，并运行黑盒设备测试 |

低于门禁不是“稍后再优化”，而是功能未完成。不能自动化验证的项目必须在提交正文
和 `docs/DELIVERY.md` 写明设备、步骤、结果和残余风险。

## 1.1 性能风险分级

每个改动先判定等级，不能每次开发功能都无条件运行整套性能测试。

| 等级 | 触发条件 | 最低验证 |
| --- | --- | --- |
| Tier A：热路径 | 主 Tab、月历 Pager/展开、长列表、IME、JSON/数据库投影、R8 或全局主题布局 | 完整 `InteractionRegressionTest` + Release `DevicePerformanceTest` |
| Tier B：定向性能 | 新页面/面板、局部动画、有限列表（通常 <100 条）、新的点击或滑动路径 | 一条针对该路径的 Compose/设备测试；必要时测该交互帧耗时 |
| Tier C：功能/静态 | 文案、颜色、现有非热路径布局、后端/文档、无新的大列表或动画 | 常规构建、Lint、单测和一次功能回归，不跑性能基准 |

如果新组件可能承载无限增长的用户数据、100 条以上列表或复杂派生数据，按 Tier A
处理。多个小功能可以合并到同一个发布里程碑，统一跑一次完整基准，不必每个功能重复。
已经覆盖同一路径的测试应复用或扩展，不能为了“有性能测试”重复造一套。

新增页面或面板仍要写清正常/上限数据量、首屏、点击/滑动/返回和 inset 需求，但只有
Tier A/B 需要新增性能路径。完整 500 条压测至少在每个 Release 里程碑执行一次；
未改动热路径的 Tier C 不需要重跑。

## 2. 已知基线

基线日期：2026-11-16；设备：`emulator-5556`，`qinghui_visual_api36`。

0.10.0 Release 包额外写入 500 条 `device-performance-*` 临时任务后的实测值：

| 指标 | 结果 |
| --- | --- |
| 15 次快速 Tab 切换，点击到辅助内容中位 | `283.09ms` |
| 最大点击到辅助内容 | `306.58ms` |
| Tab 窗口帧 P50 / P95 / 最大 | `32.10 / 61.56 / 71.37ms` |
| 月历反复展开窗口帧 P50 / P95 / 最大 | `25.40 / 45.76 / 50.43ms` |
| 标题、描述、多行描述焦点切换的 IME 间隙 | `0px` |

当前结果 **未通过** 点击最大 `<300ms` 和 P95 `<=25ms` 门禁。使用同一模拟器复测
旧基线 `b05ad14 (0.8.1)` 同样未通过：点击中位/最大 `258.32 / 331.37ms`，Tab P95
`61.69ms`，展开 P95 `44.84ms`。这说明当前 `emulator-5556` / SwiftShader 环境已
不足以证明门禁通过，需要在实体机或稳定硬件加速环境重建基线；不能把旧日期数据当作
当前通过证据。

## 3. 已采用的关键实现

### 主分区

- `RetainedPageHost.kt` 保留已访问的 Compose 页面。
- 当前页参与放置、绘制和点击命中；未选中页不进入这三个阶段。
- 页面预加载在当前页首帧后分批进行，不能把矩阵、日历和重列表同时塞进启动首帧。
- 主 Tab 只更新底栏选中状态和当前页面，不使用整页淡入、位移或 Pager 过渡。

### 月历

- 月份任务投影按月份计算并缓存，日期格不能重复解析任务 JSON。
- 展开使用固定尺寸 `Layout`。动画进度在布局/绘制读取，不能读取在 Composition 中
  触发每帧重组。
- 动画只改变行的放置、可见裁剪、透明度和绘制内容；不能每帧改变 LazyColumn 约束。
- 月份分页使用绝对页码结算，单次手势最多跨一个月。

### 任务数据

- `Task.checklistItems`、`tagIds`、重复配置和提醒配置使用有界 `lazy` 缓存。
- 大列表必须使用稳定 key 和合适的 `contentType`；避免在 draw 阶段进行过滤或 JSON 解析。
- 复杂派生列表应在 `remember`/ViewModel 或后台 projection 中完成，不能每个单元格反复扫描全量任务。

### 快速录入与 inset

- Dialog 使用 `decorFitsSystemWindows=false`，由唯一外层消费状态栏、IME 和导航栏 inset。
- 不能在输入框、内容 Row 和 Sheet 上重复叠加 `imePadding()`。
- 焦点从标题切到描述时应保持底部贴合，不能产生额外布局动画或跳高。

### Release 与验收

- Release 开启 R8 minify、资源收缩和 debug 签名（正式分发前替换为长期签名）。
- `tools/android-device-tests/` 是独立黑盒 instrumentation APK，不能把测试依赖放回目标
  release 包来“让测试跑起来”。
- 500 条性能测试任务必须在 `finally` 中清理，不能污染用户数据库。

## 4. 禁止模式

- 禁止用 `AnimatedContent`、整页 `HorizontalPager` 或大面积淡入位移包装主 Tab 重页面。
- 禁止在月历动画中对包含数百条任务的 LazyColumn 做高度动画。
- 禁止在每一帧从全量 Task 列表重新计算月份 occurrence、JSON 或筛选结果。
- 禁止在 drawWithCache、drawBehind 或 Canvas 绘制中做数据库/网络/JSON 工作。
- 禁止在主 Tab 切换时重新创建页面级 `remember` 状态或丢失滚动位置。
- 禁止在 Dialog 的多个层级重复消费 IME inset。
- 禁止只看 `dumpsys gfxinfo` 的 janky frames 就宣称流畅；必须同时看真实点击延迟和帧耗时。
- 禁止用 Debug 包的大小、启动速度或 R8 行为代表 Release 包。

## 5. 改动流程

1. 先阅读本文件、`AGENTS.md` 和 `docs/INTERACTION_REDESIGN.md`。
2. 写清楚改动影响的是组合、测量、布局、绘制、数据处理还是 IME。
3. 先定位重复工作和每帧工作，再改动画参数。
4. 先做 Release 基线，再改实现。
5. 运行功能回归和性能回归，记录同一个设备、同一个任务量下的结果。
6. 如果未达到门禁，继续找根因，不能通过缩短动画或隐藏内容掩盖卡顿。
7. 新页面/新功能先判定 Tier A/B/C。Tier A/B 要增加或复用对应关键路径测试；
   Tier C 只做功能回归，不为了流程完整而重复整套性能测试。

## 6. 验证命令

```bash
./gradlew :app:assembleDebug :app:assembleRelease \
  :app:assembleDebugAndroidTest :device-tests:assembleDebug \
  :app:testDebugUnitTest :app:lintDebug

adb -s emulator-5556 install -r app/build/outputs/apk/debug/app-debug.apk
adb -s emulator-5556 install -r app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb -s emulator-5556 shell am instrument -w \
  -e class com.qinghui.tasks.InteractionRegressionTest \
  com.qinghui.tasks.test/androidx.test.runner.AndroidJUnitRunner

adb -s emulator-5556 install -r app/build/outputs/apk/release/app-release.apk
adb -s emulator-5556 install -r -t \
  tools/android-device-tests/build/outputs/apk/debug/device-tests-debug.apk
adb -s emulator-5556 shell am instrument -w \
  -e class com.qinghui.tasks.DevicePerformanceTest \
  com.qinghui.tasks.devicetests/androidx.test.runner.AndroidJUnitRunner
```

性能日志标签：`QinghuiDevicePerformance`。

完整基准只在 Tier A 改动或 Release 里程碑执行；如果本次提交没有改到热路径，
复用最近一次同设备、同数据规模的基线并在交付说明中标注即可。

## 7. 相关文件

| 责任 | 文件 |
| --- | --- |
| 主分区保留 | `RetainedPageHost.kt` |
| 月历布局与展开 | `CalendarMonthView.kt` |
| 月份投影 | `CalendarProjection.kt` |
| 任务派生缓存 | `data/Task.kt`、`data/TaskRecurrence.kt` |
| 快速录入与 IME | `QuickAddDialog.kt` |
| 矩阵卡片 | `MatrixBoard.kt` |
| Compose 回归 | `app/src/androidTest/.../InteractionRegressionTest.kt` |
| Release 黑盒验收 | `tools/android-device-tests/.../DevicePerformanceTest.kt` |
