# Android Qh Gallery 与页面金标验收

> 历史记录：本文保留当时版本与结论。思源同步已移除，主分区和助手页也已扩展；当前行为以 `AGENTS.md`、`docs/EXPERIENCE_CONSISTENCY.md` 和最新交付记录为准。

## Android 1.8.1（55）桌面卡片审查修正

日期：2026-11-29。设备：独立 API 36 模拟器 `emulator-5556`，逻辑分辨率
390×844。合成任务来自 debug-only `QhGoldenSeedActivity`，未使用真实账号数据。

| 路径 | 结果 |
| --- | --- |
| 清辉今日 | 左上“11月29日 星期日”，右上加号，3 项待办；无整行添加、底部入口和居中空态 |
| 清辉今日，桌面完成 | 点击首项圆圈后 `3 项待办 → 2 项待办`，首项“提交上季度报销”从列表移除 |
| 清辉今日，加号 | 打开“准备做什么？”创建态，日期为“今天”；关闭编辑器和输入法后回到今天任务页 |
| 清辉周历 | 五列为今天 29、周一 30、周二 12/1、周三 12/2、周四 12/3；今天为红色，任务卡浅蓝圆角并显示时间 |
| 清辉周历，多任务与重叠 | 今天列 5 项显示前 4 项与 `+1`；09:00/09:30 两项时间标红并显示“重叠”，未丢任务 |
| 清辉周历，加号 | 打开“今天”的创建态，背景回到周视图 `11月23日–11月29日` |
| 清辉周历，日期头 | 点击 11月30日进入 `11月30日 星期一` 日视图 |
| 清辉周历，任务卡 | 点击“设计评审”打开对应编辑器，背景仍为所选周视图 |

`./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug :app:assembleTrial`
通过，JVM 单测 164/164，Lint 0 error。签名试用包 `1.8.1（55）` 已覆盖安装并启动，
系统 AppWidget 服务枚举到今日、周历和快速添加 Provider；未把 R8 包重新挂载到
启动器桌面。证据在 `<artifact-root>/android/artifacts/qinghui/1.8.1-55/evidence/`。

## Android 1.8.0（54）桌面卡片改版与清辉周历

日期：2026-11-29。设备：独立 API 36 模拟器 `emulator-5556`。合成任务来自
debug-only `QhGoldenSeedActivity`，未使用真实账号数据。

| 路径 | 结果 |
| --- | --- |
| 清辉今日，非空 | 左上“11月29日 星期日”，右上白色加号，下方三项任务；无整行添加、底部入口或居中空态说明 |
| 清辉今日，空态 | 日期与“今天没有待办”留在左上，正文保持空白，加号仍可进入创建态 |
| 清辉今日，桌面完成 | 点击任务圆圈后计数 `3 项待办 → 2 项待办`，任务从列表移除 |
| 清辉今日，加号与标题 | 加号进入任务创建态且日期为“今天”；标题/日期区进入今天任务页 |
| 清辉周历 | 五列为今天 29、周一 30、周二 12/1、周三 12/2、周四 12/3；今天日期为红色，任务卡显示两行标题和开始时间 |
| 清辉周历，入口 | 任务卡进入对应编辑器；日期头进入 `11月30日 星期一` 的日视图；右下加号进入今天的任务创建态 |
| 清辉周历，多任务与重叠 | 单列 3/4 项自动切成 3/4 个等高槽，5 项保留前 4 项并显示 `+1`；09:00 与 09:30 两项的红色时间带“重叠”标记，未丢任务 |

Debug APK 在真实 `AppWidgetHost` 中渲染两块卡片。全量 JVM 单测、Debug 构建和 Lint
通过，Lint 为 0 error。R8 试用包 `1.8.0（54）` 在独立模拟器覆盖安装并成功启动，
系统 AppWidget 服务枚举到今日与周历两个 Provider；未把 R8 包重新挂载到启动器。
证据截图在 `<artifact-root>/android/artifacts/qinghui/1.8.0-54/evidence/`。

## Android 1.7.7（40）原页搜索、排期和属性

独立 API 36 模拟器 `emulator-5588` 直接覆盖已分发的 39，签名与首次安装时间一致。设备、成品和话题附件核对 SHA-256 为 `d9ff2dc268f399dfb01c16e783cf96585cdacb6ede4a8966efc764163e0f23c4`。

| 路径 | 验收结果 |
| --- | --- |
| 今天 → 搜索 → 当前范围 / 全部清单 | 同一份明日任务在全工作区命中，在今天范围没有命中。两种范围之间输入框坐标、焦点和文本相同。打开命中任务再返回保留查询。 |
| 矩阵、日历、我的侧栏 → 搜索 | 三个入口切换范围均保留输入位置和关键词。日历的顶部计数随原日历范围显示；矩阵收起键盘后底栏可见。 |
| 新建 → 排期；已有任务 → 排期 | 两处打开同一日期和时间段面板，具备提醒、重复与全天。设备保存 09:00 时点，取消一次时间段草稿，另一次保存 09:00–10:00 并重开核对。 |
| 任务属性 | 普通任务仅显示分类、截止日、多条提醒和删除操作。带关系的跨午夜任务在设备用例中核对截止日、上级、链接、看板列与两条提醒。 |
| 主页恢复 | 覆盖后保留「生活」。从保存的筛选器进入最近删除再返回，退出到手机桌面，重新打开仍是该筛选器。 |

本次 145 项 JVM 测试通过。首轮 6 个相关设备用例有 5 个通过，一个用例在输入法动画结束前断言保存按钮可见；改为等待按钮实际可见后，定向复测通过。最终版本另行验证搜索页专属排布和切换搜索范围，累计覆盖 7 个用例。Debug 和签名 Trial 构建通过，Lint 零错误。验证目录为 `<artifact-root>/android/artifacts/qinghui/1.7.7-40/evidence/`。其中 `routes.json`、`upgrade.json` 和 `device/` 对应签名包的实际交互；`functional-results.json` 为设备测试记录。


日期：2026-11-17

设备：`emulator-5556`（`sdk_phone64_arm64`，物理 1080×2400 / density 420）。

参考视口：临时设为 1170×2532 / density 480，即 390×844 逻辑尺寸；截图完成后
已恢复物理显示。测试数据来自 debug-only `QhGoldenSeedActivity`，不写入 release，
不含真实用户数据。

## 1. 构建与自动化

以下命令全部通过：

```bash
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
./gradlew :app:lintDebug
./gradlew :app:assembleDebugAndroidTest
./gradlew :app:assembleRelease
./gradlew :device-tests:assembleDebug
```

- JVM 单测：105 个，0 失败。
- Lint：0 error，83 warning，4 hints。
- Compose 交互回归：46 个，182.779 秒，全部通过。
- 独立 `DevicePerformanceTest`：2/2 通过，12.727 秒；500 条指标仍超帧 P95
  红线，明细见第 14 节末尾的最终复测。
- `tools/qh_usage_audit.sh`：
  - 页面层 Material3 视觉组件：0；
  - 页面层直接 Material3 `Icon`：0；
  - 页面层直接 Material Icons 导入：0；
  - 原生日期/时间选择器：0；
  - 统一 SVG 图标：46；
  - QhIcon 内部临时 Material 映射：0；
  - 页面层 `MaterialTheme.colorScheme` 取色：0。

图标预览与浅色/深色 Gallery：

截图：统一图标总览（保存在本机或 CI 外部制品，不提交 Git）

截图：Gallery 图标浅色（保存在本机或 CI 外部制品，不提交 Git）

截图：Gallery 图标深色（保存在本机或 CI 外部制品，不提交 Git）

本轮执行了 500 条 Release 设备用例，但帧 P95 未达到性能红线，因此不把完整
500 条性能门禁标记为通过。

## 2. Gallery

390×844 逻辑视口下重新生成：

- 浅色冷启动、深色冷启动均成功，状态栏与系统导航栏完整。
- `QhButton` secondary 固定为 `BlueSoft + Ink`：
  - 浅色 `#EDF1FF / #182033`，约 `14.4:1`；
  - 深色 `#232C4C / #E7EBF5`，约 `11.46:1`。
- `QhTextButton`、`QhChip` 在深色首选色不足 4.5:1 时回退到 `Ink`；
  `QhSnackbar` message/action 对比度约 `13.61:1 / 11.46:1`。
- Gallery 数据与 `design/parity/gallery-data.json` 字节一致，任务行备注不再重复日期。
- `QhIconButton` 的 48dp 触控区由 `InteractionRegressionTest` 覆盖；深浅色
  Gallery、任务页、矩阵、日历和设置均完成 tint 走查。

截图：

截图：Gallery 浅色（保存在本机或 CI 外部制品，不提交 Git）

截图：Gallery 深色（保存在本机或 CI 外部制品，不提交 Git）

截图：Gallery 任务行与反馈状态（保存在本机或 CI 外部制品，不提交 Git）

## 3. 页面金标

固定任务、导航步骤和全部截图索引见 `docs/android/PARITY_REFERENCE.md`。
页面金标任务来自 `design/parity/fixtures.json v1`；debug asset 与共享文件字节一致，
`QhGoldenSeedActivity` 不再包含手写任务清单。

覆盖：

- 今天：逾期、今天、已完成分区。
- 收集箱：`工作 · #本周` 分类和标签筛选。
- 快速录入：标题、描述、日期、18:00 提醒。
- 任务编辑器：标题、描述、检查清单、日期、每周重复入口。
- 任务编辑器高级：分类、上级任务、结束时间、提醒、看板、链接、删除。
- 日历：日程月历展开当天任务。
- 日历筛选：横向分类、全部来源、清单和标签菜单。
- 月份 Pager：跟手翻月、单次最多一月、可中断。
- 年视图：12 个月缩略点阵、任务计数和月份点击。
- 页头与溢出菜单：标题、前后月、视图模式、月历样式和周网格动作。
- 选中日任务卡：添加、关闭、任务编辑、完成、重复实例菜单和空态。
- 三日时间轴：当前时间线、自动定位、任务条和日期条。
- 矩阵：四个象限均有任务卡。
- 设置：主题、字号、品牌配色；第二张覆盖底栏顺序。
- 深色补：今天、快速录入、日历、设置。
- 200% 字体：今天和快速录入。

截图位置：

