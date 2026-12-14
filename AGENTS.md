# 清辉清单 Agent 开发指南

## 开工硬门禁（任何代码修改前）

- 仓库主检出只用于合并和发布，不用于实现：禁止在主检出直接编辑、`git switch -c` 或 `git checkout -b`。
- 每个实现任务必须从最新 `main` 建独立 worktree，路径为仓库同级的
  `../worktree/<repo-name>/<slug>`；本仓库示例为 `../worktree/qinghui-tasks/<slug>`。
  由 Orca 托管、位于 `/Users/liuyahui/orca/workspaces/<repo>/<任务>` 的工作树视为等价隔离：
  只要它不是主检出、分支不是 `main`、工作区干净且与主检出共享同一 git common dir，就允许使用；
  分支名可以是 `aaqinghui/<任务>`。`python3 tools/agent_worktree.py check` 会同时识别两种位置。
- 统一用 `python3 tools/agent_worktree.py start "<branch>"` 创建标准 worktree；进入后先运行
  `python3 tools/agent_worktree.py check`。脚本的正常输出使用相对路径。
- 修改前必须同时满足：`pwd` 不是主检出；当前分支不是 `main`；`git status --short --branch`
  干净；`git worktree list` 包含本任务 worktree。任一不满足就停止，不得写文件。
- 多个会话并行时，每个会话使用独立 worktree；主检出不得承载任何未提交实现改动。
- 默认禁止运行真机或模拟器：不得自行安装、启动、截图、点击、读取设备日志或修改用户设备。
  只有用户在当轮明确命令时才做设备检查；用户明确授权时，可以派只读设备检查 Agent，但必须
  记录设备 serial/AVD、安装包、fixture 和证据，结论仍由负责人汇总；未获当轮授权时不得自行派 Agent 去检查设备。
- 功能完成的默认门禁是实现、相关单测和必要构建。设备验收不是默认项；未做时明确写
  “未做设备验收”，不得把推断写成已实测。

