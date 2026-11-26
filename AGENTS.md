# 清辉清单 Agent 开发指南

本文件是仓库级执行约定。开始任何开发前，先读本文件、`README.md`、
`docs/ROADMAP.md` 和 `docs/PERFORMANCE.md`；涉及数据或接口时同时读
`docs/DATA_MODEL.md`、`docs/API.md` 和 `docs/USER_SYSTEM.md`；涉及鸿蒙端时
先读 `docs/HARMONYOS.md` 和 `docs/HARMONYOS_SETUP.md`。
涉及界面时，新会话先看[全局布局 v2 交互稿](design/layout-preview-v2.html)和[界面设计手册](design/ui-guide.html)，再读
[页面规范](docs/DESIGN.md)、[跨端组件契约](docs/CROSS_PLATFORM_UI.md)及[设计令牌](design/tokens.json)。
新建、改版和评审页面都先读[文案、层级与弹出操作](docs/DESIGN.md#ui-copy-and-interaction)，再按受影响页面列出必留信息和重复提示。
新增导航入口时，按[页面关系与转场](docs/DESIGN.md#navigation-motion)标明来源、呈现类型、进入和返回方式，记录返回中途取消后的页面、焦点和滚动位置。
负责人先明确入口、布局、组件、交互状态与返回，再分派平台实现。既有设计直接引用手册页码与提交；
新增页面或改变设计时，负责人先在 main 补上规则和可看的示意图，然后将同一版本交给两端。
新增页面和组件在[外观目录](design/layout-v2.json)登记所属页面、可移动区块或控件角色，两端从已应用的主题读取样式和排布。检查整套切换、单页例外与恢复继承时使用实际产品入口。
交付时，两端在各自的组件文档标注实现入口与差异。负责人对照实际实现核对设计稿，
把最终采用的调整同步到图解和 PDF，并在[交付记录](docs/DELIVERY.md)关联设计版本、安装包和待验证项。

## 1. 产品目标

清辉清单是本地优先、可自托管、支持多用户工作区隔离的任务与日程应用。Android 是主线，
思源笔记/S3 是现有同步路线；后续 HTTP 后端、Agent CLI 和其他客户端必须
围绕同一套领域语义工作。

衡量完成度时，优先级如下：

1. 数据不丢失，同步结果可解释、可恢复。
2. 核心任务流能在真实设备上完成：收集、安排、提醒、完成、查找、改期。
3. 页面结构、信息密度和操作路径接近滴答清单，但品牌、图标和实现必须独立。
4. 启动和常规交互保持流畅，不用网络请求阻塞本地操作。
5. 每次里程碑都有自动化检查、可审阅的设备验收记录和中文 Git 提交；截图只保存在本地或 CI 外部制品，不提交到 Git。

“Gradle 构建通过”不等于功能完成；至少还要完成对应测试和真实交互验收。

## 2. 当前架构

- `app/`：Kotlin + Jetpack Compose Android 客户端，`minSdk 26`，`targetSdk 36`。
- `app/src/main/java/com/qinghui/tasks/data/`：任务领域模型、SQLite、备份、重复规则。
- `AppPreferences.kt`：主题、字号、动态取色、底栏顺序和已完成策略的 DataStore。
- `DesignSystem.kt`：颜色、语义 token、字体、形状、动效和系统栏外观。
- `SettingsHome.kt` 为安卓「我的」和侧栏「设置」共享的入口页。`AppSettingsScreen.kt` 与 `CompletedTasksArchiveScreen.kt` 承载设置详情和已完成归档。
- `ExternalCalendarScreen.kt` / `ExternalCalendarSyncClient.kt`：外部日历订阅、只读详情与独立缓存。
- `CategoryIconPicker.kt`：分类图标的内置 emoji 目录与选择面板；图标值必须保持跨端可序列化。
- `CalendarMonthView.kt` / `CalendarProjection.kt`：月历网格、异步月份投影和展开布局。
- `RetainedPageHost.kt`：保留主分区组合，只放置和绘制当前页面。
- `MatrixBoard.kt` / `QuickAddDialog.kt`：矩阵卡片和贴合 IME 的快速录入面板。
- `app/src/main/java/com/qinghui/tasks/sync/`：思源、S3、外部日历和 WorkManager 同步。
- `server/`：Go + GORM 多用户服务器，支持邮箱注册/登录、会话鉴权、工作区隔离、任务 CRUD、revision 同步、Agent 写入与 ICS/CalDAV 外部日历连接器。
- `tools/qinghui-cli/`：零第三方依赖的 `qinghui` 命令行。
- `tools/android-device-tests/`：独立设备验收 APK，可黑盒测试 R8 优化包。
- `.agents/skills/qinghui-tasks/`：Agent 创建/查询日程的仓库内 Skill 源。
- `app/src/main/java/com/qinghui/tasks/notifications/`：提醒调度与通知动作。
- `prototype/`：用于快速验证交互的 HTML 原型，不是生产数据源。
- `ios/`：SwiftUI 客户端与跨端同步核心；未完成前不得声称 iOS 可交付。
- `harmony/`：规划中的 HarmonyOS NEXT 客户端；技术栈和组件约束见 `docs/HARMONYOS.md`，环境未就绪前不创建空壳工程。
- `docs/`：产品、设计、架构、数据模型、接口和路线图。
- `docs/PERFORMANCE.md`：主分区、月历、矩阵、录入和大列表的性能红线与验收命令。

当前主链路：配置清辉服务器后优先使用 HTTP 同步；思源与 S3 为兼容/备份路线。

账号与工作区约定：会话令牌只通过注册/登录返回，服务端只存 SHA-256 哈希；所有业务
查询必须绑定会话中的 `workspace_id`。新增表或接口时不得回到全局单用户 Token，
也不得让跨工作区访问返回可区分资源存在性的状态码。详见 `docs/USER_SYSTEM.md`。

已知技术债：`MainActivity.kt` 仍承载抽屉、主页面和同步弹窗，体积过大；
元数据仍部分存放在 `SharedPreferences`，Android UI 自动化测试覆盖不足。
新增功能不得继续扩大 `MainActivity.kt`；优先把纯逻辑和新页面抽到独立文件，
下一批优先抽取同步设置弹窗、抽屉和月历分页。

## 3. 开发环境

```bash
./gradlew :app:assembleDebug
./gradlew :app:testDebugUnitTest
./gradlew :app:lintDebug
./gradlew :app:assembleRelease
./gradlew :device-tests:assembleDebug
(cd server && go test ./... && go vet ./...)
java -version
adb devices -l
```

外部日历必须保持独立领域：服务器保存订阅与加密凭据，客户端只能读取标准化日程；
不得把外部事件写入任务表、matrix/today 统计或任务同步 oplog。RRULE 只在查询窗口展开。

Android 设计验收默认使用 `emulator-5556`，绝不要操作 `emulator-5554`。
需要看真实视觉时优先使用有系统 UI 的 `qinghui_visual_api36` AVD；ATD
镜像可能只能提供控件树，截图可能为黑帧。

安装并启动：

```bash
adb -s emulator-5556 install -r app/build/outputs/apk/debug/app-debug.apk
adb -s emulator-5556 shell am start -W -n com.qinghui.tasks/.MainActivity
```

APK 输出：`app/build/outputs/apk/debug/app-debug.apk`。
优化包输出：`app/build/outputs/apk/release/app-release.apk`。
设备验收 APK：`tools/android-device-tests/build/outputs/apk/debug/device-tests-debug.apk`。

### HarmonyOS

鸿蒙端使用 **Stage 模型 + ArkTS + ArkUI**，技术调研和官方文档索引见
`docs/HARMONYOS.md`。当前推荐基线是 DevEco Studio 26.0.0 Release、
HarmonyOS SDK 26.0.0 Release（API 26），新代码使用状态管理 V2。

- Hvigor 6.26.9 会拒绝包含中文的工程路径；鸿蒙工作树和 `harmony/` 工程必须
  放在只含 ASCII 字母、数字、短横线、下划线、点和空格的路径下。不要在中文字符
  目录里初始化或构建 Stage 工程。
- 页面导航用 `Navigation`/`NavPathStack`，主 Tab 用 `Tabs`，复杂月历用 `Grid` 自绘。
- 网络用 `@kit.NetworkKit` 的 `http`，认证/同步协议必须与 `docs/API.md` 一致。
- 本地数据用 `RelationalStore`；轻量设置用 `Preferences`；会话令牌用 Asset Store/HUKS。
- 提醒用 `reminderAgentManager`，后台同步用 `WorkSchedulerExtensionAbility`，
  桌面卡片用 Form Kit；不要假设它们与 Android 的 AlarmManager/WorkManager 等价。
- 首版不引入重型 UI 框架；第三方包必须锁定版本并检查 API 兼容性。
- 环境就绪后先在 `harmony/` 生成可运行骨架，再按任务闭环、同步、日历、卡片的顺序推进。
- 没有通过 `hvigorw`/DevEco 构建和真机/模拟器验收前，不得把鸿蒙端标记为可交付。

## 4. 代码规范

### Kotlin / Compose

- 纯领域逻辑写在不依赖 Android 的文件中，输入输出显式，便于 JVM 单测。
- UI 不直接执行网络和磁盘 I/O；数据库/网络操作走 repository 或 use case。
- Compose 可组合函数按页面/组件拆分，单个文件建议不超过 800 行。
- 新状态优先使用不可变 data class；一次性事件不要伪装成长期 UI 状态。
- 日期用 `LocalDate`/`LocalTime` 解析，传输用 ISO-8601；时间戳统一使用
  epoch milliseconds 或 UTC ISO-8601，不混用本地时间语义。
- 用户可见字符串使用中文；日志、注释和代码标识优先使用英文。
- 注释只解释不显然的约束、协议或兼容逻辑，不为简单赋值写注释。
- 所有外部输入（备份、HTTP、JSON、自然语言）都必须有边界和错误处理。
- 不把 token、密码、Cookie、`.env` 或真实用户数据写入源码、测试夹具或 Git。
- 视觉改动必须考虑状态栏、导航栏、输入法和横屏/窄屏安全区。

### 数据

- SQLite 列名使用 `snake_case`，JSON 使用 `camelCase`。
- 新增 SQLite 版本必须提供可重复、可回滚验证的 `onUpgrade` 迁移。
- 删除默认软删或写 tombstone；同步成功后再做不可逆清理。
- 任务写入与必要的检查项、提醒、同步 outbox 应在同一事务边界内。
- 所有写请求带 `updatedAt`、`version`、`updatedBy`；冲突不能静默覆盖。
- 元数据（项目、分类、文件夹、标签）最终以 SQLite 为本地事实源；
  迁移期间可以保留读取回退，但不能形成两套长期真相。

### 同步与 API

- 本地优先。远端故障时核心 CRUD 和通知仍可用。
- 同步使用 revision/cursor 和幂等 `mutationId`，禁止无版本整包覆盖。
- API 错误返回稳定 `code`，客户端展示可操作的中文消息。
- 所有网络超时、重试和授权失效必须有明确行为；不得无限重试。
- 401 表示会话过期或被撤销；客户端应清除本机会话，并在切换账号时先同步再清理本地数据。
- 新增业务接口必须使用会话鉴权，禁止读取固定 `QINGHUI_WORKSPACE_ID` 作为当前用户。
- 传输 DTO 与 UI model 分离；服务端字段变化不能让旧客户端崩溃。

### 视觉与交互

- 设计基准是滴答清单的真实信息架构和密度，不复制其商标、图标或专有素材。
- 主操作必须单手可达；多页面时底栏常驻，单页面设置下隐藏底栏；页面切换不能闪断。
- 主 Tab 只响应底栏点击并即时切换；横向手势留给日期条、月历和时间轴。
- 月视图必须同时保留简约圆点模式和完整日程标题模式，两者可切换并记忆。
- 日程月历默认占满可用区域，点击日期后在月历内部展开任务卡，不预留固定空白区。
- 每月分页必须跟手、可中断，单次滑动最多跨一个月，禁止累积跳月。
- 对直接拖动的页面和面板，在手指仍按住时验收中间位置。向前拖、停住、回拖都要与手指同步，松手才吸附。测试至少保留一次松手前的位置断言。
- 矩阵任务必须使用左对齐的独立 Surface 卡片；矩阵不提供勾选、滑动完成或其他完成入口。
- 快速录入面板只允许外层消费 IME inset；标题、描述和多行输入的面板底边都必须贴合键盘。
- 任务编辑默认只显示标题、描述、日期提醒、清单和分类；高级字段统一折叠。
- 安卓底栏「我的」与侧栏「设置」共用同一组入口。详情返回发起入口，侧栏路线还原原滚动位置。同步与备份属于二级页。
- 先关闭弹层，再返回编辑或二级页的上一层。侧栏打开的页面根层以水平推回原侧栏，保留侧栏滚动位置；从主分区直接进入的路径回到原分区。用系统边缘手势与返回键分别核对。
- 跨主分区返回必须恢复滚动位置；完成等破坏性操作必须提供 Snackbar 撤销。
- 使用统一视觉 token，颜色、圆角、字号和间距不得在组件里散落魔法值。
- `design/tokens.json` 是三端设计令牌唯一源文件；页面层禁止写裸颜色、裸圆角或裸动效时长。
- 品牌可见的按钮、任务行、顶栏、底栏、弹层、复选框、chip 和月历格必须使用项目自有 `Qh*` 组件；
  平台组件只能作为滚动、输入、手势、无障碍和导航能力的底层实现。
- 动态取色默认关闭；开启时视为平台个性化，不作为三端一致性验收基准。
- 产品图标必须来自同一套仓库 SVG 导出；Android 当前 Material 图标只作为临时源，
  接入 iOS/HarmonyOS 前导出为同一套资源，禁止改用 SF Symbols 或 SymbolGlyph；
  系统权限弹窗、分享面板、文件选择器和输入法键盘保持原生。
- Android、iOS、HarmonyOS 的同一 UI 里程碑必须按同一组测试数据和逻辑尺寸保存视觉金标；
  未完成三端比对前不得声称界面已一致。
- 外观偏好只通过 `AppPreferences` 写入；颜色同时更新 MaterialTheme 与
  `LocalQinghuiColors`，字号必须同时缩放显式 `sp` 和 Material Typography。
- 底栏顺序由 DataStore 驱动；隐藏页面不等于删除路由，返回根页必须使用
  `visibleMainSections.first()` 而不是硬编码任务页。
- 设置、已完成页和搜索打开时禁用抽屉手势，二级页返回必须恢复父设置页。
- 单 Tab 隐藏底栏时必须显式处理 `WindowInsets.navigationBars`，FAB 不得遮挡
  月历展开卡或最后一个可点击行。
- 支持 200% 字体缩放、TalkBack 可读的 content description、合理触控面积。
- 动效服务于层级和方向，默认 180–380ms；尊重系统减少动态效果设置。
- 全局使用 edge-to-edge 状态栏：状态栏保持透明，但状态栏区域必须由当前页面的顶部
  Surface 背景填充，标题、返回键、页签和操作按钮统一通过 `statusBarsPadding()` 避让，
  不得让内容压到系统时间/电量图标下面，也不得在状态栏区域露出底层页面。
- 侧边栏的 `ModalDrawerSheet` 必须让背景铺到状态栏，`windowInsets` 置零后在内部内容
  使用一次 `statusBarsPadding()`；不要把 `statusBarsPadding()` 加在抽屉 Sheet 外层，
  否则会出现顶部断色或双层留白。
- 设置页、已完成页等 Scaffold 页面使用 `TopAppBar` 自带的状态栏 inset；全屏管理页和
  自定义顶部栏必须自己绘制状态栏底色并避让。任务编辑、快速录入和底部面板同样要检查
  状态栏/导航栏 inset，不允许内容与系统图标重叠。
- 每个新增全屏页面都要在浅色、深色主题以及侧栏打开、管理页、设置页和编辑弹层下检查
  状态栏：底色连续、图标对比正确、无黑边、无重复留白、内容不压系统图标。
- 任何主分区、月历、矩阵、快速录入、大列表或 inset 改动，必须遵守
  `docs/PERFORMANCE.md` 的红线；不能用 Debug 包、构建成功或单个 jank 百分比代替验收。
- 新页面/新功能先按 `docs/PERFORMANCE.md` 判定 Tier A/B/C。Tier A 跑完整性能套件，
  Tier B 只测相关路径，Tier C 不跑性能基准；避免每次小改都重复消耗时间。

## 5. 测试门禁

开发阶段连续推进同一批功能。遇到具体故障时，只验证受影响的路径。进度盘点复用已有
提交和验收记录，负责人直接采用平台开发已核实的结果。

需求方试用时保留其可见模拟器的操作权。Android 和鸿蒙的自动点击、切页和性能脚本
使用独立的无窗口实例或 CI 设备。只有可见设备可用时，将这部分留到约定的集中回归时段。
同一批开发共用一轮设备结果。开发者负责结束自己的脚本、取消剩余设备任务，并在交接时说明设备是否仍受自动控制。

一批功能实现后，集中执行一次受影响平台的完整回归。此前的实现标为“已实现，待回归”。
Android 按本批改动范围执行以下门禁：

- `./gradlew :app:testDebugUnitTest` 通过；新增纯逻辑必须有对应测试。
- `./gradlew :app:assembleDebug` 通过。
- 影响 UI 时：`./gradlew :app:lintDebug` 无 error，并在 `emulator-5556`
  执行新增路径和至少一条回归路径。
- 主分区、月历、矩阵和录入按本批实际变化判定性能等级。颜色与文案按 Tier C 验证。
  热路径或全局布局的 Tier A 改动在阶段回归时运行 `InteractionRegressionTest`，
  再安装 release 与独立 device-tests，运行 `DevicePerformanceTest`。

```bash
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
- 影响同步时：覆盖成功、网络失败、冲突、重复重试和幂等。
- 影响数据迁移时：覆盖全新安装和从上一版本升级。

无法自动化的验收项，提交信息或交付说明中必须写明手工步骤、设备号和结果。

## 6. Git 工作流

- 每个可独立验收的功能或修复单独提交，不把多个无关里程碑混在一起。
- 标题格式：`类型：中文摘要`，例如 `功能：完善安全区与底部导航`。
- 类型使用 `功能`、`修复`、`界面`、`测试`、`文档`、`重构`、`构建`。
- 正文简短说明用户价值、关键实现和验证方式。
- 提交前查看 `git diff --check` 和 `git status --short`。
- 只暂存本次自己的文件；工作区可能有用户未提交改动，禁止 `git add -A`。
- 不修改或提交 `.env`、APK 原文件、构建产物和本地 SDK 配置。
- 不 amend、不 reset 用户已有提交；不覆盖用户未提交的 `prototype/index.html`。

示例：

```text
功能：完善 Android 安全区与底部导航

顶部和底栏避让系统状态栏、导航栏与手势区域；补充 Compose 回归测试。
```

## 7. 版本号与发布

版本号写在 `app/build.gradle.kts` 的 `defaultConfig`：

- 当前基线：`versionName = "1.2.0"`，`versionCode = 20`。
- `versionCode` 是发布计数器：每次对外分发 APK 至少递增 1；只改 `versionName` 不改
  `versionCode` 视为无效发布。内部调试构建可以不升，但不得作为对外更新包发送。
- `versionName` 使用 `主版本.次版本.修订版本`，按兼容性而不是按提交数量递增。

### 安卓功能随包交付

安卓派单把手机可安装的试用 APK 列为同一项交付物。独立功能或修复做完即交付，约定合批的需求每批交付一次。
安卓开发在 `android` 分支从本批最终代码构建试用包，完成主要操作走查后，回报可外发的版本、APK 路径、SHA-256 和体验入口。这份归档对应唯一文件，后续更正包使用新的版本码和目录。
负责人核对这份签名试用包已在独立设备上从正常入口完成本次主要操作，就在原需求飞书话题发送 **APK 文件附件**，附版本和体验入口，并确认附件送达。
试用包复用同批构建和设备记录，待集中回归的项目随包注明。保留现有试用包名和签名，使下次安装可覆盖更新。
构建命令和产物位置见 [交付说明](docs/DELIVERY.md)。

### 修订版本（patch）

适用于小修小补：文案、样式、非破坏性 bug 修复、局部交互优化、无用户可见新功能的
重构。数据字段和同步/API 语义保持兼容。

示例：`0.5.1 → 0.5.2`，`versionCode` 同时 `+1`。

### 次版本（minor）

适用于新增用户可见能力，但保持旧数据和旧客户端可用的变更，包括：

- 新增页面、设置项、小组件或明确的新功能；
- 新增带默认值、可回退读取的 SQLite 字段或 API 字段；
- 兼容性重构，或一次包含多项新特性的阶段迭代。

示例：`0.5.2 → 0.6.0`，`versionCode` 同时 `+1`。新增数据库字段本身不等于破坏性
变更；只要提供默认值、`onUpgrade` 迁移和升级验证，就按次版本发布。

### 主版本（major）

适用于破坏性或不兼容变更，包括删除/重命名已有字段或核心页面、不可逆数据迁移、
同步/API 协议不兼容、旧客户端无法读取新数据，或大规模重构改变安装/升级语义。

示例：`0.6.0 → 1.0.0`，`versionCode` 同时 `+1`。不能只因为“代码改得多”就升主版本；
外部行为和兼容性没有破坏时，优先升次版本。

### 发布检查

- 修改 `app/build.gradle.kts` 的 `versionName` 和 `versionCode`。
- 同步更新 `docs/DELIVERY.md` 的推荐安装包版本和 SHA-256；涉及用户可见变化时更新
  `README.md` 和对应设计文档。
- 发布提交使用 `发布：0.x.y`，并在同一提交中确认测试门禁和 APK 路径。
- 对外发送 APK 时必须写明 `versionName` 和 `versionCode`；同一版本不得反复覆盖
  已发布的 `versionCode`。

## 8. Definition of Done

一个功能只有同时满足以下条件才算完成：

- 用户路径可用，空态、加载、错误和恢复路径都有处理。
- 数据模型和迁移明确，旧数据不丢失。
- 单元测试或可重复的手工验证覆盖关键边界。
- Debug APK 构建成功并安装到 `emulator-5556` 实际走查。
- 文档更新，Git 提交为中文且工作区没有混入用户改动。
- 对尚未验证的部分明确说明，不把计划或推断写成已完成。
- 性能相关改动还必须写明 Release 设备基线、压力任务量、窗口帧 P95 和点击延迟；
  未达到 `docs/PERFORMANCE.md` 门禁的改动不得标为完成。
- 新页面/新功能必须写明性能等级和预期数据上限。Tier A/B 增加或复用
  Compose/设备测试；Tier C 只需常规功能回归，不额外跑完整性能套件。