- `docs/android/evidence/pages/today-light.png`
- `docs/android/evidence/pages/today-dark.png`
- `docs/android/evidence/pages/inbox-light.png`
- `docs/android/evidence/pages/quick-add-light.png`
- `docs/android/evidence/pages/quick-add-dark.png`
- `docs/android/evidence/pages/task-editor-light.png`
- `docs/android/evidence/pages/task-editor-top.png`
- `docs/android/evidence/pages/task-editor-advanced.png`
- `docs/android/evidence/pages/calendar-expanded-light.png`
- `docs/android/evidence/pages/calendar-expanded-dark.png`
- `docs/android/evidence/pages/calendar-year-light.png`
- `docs/android/evidence/pages/calendar-year-dark.png`
- `docs/android/evidence/pages/agenda-light.png`
- `docs/android/evidence/pages/agenda-dark.png`
- `docs/android/evidence/pages/matrix-light.png`
- `docs/android/evidence/pages/settings-light.png`
- `docs/android/evidence/pages/settings-light-bottom.png`
- `docs/android/evidence/pages/settings-dark.png`
- `docs/android/evidence/pages/sync-settings-light.png`
- `docs/android/evidence/pages/sync-server-light.png`
- `docs/android/evidence/pages/manage-new-project-light.png`
- `docs/android/evidence/pages/manage-new-tag-light.png`
- `docs/android/evidence/pages/manage-tags-light.png`
- `docs/android/evidence/pages/today-font200.png`
- `docs/android/evidence/pages/matrix-font200.png`
- `docs/android/evidence/pages/calendar-month-font200.png`
- `docs/android/evidence/pages/calendar-expanded-font200.png`
- `docs/android/evidence/pages/calendar-year-font200.png`
- `docs/android/evidence/pages/quick-add-font200.png`
- `docs/android/evidence/pages/agenda-font200.png`
- `docs/android/evidence/pages/task-editor-font200.png`
- `docs/android/evidence/pages/today-empty.png`
- `docs/android/evidence/icons/qh-icons-overview.png`
- `docs/android/evidence/icons/gallery-light.png`
- `docs/android/evidence/icons/gallery-dark.png`

## 4. 设备交互走查

在 390×844 参考视口完成：

- 快速录入：分享文本 `今天18:00核对发布清单 提前30分钟`，保存后任务
  `核对发布清单` 出现在今天页，计数从 3 增至 4。
- 三日时间轴：启动后当前时间线定位到 05:00 附近；点击 18 日 10:00 空档，
  编辑器以 `11月18日 星期三` 和 `10:00` 打开。
- 任务编辑：点击任务打开编辑器，控件树包含“保存任务”“更多设置”和任务标题；
  点保存后编辑器关闭；高级区点“删除任务”会提示“删除重复系列？”并说明影响全部日期。
- 日历：横向滑动前进一个月后返回；点击当天日期展开任务面板，系统返回收起面板。
- 日历筛选：取消“工作”后，Work 分类任务消失、逾期/生活/学习任务保留；切到任务页
  再返回日历，取消状态仍保留。
- 月份导航：点击“下一个时间段”从 `2026年11月` 进入 `2026年12月`；交互回归验证
  快速连续滑动仍每次只前进一个月。
- 年视图：进入 2026 年后点击 12 月，页面切到 `2026年12月`，选中日仍为
  `2026-12-17`，没有回落到月初。
- R8 Release：安装 `app-release.apk` 后冷启动成功（`LaunchState: COLD`，
  `TotalTime` 约 917ms），实际走查任务、矩阵、日历和抽屉设置页。
- 矩阵：滚动左上象限时右上象限保持位置；点击象限任务卡打开编辑器。
- 设置：侧栏打开设置，返回后回到今天页。
- 同步设置：打开“同步与备份”，清辉服务器、思源兼容同步和本地 JSON 备份分区可见；
  子页返回后恢复设置页。
- 登录校验：服务器地址非 http(s)、邮箱不含 `@` 或密码少于 8 位时，“登录并同步”禁用；
  字段补齐后触发登录回调。密码、思源 Token 和 S3 Secret 均提供显示/隐藏切换。
- 冲突弹窗：手机版与服务器版并列展示，“保留手机版”回调 `useRemote=false`，
  “采用远端版/远端删除”回调 `useRemote=true`。
- 管理弹窗：新建清单、编辑分类、标签新建和筛选器删除确认均可在 390×844 下保存或取消；
  原有颜色、图标和危险色语义不变。
- 首次保存带提醒任务时系统依次展示通知和精确闹钟授权页；这是 Android 系统权限
  流程，不属于品牌页面。

## 5. 200% 字体

- 今天页任务标题、备注和元信息改为可换行布局，不再出现单行省略号。
- 矩阵任务卡在 200% 字体下扩展行数，长标题和元信息不显示省略号。
- 月历月标题、展开面板标题和任务标题不显示省略号；日期格布局仍可滚动。
- 年视图在 200% 字体下切换为两列，月份标题不截断，12 月网格可独立滚动。
- 快速录入标题在大字体下允许多行，sheet 最大高度提高，日期/提醒 chip、
  “详细设置”和“添加任务”仍可达。
- 设置、底栏和筛选 chip 保持可点击面积。
- 时间轴在 200% 字体下扩大小时行高和任务条高度，日期条标题不被截断。
- 编辑器日期/时间胶囊在 200% 字体下允许两行，保存按钮仍完整可见。

## 6. 残余风险

- 46 个图标已经全部使用 `design/icons/svg/`；QhIcon 内部临时 Material 映射为 0。
- 任务、矩阵、日历页面的具体编排已迁到 `TaskPage.kt`、`MatrixPage.kt`、
  `CalendarPage.kt`，纯状态/投影在 `TaskPageState.kt`、`MatrixPageState.kt`、
  `CalendarPageState.kt`；`MainActivity.kt` 已降至 1994 行，只保留 App 壳、
  主分区/任务页状态、数据刷新和页面编排。
- 日历/矩阵筛选 Sheet、月份 Pager、月页展开布局、年视图、页头菜单和选中日任务列表均已独立；
  设置导航、文件 launcher 和外部日历页面已分别迁到独立 host/controller。
- 第一批页面 `MaterialTheme.colorScheme.*` 品牌取色为 0。
- `QhTaskEditor` 已拆为主状态 729 行、顶部栏、高级面板和选择器四个文件；
  外部 props、回调和 `QhTaskEditorResult` 未改变。
- 同步设置、服务器登录、S3 和冲突弹窗已迁到 `QhSyncSettings.kt`；页面层只传状态
  和回调，网络、Keystore、备份读写和数据库副作用已迁到 `sync/SyncController.kt`。
- 清单/分类/标签管理弹窗已迁到 `QhManagementDialogs.kt`；归档、删除和筛选器
  删除确认统一使用 `QhConfirmDialog`。
- 并排图已生成，但 Harmony 输入不是 390×844 逻辑视口，尚未完成真正同视口金标
  和同手势录屏。
- 本轮重新跑了 Release 黑盒测试，最终 2/2 通过；帧 P95 仍未达到 25ms 红线。

## 7. 双端并排审计

已运行 `tools/qh_parity_goldens.sh`，生成 Gallery 浅/深、今天、快速录入、
任务编辑器、今天空态和图标覆盖的并排图及差异热图，位于
`docs/android/evidence/parity/`。P0/P1/P2 明细见 `docs/android/PARITY_DIFF.md`。

Android 自检修复：

- 今天空态改用 `QhEmptyState`，不再使用页面私有的大圆装饰。
- `QhButton` / `QhTextButton` 强制 `labelLarge`；loading 改为覆盖层，保持内容宽度。
- `QhTaskRow` 的时间、重复和检查项改用 `QhIcon`，移除 `◷/↻/☑` Unicode 图标。

Harmony 工作树在本轮只读，未修改其未提交改动。

## 8. R8 与交付检查

- Release APK：`app/build/outputs/apk/release/app-release.apk`。
- 实际 versionName：`1.2.0`；versionCode：`20`；本轮未修改版本号。
- 文件大小：`2,128,068` bytes（约 2.0 MiB）。
- SHA-256：
  `99dbe6284f1b574e2234d6308d3cc0a6a6290d673eb4f208854387042b69d247`。
- `emulator-5556` 安装 release 后冷启动 `COLD`，`TotalTime` 约 1560ms；
  任务、矩阵、日历和设置页均正常打开。
- 独立设备测试 APK 安装后 `DevicePerformanceTest` 2/2 通过，仅验证 R8 包可启动
  和基础交互；500 条完整性能门禁仍按用户要求挂起。

## 9. 剩余功能参考金标

新增 `tools/qh_reference_goldens.sh`，在 390×844 逻辑视口下批量生成：

- 同步与备份空态、已登录态、错误态；
- 思源设置、S3 设置和同步冲突；
- 新建/编辑清单、分类、标签；
- 筛选器新建/编辑/删除确认；
- 任务编辑器高级字段；
- 外部日历订阅列表、新增和只读详情；
- 设置浅色、深色和底栏顺序；
- 已完成归档。

输出目录：`docs/android/evidence/reference/`。每个状态同时保留原始
`1170×2532` 和 `*-390.png` 归一化图，共 24 组、48 张。生成后已检查：

- 所有原图尺寸为 `1170 × 2532`，归一化图为 `390 × 844`；
- 24 张原图均非空白，标准差和颜色数通过阈值；
- 同步已登录态未再出现自动同步错误；错误态为 debug seed 固定文案；
- 现有页面金标未回归；参考脚本退出码 0。

## 10. 主页面拆分

- `MainActivity.kt`：1994 行，只保留 Activity、主题、主壳编排、抽屉、页面状态、
  数据刷新和页面切换。
- `MainShellState.kt`：纯分区恢复、可见性、根分区和返回层级。
- `commands/TaskCommandPlanner.kt`：完成、跳过、删除、顺延的纯任务变换。
- `commands/TaskCommandCoordinator.kt`：数据库、通知调度和命令结果。
- `TaskRepeatAndReminder.kt`：重复规则与提醒时间解析/序列化。
- `TaskPage.kt`：任务页头、搜索槽位、任务列表/空态和已完成分区编排。
- `MatrixPage.kt`：矩阵页头和状态色；象限继续由 `QhMatrixQuadrant` 组合。
- `CalendarPage.kt`：日历页内容、月/年/时间轴/列表和选中日任务编排；筛选由页头菜单和 `CalendarFilterSheet` 承担。
- `TaskPageState.kt` / `MatrixPageState.kt` / `CalendarPageState.kt`：纯投影、
  排序、月份步进和看板状态选择。

设备走查：

- 今天 → 矩阵：四象限和任务卡正常显示。
- 矩阵 → 日历：月份标题和月视图任务正常显示。
- 日历 → 设置：设置页打开，系统返回后恢复日历状态。
- 页面金标、并排图和 44 个历史交互回归通过；当前交互回归为 45 条。
- 结构门禁 `tools/android_main_activity_audit.sh`：1994/2000 行，通过。
- 500 条性能门禁仍未通过；R8 路径有一次完整 2/2 通过，但帧 P95 超红线。