本文件是仓库级执行约定。开始任何开发前，先读本文件、`README.md`、
`docs/EXPERIENCE_CONSISTENCY.md`、`docs/ROADMAP.md` 和 `docs/PERFORMANCE.md`；涉及数据或接口时同时读
`docs/DATA_MODEL.md`、`docs/API.md` 和 `docs/USER_SYSTEM.md`；涉及鸿蒙端时
先读 `docs/HARMONYOS.md` 和 `docs/HARMONYOS_SETUP.md`。
新增、改版或评审界面，从[体验一致性](docs/EXPERIENCE_CONSISTENCY.md)、[页面目录](docs/ui/PAGE_CATALOG.md)和[新页面设计与组件选用指南](docs/UI_BUILD_GUIDE.md)开始。负责人先写同一段用户体验，再按用户动作选页面和真实组件，直接完成 Android 与 HarmonyOS 的同一体验实现；不是先列两份平台功能。组件有缺口时标明采用已有变体、页面内组合或补公共库。负责人的完整交付门禁见 [`qinghui-lead-implementation`](.agents/skills/qinghui-lead-implementation/SKILL.md)，项目 UI Skill 的入口是 [`qinghui-ui`](.agents/skills/qinghui-ui/SKILL.md)。
`main` 是唯一主干和发布来源；新功能从 `main` 用独立 worktree 建短功能分支，完成后合回 `main`。详见 [`docs/BRANCHING.md`](docs/BRANCHING.md)。
涉及服务端、CLI、Skill 或 GitHub Release 的改动，先读 [`docs/AGENT_RELEASE_RUNBOOK.md`](docs/AGENT_RELEASE_RUNBOOK.md)。
查看[手册第 6 页的通用示例](design/ui-guide.html#p6)，按需要查[已有交互组合](design/parity/ANATOMY.md#shared-flows)。[全局布局 v2 交互稿](design/layout-preview-v2.html)展示协议支持的预设，平台实际开放的入口以交付记录为准。再读
[页面规范](docs/DESIGN.md)、[跨端组件契约](docs/CROSS_PLATFORM_UI.md)及[设计令牌](design/tokens.json)。
新建、改版和评审页面都先读[文案、层级与弹出操作](docs/DESIGN.md#ui-copy-and-interaction)，再按受影响页面列出必留信息和重复提示。
共享运行规则、原生宿主与页面组合分层见[双端界面基础](docs/UI_FOUNDATION.md)。
移植前用 `python3 tools/ui_journeys.py <场景名>` 找安卓参照、生产入口和观察阶段。
纯交互规则在共享目录维护并生成两端实现。新页面组合已有宿主；如做设备验收，记录实际安装包、测试数据和结果。
移植交互或新增页面时，先查[页面目录](docs/ui/PAGE_CATALOG.md)、[生产页面接线](design/parity/presentations.json)和[新页面接入办法](docs/UI_BUILD_GUIDE.md#新页面从入口搭起)。从安卓实际调用点跟到宿主和返回，再在本端接同一行为。页面交付把「源码已接线」「自动测试」和「设备实测（仅在用户明确要求时）」分开记录。
新增导航入口时，按[页面关系与转场](docs/DESIGN.md#navigation-motion)标明来源、呈现类型、进入和返回方式，记录返回中途取消后的页面、焦点和滚动位置。
负责人先明确入口、布局、组件、交互状态与返回，再在同一实现流程内完成两端。既有设计直接引用手册页码与提交；
新增页面或改变设计时，负责人在当前功能分支补上共同体验契约、规则和可看的示意图，让 Android 与 HarmonyOS 实现读取同一版本，再一起合回 `main`。
跨端移植从 Android 生产调用追到宿主与返回栈，按[交互选件表](docs/UI_BUILD_GUIDE.md#interaction-ownership)明确手势、选中态、焦点和弹层的归属。同批集中核对拖动途中、取消和关闭后的状态。
新增页面和组件在[外观目录](design/layout-v2.json)登记所属页面、可移动区块或控件角色，两端从已应用的主题读取样式和排布。检查整套切换、单页例外与恢复继承时使用实际产品入口。
交付时，两端在各自的组件文档标注实现入口与差异。负责人对照实际实现核对设计稿，
把最终采用的调整同步到图解和 PDF，并在[交付记录](docs/DELIVERY.md)关联设计版本、安装包和待验证项。

## 0. 体验第一性原则

清辉清单交付的不是“两端各有一个功能”，而是“同一个用户在 Android 和 HarmonyOS 经历同一件事”。

- 开工先写同一段用户经历和两端共同状态，再拆平台实现；不得先写 Android、HarmonyOS 两份功能清单。
- 功能存在、同名 `Qh*` 组件、两端各自构建通过，都不等于体验一致。
- 入口、对象、布局、可见组件、文案、状态、成功/失败反馈、业务结果、取消和返回必须对应。
- 平台只负责底层机制；品牌可见的组件、布局和反馈不得交给平台默认。
- 需要品牌可见控件但仓库没有对应 `Qh*` 时，先停工补两端公共组件；不准用平台默认控件兜底。
- 未写明的可见行为默认按 Android 生产实现。用户说另一平台更好时，把那个表现写成两端共同规则，不保留“一端这样、一端那样”的差异。
- UI 布局和组件可以各写各的，控制层不能：时长、阈值、上限、默认元数据、同步/重试、提醒窗口、重复类型、筛选/搜索字段、周回顾分界、小组件条数和助手限制统一写入 `design/parity/control-policy.json`，由 `tools/generate_control_policy.py` 生成两端 `QhControlPolicy`。跨语言算法由 `design/parity/behavior-vectors.json` 的同一组输入和期望锁定；新增控制行为先补共享源和向量，再改两端实现。平台机制差异写成“共享目标 + 平台下限/上限”，不得只在平台代码里换值。完整规则见[共享控制层](docs/UI_FOUNDATION.md#共享控制层)和[共享控制层审计](docs/SHARED_CONTROL_AUDIT.md)。
- 发现规范冲突或空白，先停下补契约。禁止先实现再补规范，也禁止把当前实现差异反向写成设计。
- 历史验收记录里的“平台差异”不能直接作为新任务的例外；只有允许差异清单和用户确认的两端共同规则有效。

完整的体验契约、反模式和任务派发句式见[体验一致性](docs/EXPERIENCE_CONSISTENCY.md)。

构建执行 `python3 tools/check_qh_visual_ownership.py`：页面和业务组件新增原生可视控件、
进度环绕过 `QhSpinner`/`QhProgress`、图标绕过 `QhIcon`，直接失败。存量原生控件只冻结在
`design/parity/native-visual-baseline.json`，新增不能改基线放行；迁移到 `Qh*` 后同步缩减基线。

### 负责人施工单与公共层门禁

把用户原话直接当作施工单不算合格开工。负责人先按[体验一致性](docs/EXPERIENCE_CONSISTENCY.md)写出同一段用户体验：从哪来、对什么做什么、两端共同看到什么、成功后/失败/取消/返回如何；再按[修 Bug 或修改公共组件](docs/UI_BUILD_GUIDE.md#bug-fix-workflow)写生产链路、对象和状态、全部同类入口、应改层级、禁止扩大范围及证据要求。信息不足时先调查代码补齐施工单，再开始实现。

施工单先写共同体验，再写 Android 与鸿蒙的落地；两端链路不是两个独立需求。写不出共同可见结果时不准开始写代码。不得把“Android 这样做、鸿蒙那样做”直接写成设计方案。

清辉清单采用单一实现负责人。默认不调用 `botmux dispatch`、不创建子话题、不把实现转交给其他 Bot；现有 Android/Harmony Bot 可以保留，但不参与默认开发流程。用户明确要求派给某个具体 Bot 时才按当轮授权处理。

只读审查 Agent 不属于实现转交：每个用户可见功能批次收口后，负责人应主动派 2–3 个只读 Agent，
分别检查双端 UI/交互、数据/同步/协议、范围/契约符合性。它们只返回 `file:line`、严重级别和证据，
不改代码、不合并；负责人逐条处置，P0/P1 未关闭不得合回 `main`。独立 worktree 内的有界实现 Agent
只在用户当轮授权时使用，负责人保留契约、集成、合并和最终验收。

新增页面、可见控件、默认文案、自动网络请求或页面层级时，施工单必须列出每一项的
来源（用户原话或已确认契约）。找不到来源的先不做并询问；不得把“本地 Repository 有”
或“审计发现缺口”自动写成产品范围。

修改公共按钮、任务行、字段、菜单、表单宿主或导航宿主前，先用生产符号搜索列出全部调用方和受影响状态。修复落在公共层时，提交说明列出调用点，并从每个实际入口核对至少一个相关状态。触摸、拖动、键盘焦点和菜单已开属于不同状态，不能共用未经验证的背景反馈。

Android 是默认行为参照。需求方确认另一平台的表现更好时，把该表现写成两端共同规则，不是只保留在其中一端；例外先进入共享契约、设计复盘和两端生产接线，再实施。负责人作为唯一实现者，在独立 worktree 的隔离分支完成调查、双端实现和自动检查；最终集成、安装包、交付与合并也由负责人完成。设备操作只在用户当轮明确命令时执行。

### 只读审查与合并门禁

功能批次完成源码、相关单测和必要构建后，负责人先冻结 `merge-base..HEAD` 范围，再派 2–3 个只读 Agent：双端 UI/交互一致性、数据/同步/服务端/CLI 链路、范围与文档/契约符合性。评审只报 `file:line`、严重级别、触发场景和证据；负责人去重、修复、补跑受影响门禁，并在交付记录写评审提交号、发现数、关闭提交和剩余风险。P0/P1 未关闭不得合回 `main`，未关闭项必须由用户明确豁免。

只读 Agent 一律不得改文件、提交或操作设备。需要设备证据时，仅当用户当轮授权，由负责人自己或一个只读设备 Agent 执行，并记录 serial/AVD、安装包、fixture 和未测项。

### 交付、冻结与文档状态

“功能完成”只表示可以生成候选验收包，不等于发布。没有用户当轮明确的“推送/打 tag/发布”指令，不得 push、打 tag、创建 GitHub Release 或写发布日期；版本号和更新日志可以在 release 分支准备，但发布记录状态必须是“候选/未发布”，直到 tag 成功。

每次合并回 `main` 后给固定回执：分支、merge commit、`main` 相对远端 ahead/behind、tag 状态、剩余工作。同一事实只保留一个状态来源：源码接线、自动测试、构建、设备观察分开写；未做设备验收就写“未做设备验收”，不得用提交信息或计划推断替代。功能合并、审计结论或发布状态变化时，同批更新 `README.md`、`ROADMAP.md`、`AGENT_TOOL_AUDIT.md`、`DELIVERY.md`、`docs/releases/<tag>.md` 和相关 Goal/Overhaul 文档，并给被取代的旧章节加“已被 X 取代”。交付前搜索“待实现/进行中/第一版/未做”，逐项核对是否为事实。

## 1. 产品目标

清辉清单是本地优先、可自托管、支持多用户工作区隔离的任务与日程应用。Android 是主线；
HTTP 是主同步链路，S3 是兼容、备份和未登录时的自动回退路线；Agent CLI 和其他客户端必须
围绕同一套领域语义工作。

衡量完成度时，优先级如下：

1. 同一个用户动作在两端产生同一组可观察结果，不是两端各有一个同名功能。
2. 数据不丢失，同步结果可解释、可恢复。
3. 核心任务流能在真实设备上完成：收集、安排、提醒、完成、查找、改期。
4. 页面结构、信息密度和操作路径接近滴答清单，但品牌、图标和实现必须独立。
5. 启动和常规交互保持流畅，不用网络请求阻塞本地操作。
6. 每次里程碑都有自动化检查、可审阅的测试/构建记录和中文 Git 提交；设备验收仅在用户明确要求时记录。截图只保存在本地或 CI 外部制品，不提交到 Git。

“Gradle 构建通过”不等于功能完成；至少还要完成对应测试。设备交互验收仅在用户明确要求时执行。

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
- `app/src/main/java/com/qinghui/tasks/sync/`：HTTP、S3、外部日历和 WorkManager 同步。
- `server/`：Go + GORM 多用户服务器，支持邮箱注册/登录、会话鉴权、工作区隔离、任务 CRUD、revision 同步、Agent 写入与 ICS/CalDAV 外部日历连接器。
- `server/internal/httpapi/admin_*.go`：实例管理员、管理 Web 会话、CLI 审计和管理 API。
- `tools/qinghui-cli/`：Go + Cobra 的 `qinghui` 命令行，面向服务器上的 Agent 非交互调用。
- `tools/agent-runtime/`：Android/HarmonyOS 内置的 Pi 运行时、24 个工具 schema、审批与 Markdown AST；两端通过隐藏 WebView/ArkWeb 宿主调用本地 Repository。
- `docs/AGENT_PAGE_UX.md`、`docs/AGENT_PAGE_OVERHAUL.md`、`docs/adr/0003-agent-page-architecture.md`：助手页共同体验、实现记录和架构决策。
- `web/admin/`：React + TypeScript + Vite 管理后台源码，构建产物嵌入 Go 服务端。
- `tools/android-device-tests/`：独立设备验收 APK，可黑盒测试 R8 优化包。
- `.agents/skills/qinghui-tasks/`：Agent 创建/查询日程的仓库内 Skill 源。
- `.agents/skills/qinghui-lead-implementation/`：负责人完成 Android、HarmonyOS 与共享层交付的强制工作流。
- `.agents/skills/qinghui-review-gate/`：功能批次收口前的只读审查门禁与 P0/P1 关闭规则。
- `app/src/main/java/com/qinghui/tasks/notifications/`：提醒调度与通知动作。
- `prototype/`：用于快速验证交互的 HTML 原型，不是生产数据源。
- `ios/`：SwiftUI 客户端与跨端同步核心；未完成前不得声称 iOS 可交付。
- `harmony/`：HarmonyOS NEXT 的 ArkUI 客户端。实现和构建说明见 `docs/harmony/ARCHITECTURE.md`、`BUILD.md` 与 `COMPONENTS.md`。两端代码、文档和共享契约都在 `main` 主干维护。
- `docs/`：产品、设计、架构、数据模型、接口和路线图。
- `docs/PERFORMANCE.md`：主分区、月历、矩阵、录入和大列表的性能红线与验收命令。

当前主链路：配置清辉服务器后优先使用 HTTP 同步；未登录或 HTTP 不可用时按设置启用 S3 自动同步；S3 同时承担备份。

账号与工作区约定：会话令牌只通过注册/登录返回，服务端只存 SHA-256 哈希；所有业务
查询必须绑定会话中的 `workspace_id`。新增表或接口时不得回到全局单用户 Token，
也不得让跨工作区访问返回可区分资源存在性的状态码。详见 `docs/USER_SYSTEM.md`。

已知技术债：`MainActivity.kt` 的行数由 `tools/android_main_activity_audit.sh` 检查，仍承载
任务/矩阵/日历主页面编排、快速添加、筛选和管理弹层；Android UI 自动化测试覆盖不足。
新增功能不得继续扩大 `MainActivity.kt`；优先把纯逻辑和新页面抽到独立文件，
下一批优先抽取任务编辑器草稿状态、快速添加/筛选/管理弹层。任务主页刷新复用 `TaskScreenState` 和 `TaskScreenRefresh`。

## 3. 开发环境

```bash
./gradlew :app:assembleDebug
./gradlew :app:testDebugUnitTest
./gradlew :app:lintDebug
./gradlew :app:assembleRelease
./gradlew :device-tests:assembleDebug
(cd server && go test ./... && go vet ./...)
(cd tools/qinghui-cli && go test ./... && go vet ./...)
(cd web/admin && pnpm install --frozen-lockfile && pnpm typecheck && pnpm test && pnpm build:embed)
java -version
adb devices -l
```

外部日历必须保持独立领域：服务器保存订阅与加密凭据，客户端只能读取标准化日程；
不得把外部事件写入任务表、matrix/today 统计或任务同步 oplog。RRULE 只在查询窗口展开。

默认不连接或操作任何真机、模拟器。只有用户当轮明确要求设备走查时，才使用本批独立验收设备，保留需求方的可见模拟器，绝不要操作 `emulator-5554`。先用 `adb devices -l` 或 `hdc list targets` 确认独立实例的序列号，并确认同一设备没有被其他会话占用；将其赋给 `QH_TEST_SERIAL`。用户授权模拟器/设备走查时，默认覆盖本次改动涉及的浅色/深色、100%/200%、键盘、空/加载/错误、取消/返回状态；未观察项逐条写“未做”。需要真实画面时选择带完整系统 UI 的镜像，ATD 可能只返回黑帧。

在已确认的独立设备上安装并启动：

```bash
adb -s "${QH_TEST_SERIAL:?请指定独立验收设备}" install -r app/build/outputs/apk/debug/app-debug.apk
adb -s "${QH_TEST_SERIAL:?请指定独立验收设备}" shell am start -W -n com.qinghui.tasks/.MainActivity
```

APK 输出：`app/build/outputs/apk/debug/app-debug.apk`。
优化包输出：`app/build/outputs/apk/release/app-release.apk`。
设备验收 APK：`tools/android-device-tests/build/outputs/apk/debug/device-tests-debug.apk`。

### HarmonyOS

鸿蒙端使用 **Stage 模型 + ArkTS + ArkUI**，技术调研和官方文档索引见
`docs/HARMONYOS.md`。当前推荐基线是 DevEco Studio 26.0.0 Release、
HarmonyOS SDK 26.0.0 Release（API 26），新代码使用状态管理 V2。

- Hvigor 6.26.9 会拒绝包含中文的工程路径；鸿蒙工程目录和 `harmony/` 必须在
  放在只含 ASCII 字母、数字、短横线、下划线、点和空格的路径下。不要在中文字符
  目录里初始化或构建 Stage 工程。
- 整屏子页交给 `Navigation`/`NavPathStack`。主分区复用 `Index` 的 `activeSection` 和 `QhBottomBar`，底栏选中态、可见正文和读屏选中态读取同一值。月历复用 `QhCalendarMonthGrid`。
- 网络用 `@kit.NetworkKit` 的 `http`，认证/同步协议必须与 `docs/API.md` 一致。
- 本地数据用 `RelationalStore`；轻量设置用 `Preferences`；会话令牌用 Asset Store/HUKS。
- 提醒用 `reminderAgentManager`，后台同步用 `WorkSchedulerExtensionAbility`，
  桌面卡片用 Form Kit；不要假设它们与 Android 的 AlarmManager/WorkManager 等价。
- 首版不引入重型 UI 框架；第三方包必须锁定版本并检查 API 兼容性。
- 在 `main` 的 `harmony/` 工程接入功能。先从 `design/parity/presentations.json` 查来源和宿主，再选平台已有组件；重复交互在公共组件中补齐，并从所有调用入口验证。
- 没有通过 `hvigorw`/DevEco 构建和相应自动测试前，不得把鸿蒙端标记为可交付；设备验收按用户当轮要求单独记录。

## 4. 代码规范

### 注释（所有语言）

注释服务于下一次修改代码的人和 AI，只写“为什么、约束、契约、迁移”，不重复代码字面。改到以下位置必须同时补注释：

- 超过 400 行的文件，或承载同步、迁移、跨端契约、Agent 工具语义的文件：文件头用 3–6 行说明职责、关键不变量、对应另一端实现或共享契约路径。
- 非显然的边界、失败降级、幂等、版本兼容、时区/重复规则、缓存覆盖、账号隔离：在代码旁写明为什么这样做、改坏会发生什么。
- Android 与 HarmonyOS 的镜像实现：在分叉点注明共享契约（`design/parity/...` 或对应文档）和另一端文件，改一端时必须核对另一端。
- 新增 SQLite 版本、协议字段或迁移：写明旧数据如何升级、是否可重复执行、失败或回滚时的行为。
- 公共数据/同步/Agent 类型与函数：用 KDoc/文档注释写契约、单位、空值语义、副作用和错误行为。

不写显而易见的赋值、循环、getter 和纯布局行；不为注释覆盖率凑数；不写行号或“当前实现”这类会随代码失效的内容。注释用英文，与现有代码一致；用户可见文案仍用中文。改动非显然逻辑却没有对应注释，视为未完成。

ArkTS 的表达式箭头函数不要把注释放在 `=>` 和表达式之间（例如 `x =>` 换行写 `// ...` 再接表达式）；Hypium 实测会把返回值变成 `undefined`。注释写在整条语句上方，或把箭头改成块体 `{ return ...; }`。

### Kotlin / Compose

- 纯领域逻辑写在不依赖 Android 的文件中，输入输出显式，便于 JVM 单测。
- UI 不直接执行网络和磁盘 I/O；数据库/网络操作走 repository 或 use case。
- Compose 可组合函数按页面/组件拆分，单个文件建议不超过 800 行。
- 新状态优先使用不可变 data class；一次性事件不要伪装成长期 UI 状态。
- 日期用 `LocalDate`/`LocalTime` 解析，传输用 ISO-8601；时间戳统一使用
  epoch milliseconds 或 UTC ISO-8601，不混用本地时间语义。
- 用户可见字符串使用中文；日志、注释和代码标识优先使用英文。
- 所有外部输入（备份、HTTP、JSON、自然语言）都必须有边界和错误处理。
- 不把 token、密码、Cookie、`.env` 或真实用户数据写入源码、测试夹具或 Git。
- 视觉改动必须考虑状态栏、导航栏、输入法和横屏/窄屏安全区。

### 数据

- SQLite 列名使用 `snake_case`，JSON 使用 `camelCase`。
- 新增 SQLite 版本必须提供可重复、可回滚验证的 `onUpgrade` 迁移。
- 删除默认软删或写 tombstone；同步成功后再做不可逆清理。
- 任务写入与必要的检查项、提醒、同步 outbox 应在同一事务边界内。
- 所有写请求带 `updatedAt`、`version`、`updatedBy`；冲突不能静默覆盖。
- 元数据（项目、分类、文件夹、标签、看板列、保存的筛选器）以 SQLite 为本地事实源；
  旧偏好只用于一次性回填，不能形成两套长期真相。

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
- 快速录入和任务详情由最外层消费 IME inset。正文按当次可见高度移动到光标整行可见，键盘停住后正文位置应稳定。检查点按的行、键盘上升途中和输入第一个字前的位置。
- 任务编辑默认只显示标题、描述、日期提醒、清单和分类；高级字段统一折叠。
- 安卓底栏「我的」与侧栏「设置」共用同一组入口。详情返回发起页，再次主动打开侧栏时保留其滚动位置。同步与备份属于二级页。
- 侧栏属于临时导航。侧栏选中的日程视图就是任务主页，今天、收集箱、未来 7 天、所有任务、清单、分类和保存的筛选器平级。主页的系统返回交回手机桌面，冷启动恢复上次选择。已完成、最近删除在「历史记录」组，和设置、管理、搜索一样返回实际来源。侧栏展开时，返回只收起侧栏。新增整屏子页采用共享的推入和返回手势。
- 跨主分区返回必须恢复滚动位置；完成等破坏性操作必须提供 Snackbar 撤销。
- 使用统一视觉 token，颜色、圆角、字号和间距不得在组件里散落魔法值。
- `design/tokens.json` 是三端设计令牌唯一源文件；页面层禁止写裸颜色、裸圆角或裸动效时长。
- 品牌可见的按钮、任务行、顶栏、底栏、弹层、复选框、chip 和月历格必须使用项目自有 `Qh*` 组件；
  平台组件只能作为滚动、输入、手势、无障碍和导航能力的底层实现。
- 动态取色默认关闭；开启时视为平台个性化，不作为三端一致性验收基准。
- 产品图标统一使用[语义清单](design/icons/icons.json)与同名 SVG。Android 使用 `QhIcons`，鸿蒙使用对应 media 资源。iOS 迁移品牌界面时按同一语义接入。
  系统权限弹窗、分享面板、文件选择器和输入法键盘保持原生。
- 当前交付基线是 Android 与 HarmonyOS：同一 UI 里程碑必须按同一组测试数据和逻辑尺寸保存
  视觉金标并并排比对；未完成两端比对前不得声称界面已一致。iOS 仍为非交付状态，进入交付阶段后
  再启用三端金标门禁，不能因为 iOS 未做而阻塞两端交付，也不能声称三端已一致。
- 外观偏好只通过 `AppPreferences` 写入；颜色同时更新 MaterialTheme 与
  `LocalQinghuiColors`，字号必须同时缩放显式 `sp` 和 Material Typography。
- 底栏顺序由 DataStore 驱动；任务主页可由侧栏主动打开。其他分区需要返回底栏首项时使用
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
- 常规功能、交互、样式和安装包交付只做相关的功能验证。包括热路径在内，性能瓶颈分析、
  帧耗时采样、压力测试和超时重试，仅在需求方明确提出性能专项时开展。发布版本本身不触发专项。
- 需要设备验证时，键盘、滑动和返回要覆盖操作途中、结束时和返回后的画面，使用小规模合成数据；默认用源码、单测和构建检查。

## 5. 测试门禁

验收门禁只证明功能、接线和回归没有坏，不能替代体验设计。体验一致必须在开工前的共同契约里定义；如果契约允许两端不同，所有门禁通过也不算完成。

开发阶段连续推进同一批功能。遇到具体故障时，只验证受影响的路径。进度盘点复用已有
提交和验收记录，负责人直接复用自己已核实的结果。

### 5.1 重跑判定

门禁按构建输入触发，不按提交次数、提交哈希或 Agent 回复次数触发。构建输入包括源码、
资源、配置、测试夹具、设计规则、生成文件、依赖、构建工具版本，以及构建或版本脚本
显式读取的 Git 元数据。提交、修改提交说明或无内容变化的 rebase 可能改变 SHA，但源码树
没有变化，不构成重跑理由。

- 开发过程中只跑受影响的最小测试和编译；同一批改动收口时，再对最终构建输入集中跑一次完整门禁。
- 同一构建输入已有完整门禁结果时，不因再次提交、改提交说明、准备回复或只改不参与构建的文档而重跑。
- 合并、变基、cherry-pick 或应用补丁带入新的源码、资源、配置或生成文件时，以合并后的最终树为准，
  重跑受影响范围；准备合回 `main` 前，完整门禁必须对应该最终树。
- 本地和 CI 对同一输入各跑一次不算重复：本地证明当前工作环境，CI 证明干净环境和发布链路。
  没有当前环境的结果时补跑，不能借用另一环境的通过结论。
- 打 tag 本身不改变源码树；只有构建或版本解析读取 tag 时，才把它算作新的构建输入。
  release 门禁已覆盖同一输入时，本地不因打 tag 重跑；CI 仍须从 tag 对应的干净输入完成
  其负责的构建、测试和签名核对。
- 仅重新构建已有提交且没有构建输入变化时，不触发本节测试门禁；只执行对应构建、签名和产物校验。
- 交付记录写清门禁对应的提交或工作树、实际命令、结果和未执行项。复用旧结果前先确认构建输入未变。

默认不操作真机或模拟器，也不连接、安装、启动、截图、点击或读取设备日志。需求方保留自己的
设备操作权；只有用户当轮明确要求设备检查时，才按指定设备执行；未授权时不得自行派 Agent 去检查设备。

一批功能实现后，集中验证本批受影响的入口、操作和返回路径。此前的实现标为“已实现，待回归”。
Android 按本批改动范围执行以下门禁：

- `./gradlew :app:testDebugUnitTest` 通过；新增纯逻辑必须有对应测试。
- `./gradlew :app:assembleDebug` 通过。
- 影响 UI 时：`./gradlew :app:lintDebug` 无 error；从现有 Compose 测试中选择覆盖本次问题的用例。
- 新增或修改 `app/src/androidTest` 时，至少 `./gradlew :app:assembleDebugAndroidTest` 编译通过。
  `testDebugUnitTest` 不执行 instrumentation；未在用户当轮指定设备上运行时，记录
  “instrumentation 已编译，未执行”，不能写成“回归通过”。
- 默认通过源码、单元测试、构建和静态检查定位问题，不用设备复现作为调查步骤。
- 设备验收只在用户当轮明确要求时执行；未要求时记录“未做设备验收”。
- 不得默认跑全量设备回归；专项性能工具、运行说明及历史数据见 `docs/PERFORMANCE.md`。
- 影响同步时：覆盖成功、网络失败、冲突、重复重试和幂等。
- 影响数据迁移时：覆盖全新安装和从上一版本升级。

用户明确要求设备验收时，提交信息或交付说明中写明手工步骤、设备号和结果；未要求时写明未做设备验收。

## 6. Git 工作流

- `main` 是唯一主干、最新实现和发布来源。Android、HarmonyOS、共享设计、服务端与文档在同一提交历史中维护。
- 新功能从 `main` 用独立 worktree 建一个短生命周期分支：单端用 `feat(android)/<slug>` 或 `feat(harmony)/<slug>`，双端或共享功能用 `feat(both)/<slug>`；修复用 `fix/...`，文档用 `docs/...`，杂务用 `chore/...`。不再使用 `codex/` 前缀。禁止在主检出直接开分支或编辑。
- 一个跨端功能在同一个 `feat(both)/<slug>` 分支完成共享契约和两端实现，完成后合回 `main`。
- 不再从旧的 `android`、`harmony` 分支开发新功能，也不为每个功能建立三条并行主线。旧分支只保留为迁移前的历史记录。
- 发版时从最新 `main` 创建短生命周期 `release/<version>` 分支；功能仍先合入 `main`，
  release 分支只放版本号、`docs/releases/<tag>.md`、交付记录和发版阻塞修复。测试通过后
  在 release 分支打 `vX.Y.Z` tag，发布后把 release 分支合回 `main` 并删除。详细步骤见
  [`docs/RELEASING.md`](docs/RELEASING.md)。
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

- 发包时以 `release/<version>` 分支打出的 `vX.Y.Z` tag、对应构建配置和
  [交付记录](docs/DELIVERY.md)为准。
- `versionCode` 是发布计数器：每次对外分发 APK 至少递增 1；只改 `versionName` 不改
  `versionCode` 视为无效发布。内部调试构建可以不升，但不得作为对外更新包发送。
- `versionName` 使用 `主版本.次版本.修订版本`，按兼容性而不是按提交数量递增。

### 安卓功能随包交付

安卓交付把手机可安装的正式 APK 列为同一项交付物。独立功能或修复做完先生成可验收的候选包，约定合批的需求每批交付一次；**候选包不等于对外发布**。负责人在 `release/<version>` 分支准备版本号、更新日志和交付记录，只有用户完成验收并当轮明确说“可以发布”后，才测试通过后打 tag；GitHub Actions 从 tag 构建正式包，并把最新 CLI tag 的 CLI/Skill 一起放进同一个 Release。
发布后记录可外发的版本、Release 地址、APK 路径、SHA-256 和体验入口。这份归档对应唯一
文件，后续更正包使用新的版本码和目录。
默认只构建、验签和归档，不安装到设备。只有用户当轮明确要求设备走查时，才在指定设备上
从正常入口完成本次主要操作；未做时在交付记录写明“未做设备验收”。
正式包使用 `com.qinghui.tasks` 和 release keystore；`com.qinghui.tasks.trial` 只保留给
本地调试，不作为自动发布包。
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
- 在 `docs/releases/<tag>.md` 写更新日志：新增、改进、修复必须标明模块；缺失时
  GitHub Actions 发布失败。
- CLI/Skill 有变化时先发布新的 `qinghui-cli-vX.Y.Z`；应用 tag 只附带最新 CLI tag 的
  CLI/Skill。
- 发布提交使用 `发布：0.x.y`，并在同一提交中确认测试门禁、更新日志和 APK 路径。
- 对外发送 APK 时必须写明 `versionName` 和 `versionCode`；同一版本不得反复覆盖
  已发布的 `versionCode`。

## 8. Definition of Done

一个功能只有同时满足以下条件才算完成：

- 同一个用户动作在两端可观察结果一致；两端都有功能、同名组件或各自设备通过不算完成。
- 用户路径可用，空态、加载、错误、取消、返回和恢复路径都有处理。
- 数据模型和迁移明确，旧数据不丢失。
- 单元测试或可重复的手工验证覆盖关键边界。
- Debug APK 构建成功；如用户明确要求设备走查，在本批独立验收设备验证，交付包核对签名、覆盖安装和正常入口。
- 文档更新，Git 提交为中文且工作区没有混入用户改动。
- 对尚未验证的部分明确说明，不把计划或推断写成已完成。
- 已确认的平台例外写入共享契约并让两端共同采用；没有一端保留另一套可见实现。
- 性能专项的验收口径见 `docs/PERFORMANCE.md`。常规交付报告本批功能实测结果。