## 11. 发布就绪审计

完整分支审计、提交列表、APK/签名信息、与 Harmony 的合并建议和人工确认清单见
`docs/android/RELEASE_READINESS.md`。当前 release APK 使用 Android Debug
证书，只能作为本地验收包，不能作为正式分发包。

## 12. MainActivity P0 行为冻结走查

设备：`emulator-5556`。安装包：R8 Release `1.2.0 (20)`，版本号未修改。

主路径：

- 冷启动进入今天页，待完成计数和空态正常。
- 今天 → 矩阵：四象限、页头和空态显示正常。
- 矩阵 → 日历：`2026年11月` 月历和日期格正常显示。
- 日历 → 抽屉：品牌区、路线、已完成、管理和设置入口可见。
- 抽屉 → 设置：外观、字号和日历设置正常显示；系统返回后恢复日历页。

任务命令与通知：

- 通过快速录入保存 `Reminder_Flow_Check`，日期为 2026-11-17，提醒时间为
  15:00；数据库记录 `completed=0`、`reminder_times_json=["15:00"]`。
- 系统通知授权和精确闹钟授权完成后，`dumpsys alarm` 出现 15:00 的
  `RTC_WAKEUP` 精确闹钟。
- 使用通知“完成”同一个 `ReminderReceiver.ACTION_COMPLETE` 广播完成任务；
  数据库变为 `completed=1`，今天页从“0 项待完成”刷新为“已完成 1”，说明
  `ACTION_TASKS_CHANGED` 广播仍能驱动页面重新投影。
- 完成后再查 `dumpsys alarm`，该任务的 15:00 活动 Alarm 已不存在。
- 长按任务 → 删除 → 确认后，本机任务行 count 为 0，活动 Alarm 为 0；
  页面不再出现该任务。

R8 性能用例：

- 一次完整运行 2/2 通过，500 条任务下 15 次点击中位/最大
  `211.41 / 263.89ms`；Tab 帧 P95 `51.15ms`，展开帧 P95 `56.23ms`；
  快速录入三个焦点位置 IME 间隙均为 `0px`。
- 另一次完整运行导航/展开通过（最大点击 `274.46ms`），快速录入因 IME 窗口
  未被系统暴露得到一次 `MAX_VALUE` 间隙；清理应用数据后单独复测 1/1 通过，
  三个焦点位置仍为 `0px`。
- 这些波动未通过改测试阈值掩盖；500 条性能门禁仍因帧 P95 高于 25ms 不判通过。

## 13. SyncController 与备份边界走查

设备：`emulator-5556`，1080×2400。安装包：Debug `1.2.0 (20)` 用于交互走查，
R8 Release 同版本用于设备黑盒测试。未操作 `emulator-5554`。

侧栏、设置与返回：

- 抽屉 → 设置 → 同步与备份，清辉服务器、思源兼容同步、S3 入口、自动同步、
  本地 JSON 备份和冲突入口均可到达。
- 关闭“同步与备份”后仍停留在原全屏设置页，滚动位置恢复，没有退回主页面。
- 清辉服务器子页取消后返回同步与备份；登录错误留在当前页，不丢失已填字段。

HTTP 登录与错误：

- 服务器 `http://127.0.0.1:9`、邮箱 `test@example.com`、8 位以上密码提交后，
  页面展示 `登录失败：Failed to connect to /127.0.0.1:9`，主按钮恢复可操作。
- 取消后回到同步与备份，未保存会话，也没有清空本机任务。

思源与 S3：

- 思源地址 `http://127.0.0.1:9` 和 Token 测试失败后展示
  `连接失败：Failed to connect to /10.0.2.2:9`；未观察到自动重试循环。
- 自动同步开关从开切到关后保持关闭；回调、WorkManager 刷新和局部状态正常。
- S3 空表单提交被阻断，提示 `S3 地址必须以 http:// 或 https:// 开头`；
  Secret 的“显示/隐藏”按钮可切换。

JSON 备份：

- 导出打开系统 `CreateDocument`，默认文件名为
  `清辉清单备份-20261117-1305.json`；取消后回到同步与备份。
- 再次导出成功，系统 Downloads 文件为 `1755` bytes，页面提示约 `1 KB`。
- 导入取消无副作用；再次选择后展示导出时间、任务/分类/清单/看板/筛选器数量，
  点击“合并恢复”后显示补入数量并刷新页面。
- 无效 JSON 被读取校验阻断，停留在设置页并显示“无法导入”提示；底层解析异常
  仍可能包含英文技术描述，本轮为行为冻结重构，未改写该既有文案。

冲突与通知：

- 为设备走查注入一条同时包含手机标题和远端标题的冲突记录；同步与备份显示
  “处理同步冲突（1）”，弹窗并列展示手机/思源版本。
- 选择“采用远端版”后标题更新为“远端冲突任务”，冲突计数消失并返回同步与备份。
- 注入下一条到点任务并授予通知/精确闹钟测试权限；到点后通知频道
  `qinghui_task_reminders_v2` 出现“通知验收任务”，包含“完成”和
  “稍后 10 分钟”动作。
- 点击通知“完成”后数据库 `completed=1`，该通知从通知栏消失；说明通知动作、
  任务变更广播和提醒取消语义未因控制器抽取回退。

自动化与 R8：

- `InteractionRegressionTest` 45/45 通过，82.393 秒。
- 清理应用数据后 `DevicePerformanceTest` 最终 2/2 通过，10.422 秒。
- 500 条数据下点击中位/最大 `141.82 / 253.01ms`，Tab 帧 P95 `61.78ms`，
  展开帧 P95 `51.11ms`，三个 IME 焦点间隙均为 `0px`。
- 点击最大延迟低于 300ms，但帧 P95 仍高于 25ms 红线；本轮不声明完整性能门禁通过。
- 最终全量通过前遇到一次导航 `307.73ms` 越线和一次 IME 窗口未暴露；分别清理
  数据后定向复测导航最大 `287.29ms`、三个 IME 间隙 `0px`，再跑完整 2/2 通过。
  未修改测试阈值或失败断言。

## 14. 设置导航、文件 launcher 与外部日历接线走查

设备：`emulator-5556`，1080×2400。Debug `1.2.0 (20)` 用于交互和 launcher 走查，
R8 Release 同版本用于黑盒性能与启动验证。未操作 `emulator-5554`，未修改版本号。

设置逐级返回：

- 日历 `2027年1月` → 抽屉 → 设置 → 同步与备份 → 清辉服务器，系统返回回到
  同步与备份；S3 子页返回同样回到同步与备份。
- 关闭同步与备份后仍停留在全屏设置页的“数据与服务”位置，滚动位置未丢失；
  再返回后恢复原日历主分区和 `2027年1月`。
- 设置打开时从屏幕左缘向右滑不会打开抽屉，底层主分区不可交互。
- 关于弹窗、已完成归档入口和管理页的原有覆盖顺序未变。

文件 launcher：

- 导出取消后回到同步与备份；再次导出并确认后，Downloads 生成
  `1755` bytes 的备份文件，页面仍停留在同步与备份。
- 导入取消无副作用；选择无效 JSON 后没有出现合并弹窗，仍停留在同步与备份。
- 选择有效备份后展示任务/分类/清单/看板/筛选器摘要，点击“合并恢复”后弹窗关闭
  并返回同步与备份。

外部日历：

- 使用 debug fixture `reference-external` 注入一个只读 ICS 订阅和今天 10:00 日程。
  日历列表显示来源为“产品团队日历”的外部日程，点击后打开“外部日历 · 只读”详情，
  包含时间、地点、描述和“打开来源”。
- 设置 → 外部日历订阅显示订阅、日历和“只读”状态；添加弹窗支持 ICS/WebCal、
  CalDAV、显示名称、地址和凭据字段，取消后列表不变。
- fixture 指向不可达服务器时，刷新和删除确认均返回错误反馈且订阅仍保留，
  没有清空本机独立缓存。
- 外部日程只出现在日历；今天页仍为 3 项（1 项逾期 + 2 项今天），矩阵页未出现
  外部日程，任务/逾期/完成统计未混入外部事件。
- 外部日历返回设置页，再返回恢复日历列表和原订阅数据。

通知与提醒：

- 通过 `ReminderReceiver.ACTION_COMPLETE` 完成 `golden_harmony`，数据库
  `completed=1`，今天页待完成计数从 3 降到 2，任务变更广播正常刷新页面。
- 快速录入 `ReminderAuthCheck 18:00` 被识别为 18:00 提醒；保存时弹出通知权限，
  允许后任务创建成功，`dumpsys alarm` 可见任务和重复任务对应的
  `RTC_WAKEUP` 闹钟。
- 本轮模拟器没有再次展示精确闹钟系统设置页，`SCHEDULE_EXACT_ALARM` 仍为未授予；
  已确认通知授权弹窗和提醒闹钟调度路径，精确定时权限页需在目标真机复测。

自动化与性能：

- `InteractionRegressionTest`：46/46 通过，84.346 秒。
- JVM：103/103 通过，0 失败；新增设置导航、恢复路径、同步事件和外部日历映射测试。
- `DevicePerformanceTest` 清理数据后最终 2/2 通过，11.463 秒。
- 500 条数据下 15 次点击中位/最大 `168.29 / 295.43ms`；Tab 帧 P95 `50.65ms`，
  展开帧 P95 `49.96ms`，快速录入三个焦点 IME 间隙均为 `0px`。
- 首次未清理数据时出现设置/导航残留导致等待失败；清理后完整 2/2 通过。另一次
  完整运行导航通过但 IME 窗口未暴露，`pm clear` 后定向快速录入 1/1 通过，再跑
  完整 2/2 通过；未修改阈值。
- 帧 P95 仍高于 `docs/PERFORMANCE.md` 的 25ms 红线，因此只声明功能、返回栈、
  launcher 和 R8 黑盒回归通过，不声明完整性能门禁通过。
- 本轮最终复测：15 次点击中位/最大 `180.03 / 270.46ms`，Tab 帧 P95
  `59.67ms`，展开帧 P95 `78.07ms`，快速录入三个焦点 IME 间隙均为 `0px`。
  点击最大延迟满足门禁，帧 P95 仍未达标，阈值未修改。

## 15. 外部日历真实服务端链路

日期：2026-11-17。设备：`emulator-5556`，390×844 逻辑视口（1170×2532 / 480dpi）。
Debug `1.2.0 (20)`。未操作 `emulator-5554`，未读取真实 `.env`。

环境：

- 仓库内 Go `httpapi.New` + 临时 SQLite + 随机回环端口；
- 一次性合成账号和随机密码；
- 本地合成 ICS：每日重复、单次改期例外、全天事件、地点和说明；
- `X-WR-CALNAME:合成日历源`，截图不展示回环端口或真实日历地址。

结果：

- 设置 → 同步与备份 → 清辉服务器登录成功；
- 外部日历订阅新增、刷新、只读列表、详情和删除均通过真实 Go 服务；
- 当前月可见 09:00、改期 14:00 和跨日全天事件；
- 详情显示“外部日历 · 只读”，无完成、编辑、删除任务或矩阵入口；
- 今天页保持 `0 项待完成`，矩阵无外部日程；
- Android 任务表 0 条，服务端任务表 0 条；
- 客户端独立缓存 11 条外部事件、1 个订阅；
- 订阅 URL 改为不可达地址后刷新，错误卡片和 Toast 均为中文可操作提示；
- 错误前后客户端外部事件缓存均为 11 条，日历仍显示旧日程；
- 删除后服务端订阅、客户端订阅和事件缓存均归零；
- 重新添加有效订阅后重启，外部事件缓存仍大于 0，任务表仍为 0。

命令：

```bash
tools/verify-android-external-calendar.sh --skip-build
```

证据：`docs/android/evidence/external-calendar/`，9 张截图和
`verification.json`。截图均为 1170×2532，报告记录场景状态、表计数和 SHA-256。
详细说明见 `docs/android/EXTERNAL_CALENDAR_E2E.md`。

## 16. 新建任务面板与日期/时间段 Sheet

日期：2026-11-19。设备：`emulator-5556`，390×844 逻辑视口
（1170×2532 / 480dpi），仅使用 `emulator-5556`。

- 加号主面板改为图标属性行：日程、优先级、标签、清单、更多；未选时不显示中文
  属性名，选中日期后在日历图标旁显示蓝色日期与时间。
- 日期与时间段共用 `QuickDateTimeSheet`：顶部日期/时间段页签、共享跟手月历、
  年月快选、时间轮、提醒、重复、全天和固定红色清除。
- 时间段写入任务的 `dueDate/dueTime/endDate/endTime`；一条合成任务已通过 SQLite
  核对为同日起止时间和 1 小时时长，核对后删除。
- Dialog 窗口动画置 0，创建时立即 focus，并使用 `SOFT_INPUT_ADJUST_RESIZE`；
  内容层统一做 24dp 上移和 IME inset 动画。
- `InteractionRegressionTest` 52/52 通过，122.216 秒；`testDebugUnitTest`、
  `lintDebug`、`assembleRelease`、`assembleDebug`、
  `assembleDebugAndroidTest` 通过。
- 已走查 390×844 浅色、深色和 200% 字号；200% 字号下日期/时间卡改为纵向排列
  并允许内部滚动。
- 残余限制：Task 没有独立“全天”字段，全天时间段以同日、空起止时间表达；
  不修改现有 schema/API。

## 17. 时间轮、加号待办、长按与编辑保存

日期：2026-11-19。设备：`emulator-5556`，390×844 逻辑视口。

- `QhWheelPicker` 改为 2001 个周期虚拟页并按取模映射小时/分钟值；时间点、时间范围
  的开始和结束四个轮子均复用该实现。`00` 上方显示 `22/23` 或 `58/59`，
  `23/59` 下方显示 `00/01`，保留多格惯性和整格吸附。
- 加号主面板新增待办图标，空态不显示计数；编辑 Sheet 复用
  `TaskChecklistItems` 与 `QhTaskEditorChecklistRow`，支持新增、勾选、删除和清空。
  合成任务通过 SQLite 核对 `checklist_items_json` 含 `review`，核对后删除。
- `QhTaskRow` 移除点击/长按震动与按压背景颜色动画；长按只由
  `combinedClickable` 触发快捷操作，重复长按回归稳定。
- `QhTaskEditor` 普通编辑和高级设置均移除顶部保存主操作，统一在底部右侧显示
  “保存任务”；底部栏位于 IME 和导航栏安全区内。
- `InteractionRegressionTest` 54/54 通过，128.175 秒；`testDebugUnitTest`、
  `lintDebug`、`assembleRelease`、`assembleDebug`、
  `assembleDebugAndroidTest` 通过。
- 已走查时间轮 `00:00`、`00:59`、`23:59`，加号待办、编辑底部保存及 200% 字号。

### 17.1 Tier A Release 性能核验（未通过）

2026-11-19 独立核验。安装包为 R8 Release `1.2.0 (20)`，使用 500 条同日任务；
安装后执行
`cmd package compile -m speed-profile -f com.qinghui.tasks`，每组运行前
`pm clear` 并重新写入测试数据。设备为 `emulator-5556`（AVD
`qinghui_visual_api36`，Android 16 / API 36，arm64；1170×2532 / 480dpi）。
guest 报告 `ro.hardware.egl=emulation`，属于模拟器渲染环境，结果不能替代
实体机或稳定硬件加速设备上的性能结论。

| 验收项 | 结果 | 门禁 | 结论 |
| --- | ---: | ---: | --- |
| 快速录入三个焦点切换的 IME 间隙 | `0px` | `<=3px` | 通过 |
| 点击到辅助内容中位 | `252.59ms` | 仅记录 | — |
| 点击到辅助内容最大 | `398.66ms` | `<300ms` | 未通过 |
| Tab 窗口帧 P95 | `52.64ms` | `<=25ms` | 未通过 |
| 月历展开窗口帧 P95 | `66.96ms` | `<=25ms` | 未通过 |

`DevicePerformanceTest` 已完成执行并采集到上述指标，但点击最大耗时、Tab 和月历
展开帧 P95 均未达到红线。结果与 `docs/PERFORMANCE.md` 已记录的模拟器 GPU 和
尾延迟限制一致，不能据此认定本次代码回归，也不能把 Tier A 性能门禁标记为通过。
本轮交互功能验收通过，性能门禁仍未闭环，因此暂不标记为可合并或可发布；需在
实体机或稳定硬件加速设备上按同一 500 条任务、`speed-profile` 和清理数据条件
重建基线。

标准设备回归前必须先恢复并确认字体缩放为 `1.0`。本轮验收结束后设备曾留在
`font_scale=2.0`，导致首轮 3 项无关测试失败；恢复后 `InteractionRegressionTest`
54/54 通过。

```bash
adb -s emulator-5556 shell settings put system font_scale 1.0
adb -s emulator-5556 shell settings get system font_scale
```

## 18. 任务多选整理与清单手动排序

2026-11-26，`emulator-5556`（`qinghui_visual_api36`，Android 16 / API 36，
arm64，1170×2532，480 dpi）。应用为 `1.2.0 (20)`。Debug 交互使用 SwiftShader，
Release 走查和性能测试以 `-gpu host` 启动，渲染器为 Apple M4。

- `testDebugUnitTest` 115/115。Debug、AndroidTest、R8 Release 和独立设备 APK 均构建成功。
  `lintDebug` 无 error，主 Activity 结构门禁为 1975/2000 行。
- 既有 `InteractionRegressionTest` 54 项和新增设备回归 3 项共 57/57 通过，耗时
  238.46 秒。新增回归覆盖原长按、多选计数、改期撤销、实际移动清单、拖动释放写入、
  分组限制、重开数据库、旧库迁移和事务回滚。
- Release 实机走查了批量改期与撤销、目标清单选择和无变更提示。验证系统返回退出多选，
  并确认拖动后重启进程可恢复手动模式和任务顺序。100% 与 200% 字号截图检查了状态栏、
  导航栏安全区和操作按钮，字号已恢复至 100%。
- JVM 与 SQLite 回归覆盖版本保护、工作区代际隔离、备份 `sortOrder` 及旧 `sort`、
  思源 `sort`、HTTP upsert 标记和 pull 解码。跨端样例
  `a=2048, b=0, c=1024` 的预期顺序为 `c, a, b`。HTTP 旧端占位零的服务端验证
  复用本地 main 的 `8056583` 验收结果。
- 交互与架构细节见 [Android 任务整理](../../android/TASK_ORGANIZATION.md)。截图和原始输出保存在本机
  验收产物中。

### 18.1 Tier A Release 实测

在空任务库开始，独立 `DevicePerformanceTest` 写入并清理 500 条同日任务。Release
安装后执行 `cmd package compile -m speed-profile -f com.qinghui.tasks`。
独立用例 2/2 通过，耗时 8.161 秒。

| 指标 | 结果 | 门禁 |
| --- | ---: | --- |
| 15 次 Tab 点击到辅助内容中位 / 最大 | 68.86 / 285.01 ms | 最大 <300 ms，通过 |
| Tab 窗口帧 P50 / P95 / 最大 | 20.32 / 53.07 / 176.55 ms | P95 ≤25 ms，未通过 |
| 月历展开帧 P50 / P95 / 最大 | 36.16 / 47.02 / 53.03 ms | P95 ≤25 ms，未通过 |
| 快速录入三次焦点切换的 IME 间隙 | 0 / 0 / 0 px | ≤3 px，通过 |

Tab 和展开的布局 P95 分别为 0.04、0.03 ms，GPU P95 分别为 26.25、27.04 ms。
两项窗口帧 P95 高于门禁，批次性能验收未通过。当前授权验收设备为此模拟器，
下一步需要在稳定基线设备复核这两个场景。

Release APK SHA-256 为
`562bbb51cf05a478463de2baeba3b5ef7ad6ed5710214ea5e6513113a54efcb6`。

## 19. 顶栏主题菜单

2026-11-26，`emulator-5556`（`qinghui_visual_api36`，Android 16 / API 36，arm64）。
使用 Debug `1.2.0 (20)`。A1–A3 属于 Tier B，日历二级最多 9 个可点选项，列表只在
打开菜单后绘制。交互与状态接线见 [Android Qh 组件](../../android/COMPONENTS.md#顶栏菜单)。

- 工程 Gradle 的 `:app:assembleDebug`、`:app:testDebugUnitTest`、`:app:lintDebug`、
  `:app:assembleDebugAndroidTest` 通过。JVM 单测 115 项通过，Lint 0 errors。
- 定向设备回归共 6 项通过。最终样式包重跑日历菜单和大字号菜单 2 项，
  覆盖系统返回、外部点击、焦点恢复、选中语义、文字换行和禁用状态。复用本批日历
  搜筛、矩阵直达、任务批量流程和手动拖拽的 4 项通过结果。
- 使用现有 Debug 金标合成数据，在同一 390×844 逻辑视口（1170×2532、480 dpi）
  和清辉蓝浅色下记录 `01-task-menu-before.png`、`02-task-menu-after.png`
  和 `03-calendar-display-submenu.png`，保存于本机临时目录。
- 收集箱菜单复查多选、计数、返回退出、排序当前值和页头搜索。日历复查一级命令、
  两级系统返回、打开日期选择、打开和关闭搜索、月历样式与周显示切换。杀进程重启
  后检查已保存的日历视图。矩阵漏斗一次打开原有筛选面板，复查来源、清单、标签入口、
  应用、启用态、返回和清除。
- 390 逻辑宽度下实测日历菜单宽 216dp。月视图、周视图及各自的显示选项均有选中语义，
  月历和周的显示组标题保留。通过设备截图核对浅底与右侧勾选。
- 通过应用设置切到海松青深色，在 320×700 逻辑视口、Android 系统 200% 字号下
  查看任务菜单和日历二级菜单。日历弹层移动到可用区域内，标签和选中勾可读，
  状态栏与导航栏仍可用。测试后恢复模拟器原分辨率与字号。
- Debug Gallery 实际切换海松青、深色与 200% 预览，打开两级菜单并选择「创建时间」。
  一级显示新值，二级显示选中底色和勾。测试数据使用模拟器临时 Android 用户。

本批范围为 Debug 定向验收。旧版 Android、实体设备的 TalkBack 朗读、Release 和
500 条任务性能基准未复测。前一批性能证据见本文件第 18.1 节。

## 20. 个人计划与清单

2026-11-26 在 `emulator-5556` 完成三批功能回归与隔离账号联调。Release 已核对鸿蒙
任务和 dayPlan v2 的三项顺序。500 条任务收尾复测的点击最大耗时通过，Tab 和月历
展开两项帧门禁待通过。各入口、SQLite 和同步架构、用例与主机负载见
[Android 个人计划与清单](../../android/PERSONAL_PLANNING.md#验收记录)。

## Android 1.3.1 (22) 搜索与主题试用

设备为 `emulator-5556`（`qinghui_visual_api36`，API 36，1170×2532、480 dpi）。试用验证在
独立 Android 临时用户中完成，以本地 JSON 导入两个合成清单和九条任务。任务覆盖当天、
逾期、当周、周外、无日期、完成和删除状态。图像及设备日志保存在本机临时验收目录。

### 1.3.0 (21) 复现

原安装包的 SHA-256 为 `d384625706fc38581711da9eb66615400d707a6d3b8b3a8cb8d6a7f696218103`，
与应用方原试用包记录一致。

| 入口 | 设备现象 | 代码原因 |
| --- | --- | --- |
| 任务 → 今天 → 搜索任务 | 当天的「合成甲今日」可命中。加首尾空格后无结果。「合成甲下次」在当前范围无结果，切换全部清单后成功。 | 默认进入当前范围，输入未经去空格便传给页内投影。今天视图查询还会跳过原页的逾期段。 |
| 任务 → 合成清单甲 → 搜索任务 | 同清单的「合成甲下次」可命中，其他清单的「合成乙今日」仅在切换全部清单后出现。 | 局部候选取该清单。全局候选取工作区已加载的任务。 |
| 日历 → 周视图 → 右上三点 → 搜索任务 | 周外的「合成甲远期」在当前范围无结果，全部清单可命中。年视图输入可匹配的当天标题后连结果空态也不显示。 | 默认沿用日期窗口，年视图在搜索模式下也跳过结果区域。 |
| 矩阵 → 清单甲筛选 → 放大镜 | 当前范围无其他清单任务，全部清单可命中。 | 局部候选沿用矩阵的筛选和待整理任务。 |
| 日程月历展开日期、周视图点任务进入编辑、周时间网格 | 合成任务复现月历面板和编辑均偏蓝，周网格为白色。截图主要采样色分别为 `#F4F7FF`、`#F6F8FF` 和 `#FFFFFF`。 | 前两个面板将 Surface 与品牌浅底按 0.58、0.5 混合，周网格直接取 Surface。 |

上表记录可重复的模拟器路径。用户手机的搜索词输入过程、选中清单、日期范围与筛选组合尚未实机核实。
主题的源码扫描覆盖主壳、抽屉、设置栈、管理、录入和编辑、计划、模板及看板，
也覆盖 Qh 控件、启动窗口和两种桌面组件，按角色的改动见 [Android 组件说明](../../android/COMPONENTS.md#8-android-131-表面与状态用色)。

### 已分发试用包

- `com.qinghui.tasks.trial`，`1.3.1`、`versionCode 22`，最低 API 26。`:app:assembleTrial` 产出 R8 优化的 `app/build/outputs/apk/trial/app-trial.apk`。
- `清辉清单试用-1.3.1-22.apk` 为 2,294,380 字节，SHA-256 为
  `d0c2aff243099ae50bca8f0c32168f24c5481a8b268512f19f9045c1a34335b3`。派单负责人核对了已分发附件的同一哈希。
- APK Signature Scheme v2 验证通过。21、22 签名证书 SHA-256 同为
  `b07fd47119b5d7982fe100e34606fe5c14f42b7c3d90e6f186d86e12c2236924`。
- 在临时用户中对 21 执行覆盖安装可启动 22，设备 APK 哈希一致。现有合成清单、标签及跨日期任务可继续查询和打开。
- 集中 Gradle 检查通过。`:app:assembleDebug`、`:app:assembleTrial`、`:app:assembleDebugAndroidTest`、
  `:device-tests:assembleDebug`、`:app:testDebugUnitTest` 与 `:app:lintDebug` 通过。
  JVM 126 项通过，Lint 为 0 error、88 warning、11 hint。

### 22 在实际页面的结果

- 任务今天、具体清单、日历、矩阵和侧栏入口都默认「全部清单」。中文标题、连续片段、前后普通或全角空格、
  输入替换、范围切换和退出重进都能得到相应结果。任务编辑返回保留输入和选中范围。
- 日历周视图加清单甲筛选时，全局能找到周外及清单乙标题。当前范围保留当周和清单甲，年视图可找到选中日以外的今年任务。
  今天局部搜索可找到原页逾期项。侧栏标签结果打开所属清单及标签筛选，返回搜索保留查询，删除记录不进入全局结果。
- 覆盖启动恢复到原周视图，清单筛选在本次冷启动中显示为全部。重新选清单甲后，搜索切换、任务编辑与返回都保留该筛选。
  冷启动的筛选恢复逻辑沿用原接线，未对原包补做同一路径的冷启动对照。
- 月历展开、周网格、周视图打开编辑在浅色和深色各完成一次真实入口截图。三个大面积底色的截图采样均为浅色
  `#FFFFFF`、深色 `#171B24`，分隔线、遮罩、选中日、分类和当前时间线可区分。
- 走查了抽屉、设置、日历菜单及筛选、矩阵、管理、安排今天、每周回顾和最近删除。APK 资源表验证两种桌面组件
  的 Surface、Ink、Line 以及启动栏图标角色有普通和 night 配置。

### 定向回归与压力数据

- Debug 用仅限临时用户的测试包名运行，避免更换设备中的原版。既有 55 项
  `InteractionRegressionTest` 通过，5 项 `PersonalPlanningInteractionTest` 通过。
  两项新增搜索用例在收紧重复文字的匹配后定向复测，覆盖默认范围、逾期、编辑返回与从清单返回的结果滚动位置。
  模板套用和看板移卡复用同批通过的个人计划交互用例。
- 对已分发的同哈希 Trial 包执行 `speed-profile`，以独立黑盒 APK 运行
  `DevicePerformanceTest`，仅将测试目标指向试用包。两项断言通过，临时 500 条任务由用例清理。
  15 次 Tab 点击到可读内容中位 85.25 ms、最大 251.42 ms，满足最大 <300 ms。
  Tab 合并窗口帧 P95 44.44 ms、月历展开 P95 52.65 ms，均高于 25 ms 门禁。
  快速录入标题、描述、再回标题的 IME 间隙均为 0 px。
- 实体机、不同启动器和较早 Android 版本仍待对照。设备日志与合成截图仅保存在本机工件目录。
- 深色 200% 字号实际输入带空格的中文标题片段，打开命中任务并返回。截图检查了搜索范围、结果、编辑保存按钮、录入和待办面板在键盘与系统栏区域的显示。
- 设备操作的最后记录为 2026-11-26 11:05:57（北京时间），随后按派单要求停止自动验收。
  两种桌面小组件已核对打包后的日夜资源，启动器实际挂载、旧系统及其他启动器外观仍待验。
- 证据保存在 `<artifact-root>/android/artifacts/qinghui/1.3.1-22/evidence/`。

## Android 1.3.2 (23) 矩阵、搜索与控件边界

本批已完成实现、离线检查和试用包验签。设备验收待集中回归。

| 1.3.1 反馈原图 | 页面和源码根因 | 1.3.2 实现 |
| --- | --- | --- |
| 图 1 | 矩阵 `MatrixBoard` → `QhMatrixQuadrant`。`6855cd3` 将象限背景改为 `Surface`，原语义底色只剩计数标记。 | 恢复左上柔红、右上品牌柔色、左下柔琥珀、右下柔绿的日夜映射。保留中性任务卡、象限色条和独立滚动。 |
| 图 2 | 搜索「当前范围／全部清单」由 `SearchScopeControl` 复用 `QhChip`。普通未选底与画布相近，两种状态都无轮廓。 | 全局和页内入口显示同宽描边按钮。选中项加勾和强调底，大字号可换行增高。 |
| 图 3 | 全局搜索「任务」组的标题和收集箱来源属于同一个 `SearchResultRow`。结果列表铺满 `Surface`，行静止时的 `QhTextButton` 透明。 | 列表沿用 `Canvas`，任务、清单和标签组头独立。标题和来源在同一张整卡可点的 `Surface` 上，单条、末条和多条均完整闭合。 |

原图和旧试用版的浅深色记录仅保存在本机。复用核对覆盖任务行和复选框、清单看板、
日历时间轴、月历和年历。主页面及表单延续中性表面。组件对应手册第 2–5 页，见
[Android Qh 组件说明](../../android/COMPONENTS.md#9-android-132-矩阵搜索与控件边界)。

### 试用包与离线检查

- 源码构建点 `f3582a7`。之后同步设计手册的提交为 `ff52b18`，本批 APK 对应相同 `app/` 源码。
- 试用包 `<artifact-root>/android/artifacts/qinghui/1.3.2-23/清辉清单试用-1.3.2-23.apk`，大小 2,294,380 字节。APK SHA-256 为 `01d3d2d8f92eacfe4493982619cb3f07d75b023ab8b710e54c1211bae7863b2e`。
- `aapt` 读取 `com.qinghui.tasks.trial`、`1.3.2`、`versionCode 23`、最低 API 26。`apksigner` 验证 APK Signature Scheme v2，并确认与已分发的 1.3.1 (22) 使用同一证书，其 SHA-256 为 `b07fd47119b5d7982fe100e34606fe5c14f42b7c3d90e6f186d86e12c2236924`。包名、签名和版本码满足覆盖更新条件。
- `./gradlew --offline :app:assembleDebug :app:assembleTrial :app:testDebugUnitTest :app:lintDebug` 通过。128 项 JVM 测试通过，Lint 为 0 error、88 warning、11 hint。`QhContrastTest` 对四套静态品牌的浅深色验证了交互轮廓在控件内外均达到 3:1，并覆盖半透明候选色合成后的降级。
- 本机离线构建日志及包信息保存在 `<artifact-root>/android/artifacts/qinghui/1.3.2-23/evidence/`。

集中回归需用签名 APK 从 1.3.1 覆盖更新，核对任务仍可见。随后检查浅深色及 200% 字号的
空象限、搜索空态、单条与跨组结果、范围切换、IME 和详情返回，并走查列表、看板、月历和日／周时间轴。


## Android 1.4.3 (27) 全局外观与布局 v2

同一轮使用独立无窗口 `qinghui_layout_v2_390`（`emulator-5588`、API 36、1170×2532、480dpi）。应用内容为合成测试数据。页面、控件和布局清单见 [安卓外观 v2](../../android/APPEARANCE_V2.md)。

### 试用包与更新链

- 版本码 24 的外观入口在 Android ICU 初始化旧规则正则时崩溃。证据为 `1.4.0-24/evidence/appearance/appearance-open-crash-24.log`。`d6abdd3` 改用显式花括号边界，25 在同一设备复验后保留为内部档。
- 已分发 26 保留原文件及对应证据，SHA-256 为 `b496fc58bb05fc01e0ff708c20e9a6296095c180259c7239c886aaad0a9da240`。该包进入外观、应用和重启均有记录，深色预览的场景标题前景色错误在 27 修复。
- 首轮设备验证使用 27 的 `2f41086`。该 APK 位于 `<artifact-root>/android/artifacts/qinghui/1.4.3-27/清辉清单试用-1.4.3-27.apk`，包名 `com.qinghui.tasks.trial`，大小 2,425,142 字节，APK SHA-256 为 `c8d44ebca8d1255bdb45606309ad6401ca851843dca4e1263977a936738379f6`。签名证书 SHA-256 为 `b07fd47119b5d7982fe100e34606fe5c14f42b7c3d90e6f186d86e12c2236924`。
- 使用归档中的原 26 覆盖安装这一份 27，`adb install -r` 返回 Success，`am start -W` 返回 Status ok。合成任务 `V2SmokeTask` 在升级后仍可见。包元数据及安装记录位于制品的 `evidence/apk.json` 和 `evidence/upgrade-26-to-27.txt`。

### 正常入口与规则

- 从「侧栏 → 设置 → 外观」进入浅色实包，选择深色紧凑草稿预览四象限，完成取消和应用。深色预览的场景标题已恢复可读。任务卡保留侧色条，无常态描边或投影。
- 用紧凑全局布局与单页例外，重启后矩阵保持两列，编辑保持「标签 → 安排 → 待办」并在底部显示保存。对应截图和控件树为 `evidence/appearance/05-27-matrix-page-exception-grid.*` 和 `06-27-editor-page-exception.*`，操作断言在 `checks.jsonl`。
- 同一设备此前在 25 实测导入非法版本被拒绝、已应用规则保留、导出不补写 `mode`/`brand`。证据位于 `1.4.1-25/evidence/appearance/`。27 的规则代码在主机双向互导 5 份 v2/v1 主题，两份原生解析器均拒绝 10 份非法输入，结果见 `evidence/native-rule-roundtrip.log`。

### 构建

七个 Gradle 目标通过，原始日志为 `evidence/gradle-build.log`。JVM 136 项通过，Lint Debug 零错误。

### 设备回归与移交

- 27 首轮签名包通过真实任务搜索、日历底部操作表及二级返回、紧凑年历两列。系统字号 200% 时，矩阵转为纵组，外观保留预览及取消操作。走查后恢复设备原字号，证据见 `1.4.3-27/evidence/appearance/`。
- 同源 Debug 的 `InteractionRegressionTest` 55 项及 `AppearanceInteractionTest` 3 项全部通过，合计 58 项，耗时 418.232 秒。日志位于 `1.4.3-27/evidence/tier-a/interaction.log`。
- 年历截图暴露深色三点图标混入黑色默认值，以及切换预览时的系统栏着色差异。`34bda64` 修正图标与预览系统栏，七个 Gradle 目标通过。该提交的独立签名候选位于 `<artifact-root>/android/artifacts/qinghui/1.4.3-27-handoff/清辉清单试用-1.4.3-27-34bda64.apk`，SHA-256 为 `32e7b66b2ec517da8419b71356d2ab9a3d7cba829b46b1644040c4a94c35153d`。包名和签名证书沿用上表。
- 移交时取消剩余安装和测试，候选 `34bda64` 的覆盖和画面复核待补。500 条任务的 Release 黑盒性能用例未启动，本轮没有点击延迟和帧 P95。看板、模板、恢复目标和桌面小组件的实机走查待补。
- `emulator-5588` 保持运行，交还负责人控制。设备上仍是 SHA `c8d44ebc…` 的首轮 27，已无本轮控制脚本。

## Android 1.4.5（29）任务编辑、空分组和每周回顾

试用包从界面提交 `499053c`、版本提交 `8ad483b` 构建。签名包、四页实装对照及设备原始记录在 `<artifact-root>/android/artifacts/qinghui/1.4.5-29/`。使用独立 `emulator-5588`（API 36，1170×2532，480 dpi，逻辑宽 390dp）和合成任务。以下是从签名试用包正常入口完成的检查。

| 入口 | 实际结果 | 本地证据 |
| --- | --- | --- |
| 从已发的 28 号包覆盖安装 | 首次安装时间相同，原合成任务可打开。设备安装文件和回读的飞书附件均为 SHA-256 `71b0d7abdd2d6638f15cab4d756d935913d87d9282acdd17d275721177e7dcdc`。 | `evidence/upgrade.json`、`evidence/feishu-apk.json` |
| 编辑、清单、旗标、更多 | 标准字号下六项常用工具在同一行。清单、优先级可原位再点收起，可在两者之间切换。更多先开小菜单，从菜单进入属性或删除确认，取消后可返回编辑。 | `evidence/editor-measurements.json`、`evidence/review-editor.png`、`evidence/review-more.png` |
| 快速录入、矩阵筛选和侧栏 | 快速录入的清单、优先级和更多也可同位置点两次。无标签时筛选省去标签组，录入仍能打开首个标签的创建框。侧栏在无自建清单时直接显示管理入口。 | `evidence/quick-first-tag.png`、`evidence/quick-create-tag.png`、`evidence/review-filter.png`、`evidence/review-drawer.png` |
| 今天与侧栏 → 每周回顾 | 星期范围按月日显示，可来回切换一周。点待跟进任务打开改期。跨月、跨年和完成日期另由 `WeeklyReviewProjectionTest` 覆盖。 | `evidence/review-weekly.png`、`evidence/review-reschedule.png` |
| 搜索、重复规则、月历 | 搜索从空输入到命中合成任务，编辑返回后查询仍在。重复机制从说明按钮打开。浅色月视图沿用圆形选中日、轻周线、居中日期与月内展开。 | `evidence/route-search-empty.png`、`evidence/route-search-match.png`、`evidence/route-repeat-help.png`、`evidence/after-month.png` |
| 外观与字号 | 浅色清爽、深色紧凑、200% 系统字号均检查编辑和快速录入。快速录入弹层覆盖系统栏时，浅色／深色的状态栏图标对比分别为 9.74∶1 和 20.15∶1。恢复了测试设备原字号。 | `evidence/status.json`、`evidence/compact-large-quick.png`、`evidence/compact-large-editor.png` |

Debug、Trial、Release、应用器测 APK、独立黑盒测试 APK 构建通过。JVM 单测 137 项通过。Lint Debug 为 0 个错误、97 个警告和 11 条提示。页面盘点及未直接操作的范围见[安卓外观页目录](../../android/APPEARANCE_V2.md)。本轮的设备是模拟器，实体设备和实体机 TalkBack 待复核。

1.4.5 的三组交互器测合计 62/63。矩阵筛选测试仍按旧提示「搜索任务」定位，实际已显示「搜索当前范围」。本版的 500 条性能基准未运行。

## 1.4.6（30）反馈复验

`com.qinghui.tasks.trial` 与已分发 29 同签名。在独立手势导航模拟器 `emulator-5588`（API 36、390dp 宽、3 倍像素密度）从 29 覆盖到 30。首次安装时间及合成任务保留。归档、设备安装文件与飞书收到的 APK 摘要同为 `402d9790e46135f0c58c5da77cc844af0d771a32f2467f03b0ca4da64de29451`。

| 正常入口 | 在签名试用包上的观察 | 本机版本归档中的证据 |
| --- | --- | --- |
| 今天 → 一条任务 → 待办 | 打开已有条目后点添加才唤起输入法。标准字号下，键盘上缘与面板底缘都在 y=1623 px。完成带回草稿，关闭放弃面板内的修改。200% 字号下仍可输入、关闭和完成。 | `evidence/after-checklist-ime.png`、`evidence/after-checklist-200-ime.png`、`evidence/production-checks.json` |
| 今天 → 普通任务行 | 同一任务的标题与勾选中心差从 48.5 px 降为 0.5 px，分类文字中心与勾选中心同高。 | `evidence/before-today.xml`、`evidence/after-today.xml` |
| 日历 → 三点 → 视图与显示 | 从屏幕左边缘向内划一次回到一级菜单，再划一次回到月历；点菜单以外收起整组。 | `evidence/after-menu-child.png`、`evidence/after-menu-back.png`、`evidence/after-menu-closed.png` |
| 今天 → 安排今天 | 日期本地化，候选项按清单显示。选入两条合成任务，把第二条上移并保存，重新进入后两条顺序一致，再逐条移出并保存。 | `evidence/after-plan.png`、`evidence/after-plan-order.png`、`evidence/plan-order.json` |
| 侧栏 → 目的页 → 系统边缘返回 | 收集箱、今天、未来 7 天、已完成、最近删除、设置、管理、工作、学习、生活、所有任务、搜索共 12 个入口返回同一位置。搜索输入先退键盘。外观先退设置，再回侧栏。200% 字号下管理行返回同高。另在 390 × 504dp 窗口实际向下滚动了 398 px 才看到管理项，进入并返回后行上缘均为 y=1311 px。录屏包含管理页推进和侧栏推回的中间帧。 | `evidence/drawer-progress.json`、`evidence/drawer-scroll-200.json`、`evidence/drawer-scroll-position.json`、`evidence/drawer-motion.mp4` |

本机归档在 `<artifact-root>/android/artifacts/qinghui/1.4.6-30/`。设计依据和后续页面开工的检查项见[侧栏、输入与任务行规则](../../DESIGN.md#navigation-and-input-review)。设备使用合成数据，实体机及厂商自有手势仍待复验。

Debug、Trial、Release、Debug 器测、独立黑盒测试 APK 构建成功。JVM 137/137，Lint Debug 为 0 个错误、97 个警告、11 条提示。三组设备交互回归为 63/63，包含矩阵筛选和标题范围提示。

500 条同日任务的 Release 黑盒仅运行一轮。15 次主分区切换到内容可读的中位耗时 405.12 ms、最大 966.83 ms，门槛为最大低于 300 ms。Tab 和月历展开的窗口帧 P95 分别为 235.56 和 253.35 ms，门槛为 25 ms。两项黑盒用例中快速录入通过，三个输入焦点与键盘的间隙均为 0 px，主分区性能用例失败。该独立模拟器使用 SwiftShader；日志同时记录 Tab／展开的渲染提交阶段 P95 为 62.96／99.31 ms，布局阶段分别为 0.08／0.33 ms。实体机表现及卡顿的具体原因仍待验证。原始记录在 `evidence/tier-a/`。验收后测试设备恢复原分辨率与 100% 字号。

## 1.5.0（31）我的、外观、矩阵与清单

试用 APK 以提交 `80deeb0` 的内容构建，包名 `com.qinghui.tasks.trial`。使用独立 API 36 模拟器 `emulator-5588`，逻辑宽 390dp，密度 3。通过正常分享入口添加六个合成任务，让同一象限共有八项。用已分发的 30 作为覆盖源，原任务和首次安装时间在 31 均有记录。

- 在「我的」与侧栏「设置」查看同一组入口。底栏详情返回「我的」，侧栏详情返回设置首页，再返回原侧栏。账号栏在未登录时显示「本机工作区」。标准字号下，同一行的「同步与备份」「外部日历订阅」「关于清辉清单」均完整显示。
- 外观页直接选择模式、字号或颜色，色样和名称一起显示。旧版选择内置紧凑后升级，预览打开清爽布局。取消能放弃草稿，应用深色和海松青后重启仍能恢复。
- 使用已分发的签名包从界面导入并应用仅含紧凑基底的 v2 主题，再导入版本号为 3 的文本。页面显示版本错误，点「导出草稿」得到原先的 v2 紧凑主题，未写入本机颜色偏好。记录见 `shipping-rules.json` 和 `device/shipping-rules-export.png`。
- 矩阵八项的同一象限，在 30 和 31 分别完整显示 3 张和 5 张卡。标准字号短标题加日期的整卡从 192px 降到 144px，即 64dp 降到 48dp。点整卡仍打开编辑，顶栏直接显示搜索与筛选。
- 从侧栏「所有任务」打开清单，第一组任务紧跟标题。点「更多操作」可读到当前筛选范围，可分别进入筛选与模板，返回后仍在原清单。具体清单另有「保存为模板」，看板仍在清单上切换。

本轮归档 `<artifact-root>/android/artifacts/qinghui/1.5.0-31/evidence/` 保存签名信息、合成任务截图、控件树和设备日志。矩阵前后对照见 `device/before-matrix.png` 与 `device/shipping-matrix.png`，设置入口见 `device/shipping-profile.png`、`device/shipping-settings.png` 和 `device/shipping-appearance.png`。

31 的飞书附件摘要为 `ddbdb6f93fab3899250a2d4554cb17baaf0bb2db74f025d340541f5d3a06ab27`，与设备安装文件、原始签名 APK 一致。文件回执为 `<internal-evidence>`。200% 系统字号时设置入口降为两列，品牌选项纵排。通过实际点选与返回检查后恢复字号。

七个 Gradle 目标通过。JVM 140 项、设备交互 65 项通过。Lint Debug 为 0 error、97 warning、11 hint。额外的组件审计通过 SVG 清单及页面图标检查，严格模式仍报告 1 处设计系统读取 Material 颜色角色。这一读取也存在于 30 的源码。

独立模拟器一轮 500 条任务 Release 基准未达到性能目标。主分区点击到可读内容中位 353.31 ms，最慢 454.03 ms。切换分区与展开月历的窗口帧 P95 分别为 136.98 ms 和 147.88 ms。快速录入三次键盘间隙为 0、0、0 px。

项目目标为点击最慢低于 300 ms、窗口帧 P95 不超过 25 ms。该设备上 30 的同项记录为 966.83 ms、235.56 ms 和 253.35 ms。两版均超过目标。31 的交互记录和性能原始读数见版本归档的 `evidence/tier-a/interaction.log` 和 `evidence/tier-a/performance-frames.log`。

## 安卓 1.6.0（32）筛选器与即时外观

在独立 API 36 模拟器 `emulator-5588` 上，以同签名 APK 从已分发 31 覆盖至 32。首次安装时间与原自定义筛选器保留。原文件、设备安装文件与飞书附件的 SHA-256 均为 `b671e548cbc90f53ff96ef22c04c0fc99760365f3c55142f8f8617d5f2b3c831`。设备证据使用合成任务和筛选器，归档于 `<artifact-root>/android/artifacts/qinghui/1.6.0-32/evidence/`。

| 路径 | 观察结果与复验材料 |
| --- | --- |
| 自定义结果 → 更多 → 编辑 | 在 31 将优先级由高改为低，标题跳到「清单」，从管理页重新打开仍为高。32 覆盖升级后修改同一对象的名称与优先级，仍在原结果页。再编辑后取消，返回管理页核对名称与低优先级。用系统返回键也回到管理页的筛选器标签，见 `system-back.json`。前后对照见 `before.json`、`named.json`、`device/04-after-save-still-named.png`。 |
| 管理 → 筛选器 | 实际走通新建、改名、隐藏后查看结果及确认删除。系统行提供显示开关。关闭「今天」和一项自定义筛选器后重启，侧栏仍隐藏两项。在管理页重新打开，两项回到侧栏。见 `crud.json`、`visibility.json`。 |
| 收集箱与空结果 | 「筛选 · 收集箱」一个控件直接进入当前范围。自定义结果无待办时可从「＋」新建。见 `device/11-inbox.png` 和 `device/02-named-empty.png`。 |
| 我的 → 外观 | 从浅色、标准、清辉蓝依次切换到深色、大号、海松青。选项与页面当场变化，强停重启后保留。开启动态取色并重启，手选品牌后恢复品牌色。见 `signed-display-states.json`、`dynamic.json` 和 `device/15-display-after-restart.png`。 |
| 大字号 | 调整为 200% 系统字号后打开管理和自定义结果，点返回箭头回到管理。复验结束恢复原系统字号。见 `large.json` 和 `device/21-manager-200.png`。 |

构建点 `22eb90c`，筛选器实现 `4ceef68`，外观实现 `0a676ba`。Debug、Trial、Release 和两份测试 APK 均构建成功，JVM 141 项通过，Lint Debug 为 0 个错误、98 个警告及 11 条提示。设备交互 68 项通过。

500 条任务的 Release 基准在独立模拟器上运行一轮。点击到内容可读中位 341.00 ms、最慢 408.62 ms。切换分区与展开月历的帧 P95 分别为 116.87 ms 和 142.05 ms，目标为 25 ms。快速录入三次键盘间隙为 0、0、0 px。本轮未达到项目性能目标。两项设备性能用例中，键盘贴合通过，导航用例因最慢点击超过 300 ms 失败。日志见 `tier-a/interaction.log` 和 `tier-a/performance-frames.log`。

## 安卓 1.7.0（33）任务详情、今天页与开关

从 1.6.0（32）覆盖安装同签名试用 APK，原安装时间与合成任务保留。在独立 Android API 36、390 × 844dp 的 `emulator-5588` 验证。签名试用包、设备安装文件和原话题附件的 SHA-256 均为 `fdc20410cc2f7d84bb05e60a9d429a64e13ae7e410b587a461e1d8f60f98ce0b`。原始材料保存在版本目录 `<artifact-root>/android/artifacts/qinghui/1.7.0-33/evidence/`。

| 路径 | 设备结果与证据 |
| --- | --- |
| 今天 → 安排今天、更多 → 每周回顾 | 日安排和待完成数量在一行，周回顾从更多菜单打开。两页返回今天。见 `today.json`、`device/new-today.png`。 |
| 管理 → 筛选器 | 在相同蓝色轨道上，开启圆点实测由 `#000000` 改为 `#FFFFFF`。关闭变为中性轨道与靠左圆点，再开启恢复。像素及开关语义见 `switch-colors.json`、`switch.json`。 |
| 点击短任务、长任务 | 两种详情都先阅读，无输入焦点或键盘。短、长样本的顶缘距屏顶分别为 1747、769 px。相同多段正文的可见高度从 276 增至 1091 px。模拟器录屏可见面板从底部滑入，见 `device/reader-motion.mp4`、`entrance-frames.log`。 |
| 全屏阅读与编辑 | 正文上滑全屏，键盘保持收起。点正文和标题分别聚焦对应字段并打开键盘。正文追加文字后保存、重新打开，原多段文本完整。放弃临时标题后恢复原名。见 `readers.json`、`device/confirm-discard.png`。 |
| 深色与 200% 系统字号 | 从搜索结果打开长任务，点把手全屏阅读，正文随整页滚到末段。「安排今天」仍可进入和返回。见 `large-dark.json`、`device/large-dark-end.png`。 |

详情 `9d365ae`，今天页 `c88d4f4`，开关 `34b5589`，试用构建 `bf6c01c`。Debug、Trial、Release、调试交互测试 APK 和独立设备测试 APK 均已构建。单元测试 142 项通过。Lint Debug 0 个错误、98 个警告、12 条提示。设备交互 69 项通过。

独立模拟器的一轮 500 条任务 Release 测试中，切换主分区到内容可读中位 331.01 ms，最慢 433.22 ms，目标低于 300 ms。切换分区和展开月历的窗口帧 P95 分别为 119.98 ms 和 144.21 ms，目标不高于 25 ms。快速录入三次键盘间隙依次为 0、0、0 px。键盘贴合用例通过，导航延迟用例未通过。 见 `tier-a/interaction.log`、`tier-a/performance-instrumentation.log` 和 `tier-a/performance-frames.log`。

<a id="detail-sheet-drag-34"></a>

## 安卓 1.7.1（34）详情面板跟手拖动

在独立 API 36 模拟器 `emulator-5588`（390 × 844dp，1170 × 2532px）上，用原签名 33 复现，再覆盖安装试用包 34。首次安装时间保留，同一批长、短任务均可重新打开。待发送文件、设备安装文件和飞书附件的 SHA-256 均为 `050a34f6bfe9afa66f8ecb032a7ebc901cadfeb8fd43d1d56e3477afadf64538`。

同一次触摸中单独发送按下、移动、停住、反向移动和抬起。移动过程中保留触点，用截图测面板顶缘距屏顶的像素数，并检查控件树和键盘状态。纵向开始移动时，系统先识别拖动手势。

| 入口及操作 | 观察结果 |
| --- | --- |
| 33 搜索 → 短任务 → 把手 | 手指上移 120 px，继续到 350 px，停住再退回到 200 px。整个过程中面板顶缘都在 1747 px，抬手后才展开到 0 px。 |
| 34 搜索 → 同一任务 → 把手 | 相同操作的顶缘依次是 1747、1651、1421、1421、1571 px，抬手后为 0 px。上移 230 px，面板随之上移 230 px，回拖 150 px 时面板下降 150 px。 |
| 短拉松手、系统取消 | 短拉时顶缘从 1747 到 1715 px，松手后回到 1747 px。另一次拖到 1451 px 时发系统取消事件，面板同样回到半屏。 |
| 搜索 → 长任务 → 正文 | 从正文起拖，顶缘从 769 到 673 px，随后随指上移 180 px、停住、下移 110 px。松手进入全屏阅读，键盘收起。点正文能聚焦输入，退出编辑返回原搜索。 |
| 日历 → 日期格 → 当日任务 | 打开当日任务后上移 120 px、停住和回拖 80 px，面板顶缘分别移动 120、0、80 px。松手全屏，系统返回回到月历。 |

实现 `cb04527`，构建 `c3754ce`。Debug、Trial、Release 与调试器测 APK 构建通过。142 项 JVM 测试通过，Lint Debug 0 个错误、98 个警告、12 条提示。8 项定向设备回归通过，覆盖松手前位置、长文滚动与编辑、放弃修改、待办、重复设置、重复任务保存、删除确认和月历快速翻页。

本次按 Tier B 验证已有详情入口的手势，500 条任务的主分区及月历结果见上一版。归档目录为 `<artifact-root>/android/artifacts/qinghui/1.7.1-34/evidence/`。`checks.json` 与 `calendar.json` 记录实测位移，原始截图与控件树在 `device/`，设备用例结果在 `regression/result.log`。

## Android 1.7.2（35）长正文的键盘避让

独立 390 × 844dp、API 36 模拟器 `emulator-5588`。先在签名版 34 通过正常任务入口建立 60 行合成正文，覆盖安装 35 后在同一任务、同一屏幕坐标（291, 2262 px）点第 20 行。两版的后续插入均发生在原字符位置，原始故障出现在第一下输入之前。

| 时刻 | 34 | 35 |
| --- | --- | --- |
| 点击阅读面板的第 20 行，键盘已弹出，尚未输入 | 截图中找不到该行，工具栏上缘为 1314 px | 整行位于 1192–1240 px，行底距工具栏 74 px |
| 在刚点的位置输入标记 | 输入后才能在画面中找到标记 | 输入前后均能看到该行，标记插在原位置，余下文字与原文一致 |

签名 APK 从 34 覆盖到 35，首次安装时间保持一致，设备上的摘要与已发文件一致。两次缩小正文可见高度以及继续输入的中文设备回归通过。Debug、Trial、Release、JVM、Lint 与 71 项设备交互检查通过。证据在版本归档的 `evidence/old34-long.json`、`new35-long.json`、`device/` 和 `tier-a/`。

本次 IME 改动按 Tier A 运行一轮 Release 500 条任务测试。快速录入三种输入状态下键盘间隙均为 0 px。主分区切换 15 次中位 387.33 ms、最大 487.64 ms，高于 300 ms 上限。切换与月历展开的帧耗时 P95 分别为 159.24 ms、155.16 ms，高于 25 ms。设备黑盒两项中键盘项通过，导航性能项未达标。截图与日志仅含合成数据。

## Android 1.7.3（36）设置子页的进入与返回

在独立 390 × 844dp、API 36 模拟器 `emulator-5588` 上，把已发送的 35 原包覆盖更新至签名试用包 36。首次安装时间一致。设备 APK、归档和飞书重新下载的附件 SHA-256 均为 `bbf9e7260dbd1fbbf0d463c3385ca21fdc9ab68ce62aa432b7bc8378dfa2ff66`。用 35 留下的 60 行任务再次点第 20 行，键盘出现后行底仍在 1240 px，工具栏上缘为 1314 px，实际字符插入位置一致。

| 入口与操作 | 设备结果 |
| --- | --- |
| 设置 → 外观、底栏页面、月视图显示、已完成任务、外部日历订阅 | 五个子页分别打开，逐个由顶栏或系统返回到设置。同一签名包从「我的」开外观后返回「我的」。 |
| 外部日历订阅的进入与退出 | 为抽取中间帧，临时使用 4 倍系统动画时长。1170 px 宽的屏幕上，进入中间帧子页距最终位置 +1056 px、父页 −29 px。返回中间帧分别为 +210 px 和 −240 px。恢复系统设置后再测试普通交互。 |
| 外观 → 边缘返回、按住、撤回、松手 | 默认系统动画时长。用真实触摸事件从左边缘拖动，手指未抬起时外观标题右移 452 px。回拖并取消后，标题回到 0 px，外观仍在。再次从边缘完成手势，来源设置页恢复。 |
| 关闭系统动画 | 将独立设备的动画缩放设为 0，外部日历订阅仍可打开与返回。核对后恢复设备原设置。 |

本批导航属于 Tier B。页面位移的定向设备用例同时检查 LTR、RTL 下两层的实际坐标，覆盖前进中间帧、返回中间帧、按住、反向滑动、取消及只退一层。归档目录的 `evidence/device/` 保存实际入口截图，`frames.json` 和 `pixels.json` 保存像素比对，`interaction.log` 保存 8 项定向设备回归。另以实际键盘事件进入外观，返回后断言原「外观」按钮重新获得键盘焦点，见 `focus-device.log`。触摸截图使用普通点击路径，键盘焦点另行验证。

## Android 1.7.4（37）侧栏返回和半屏正文编辑

在独立 API 36 模拟器 `emulator-5588`（390 × 844 dp）上以合成任务复现。将已发的 1.7.3（36）原签名包覆盖更新到本批试用包，首次安装时间一致。安装文件与飞书话题重新下载的附件 SHA-256 均为 `c7a444897b57252e8a08cbee6e0ed990cdfefd697ec3866cbb8ea18d4d99d3fc`。

| 入口与问题 | 验收记录 |
| --- | --- |
| 侧栏选择分类或保存的筛选器后返回 | 36 第一次返回会重开侧栏，第二次收起侧栏，第三次出现筛选器标题配「安排今天」。把该状态带到 37，冷启动回到「今天」。在 37 选「收集箱」再选「今天」均显示对应内容。边缘返回自定义筛选时，一次手势恢复「今天」的标题、日期和任务。 |
| 从「生活」打开设置里的外观 | 层级依次退到「设置」、「生活」、「今天」。搜索、管理、归档、回收站、安排今天、周回顾及模板浏览复用整屏转场。补充走查覆盖嵌套归档、搜索和安排今天，其记录来自导航代码相同的内测构建。 |
| 半屏打开 60 行任务，点第 20 行 | 编辑前触点位于第 20 行。系统键盘尚未移动时，正文保持在触点。键盘上升中仍可见该行。键盘停住后，相邻第 19 行稳定在约 1148 px。第一次打字前，第 20 行的下缘为 1237 px，工具栏上缘为 1314 px。输入的字符落在原行。 |
| 定向功能回归 | 六个不同的设备用例覆盖设置前进和返回、反向布局及取消、侧栏转场、光标与键盘、详情拖住并反向、快速录入键盘贴合。最终光标改动另在新版 Debug 上复核。144 项 JVM 通过。Debug、Trial 和 Lint 通过，Lint 零错误、98 个警告、12 条提示。 |

签名、覆盖安装、路由、合成样本录屏、逐帧位置和飞书文件回执在 `<artifact-root>/android/artifacts/qinghui/1.7.4-37/evidence/`。代码 `79f9d13`、`55684c8`、`0c7f5b8`，版本 `33c33a7`。本轮设备操作只验证上述功能。今后性能测试由需求方明确发起。[界面手册第 9 页](../../../design/ui-guide.html#p9)　[第 10 页](../../../design/ui-guide.html#p10)

## 1.7.6（39）侧栏主页与历史记录

独立 API 36 模拟器 `emulator-5588`，390 × 844 dp。使用已分发的 37 原包复现自定义筛选器返回至今天，再分别覆盖安装 38 与 39。首次安装时间一致。最终 APK 的 SHA-256 为 `851d281cbf3f852ee8f8785abf3f77767c326a4c711ad02d0a1b3c459f5f941c`，设备安装文件与原话题下载副本一致。

| 用户操作 | 39 的实际结果 | 证据 |
| --- | --- | --- |
| 从已保存筛选器打开最近删除，返回后再做系统边缘返回 | 第一次回到筛选器，第二次由 Pixel Launcher 接管。 | `routes.json` 中的 `custom` 与 `device/new-filter-exit.txt` |
| 在最近删除中进入系统最近任务，划掉清辉卡片，再点应用入口 | 该任务 ID 从系统最近任务列表移除，启动后恢复原筛选器。 | `routes.json` 中的 `removeFromRecents` 与 `device/new-after-remove.png` |
| 按「生活」分类创建有匹配任务的自定义筛选器，再打开最近删除并返回 | 返回和重开后，筛选器标题与整组可见任务均与进入前一致。「生活」分类打开已完成再返回，也保留原列表。 | `living.log`、`device/custom-life-return.png`、`primary.log` |
| 从「生活」进入管理，新建清单或分类 | 38 新建清单后标题变为新清单。39 两项操作返回后仍显示「生活」及相同的任务。主动点选新清单，再退出并冷启动才恢复为新清单。 | `list.log`、`category.log`、`views.log` |
| 逐个从侧栏选收集箱、未来 7 天、今天、所有任务 | 在各页返回均交给桌面。终止进程并从正常入口重开后，各自恢复。 | `routes.json`、`views.log` |

Debug、签名 Trial 和设备测试 APK 构建通过。JVM 144 项通过，Lint 零错误。4 项相关设备用例覆盖管理新建后的来源、命名筛选器编辑和归档返回、最近删除恢复及侧栏转场。本批证据目录为 `<artifact-root>/android/artifacts/qinghui/1.7.6-39/evidence/`。
