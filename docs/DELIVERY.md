# 清辉清单交付说明

GitHub Actions 的正式构建、Android release keystore 和 Secrets 配置见
[CI_RELEASE.md](CI_RELEASE.md)；分支、版本和更新日志规范见
[RELEASING.md](RELEASING.md)。

只重新构建并签名当前已有提交时，按纯构建处理：不运行单测、Hypium、Lint 或设备用例。只有源码、资源或行为有改动，或需求方明确要求测试时，才进入 `AGENTS.md` 第 5 节的测试门禁。默认不运行真机或模拟器；设备检查只在需求方当轮明确要求时执行。

## 助手键盘最新态关闭动画修复 · 未发布

基线 `9d582328`，功能提交 `b6e21ea2`，分支 `aaqinghui/fix-harmony-keyboard-flicker`。本批只处理跟随最新消息时的键盘关闭分层与提前跳转，不改历史锚点、遮罩、公共交互规则或 Android 运行代码；未合并 `main`、未推送、未打 tag、未发布。

- **真机证据支点**：上一候选在系统返回开始约 25ms 后让消息提前到达终态；输入法折叠键关闭时新进入视口的历史消息提前落位，与移动中的消息重叠，输入框上方出现空白。阅读历史时两种关闭方式正常。
- **根因与修复**：旧实现通过 `animateTo` 隐式补间 `AgentPage` 底部 inset，同时 `List.stackFromEnd(true)` 按变化视口重排尾部；关闭时新进入视口的行与隐式补间处于两套坐标。`Index` 现在优先读取 `keyboardWillShow` / `keyboardWillHide` 给出的 `KeyboardInfo.config`，由显示帧逐帧提交实际高度；`AgentKeyboardMotion` 计算线性、三次贝塞尔和插值弹簧值，不再用 `animateTo` 包装列表布局。生命周期事件不可用时回退到 `keyboardHeightChange`。
- **竞争关闭**：动画期间 `keyboardMotionActive` 暂停 `scheduleFollow()`，结束时恢复一次滚尾；活动运动中的中间高度回调不会反转关闭方向，只有明显超出当前起终区间的报告才会重定目标；非收敛弹簧回退到有界默认弹簧。中途反向从当前已渲染高度继续，系统返回与折叠键只请求收起输入法，`didHide` 不提前清零 inset。
- **只读审查**：2 名审查者完成键盘实现与范围/契约复核，首轮均无 P0，提出 2 项 P1（隐藏过程中的正中间高度被误判为反向、动画结束后被抑制的滚尾请求未补发）及若干 P2；P1 均在 `b6e21ea2` 关闭，复审确认无剩余 P0/P1。P2 中的弹簧硬停止、目标高度重定、文档入口表述和共享用例口径已补强；事件顺序与 `FrameCallback` 令牌目前由纯运动测试和生产接线断言共同覆盖，仍没有真实系统键盘/列表的逐帧自动化测试。
- **自动与构建门禁**：鸿蒙 Hypium 615/615 通过（`Failure 0 / Error 0`），`assembleHap` 通过；共享 `test_ui_*.py` 32 项、双端生产接线、页面目录、视觉控件归属和两份决策记录校验通过。
- **签名候选**：`/Users/liuyahui/install/qinghui-delivery/2026-12-15-b6e21ea2/qinghui-harmony-1.11.0-27-b6e21ea2.hap`，SHA-256 `a39b11213d04dc7e60d8e70276ecb4bb8c8d50e53d9e399164c5d67f01d30b53`，由现有测试机签名材料签名并验签。产物对应代码提交 `b6e21ea2`；本交付记录提交只改文档，不改变构建输入。
- **未做设备验收**：未连接、安装、启动或操作任何设备。需用户在独立真机复测四次动作：最新态系统返回、最新态折叠键、历史态折叠键、历史态系统返回，并重点观察中间帧是否仍存在消息重叠、空白或提前回位。

## 助手会话视口与全局沉浸遮罩修复 · 未发布

已被“助手键盘最新态关闭动画修复 · 未发布”取代；旧候选 HAP 与隐式 `animateTo` 键盘方案不再用于验收。

基线 `68359056`，工作树 `aaqinghui/fix-harmony-keyboard-flicker`。本批只解决鸿蒙助手键盘升降、历史阅读锚点和全局系统栏/遮罩绘制边界，不改 Android 运行行为、同步协议或数据模型。当前未提交、未推送、未打 tag、未发布。

- **键盘与历史锚点**：助手主会话关闭页面级 `RESIZE`，`Index` 只保留一个原始键盘高度并换算为内部 inset；底栏只因子页卸载，键盘期间保持挂载，输入区按系统开合弹簧曲线升降。跟随最新消息时由 `stackFromEnd(true)` 保持消息尾部与输入区相邻，短会话也贴底；阅读历史时关闭尾部锚定，只按消息 ID 和相对视口顶部偏移恢复锚点。聚焦输入框不再修改 `followLatest`，关闭动画完成前不突降 inset。
- **沉浸窗口与遮罩**：根背景、顶栏和底栏分别只在背景层向对应系统栏扩展，内容仍避让安全区；窗口底色与透明状态栏/导航栏使用同一主题。`QhModalBackdrop` 覆盖上下系统区域，抽屉、任务详情及所有底部表单/菜单由实际圆角面板承担底边背景扩展，包装层不再绘制方角底色或裁剪扩展区。`QhDialogWindow` 使用嵌入扩展窗口的全高透明包装层，并让空白区穿透命中系统遮罩，保留 `autoCancel`。
- **共同契约与记录**：共享助手跟随用例新增键盘、输入框聚焦在最新态和历史态下的结果；体验文档、ArkUI 交互、组件文档、遮罩约定与决策记录同步到当前实现。
- **只读审查**：3 名审查者分别覆盖键盘/滚动、窗口/遮罩、范围/契约。首轮 P0 为 0；去重后的 P1（历史态双滚动所有者、关闭动画被 `didHide` 直接清零、方形外层覆盖底部面板圆角、任务详情裁剪扩展底边、全屏弹窗阻断系统遮罩 `autoCancel`）均已在当前工作树关闭。复审确认窗口链路无剩余 P0/P1，键盘链路无剩余 P0/P1；剩余风险是短会话贴底、切换历史边界帧和真实系统合成只能由真机逐帧确认，已补测试与文档口径。
- **自动与构建门禁**：鸿蒙 Hypium 609/609 通过（`Failure 0 / Error 0`），`assembleHap` 通过；Android `:app:testDebugUnitTest` 411/411、`:app:assembleDebug`、`:app:lintDebug` 通过（0 error、129 warning、14 hint）。共享 `test_ui_*.py` 32 项、双端生产接线、页面目录、视觉控件归属、交互行为向量和决策记录校验通过。
- **候选产物**：鸿蒙未签名 Debug HAP `harmony/entry/build/default/outputs/default/entry-default-unsigned.hap`，`12,234,490` 字节，SHA-256 `adb6677e357db5868990d6c231d7fae60ac8dd04e1ae0c294bbda78de2506e7b`。Android Debug APK `app/build/outputs/apk/debug/app-debug.apk`，SHA-256 `eaf39e26a59601da88cc2c694d702f6cd96af3f3ca9f7cb7a9649d6fda1434f7`。
- **未做设备验收**：未连接、安装或操作任何真机/模拟器；本次没有用户授权的设备逐帧证据。因此不得把自动测试和构建通过表述为“鸿蒙键盘闪烁与遮罩已在真机消除”，需要用户在独立设备上复测图一至图三及键盘开合、中间帧、历史锚点和取消返回。

## 助手与系统栏真机反馈修正 · 未发布

已被“助手会话视口与全局沉浸遮罩修复 · 未发布”取代；旧的 `RESIZE`、逐帧高度修补和局部安全区结论不再执行。

基线 `4cf4b4bc`。旧的逐帧系统栏调色、助手手工键盘高度、抽屉整条系统栏保持面板色的规则已被[遮罩约定](UI_SCRIM.md)和[助手体验](AGENT_PAGE_UX.md)取代。

| 验收动作 | 原因和修改 |
| --- | --- |
| 助手 → 输入、收起、快速重开 | Android 会话消费 Scaffold 已用高度后应用 IME inset。鸿蒙焦点先收栏、手工加键盘高度并保持到 didHide。改为 RESIZE，列表按实际视口跟随。检查顶栏位置、历史锚点和首帧前返回。 |
| 拖开侧栏、长按回复、我的与侧栏设置 → 关于 | Android 窗口内绘制。鸿蒙抽屉裁剪、系统栏异步合成和底部窗口默认四圆角分别处理为扩展移动背景、透明栏和面板自管上圆角。核对拖动途中、展开、关闭、嵌套表单和深色模式。 |
| 点按与长按 AI 正文 | Compose 默认按压指示与 ArkUI 仅手势回调不同，改为两端识别后用 pressed 透明度和 standard 时长扩散，短按或滚动取消不启动。 |
| 写工具允许后观察卡片 | Pi snapshot 按 callId 合并结果。鸿蒙列表键漏工具状态，现包含审批、摘要和结果，双端仅实际匹配的写审批可重开。验证只读、允许、拒绝、失败、历史重开。 |
| 收集箱 → 已完成 → 展开/收起 | Android 标题与空白同时分配剩余宽度，鸿蒙 Blank 推到末端。任务列表操作改为紧跟数量，保留整行点击。 |

本地验证：Android 411 项通过，Lint 0 错误、129 警告，Debug APK 构建成功。鸿蒙 602 项通过，Debug HAP 构建成功。共享 UI 32 项、双端生产接线、页面目录及控件归属检查通过。

三名只读审查者检查 `4cf4b4bc..f48cf009`。1 项 P1（首次键盘正高度前返回）和 3 项 P2（实际表单底色、工具摘要更新、镜像注释）由 `92bbbf5e` 处理。未做设备验收，截图用于定位，无法据静态图判断动画帧和输入法时序。未连接在线模型。

## DeepSeek Flash 执行队列 F01/F02/F06 · 本地候选

在独立 worktree `aaqinghui/feat-both-completion-assistant`（基线 `1434f474`）依次完成 F01、F02、F06。技术负责人审查 `1434f474..99e0afdd` 后要求补一轮修正；下表记录首轮提交和后续修正提交。未新增产品功能，不改同步协议、数据模型或共享参数。未推送、未打 tag、未发布。

合并复核范围为 `1434f474..39344dd0`。两名只读审查者检查数据、交互和测试证据，未发现 P0/P1。3 项 P2 中，`3630c2cf` 修正两项测试，归档入口限定在 CompletedArchivePage 内，切号先断言旧结果不会回填空列表，再读取账号 B 的独立任务。内存中移除归档回调后检查按预期失败。复跑共享 UI 测试 31 项、鸿蒙 Hypium 591 项通过。第 3 项为 F02 证据边界，Android 测试自行提供输入文案，鸿蒙只驱动键盘状态机，均未验证真实助手页的草稿恢复；实际焦点和历史位置仍待设备观察。Android instrumentation 已编译，未执行。

| 任务 | 提交 | 改动与自动结果 |
| --- | --- | --- |
| F01 任务完成与撤销 | `4655236c`、`6644c4f7`、`0bc5ca9c` | 首轮补了旧读取、两次通知、撤销和重放回执的页面状态回归。审查发现撤销是「先读版本、再调回调、再写入」，检查与写入之间可被本地编辑或同步回执插入；`6644c4f7` 改为同一工作区事务内校验并写入。随后复审又确认普通勾选完成仍用页面旧快照写入，`0bc5ca9c` 让 `toggleCompletion` 与撤销一样在 `TaskWorkspace` 代次保护内用 `editTaskRows` 读取当前行，页面快照只决定目标与完成方向，标题/备注等字段保留数据库最新值；数据库已达到目标完成状态时返回 `applied=false`，不反向翻转。普通任务、重复实例、已删除任务、提醒重排、undoTask 回执、dirty 与同步副作用保持。测试覆盖旧读取重放、旧快照覆盖、同步回执、账号切换和提醒重排；鸿蒙事务内版本检查保持原实现。 |
| F02 助手键盘与返回 | `748b5ab6`、`6644c4f7` | Android `AgentConversationViewportTest` 覆盖视口关闭未结束就重开、子页打开时视口收缩、会话子树未重建和历史阅读锚点保持；用例明确标注这是视口仲裁，不冒充真实 IME/焦点测试。鸿蒙 `AgentKeyboardHost.test.ets` 用生产 `AgentKeyboardSession` 驱动与 `Index` 相同的宿主值，覆盖关闭中重开、子页键盘和迟到 `didHide`；修正时删除了固定 draft/anchor 替身断言，只保留真正变化的会话号、所有权、inset 和焦点清理。 |
| F06 返回栈 | `7392f9cf`、`6644c4f7` | Android 覆盖归档覆盖设置子页后的逐级返回；生产 `CompletedTasksArchiveScreen` 加 `PageTransition` 的系统返回只消费一次；新增生产 `QhTaskEditor` 的顶部返回和高级属性逐层关闭用例；通用 `PageTransition` 用例只证明宿主逐层消费和滚动保持，不冒充编辑器完整回归。鸿蒙 `ReturnStack.test.ets` 用生产 `ChildNavigation` 验证编辑层逐层关闭不改变归档路由和栈顶。共享接线检查锁定归档打开编辑及 `editorBack`/`back` 路径。 |

| 本地检查 | 结果 |
| --- | --- |
| 最终树 Android | `:app:testDebugUnitTest` 408 项通过，`:app:assembleDebug`、`:app:lintDebug`、`:app:assembleDebugAndroidTest` 通过。 |
| 最终树 HarmonyOS | `hvigorw test` 591 项通过，`assembleHap` 通过（未签名 Debug HAP）。 |
| 共享层 | `test_ui_actions.py` 8 项、`test_ui_presentations.py` 5 项、`test_ui_visual_ownership.py` 7 项、`test_ui_interaction_foundation.py` 11 项通过。 |
| 构建输入 | 修正提交 `0bc5ca9c` 的最终工作树；测试和构建均在该树执行。 |

- 未做设备验收，未观察 Android 输入法实机行为、鸿蒙软键盘动画或返回手势收口，也未测量帧耗时。
- F01 的同步场景用本地 SQLite 写入合成回执模拟 `HttpSyncClient` 的 `localVersion` 推进，没有连接真实服务器；事务锁证明的是同一设备同一数据库内的检查/写入原子性。
- F01 提醒回归已改用相对未来日期，并用 Robolectric `AlarmManager` 影子断言撤销后重新排期；它证明调度调用到达系统 AlarmManager，不等于真机实际投递。
- F02 的鸿蒙宿主测试仍使用与 `Index` 相同输入的生产状态机加宿主值替身，没有实例化 `Index` 页面；Android 的 IME 焦点清理仍由 `AgentPage` 的 `LaunchedEffect` 承担，未模拟出可复现的迟到焦点缺陷。
- F06 未断言编辑层关闭后的 Compose/Touch 焦点恢复；鸿蒙取消返回手势由 ArkUI 系统转场处理，未在 JVM/Hypium 中模拟。两者保留为设备验收项。
- F01/F02/F06 均未改动重试次数、动效时长、同步窗口或数据字段；不存在需要协议/迁移评审的兼容方案。

## 全局工程审查与同步修正 · 本地候选

范围从 `21bef183` 到 `b16b893c`。按生产路径抽查双端客户端、Go 服务、CLI、助手、管理后台、iOS 核心、CI 与文档。未逐行审完全部源码。风险依据和后续验收见[执行队列](ROADMAP.md#deepseek-flash-执行队列)，实际写入路径见[架构](ARCHITECTURE.md#4-核心写路径)。

| 审查面 | 证据及处置 |
| --- | --- |
| 任务拉取 | Android 原先在 `TaskDatabase.applySyncResult` 逐行跳过并发修改，鸿蒙 `SyncEngine` 捕获单行错误后继续。两条路径都可能保存越过失败行的游标。`b4543792` 增加整页校验、失败时保留进度、旧墓碑兼容及 12 条共享输入。已被旧客户端跳过的历史行不会自动补回。 |
| 编辑与回执 | Android 同步结束无条件清分类和筛选的待同步标记，S3 还会回写整份分类。鸿蒙筛选器先读后写有并发窗口。改为确认所见快照或在 SQL 写入时复核，旧分类回执不得在下一轮覆盖用户的新编辑。 |
| 助手和交付 | 原来两端目录与宿主各维护写名单，运行时源与内置产物可独立变化。`3a05677f` 让宿主直接查目录，补工具声明、产物、服务端及临时同步契约检查。CLI 与 Android 构建发布依赖这些检查。 |
| 文档 | 扫描 135 份跟踪中的 Markdown，修正归档移动导致的 34 处相对路径，另将已删除 spike 文件的引用改为历史说明。复查相对文件路径无缺失，未验证远端 URL 和全部页内锚点。更正冲突版本、outbox、提醒窗口和测试覆盖说明。 |

三名只读审查者检查 `21bef183..3a05677f`。去重后 2 项 P1（同版本删除回声、分类回执跨轮覆盖）和 4 项 P2（部分拉取通知、筛选回执与待同步状态、元数据审批、CLI 发布依赖），均在 `b16b893c` 处理。分类回归按「发出 10、本机编辑 11、旧回执 12、下轮再发」验证。Android 用 Robolectric SQLite，鸿蒙用本机 SQLite 执行源码中的语句，后者不等同于设备 RDB 验证。

| 本地检查 | 结果 |
| --- | --- |
| Android | `:app:testDebugUnitTest` 390 项全部通过，`:app:lintDebug` 0 错误、129 警告，`:app:assembleDebug` 通过。Debug APK SHA-256 为 `325bf6451439d54cf0ed8daf28ce9b282446883e083678d8b12d0d316cefb3b9`。 |
| HarmonyOS | `hvigorw test` 584 项全部通过，`assembleHap` 通过，有编译警告。未签名 Debug HAP SHA-256 为 `e06222ffd21396efc71b25112a08b83f5a287afe10faa97743fcf43569a419c0`。 |
| 共享层 | Python `test_*.py` 36 项通过，控制策略与 86 条共享向量适配器检查通过。两端单测覆盖全部分组，独立 JSON 比较器仍仅覆盖六组。 |
| 服务端、CLI | 分别执行 `go test ./...`、`go vet ./...`，通过。同步契约运行器用本机临时 SQLite 和回环 HTTP，9 个场景、32 步通过。 |
| 助手 | npm test 离线检查通过，24 个工具含 20 个写操作。npm run build 产物与两端内置页面逐字节相同。未配置 QH_AGENT_API_KEY，在线模型测试跳过。 |
| Web、iOS | 管理后台 typecheck、Vitest 1 项和生产构建通过，有大分块警告。iOS `swift run QinghuiCoreCheck` SQLite 与备份往返通过，仍非交付端。 |

未做设备验收，未执行真实 S3、MySQL、浏览器端到端、系统提醒投递、线上模型或远端 GitHub Actions。持续返回坏数据的服务器会阻塞该页，须修复来源后重试。没有帧耗时或输入延迟的新测量。未推送、未打 tag、未发布。

## 任务主页刷新与工作区切换 · 本地候选

- 从收集箱完成任务，写入通知、同步和返回可能同时请求刷新。按[工作区隔离](USER_SYSTEM.md#3-工作区隔离)合并读取，先检查账号代次再展示。只合并主页回读，保留每次写入、撤销和同步。未发布、未打 tag。
- Android 的 `TaskScreenState` 接管任务和元数据，启动及刷新用 `loadScreenData` 在 IO 线程读分类、文件夹、保存筛选和隐藏项。管理页直接编辑仍有同步数据库调用，未纳入本批。鸿蒙 `Index.readTaskScreen` 先收集数据及排序偏好，再更新列表和计数。账号清空时撤下旧列表。两端均沿用本地存储和现有协议。
- 只读审查 `c97b8660..f7ad74c3`，2 人，去重后 2 项 P2，P0/P1 为 0。`894c333c` 关闭两项，鸿蒙恢复手动排序前不先投影默认列表，Android 打开冲突页不再等外部日历缓存，读取期间离开来源页也不会再推入。
- Android `:app:testDebugUnitTest` 384/384 通过，含 5 项刷新测试，`:app:lintDebug` 通过。视觉测试的「今天」改为相对日期，保留固定月历、原有金标和阈值，首轮失败的 4 项已通过。鸿蒙 `hvigorw test` 582/582 通过，含 4 项刷新测试。共享 `test_ui_*.py` 30 项、页面目录、双端生产接线、原生控件归属和安卓主壳结构检查通过。
- 构建输入 `894c333c`。Android `:app:assembleDebug` 生成 `app/build/outputs/apk/debug/app-debug.apk`，SHA-256 为 `b3e4ba0a80f7121c7973a668a86da7699286f675444f91cb0c399b4bfa622752`。鸿蒙 `assembleHap` 生成未签名的 `harmony/entry/build/default/outputs/default/entry-default-unsigned.hap`，SHA-256 为 `19ec6d5388675270051acf4ba51200b24a9a36cdc4a57bf23c3d613ed71d6994`。
- 未做设备验收。没有测量真机帧耗时，未观察快速完成后撤销、跨账号切换、手动排序首帧或冲突页返回。测试覆盖刷新协调逻辑，未模拟完整用户操作链，多条数据库查询也没有事务级快照保证。后续任务见[路线图](ROADMAP.md#下一轮体验工作的建议)。

## 安卓正式包

候选验收包只在本地构建和归档，不代表对外发布；用户完成验收并当轮明确说“可以发布”后，才进入 tag 和 Release。正式包从 `release/x.y.z` 分支打出的 `vX.Y.Z` tag 构建，GitHub Actions 输出
`qinghui-android-X.Y.Z-<versionCode>.apk` 和同名 `.sha256`，并同时附带最新 CLI tag 的
CLI/Skill。包名为 `com.qinghui.tasks`，使用 release keystore；`com.qinghui.tasks.trial`
只保留给本地调试。

`main` 的 push 只运行测试、Lint 和 Debug 构建，不产出发布包。更新日志必须写在
`docs/releases/<tag>.md`，新增、改进和修复必须标明模块。

默认只构建、验签和归档，不安装到设备。只有需求方当轮明确要求设备走查时，才在指定
设备上从正常入口完成本次主要操作；未做时在交付记录写明“未做设备验收”。发布记录
必须写明版本、更新日志、Release 地址、APK 路径、SHA-256 和体验入口。原文件与设备
证据一同归档，后续内容有变动就递增版本码。

> 迁移前历史记录中的 `android`、`harmony` 分支名保留原样，只表示当时的构建来源。当前开发、构建和交付统一从 `main` 上对应提交完成，旧分支不再接收新功能。

## 已完成任务详情返回修复 · 鸿蒙本地候选

- 从「我的 → 已完成任务 → 查看已完成任务」或侧栏打开归档中的任务。系统返回先处理编辑器最上层，关闭详情后回到原列表位置。有未保存修改时显示放弃确认。[双端界面基础](UI_FOUNDATION.md)
- 鸿蒙子页和根页都先将系统返回交给编辑器。标签保存期间由标签表单拦截返回，重复设置的结束日期选择器关闭后仍保留排期。安卓参照由独立任务详情弹窗处理返回。
- `fix(harmony)/completed-editor-back` 的修复提交为 `e60ff993` 和 `54e6db58`。三位只读审查者检查 `b31b89b4..54e6db58`，首轮一项 P1 由 `54e6db58` 关闭，复审未发现遗留项。
- `test_ui_*` 共 30 项通过，涵盖上述两处鸿蒙返回接线的回归。页面目录、双端生产接线和 `Qh*` 视觉归属检查通过。此处的回归证据来自源码检查。
- 鸿蒙在 `54e6db58` 执行 `hvigorw test` 和 `assembleHap`，564 项 Hypium 通过。Debug HAP 1.11.0（27）通过结构校验，未签名。构建产物位于本工作树 `harmony/entry/build/default/outputs/default/entry-default-unsigned.hap`，SHA-256 为 `28cbe031bdb0e06594abfe25f751ae18badca671d3489d4629623ac1cfb29e72`。
- 安卓在集成转场修复后的 `a9077c03` 执行 `./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug`，372 项 JVM 测试通过，Lint 0 错误，Debug APK 验签通过。同步整屏子页首帧回归后的最终树 `df35f51a` 再执行 `testDebugUnitTest`，374 项通过。
- 未做设备验收。候选未打 tag，未发布。

## 已完成归档转场修复 · Android 本地候选

- 从「我的 → 已完成任务 → 查看已完成任务」进入时，归档在屏外开始推入，与设置来源页同步移动。侧栏直达归档也通过同一 Android 宿主。共同转场见[页面关系与转场](DESIGN.md#navigation-motion)，鸿蒙的设置与侧栏入口由 `NavPathStack` 和 `NavDestination` 驱动。
- `fix(android)/completed-archive-push` 的修复提交为 `bdabbcf7`。只读审查范围为 `b31b89b4..bdabbcf7`，两位审查者核对了双端入口、图层位移、返回和任务数据链路，P0、P1、P2 均为 0。
- `ShellPageMotionTest` 在 390 像素宽的窗口复现旧实现首帧位于 x=0 的问题。修复后首帧在 x=390。同类审计确认设置子页、管理、归档、最近删除、安排今天、周回顾和模板浏览共用 `PageTransition`；回归直接使用生产组件核对 LTR/RTL 第二个页面的屏外首帧。`testDebugUnitTest` 374 项通过，`lintDebug` 0 error，`assembleDebug`、`assembleDebugAndroidTest`、`assembleRelease` 通过。Instrumentation 已编译，未执行。
- 鸿蒙 `hvigorw test` 564 项通过，`assembleHap` 生成 unsigned Debug HAP。共享界面基础和 `test_ui_*` 共 36 项测试、页面目录及双端生产接线核对通过。
- Android 本地签名候选为 `com.qinghui.tasks` 1.11.0（59），工作树内归档于 `app/build/outputs/candidates/completed-archive-push/qinghui-android-1.11.0-59-archive-push.apk`。APK v2 验签通过，SHA-256 为 `aec1fa5f5cc56e33b983f1c55cd84a839cb00a71d912fc274dfe67f4e247ec3f`。候选未发布，未打 tag，未做设备验收。

## 助手键盘避让与会话返回修复 · 双端本地候选

- 助手会话中，正在看最新消息时点输入框，列表会随键盘和输入区高度继续贴住消息末尾；正在阅读历史时，键盘升降保持当前阅读位置。再次从已展开的尾部点输入框会重新确认实际位置，避免遮住最新回复。
- 系统返回先收起助手输入法，键盘动画结束后再清理焦点。鸿蒙顶栏保持固定，返回不再叠加会话页向下关闭。历史、设置、提示词和工具管理等子页保留原会话列表、滚动位置和草稿。
- 惯性滚动中进入子页会先停下列表并保留可见锚点。阅读历史时点「回到最新」会优先于尚未结束的滚动，直接定位末尾。
- 复审前功能提交为 `e4b4798d`，复审修复为 `98de91b2`。两位只读审查者检查 `b31b89b4..e4b4798d`，提出两项 P1：键盘收起后再次聚焦的实际尾部判断，以及惯性滚动与子页、回到最新的交接。两项均已关闭并补自动测试；同步最新 `main` 后，等价提交为 `20dff420` 和 `def35fbb`。后续只读复审因 Agent 使用额度中断，未取得新一轮 Agent 结论；负责人完成源码复核。
- Android `AgentConversationViewportTest` 5/5 通过，覆盖长回复贴底、历史位置保持、再次打开键盘、子页返回和惯性滚动交接。`testDebugUnitTest` 379/379、`lintDebug` 0 error、`assembleDebug` 和 `assembleRelease` 通过。本地签名候选为 `com.qinghui.tasks` 1.11.0（59），Debug SHA-256 为 `d91759d9daf6e544c70cd8664760efa424278c515f10d01eb75493efe4704558`，Release SHA-256 为 `acae21359eb01bbc73d4202b7dc3617065a28ad7d2aa19cdb1ee29b18c6d2287`。
- HarmonyOS `hvigorw test` 569/569 通过，Debug HAP 构建通过。产物为 unsigned HAP，SHA-256 为 `b5a30b8ad57b89a74803004c2093f72354b419a34b6d10cd8957426188888e79`。
- 共享 UI 回归 40 项、页面目录、双端生产接线和 `Qh*` 视觉归属检查通过。未做设备验收。候选未打 tag，未发布。

### 鸿蒙输入框抬升与返回叠层二次修复

- 复测指出上一批只关闭了子页返回和滚动跟随问题，助手主输入框聚焦时仍由整页系统避让驱动。修复分支 `fix(harmony)/assistant-ime-return-stack`，提交 `3a8f27b9`。
- 助手会话将页面级键盘避让设为 `NONE`，由 `Index` 读取 `keyboardHeightChange` 的 px 高度并换算为 vp，只给 `AgentPage` 会话内容增加底部 inset。顶栏和 `Navigation` 不参与键盘平移，消息区和输入区在页内收缩。
- 主对话 `TextArea` 设置 `stopBackPress(false)`，返回统一交给 `Index.onBackPress()`。第一次返回只收起键盘并消费返回事件，`keyboardDidHide` 或有限时兜底完成后才清焦点。后续返回才关闭子页或退出主分区。
- `AgentKeyboardSession` 区分主对话和其他输入框，处理关闭中重开、最后正高度保留、迟到 `didHide`、焦点转移和隐藏失败。两位只读审查者分别检查 UI/输入与跨端契约，提出的 P1 均已关闭，最终没有剩余 P0/P1。
- 鸿蒙 `hvigorw test` 578/578 通过，其中新增 8 项键盘状态机回归，覆盖输入所有权、关闭中重开、最后高度保留、旧 `didHide` 迟到、子页键盘替换和失焦不认领。Debug HAP 构建通过，产物为 unsigned HAP，SHA-256 为 `836c8390b69833238eaec9c1d011a12feb7f296460a1206b94a8cc3a0ac4f64c`。
- 共享 UI 回归 40 项、页面目录、双端生产接线和 `Qh*` 视觉归属检查通过。剩余 P2 为系统在同一可见键盘内切换焦点却不发新 `keyboardWillShow` 时，覆盖层输入可能短暂保留主会话 inset。主要产品路径和状态机回归已覆盖，未做设备验收。候选未打 tag，未发布。

## 任务、同步与助手完整版 · Android 1.11.0（59）与 HarmonyOS 1.11.0（27）

功能分支：`feat(both)/lunar-calendar-holidays`、`feat(both)/agent-capability-expansion`、`feat(both)/sync-audit-gaps` 及后续审查分支；发布分支：`release/1.11.0`；tag：`v1.11.0`。

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.11.0（59），`com.qinghui.tasks` 正式 release 签名包 | GitHub Release [`qinghui-android-1.11.0-59.apk`](https://github.com/aaqinghui/qinghui-tasks/releases/download/v1.11.0/qinghui-android-1.11.0-59.apk)；本地 release 构建 `app/build/outputs/apk/release/app-release.apk` | Release `18375a8189ce779ed11634d23bf5ce58e0c655e4292ccdefb975c191d9231235`；本地 `1096b532ec484f3ff04c3089cf1f0627e1a3a151b561b03a71b85146d400a674` |
| HarmonyOS 1.11.0（27）unsigned Debug HAP | 本地归档 `<artifact-root>/harmonyos/artifacts/qinghui/1.11.0-27/entry-default-unsigned.hap`（工作树构建路径 `harmony/entry/build/default/outputs/default/entry-default-unsigned.hap`） | `5a33fe46f48caa95687aab944419bcaf3ea93f7194bea526d2e9c67b0529340f` |

- 正式 GitHub Release：[`v1.11.0`](https://github.com/aaqinghui/qinghui-tasks/releases/tag/v1.11.0)，更新日志见 [`docs/releases/v1.11.0.md`](releases/v1.11.0.md)。Release 同时附带 [`qinghui-cli-v0.3.3`](https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.3) 的 CLI/Skill。已下载并核对 Release APK：SHA-256 与同名 `.sha256` 一致，包名 `com.qinghui.tasks`、版本 1.11.0（59）、证书 SHA-256 `75c88e8318de8e841e358c8c7449cad978e9f3b7dbee292e258057f967ed0e46`；CLI 资产校验和、`qinghui version` 输出 `0.3.3` 和 Skill 包内容已核对。
- 功能范围：月视图农历/节气/节假日与农历每年重复；助手 24 个工具、当前时间工具、看板列、批量/回收站/元数据工具和整屏设置；Android 元数据迁移到 SQLite；移除思源同步，保留 HTTP + S3；S3 自动同步、标签墓碑和写后回读；任务行/子任务/看板双端对齐。
- 数据：Android SQLite v21（新增 metadata 表并回填，新增 `agent_operations`）；HarmonyOS RelationalStore v15；CLI 0.3.3 新增元数据写入、批量任务、恢复/彻底删除和农历重复；共享农历数据覆盖 1900–2100、24 节气、40 个节日和 2024–2027 放假安排。
- 门禁：Android JVM 336/336、Lint 0 error、Debug/Release 构建和 AndroidTest 编译通过；Release 包名 `com.qinghui.tasks`、版本 1.11.0（59）、证书 SHA-256 `75c88e8318de8e841e358c8c7449cad978e9f3b7dbee292e258057f967ed0e46`。HarmonyOS Hypium 532/532、Debug HAP 构建通过。服务端 `go test ./...`、`go vet ./...` 通过；CLI `go test ./...`、`go vet ./...` 通过；Agent Runtime `npm test`、`npm run build` 通过；管理后台 typecheck、测试和构建通过；lunar/page catalog/UI 接线/Qh 视觉归属检查通过。
- 设备验收：HarmonyOS `127.0.0.1:5555` 对助手输入框聚焦、键盘收起和底栏恢复做了逐帧检查，修复后底栏不再在键盘动画中露出；Android 发布包未做真机验收，其他页面未做全量设备走查。
- 已知：GitHub Release 不分发 HarmonyOS HAP；iOS 仍不可交付；外部日历真实第三方服务需按部署环境核对；真实模型 E2E 未在本次发布门禁中重跑。

## 助手页面 · Android 1.10.0（58）与 HarmonyOS 1.10.0（26）

功能分支：`feat(both)/agent-production`；审查修正：`3ffe80a6`；合入 main：`3ffe80a6`；发布分支：`release/1.10.0`；tag：`v1.10.0`。

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.10.0（58），`com.qinghui.tasks` 正式 release 签名包 | GitHub Release `qinghui-android-1.10.0-58.apk`；本地 release 构建 `app/build/outputs/apk/release/app-release.apk` | Release `458d65f6a64d14e924ce8f2e9a201f563afbbce9fb1da1399d5f8838f80da202`；本地 `01623c55724d1af12846140f816a77f75a7da2e425ff86ca09b380c4c6e91929` |
| HarmonyOS 1.10.0（26）unsigned Debug HAP | 本地 `harmony/entry/build/default/outputs/default/entry-default-unsigned.hap` | `547648d1c3fe20728fdf3c4463782a70f760129b74ff115fffd50d2d234d6c43` |

- 正式 GitHub Release：[`v1.10.0`](https://github.com/aaqinghui/qinghui-tasks/releases/tag/v1.10.0)，更新日志见 [`docs/releases/v1.10.0.md`](releases/v1.10.0.md)。Release 同时附带 [`qinghui-cli-v0.3.2`](https://github.com/aaqinghui/qinghui-tasks/releases/tag/qinghui-cli-v0.3.2) 的 CLI/Skill；CLI 资产校验和、`qinghui version` 输出 `0.3.2` 和 Skill 包内容已核对。
- 助手从底栏第 5 项进入，Android 与 HarmonyOS 共用 Pi 运行时、8 个工具、逐次审批、业务结果卡、会话历史/重命名/删除和 Durable 恢复。
- Android 数据库升级到 v19、HarmonyOS RelationalStore 升级到 v14，新增 `agent_operations`；模型 API Key 分别保存在 Android Keystore 和 HarmonyOS Asset Store，不进入源码或 Git。
- 门禁：Android JVM 214/214、Lint 0 error、`assembleRelease` 通过，正式包 `com.qinghui.tasks` 1.10.0（58），release 证书 SHA-256 `75c88e8318de8e841e358c8c7449cad978e9f3b7dbee292e258057f967ed0e46`；HarmonyOS Hypium 432/432、HAP 构建通过；运行时 `npm test` 与 `npm run build` 通过，真实模型 E2E 覆盖创建任务、审批、业务卡、两会话、重命名、删除当前会话、空快照和 Markdown AST。CLI `go test ./...`、`go vet ./...` 通过；服务端 `go vet ./...` 通过，`go test ./...` 仍有既有 `TestAdminSessionAuditAndDeviceLogin` 失败（自 v1.9.1 以来 `server/` 无改动）。
- 设备验收（需求方当轮授权）：Android `emulator-5556` 完成助手入口、模型配置、发送、审批、任务创建、业务卡、任务详情返回、历史、重命名、删除当前会话、冷启动恢复和 200% 字体；HarmonyOS `127.0.0.1:5555` 完成模型配置与 Asset Store 持久化、发送、审批、任务创建、业务卡、历史、重命名、删除当前会话、HAP 覆盖安装后冷启动恢复。
- 修复回归：全新安装后先进入助手（无配置），再保存 API Key，运行时重建并进入可发送状态；发送、回复和冷启动恢复复测通过。修复提交 `ba06cf8b`。
- Markdown 提交 `4bbb8cd6`（合入 main `e44a8b96`）与审查修正 `3ffe80a6`：共享运行时用 `markdown-it` 生成版本化 AST，Android/HarmonyOS 块级 Qh 原生渲染；覆盖标题、段落、粗斜体/删除线、行内代码、列表/任务列表、引用、代码块、表格、链接和分隔线，流式按 120ms 合批并只更新变化消息。Android `emulator-5556` 实测表格横向滚动、代码块横向滚动与复制、复制 Markdown 原文；HarmonyOS `127.0.0.1:5555` 实测标题/列表/表格/代码块/复制按钮渲染。审查修正后 HarmonyOS 代码块和表格改为按内容展开的横向滚动，切换会话清理旧 Markdown，长消息手动纵向滚动和横向触摸滑动尚未在真机复核。
- 双端助手 UI 对齐提交 `42354b4b`：鸿蒙 AI 气泡、工具/结果卡表面色与圆角、空态建议、审批参数和确认色、模型设置字段与密码显隐、输入区多行与键盘发送；Android 修复输入区与键盘重复留白、点击外部/系统返回后输入框持续聚焦。Android `emulator-5556` 实测手势/三键导航键盘、焦点、200% 字体与深色；HarmonyOS `127.0.0.1:5555` 实测键盘避让、底栏复位、深色和大字号。Harmony 真实 AI 气泡、工具行、结果卡、审批/历史弹窗未用真实消息目视验收，依据源码和 Android 同状态参照；Harmony 系统最大字号未实测。
- 未做：HarmonyOS 最大字号、TalkBack、视觉金标、HarmonyOS `requestInStream` HTTP 错误状态和通知实际触发。HarmonyOS 端仍为 unsigned Debug HAP。

## 最近删除生命周期 · Android 1.9.1（57）正式包与 HarmonyOS 0.4.1（25）

功能提交：`cdba76c`；审查修正：`1d7dfb7`；合入 main：`7d7938d`。

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.9.1（57），`com.qinghui.tasks` 正式 release 签名包 | `<artifact-root>/android/artifacts/qinghui/1.9.1-57-production/清辉清单-1.9.1-57.apk` | `bb2e13862a46fc3663e37d59c49d96cb608a2b307dcf9fce2c4b3aae92bbbc7a` |
| HarmonyOS 0.4.1（25）unsigned Debug HAP | `<artifact-root>/harmonyos/artifacts/qinghui/0.4.1-25/清辉清单-鸿蒙-0.4.1-25-unsigned.hap` | `189ccac7dfc454248dea13971e9bbed9fc26bbcdcdddb79ff3a7b420e09edcd9` |

- 正式 GitHub Release：[`v1.9.1`](https://github.com/aaqinghui/qinghui-tasks/releases/tag/v1.9.1)，更新日志见 [`docs/releases/v1.9.1.md`](releases/v1.9.1.md)。Release 包含 Android `qinghui-android-1.9.1-57.apk`（SHA-256 `d7c5bdbf267cca039ca465f7b77384ea9bd10a1cd718ed5c2fde1ce775531c43`）、CLI `0.3.1` 的 linux/darwin amd64/arm64 包、Skill `qinghui-tasks-skill-0.3.1.tar.gz` 和对应校验文件。本地归档与 CI 构建因 R8/时间戳不同，哈希可能不同；以 Release 资产和同名 `.sha256` 为准。
- 最近删除每条记录增加「删除」。确认后写入 `purgedAt` 第二层软删除，任务、检查项、提醒和父子关系仍保留在 SQLite/RDB，普通列表与最近删除不再显示；Snackbar 提供撤销，只把任务放回最近删除。
- 设置新增「最近删除」保留时间：7 天、30 天、90 天、永久，默认 30 天。应用启动、进入最近删除或改变设置时按删除时间清理；同步 DTO、冲突快照、JSON/S3 备份和服务端 `purged_at` 一并往返。
- 合入 `main` 后 Android `:app:testDebugUnitTest :app:assembleDebug :app:lintDebug :app:assembleRelease` 通过；JVM 184/184，Lint 0 error。Gradle 构建检查 38 个外观场景、9 个补充入口、3 条归属规则和 50 项生产动作。
- 合并前功能分支在独立 API 36 模拟器 `emulator-5556` 通过 `PlanningPersistenceTest` 8/8、`TaskManualOrderDeviceTest` 2/2，以及本批最近删除恢复/删除撤销/保留期 3/3 用例。正式包 `1.9.1（57）` 已完成 release 构建、包名和签名证书核对，但未在设备上重新安装走查。
- 设备截图在 `<artifact-root>/android/artifacts/qinghui/1.9.1-57/evidence/`，来自本批试用包记录，分别为设置页、最近删除行、删除确认和删除 Snackbar；截图只含合成数据。正式包未重拍。
- HarmonyOS 合并后 Hypium 391/391 通过，Debug HAP 构建、类型检查和共享接线检查通过。当前 HDC 无在线目标，未执行 AGC 调试签名、安装和鸿蒙设备走查；因此本次只交付 unsigned HAP，不能视为鸿蒙设备验收完成。

### 服务端与 Hermes CLI 部署 · 2026-12-01

- 服务端从 `main` 的 `788b8f1` 构建 `qinghui-api:788b8f1`，替换原 `qinghui-api:a7ee00b`；构建时执行了管理后台 typecheck/test/build:embed。
- 部署前备份 `/home/ubuntu/qinghui/backups/before-788b8f1-20261201-010106`，其中包含 Compose、API 环境文件和 Caddyfile；数据库 `qinghui.sql.gz` 导入临时库校验，`tasks=21` 与生产一致后删除临时库。
- canary 与正式容器均返回 `health=ok`、`admin=200`、`device=200`；正式容器日志无 `error`/`fatal`/`panic`，`tasks` 仍为 21，GORM AutoMigrate 已新增 `tasks.purged_at`。
- 公网验收：`https://124.220.183.155/qinghui/health` 返回 `{"status":"ok"}`；`/admin/` 为 200，`/device` 为 200，空设备授权请求为 400，既有聊天接口为 401。本次未修改 Caddy。
- Hermes 容器 CLI 从 `0.3.0` 更新到 GitHub Release `qinghui-cli-v0.3.1` 的 Linux amd64 资产，SHA-256 为 `16f4876ef1e3da8d5366139ed4ea427324f27883b1a45885cd04274616b98321`；旧二进制备份在 `/home/ubuntu/qinghui/backups/cli-before-0.3.1-20261201-010441`。
- CLI 更新后 `auth status` 返回已登录（有效期至 2026-12-29），`task list` 可正常读取任务；未覆盖 Hermes 的部署专属 Skill 文件。
- 服务端新增 `purgedAt` 用例与 `go vet ./...` 通过；全量 `go test ./...` 仍有一个既有日期范围测试 `TestAdminSessionAuditAndDeviceLogin` 失败，该测试在部署前原 `main` 上同样失败，本次未修改。

## 审查修正与桌面返回来源 · Android 1.8.1（55）与 HarmonyOS 0.3.18（23）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.8.1（55），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.8.1-55/清辉清单试用-1.8.1-55.apk` | `ca1568e38ac49e1552fb361ac6bd7e33b180c3088ca3865e78cf01214a57ed5b` |
| HarmonyOS 0.3.18（23）真机调试 HAP（绑定已登记 UDID） | `<artifact-root>/harmonyos/artifacts/qinghui/0.3.18-23/清辉清单-鸿蒙-0.3.18-23.hap` | `34dbc16c5aa0207ab67f81b9c6cb276b1f783867b8d1679298d109ae4c65bccb` |

- Android 快速添加改为点击时解析“今天”；系统日期、时间或时区变化会刷新今日和周历卡片；三块卡片的刷新串行执行。
- 今日与周历的加号分别回到今天任务页和周历，任务、日期和空白区入口先关闭设置、管理、归档、抽屉、搜索和编辑层，再进入实际来源。
- 今日卡完成、跨日“进行中 · 至…”语义、`widget` 圆角 token、周历 2–4 槽/`+N`/重叠标记继续保留。
- HarmonyOS 今日卡支持桌面完成，后台同步和配置变化后刷新已发布卡片；Form 名在进程重建后从运行中卡片恢复，周历节点随任务 key 更新。
- `./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug :app:assembleTrial` 通过；JVM 单测 164/164，Lint 0 error。
- 独立 API 36 模拟器 `emulator-5556` 复验：今日卡完成 `3 项待办 → 2 项待办`；今日加号进入“今天”并在返回后回到今天页；周历显示 4 项和 `+1`、09:00/09:30 重叠标红；周历加号返回周历，日期头进入 `11月30日` 日视图，任务卡打开对应编辑器。
- 签名试用包 1.8.1（55）已覆盖安装并启动，系统 AppWidget 服务枚举到今日、周历和快速添加 Provider；未把 R8 包重新挂载到启动器桌面。
- 证据截图在 `<artifact-root>/android/artifacts/qinghui/1.8.1-55/evidence/`。
- HarmonyOS Hypium 341/341 通过，0.3.18（23）debug HAP 已用已登记 UDID 的 AGC 调试证书和 Profile 签名，`verify-app` 通过；HDC 真机当前 Offline，未做安装、桌面挂载和真机验收。

## 桌面卡片改版与清辉周历 · Android 1.8.0（54）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.8.0（54），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.8.0-54/清辉清单试用-1.8.0-54.apk` | `3a57e53fef086c439a347542abb4d94768a3bffbfb15649ed84d9563424bc566` |

- 清辉今日移除整行添加、底部打开入口和居中空态说明；日期在左上，加号固定在右上，正文只保留任务列表。今天为空回退未来 7 天的上界同时修正。
- 新增清辉周历 4×2 小组件：今天起连续五列；单列按 1/2/3/4 项自适应等高槽，超过 4 项显示 `+N`，重叠时间保留并标红。任务卡进入编辑器，日期头进入日视图，空白区进入周视图，右下加号进入今天的任务创建态。
- Android 执行全量 JVM 单测、Debug 构建、Lint（0 error）和 R8 `assembleTrial`。Debug APK 的 `AppWidgetHost` 验证了今日/周历样式、桌面完成、加号打开今天、任务卡打开编辑器和日期头进入日视图。
- 签名试用包已在独立 `emulator-5556` 覆盖安装，`versionName=1.8.0`、`versionCode=54`，今日与周历 Provider 均在系统 AppWidget 服务中注册；R8 包本身未重新挂载到启动器。
- 证据截图在归档目录 `evidence/today-widget.png`、`week-widget.png` 和 `week-many-widget.png`；后者覆盖 4 项可见、`+1` 溢出和 09:00/09:30 重叠。
- HarmonyOS 同步完成今日卡片改版、`week_calendar` Form Kit、五列布局、日期/空白区深链和两级刷新发布器；Hypium 与 debug HAP 构建通过。HDC 目标全部离线，本轮没有生成签名 HAP，也没有桌面挂载、截图或真机验收。

## 下拉同步延迟、流畅度与共享规格 · 1.7.20（53）与 0.3.17（22）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.7.20（53），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.20-53/清辉清单试用-1.7.20-53.apk` | `850919873276eb648b20b90b2d067b180aef14c6429f7a0f7e1889db1087635f` |
| HarmonyOS 0.3.17（22）调试 HAP | `<artifact-root>/harmonyos/artifacts/qinghui/0.3.17-22/清辉清单-鸿蒙-0.3.17-22.hap` | `21698438f2f0a822b751b87573107f0660a92e51ccb091d5c8b375ed18a07002` |

- Android 同步收尾不再在 UI 协程里遍历全部任务重排提醒。提醒对账改为 IO 后台串行任务，只有最新一代生效；任务列表刷新完成后进度环即可收起，不再等数十个 alarm 的取消与登记。
- Android 下拉内容和指示器只在 `graphicsLayer` 阶段读取进度，不再每帧在 Composition 中改整页位移；指示器常驻图层，加载环只在可见或刷新时旋转，避免空闲动画和逐帧重组。
- 加载环直径、描边、扫过角度、周期，以及下拉高度、触发距离、最大距离和阻尼，统一由 `design/parity/interaction-rules.json` 生成两端常量；Android 与鸿蒙加载环都使用 `QhRole.Progress` 的可读强调色，尺寸、弧长、圆头、转速和可见结构一致。
- `tools/check_qh_visual_ownership.py` 已扩展到 Harmony `components`、`pages`、`widgets`，并按角色所有者约束输入、按钮、图标和加载/进度控件。当前基线冻结 5 处既有原生可视控件债；新增用法或增加计数会使两端构建失败，不能通过改基线放行。
- Android 执行 153 项 JVM 单测、Debug 构建、Lint 和 R8 `assembleTrial`；Lint 为 0 error，APK 使用原调试证书，v2 验签通过。
- HarmonyOS 执行 329 项 Hypium（0 失败）、HAP 构建；沿用用户现有真机调试证书和 Profile 签名，`verify-app` 通过，可覆盖上一版。
- 两端共享检查 26 项通过，38 个场景、8 个补充入口、9 项所有权规则和 49 个生产动作核对通过。设备当前不在线，且需求方明确自行安装，本轮未做设备视觉或手感复验；安装后重点看 Android 转圈是否连续、下拉从松手到收起的耗时，以及两端圆弧颜色和速度。

## QhSpinner 与原生可视控件门禁 · 1.7.19（52）与 0.3.16（21）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.7.19（52），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.19-52/清辉清单试用-1.7.19-52.apk` | `72d5cc719751a549414b4368b47a5ea7eee379f984ab2a0ffd344dc3d6130c47` |
| HarmonyOS 0.3.16（21）调试 HAP | `<artifact-root>/harmonyos/artifacts/qinghui/0.3.16-21/清辉清单-鸿蒙-0.3.16-21.hap` | `3f67a0c0dbf58d39781766f9418e37c51b723ac2b24e41ecc14de31a53c50bc3` |

- 新增两端 `QhSpinner`：18×18、2 描边、250° 圆弧、圆头端点、900ms 线性旋转；Android 使用 Qh 自绘进度环，鸿蒙改为 Canvas + Animator 自绘，不再在 `QhPullToRefresh` 中直接使用 `LoadingProgress`。
- 新增 `tools/check_qh_visual_ownership.py` 并接入两端构建：页面层新增原生可视控件、或在 `QhSpinner`/`QhProgress` 之外使用平台进度环时直接失败。当前存量基线为空，表示页面层没有需要冻结的原生控件债。
- Android 执行 152 项 JVM 单测、Debug 构建、Lint 和 R8 `assembleTrial`；APK v2 签名通过，证书沿用 `b07fd47119b5d7982fe100e34606fe5c14f42b7c3d90e6f186d86e12c2236924`。
- HarmonyOS 执行 328 项 Hypium（0 失败）、HAP 构建、真机调试 Profile 签名和 `verify-app`；包名 `com.qinghui.tasks`，签名校验通过。
- 按需求方要求本轮不打开界面做视觉验收；设备上重点试用两端 `QhSpinner` 的转速、圆弧长度和转圈连续性，以及新增原生控件门禁。

## 任务页下拉同步体验 · 1.7.18（51）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.7.18（51），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.18-51/清辉清单试用-1.7.18-51.apk` | `62f3cb02148133e5b089b457db8f0d7b6e7f365aa24f08639b1e4759f274d18c` |
| HarmonyOS 0.3.15（20） | 本批以现有鸿蒙实现为体验基准，未改鸿蒙源码，未生成新 HAP | — |

- 任务页下拉改为鸿蒙同一可见结构：32 高胶囊、18 进度环、“同步中…”标签、左右 16 间距和 8 图标文字间距；内容随下拉位移，触发 48、最大 96、阻尼 0.65。Android 使用 Material 嵌套滚动，但按同一阈值补偿手势。
- 手动下拉只同步任务数据：HTTP 配置时不再顺带同步外部日历；没有 HTTP 但配置了思源/S3 时保留兼容任务同步。成功只收起指示，不再弹结果 Toast；失败使用主题化 Snackbar。未登录时结束指示，显示“同步设置”动作。
- Android 下拉在批量操作保存中也会禁用，与鸿蒙的多选、手动排序、拖动/批量状态保持一致。版本从 1.7.17（50）递增到 1.7.18（51）。
- 验证：152 项 JVM 单测通过，Debug 构建和 Lint 通过，R8 `assembleTrial` 构建通过；APK v2 签名通过，证书沿用 `b07fd47119b5d7982fe100e34606fe5c14f42b7c3d90e6f186d86e12c2236924`。
- 按需求方要求本轮只核对代码、不查看界面，未做设备视觉验收；安装后重点试用下拉中间态、阈值、松手回落、成功静默、失败提示和未登录动作。

## 设置父子页整屏推入 · 1.7.17（50）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.7.17（50），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.17-50/清辉清单试用-1.7.17-50.apk` | `d83aeb40c9673b18b2b59c16cb59773ac031f796c1548aac37ba7541630967c8` |
| HarmonyOS 0.3.15（20）调试 HAP | `<artifact-root>/harmonyos/artifacts/qinghui/0.3.15-20/entry-default-signed.hap` | `61fdb419093bc68b721b071ce5dca0590ae437aa46046806c3e706e76bbb616e` |

- 父子页位移从父页只退 `0.25 × 屏宽` 改为整屏：push 时父页 `-W × p`、子页 `+W × (1-p)`，两页边缘首尾相接；pop 反向，父页从左侧回来把子页向右推走。设置根页、从「我的」进入、管理/归档等同族整屏页面共用这一个比例。
- 从「我的」进入设置子页时，即使导航栈清空，只要子页还在退场就继续保留宿主，直到 `settle(0)` 和 `finishReturn()` 完成。再次打开子页会清除上一次残留的 progress，不再一帧跳过。
- Android 在 `emulator-5556` 从 1.7.16（49）覆盖到 50，`firstInstallTime` 保持 `2026-11-26 10:18:23`。从「我的」连续执行 push、pop、再次 push，120ms 帧均能看到新旧页首尾相接；证据在 `evidence/profile-*.png`。
- Android 执行 151 项 JVM 单测、6 项 `SettingsPageMotionTest`、Debug 构建、AndroidTest APK、Lint 和 R8 试用包；新增测试断言整屏位移、两页边缘相接和二次打开从 0 开始。v2 签名沿用原开发证书。
- HarmonyOS 从设置根页进入外观、返回，80ms 帧均可见设置页和新页按整屏宽度首尾相接；系统 `SLIDE_RIGHT` 已符合本批整屏推动要求，没有改鸿蒙转场代码。Hvigor 构建、签名验签、安装启动通过，证据在 `evidence/harmony-push-080ms.jpeg` 和 `evidence/harmony-pop-080ms.jpeg`。

## 设置推入动效与新建任务首帧 · 1.7.16（49）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.7.16（49），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.16-49/清辉清单试用-1.7.16-49.apk` | `6d93357681c9e584c2247f1f962ecc672dcf09c9f21e7eea3e0a705efb308f96` |

- 1.7.15 的两处入口修复保留；本包修正反馈中的两个问题。侧栏选择设置时，侧栏关闭与设置页从右侧推入同时发生，不再等侧栏关闭后直接把设置页放到原位。新建任务窗口改为透明背景，先完成一帧布局再启动面板入场，避免首帧闪烁。
- 侧栏选择在 50ms 和 120ms 的连续截图均能看到设置页从右侧推进；新建任务在 50ms、120ms、200ms 的连续截图依次为任务页、面板入场、键盘跟随，没有整屏黑帧或白帧。证据在归档目录 `evidence/new-task-*.png` 和 `evidence/drawer-settings-*.png`。
- 版本沿用原 v2 调试签名。在独立 `emulator-5556` 从 1.7.15（48）覆盖安装到 49，`firstInstallTime` 保持 `2026-11-26 10:18:23`，原有测试任务仍在。

## 新建任务布局与设置父子页转场 · 1.7.15（48）
> 已被 1.7.16（49）取代；保留该版本用于回看入口布局修复。

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| Android 1.7.15（48），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.15-48/清辉清单试用-1.7.15-48.apk` | `abedb1a553a16392772e6003931e74550f1abb9f1678714317e68819261ebc72` |

- 共享文档提交 `9081b97`。Android `codex/newtask-transition-android` 代码提交 `962dfc1`、版本提交 `发布：1.7.15`；HarmonyOS `codex/newtask-transition-harmony` 代码提交 `e3d2336`、文档 `3de0fd6`。鸿蒙 HAP 重装沿用 0.3.15（20）调试签名包。
- Android 1.7.15（48）试用包沿用 v2 调试签名，证书 SHA-256 为 `b07fd47119b5d7982fe100e34606fe5c14f42b7c3d90e6f186d86e12c2236924`。在独立 `emulator-5556` 从 1.7.12（45）覆盖安装，版本码升至 48，`firstInstallTime` 保持 `2026-11-26 10:18:23`，原有合成任务仍在。
- 试用包从「今天」主加号进入任务编辑页创建态，标题、描述、清单、优先级、日期和标签工具与编辑页一致，三点保持在顶部工具行；设置 → 外部日历订阅的推入中间帧能看见左侧设置页，父页向左退让约四分之一屏，子页背景不再覆盖父页。证据在归档目录的 `evidence/`。
- HarmonyOS 0.3.15（20）在独立 `127.0.0.1:5555` 从主加号进入 `TaskEditorPage` 创建态，标题为 `HarmonyTest`，保存后回到今天并显示新任务。设置 → 外部日历订阅的系统推入帧保留设置页；鸿蒙本批没有改动转场实现。
- Android 执行 151 项 JVM 单测、5 项 `SettingsPageMotionTest`、Debug 构建、AndroidTest APK 和 Lint；`SettingsPageMotionTest` 新增断言确认子页推入时父页仍被绘制。HarmonyOS 执行 327 项 Hypium、HAP 构建、签名验签和安装启动。共享 6 项交互基础测试、19 项 `test_ui_*` 检查，以及双端 38 个场景、8 个补充入口和 48 项生产动作核对通过。
- 本批未做 Android 实体机、HarmonyOS 真机和 200% 字号设备验收；上述结论仅覆盖独立模拟器上的本批主要操作。

## 设置、详情与外部日历来源色 · 0.3.15（20）与 1.7.14（47）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| HarmonyOS 0.3.15（20），`com.qinghui.tasks` | 鸿蒙工作树的 `harmony/build/round2-fixes/phone/清辉清单-鸿蒙-0.3.15-20.hap` | `d9c7dcf1865021bf8754a92d2cc4b07394d99b28b335fd2c9e58daf04a5bb0fa` |
| Android 1.7.14（47），`com.qinghui.tasks.trial` | 安卓工作树的 `app/build/round2-fixes/清辉清单试用-1.7.14-47.apk` | `00834133d5837171f98eb2324e8a38a7b888860fa43335661b48cef755ba7b75` |

- 设置首页统一为 Android 参照的三行布局；外观、选项网格、内嵌字段、账号与同步页继续使用公共组件。单选按钮的可见表面和触控区统一为 48vp，内嵌字段在空值、聚焦、有值和错误状态下与 Android 对齐。
- 鸿蒙任务详情改为根层唯一宿主，首页、日历、搜索、矩阵和已完成归档共用同一条编辑链路。只读详情不会自动抢焦点或拉起键盘，任务行和图标按钮不再为普通触摸或侧滑叠加 Android 没有的底色。
- 外部日历订阅颜色现在贯通月历、日期展开、列表、日/三日/周时间轴、年视图、详情和重启后的缓存读取。Android 与鸿蒙在订阅保存、颜色更新和事件重新拉取时都会刷新已缓存事件。
- Android 设置子页在父页缩小前完成一次屏外首帧布局，并由不透明子页表面覆盖首帧，返场继续复用同一个预测返回运动。两端登记的 38 个场景、8 个附加入口和 48 项生产动作检查通过。
- Android 合并前执行 151 项 JVM 单测、Debug 构建、AndroidTest APK 和 Lint；版本更新到 1.7.14（47）后再次执行 Debug 与 R8 `assembleTrial`，试用 APK 的 v2 签名校验通过。鸿蒙各来源分支执行 327 项 Hypium、Gallery 和接线检查；集成树执行 Hvigor 构建及真机证书签名校验。按需求方要求，本轮未代替其在手机或模拟器上操作验收。

## 设置与日历跨端收口 · 0.3.14（19）与 1.7.13（46）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| HarmonyOS 0.3.14（19），`com.qinghui.tasks` | 鸿蒙工作树的 `harmony/build/ui-fixes-032/phone/清辉清单-鸿蒙-0.3.14-19.hap` | `f654bff8d55116c537f22c8ad403a4d14d519d1724f96943e8ff1e0da2ab8ec2` |
| Android 1.7.13（46），`com.qinghui.tasks.trial` | 安卓工作树的 `app/build/ui-fixes-032/清辉清单试用-1.7.13-46.apk` | `2acfe37010bfef0322495b06eec7684ec7a41694738f4a34484e8f5a360a9e0e` |

- 本批公共层新增设置等权选项网格、品牌前置色样、字段内嵌标签、空次动作省略、完成周分组、日历时长窗口、列表日期卡、3×4 年视图和外部日历来源色编辑。
- 账号页把身份、动作、服务器与自动同步、同步摘要分层。同步摘要由同步引擎终态持久化，后台同步也能保存；账号页面不再依赖 revision 小字。
- HarmonyOS 执行 Hvigor 构建和 327 项 Hypium，Gallery 为 49/49 图标、0 个页面 `QhGlyph`，签名包经内置验签工具检查通过。Android 执行 148 项 JVM 单测、Debug 构建、Lint 无错误和 R8 `assembleTrial`，APK v2 签名检查通过。
- 两端登记动作各 48 项，Go 服务端 `go test ./...` 与 `go vet ./...` 通过。按需求方要求，本轮没有代替其在手机或模拟器上操作验收；安装后重点复测设置各子页、账号重开、完成归档、六种日历视图和外部日历颜色。

## 搜索返回、详情与连续手势 · 0.3.12（17）与 1.7.12（45）

| 平台 | 可安装文件 | SHA-256 |
| --- | --- | --- |
| HarmonyOS 0.3.12（17），`com.qinghui.tasks` | 鸿蒙工作树的 `harmony/build/ui-parity-0312/phone/清辉清单-鸿蒙-0.3.12-17.hap` | `81af6ab592013c7491927335541a34e933bbfc1f1bf83d82c697ebaccf9d518e` |
| Android 1.7.12（45），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.12-45/清辉清单试用-1.7.12-45.apk` | `4b819c1cd84015e955ffe1068854618d66bd68a4c9d06e28641767b3088eee35` |

- 鸿蒙应用构建点 `7361fdd`，产品修复提交 `1d01fbe`。最终手机包沿用原设备证书和 Profile，内置签名工具校验通过；模拟器包另行签名后覆盖安装，`bm dump` 读回 `0.3.12/17` 并正常启动。证据归档在 `harmony/build/ui-parity-0312/evidence/`。
- 全局搜索从真实侧栏滚到深处后分别进入清单和标签。返回同一查询时，清单卡片相对视口从 `1027px` 回到 `1027px`，标签卡片从 `1335px` 回到 `1335px`。标签失效后通过真实任务完成动作触发重载，搜索覆盖层恢复且标签消失；关闭再打开搜索后首条待办位于 `141px`。搜索宿主保持完整尺寸，只切换 `Visibility.Hidden`，不再因搜索栏消失而收缩 204 像素。
- 同一长正文任务在 390×844 逻辑视口、标准字号、浅色主题下，收起面板顶边为 `557px`、底边为 `2448px`；展开后为 `117px` 到 `2448px`。短任务详情顶边为 `1701px`，两级菜单末项完整可点，滚动子菜单时详情边缘不变。两端共用 `taskDetailCompactCap`，比例按完整窗口高度计算，再由平台扣除系统安全区。
- 连续截图中，顶栏和清单 chip 两个背景锚点在详情入场与退场时位移均为 `0px`，只原位变暗。状态栏从 `#FFFFFF` 过渡到 `#B8B8B8`，退场经 `#F3F3F3` 回到 `#FFFFFF`；白色卡片独立移动，不再让遮罩从底部与卡片一起弹出。截图采样未能命中 280ms 动画的中间遮罩亮度，保留了首帧、近终态和退场中间帧供人工核对。
- 日历同一触摸轨迹的前拖、停住、反拖和松手位置分别为 `-544px / -544px / -180px / 0px`，纵向位移全为 `0px`。42 条日程的长列表、已完成末项、换日首行以及两个外部日历事件混排顺序均通过，返回保持同一滚动锚点。
- 鸿蒙最终执行 Hvigor 构建、304 项 Hypium、19 项共享脚本和两端 46 项登记动作。安卓执行 146 项 JVM 单测、Lint 无错误及 `assembleTrial`。安卓任务详情改接共享高度函数后单独递增到 1.7.12（45），最终 APK 在独立 `emulator-5556` 从旧试用包覆盖安装，`dumpsys` 读回 `1.7.12/45`，冷启动 Activity 成功。

## 快录、清单排序和主分区切换 · 鸿蒙 0.3.11（16）

手机包 `清辉清单-鸿蒙-0.3.11-16.hap`，包名 `com.qinghui.tasks`。SHA-256 为 `d3442b2aade7180c7eb52159edc42d6947a7674d38e11932de13c5e937ee9753`。安装包和证据归档在鸿蒙工作树的 `harmony/build/ui-parity-0311/`。沿用原手机证书和调试 Profile，最终手机包与独立模拟器签名包的 60 个应用条目一致。

- 0.3.10 曾在月历详情返回后收起当天面板并切矩阵时卡死。故障栈指向底栏选中动画同步触发布局。现用局部透明度进度更新指示器，正文即时切换。独立 `127.0.0.1:15560` 隔离修复包连续五轮、合批候选连续三轮及工具样式修订后一轮均保持同一进程，矩阵选中及正文可见，无新增故障。
- 详情和快录复用同一个任务工具按钮，并与安卓共用排期文案和快录宽度。真实短任务的详情工具同行显示 09:00–10:00。最终包在 390vp 默认快录显示完整开始时刻，末尾按可用宽度省略，读屏仍读全值。更多按钮以竖三点换到下一行，文字和图标留在对应点击区域，取消回原清单。排序、月长列表和主分区切换证据标注各自同批候选的摘要。
- 安卓的日期、优先级等非手动排序在工作区内共享，手动排序按具体清单保留。鸿蒙迁移保留旧手动配置；普通排序初值取最近具体清单的旧值，其次取收集箱，再用日期。独立设备的 A→B→A→C→收集箱检查核对选中排序和实际任务顺序，快速切换后 A 仍为手动，C 和收集箱继承 B 选定的优先级。
- `127.0.0.1:15573` 的实际日程月历用 42 条合成记录验证当天长列表。28 条待办初始可见 5 条，末项能打开，详情返回保持原滚动锚点。已完成末项可达，换日从对应日期首行开始。夹具用完按专属前缀清理。外历混排和同一次触摸内的回拖画面已在 0.3.12 补验，结果见上文。
- 鸿蒙构建点 `3a8c44c`。Hvigor 构建、300 项 Hypium、19 项共享脚本测试及两端 46 个登记动作通过。

## 共享排期摘要 · 安卓 1.7.11（44）

签名试用包 `<artifact-root>/android/artifacts/qinghui/1.7.11-44/清辉清单试用-1.7.11-44.apk`，包名 `com.qinghui.tasks.trial`，SHA-256 为 `7b3e1fa06069cbbb0a95f7ed3aa483578b5cfb6dc75a5219974c69136e4b76ad`。

- 安卓构建点 `1267182`。快录和任务详情生成同一套排期摘要，显示行为沿用上一版。试用包在独立 `emulator-5588` 从 43 原签名覆盖到 44，首次安装时间保留。实际快录选定当天 09:00–10:00，重新打开排期可读全值，回到快录时草稿保留，取消后回原清单。默认 390dp 的快录摘要末端按现有宽度省略，完整值保留在读屏和排期面板中。
- JVM 146 项通过，Lint 无错误。调试版用固定合成短任务核对详情工具一行显示完整 09:00–10:00。A 清单的手动排序保持，B 设置优先级后，C 和收集箱读回同一选项。截图和控件树归档在包旁的 `evidence/`。

## 任务详情和时间轴空档 · 鸿蒙 0.3.10（15）

手机包 `清辉清单-鸿蒙-0.3.10-15.hap`，包名 `com.qinghui.tasks`。SHA-256 为 `7f34f858717be0ba03b0a30e88dd934aa8970fd32b39d46bc1bafd858bd750a4`。鸿蒙工作树的 `harmony/build/ui-parity-0310/` 保存安装包和证据。证书及手机调试 Profile 与 0.3.8（13）一致。手机包和独立模拟器实际安装包的 60 个应用条目逐一相同，其中 59 个与未签名构建相同。

- 同一浅色、标准字号的合成短任务，从真实清单打开。按各端导航安全区后的可用范围计，安卓 1.7.10（43）Debug 约 238 dp，鸿蒙由 0.3.8 的 276 vp 缩到 239 vp。鸿蒙旧包滚动长清单菜单会把详情带到全屏。最终包滚动优先级和清单菜单均保持面板边缘不变，两种菜单的最后一项完整可点。返回先关闭菜单，再回原清单，任务行位置保持。列表、月历和矩阵的三入口同批候选均验证了详情、菜单和分层返回。
- 鸿蒙日、三日、周的空档现共用同一完整编辑器入口。独立安卓 `emulator-5588` 和鸿蒙 `127.0.0.1:15560` 都从真实日视图点 11 月 27 日 13:00 空档，核对日期、时刻和完整编辑器。原样取消都未要求确认，返回后时间轴原位置不变。周起点按 ISO 日期计算，主机测试覆盖跨月、跨年和四种时区。证据见 `evidence/`。
- 鸿蒙构建点 `0e0f7e4`，共享生产接线 `a162e35`。Hvigor 构建、291 项 Hypium、18 项共享脚本测试和双端 46 项登记动作通过。全端页面的画面对照和鸿蒙同一次触摸内前拖、停住、回拖仍在逐项验收。
- 后续走查在月历详情已返回、收起当天面板后迅速切到矩阵时记录到一次前台主线程卡死。系统栈包含底栏隐式动画同步触发布局，当前包只供试用。故障证据在 `evidence/calendar-to-matrix-freeze/`。

## 任务详情遮罩续验

| 平台 | 本机归档 | SHA-256 |
| --- | --- | --- |
| Android 1.7.10（43），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.10-43/清辉清单试用-1.7.10-43.apk` | `f428adc514eccff79a5110bd53599f5732fd1295dc6399975a035bb56cbb00de` |
| 鸿蒙 0.3.8（13），`com.qinghui.tasks` | 鸿蒙工作树的 `harmony/build/ui-parity-038/清辉清单-鸿蒙-0.3.8-13.hap` | `f4f5a8d4444ea4b9420095006878cd19e68d720cfc67e0e1ef9cfa9f1a4f77f5` |

- 同一浅色任务详情在安卓旧包与鸿蒙 0.3.7（12）的连续捕获中，都可见背景原位变暗和面板上移。鸿蒙旧包的顶栏与任务行最终亮度降幅约 57%，安卓约 28%。
- 两端共用任务详情遮罩的进度规则。共享提交 `c50f6f4`。在独立设备的真实清单中打开同一短任务，安卓新包与鸿蒙新包的顶栏亮度分别下降 27.9% 和 27.6%。短任务面板的初始顶边相差 128 物理像素。按各自导航避让核对可用内容高度，安卓约 239 dp，鸿蒙约 276 vp。鸿蒙实测高度命中现有菜单预留值，后续须同时验证短任务和长菜单的可达性。原始帧和测量值在鸿蒙 `harmony/build/ui-parity-038/evidence/`。
- 安卓构建点 `d552531`。Debug、试用 APK、单元测试及 Lint 通过。详情回拖、翻月和排期子层三项设备用例通过。试用包用原签名覆盖独立模拟器后，沿快录打开排期、时间段和结束日期，两次系统返回各回一层。
- 鸿蒙应用构建点 `d02ab18`。Hvigor 构建、290 项 Hypium 和 45 项生产接线通过。手机签名包与实际独立设备安装包 60 项应用内容一致。
- 0.3.8 当时在独立鸿蒙镜像装载单指 UiTest 载体时，系统测试驱动返回空值，未取得同一次回拖的画面证据。该限制已在 0.3.12 解决：新的原生桥接在取得 AbilityDelegator 后加载测试 API，单次触摸完成前拖、停住、反拖和松手，证据见 `harmony/build/ui-parity-0312/evidence/calendar-gesture/`。
- 0.3.8（13）在全新独立模拟器使用本机服务和两个合成账号完成在线切换。A 登录拉取，确认切换前保持 A，确认后先同步 A 再登录并拉取 B。本地任务仅保留 B。随后只中断 `/me`，B 身份与任务都保留，关闭账号页回到 B 的头像。旧验收库保留。请求顺序、七步控件树和工作区数据断言在 `evidence/account-switch/`。

## 双端续验与鸿蒙 0.3.7（12）

手机包 `清辉清单-鸿蒙-0.3.7-12.hap`，包名 `com.qinghui.tasks`。SHA-256 为 `56791535d6ee49289b177018b17a71e81d8ab902a8f0fcd6970ff4ea5ba665bc`。鸿蒙工作树的 `harmony/build/ui-parity-037/` 保存安装包及验收证据。应用构建点 `85f3732`，保留原手机证书和设备 Profile。手机与独立模拟器签名包的 60 个应用条目一致。

- Android 1.7.9（42）和鸿蒙 0.3.7（12）用相同任务从真实清单打开排期。实测浅色、标准字号、390×844 逻辑视口和 1170×2532 原始截图。排期面板与日期选择器按安卓调整底色、卡片和底部按钮；起止联动、时段、子层回退和取消后的六个对照值一致。并排截图在 `evidence/date-paired-final/`。
- 通过四个只出现于链接、待办标题、所属清单标签、看板列名的词，在旧鸿蒙 0.3.6（11）分别复现结果漏报。0.3.7 候选和安卓试用构建对应的 Debug 包均在真实全局搜索命中任务，按未完成、更新时间降序、已完成排列。鸿蒙为自定义看板保留默认列名。
- 安卓规划、外观和设置转场的 18 个设备用例通过。安卓生产月历从按下到抬起只有同一次触摸记录，日期格前拖 520 像素，停住后位置不变，回拖后离原位 156 像素。上述阶段纵坐标变化为 0，松手回原月。录屏保留详情遮罩由浅到深和面板上移的中间帧。
- 鸿蒙 0.3.6（11）在独立实例使用数据库锁触发保存中状态。连点和系统返回都保留编辑。本地写入失败时草稿仍在。释放锁后从实际按钮重试一次，任务版本从 1 增至 2 并回原清单。长锁与短锁结果都留存在该版本的 `evidence/slow-save-followup/`。
- 共享工具 18 项测试通过，视觉对照门禁要求实测外观与每阶段截图。鸿蒙 Hvigor 构建、285 项 Hypium 测试及现有 45 项动作接线通过。

## 双端公共交互试用

| 平台 | 本机归档 | SHA-256 |
| --- | --- | --- |
| Android 1.7.9（42），`com.qinghui.tasks.trial` | `<artifact-root>/android/artifacts/qinghui/1.7.9-42/清辉清单试用-1.7.9-42.apk` | `bd1de3b5198157adec176a80038c4f4ef180b63c2d22c917f1c0df105a2aa8d4` |
| 鸿蒙 0.3.6（11），`com.qinghui.tasks`，候选 | 鸿蒙工作树的 `harmony/build/ui-parity-036/清辉清单-鸿蒙-0.3.6-11.hap` | `9e88dd19a1ec427415b95a7e3bd84ef89771cc387109022e69c05271d528fde3` |

- 安卓代码 `46fd62e`，鸿蒙应用构建点 `9aaea87`，共同接线 `4327e89`。17 项共享工具测试通过。两端各核对 38 个场景、8 个补充入口和 45 项生产动作。原生窗口和底部表单宿主在实际调用点检查。
- 安卓 Debug 和签名试用包构建通过。146 项 JVM 单测通过，Lint 无错误。独立 `emulator-5588` 首轮 61 项设备用例中 60 项通过。长描述保存等待键盘结束遮挡后独立复验通过。最新 Debug 包另有 8 项表单、编辑和手势定向用例通过。签名试用包覆盖安装后，从任务分区打开快录、排期、时间段和结束日期选择器，两次系统返回分别回到排期和快录。
- 鸿蒙 Hvigor 构建和 283 项 Hypium 单测通过。候选沿用 0.3.1 的证书和手机调试 Profile。手机包与独立模拟器签名包的 60 个归档条目一致。独立 `127.0.0.1:15560` 从真实侧栏复现旧清单任务串页，0.3.3（8）走通两份清单 A→B→A，随后 0.3.4（9）延伸同类修复到排期字段和选中态。
- 同日排期用相同合成任务核对日期、时段和返回。安卓和鸿蒙 0.3.4（9）从 11 月 26 日 09:00–10:00 开始，借开始日期子层改至 25 日，起止同步移动且时段不变。返回先关闭结束日期子层，再回任务编辑，重新打开恢复 26 日。六个对照值一致。安卓实测浅色、鸿蒙实测深色，这组结果用于核对排期行为。控件树在鸿蒙 `harmony/build/ui-parity-034/evidence/`。
- 鸿蒙 0.3.4（9）日程月历走查 5→5、5→6、6→5 周翻月。按住期间，原日期格纵坐标不变，松手后只翻一个月。两个方向的短拖均回原月。简约月历验证 5→5、5→6 周和不同日期间内容刷新，详情返回保留当天列表和六周布局。详情已核对采集到的入场末段，顶栏原地变暗，面板继续上移。系统返回关闭排期子层后仍保留当天展开状态，归档来源也能正确返回。
- 0.3.4（9）实际勾选普通合成任务后可撤销。再次勾选时提示按短时反馈规则消失，数据库仍记录已完成。快录与编辑入口的排期、设置、管理、搜索、模板与看板、历史六组 49 个检查点通过。
- 0.3.5（10）修复长筛选操作被正文挤出视口。在矩阵和日历从真实入口选择清单、应用、返回，并恢复筛选。两面板的应用按钮均完整显示。选项较少的日历面板比矩阵短 74 像素，两者保持同一底缘。证据位于 `harmony/build/ui-parity-035/evidence/`。
- 0.3.5（10）从「我的」打开已登录的合成账号两次，首屏均保留账号页，弱网提示显示后可返回头像。快录草稿转交后可继续或放弃，重复设置系统返回保留父层，重复任务切换编辑范围会先确认草稿。
- 0.3.6（11）覆盖安装到独立模拟器后，分别从快录与任务编辑打开待办，新增后直接键入、应用并重开，两处都保留新条目。编辑中的清空操作按系统返回可取消。快录转交也在这一版复验。控件树和退出记录位于 `harmony/build/ui-parity-036/evidence/`。
- 0.3.6 当时未取得同主题排期画面、详情完整入场、在线切换及慢写期间返回的证据。排期、详情入场和慢写的后续结果见上文。

## 鸿蒙 0.3.1（6）试用

`清辉清单-鸿蒙-0.3.1-6.hap`，包名 `com.qinghui.tasks`。SHA-256 为 `e5b229ddc7828612428eb488985754417b39628489e470b6cbe3546acafc1418`。沿用 0.3.0 的手机调试证书和设备 Profile。文件和验收记录位于鸿蒙工作树的 `harmony/build/ui-fixes-031/`。

- 日程月历以同一视口放置前后月份，缓存每月任务投影。外部日历刷新和失败状态使用已有顶栏副行。展开当天时保持周行和任务列表的测量尺寸，以位移、裁剪和透明度呈现开合。
- 从月历点任务和其他任务详情入口共用遮罩、白卡和返回处理。遮罩固定在背景并渐变透明度，白卡独立进出。点击外部或系统返回回到来源日程。
- 从「我的」打开已登录账号时先读取本机会话，服务器校验随后刷新。旧包与新包均使用有延迟的合成服务走查首屏，单独用真实账号只读核对资料。
- 完成提示及撤销入口约 4 秒后消失。仍显示时点撤销，原任务恢复为未完成。
- 独立模拟器 15560 的日程月历通过 2026 年 9 月到 10 月（5 周到 5 周）、10 月到 11 月（5 周到 6 周），手指停住、短拖回弹和同日反复开合。详情入场的九帧保留年份和整屏背景原位变暗，以及白卡独立上移。系统返回先关闭排期，退出详情保留展开日，从归档进入则返回归档。
- 独立模拟器 15572 复现旧版已登录账号先显示登录表单，修复版在延迟校验期间显示已登录内容。撤销能恢复同一任务，等待超时后提示消失且任务仍完成。验收脚本已退出。
- Hvigor 构建、258 项 Hypium 单测和 45 项生产动作接线通过。应用内容逐项比对，手机包与两个独立模拟器包的 60 个条目一致。

## 鸿蒙 0.3.0（5）试用

`清辉清单-鸿蒙-0.3.0-5.hap`，包名 `com.qinghui.tasks`，SHA-256 为 `1df198672045c0db6012467ffde969673a7e4a1738594f9ec0110574f4cc655b`。本机文件位于鸿蒙工作树的 `harmony/build/action-030/`，测试证据在其中的 `evidence/`。此包沿用 0.2.2 的手机调试证书和设备 Profile，可通过开发者模式覆盖安装在已登记的手机上。

- 以安卓 `ccd1ede` 的界面实现为参照。鸿蒙应用打包点为 `2a3f1e4`。点普通清单的「保存为模板」在原地填写，点「清单模板」进入模板库。管理页的清单、分类和标签编辑、看板移列、日历选择时段、同步设置按各自的用户动作打开居中表单。快速新增、任务筛选、排期等使用底部表单宿主。选定动作、返回落点及调用位置见[动作表](../design/parity/actions.json)。
- 排期入场在内容就绪后交给 ArkUI 执行，外部日历缓存区分空库建表与旧库补列。两处在首轮设备回归出现的问题已复验。编辑与快速录入分别打开排期，实测月份往返、逐层返回、关闭后重开，保持同一进程，故障日志无新增。
- 两端共 45 项生产动作接线通过，动作门禁的 10 项测试通过。鸿蒙 Hvigor 构建成功，Hypium 257 项通过。手机签名包和独立模拟器签名包的 60 个条目逐一一致，已核对其中 59 个原始应用条目与未签名构建的内容相同。
- 最终包在独立 API 26 模拟器集中走查设置、管理、搜索、双来源排期、模板与看板、历史记录、各面板空白点击与排期连续开关，共八组通过。补测快速录入、重复、待办和快捷操作的空白点击后，累计九组、72 个检查点通过。同步设置验证入口与返回，用例使用本地合成工作区。
- 在 `127.0.0.1:15560` 从 0.2.2 的 RDB v10 覆盖升级到 v12，核对 7 张表 29 行记录，旧字段的逐表摘要均一致。旧任务如果没有可核对的创建时间，按创建时间排序时置于已知记录之后。
- 在 `127.0.0.1:15572` 的全新 API 26 实例正常启动，任务库为 v12，外部日历缓存为 v2。首次进入首页有默认收集箱。经快速录入添加合成任务后，创建时间写入，冷启动仍能看到该任务。外部日历缓存的全新、v1 升级及回滚重试另用原始 SQL 验证。
- 清单色可离线编辑并随本机备份恢复，服务端现有 organizer 写入只接收清单名称。桌面卡片可打开任务与快速录入，鸿蒙桌面卡片直接勾选完成仍属于独立的系统卡片功能。

## 鸿蒙 0.2.2 与安卓 1.7.8 试用

本批对齐的交互见[新页面组件选用指南](UI_BUILD_GUIDE.md)和[手册第 6 页](../design/ui-guide.html#p6)。两端构建均对照源码核对 38 个登记场景（含组件展示）及 8 个补充入口。交互验收使用合成工作区和独立模拟器。

| 平台与版本 | 可安装文件与 SHA-256 | 本批验证 |
| --- | --- | --- |
| HarmonyOS 0.2.2（4），`com.qinghui.tasks` | `清辉清单-鸿蒙-0.2.2-4.hap`，`de7e7309936f609f88f78b8f803e197fe2b1ca346c37b806c52c32dcd84d5a8d` | `harmony` 实现 `4a6e2ab`。Hvigor 构建和 254 项 Hypium 测试通过。手机签名包与独立 API 26 模拟器签名包的 59 项应用内容逐项一致。已覆盖原安装并验证启动、抽屉拖动、日视图左右翻页、月历展开与收起、从月历和搜索进入同一日程、恢复任务及冷启动恢复分类主页。 |
| Android 1.7.8（41），`com.qinghui.tasks.trial` | `清辉清单试用-1.7.8-41.apk`，`665480de455c9a1c05b27adf81d2b3f51c9c60188725cb41ea3d1783bb49ac66` | `android` 实现 `e7e07ca`。145 项 JVM 测试通过、Lint 零错误，签名试用包在独立 API 36 模拟器覆盖并启动。新增分类写入兼容下述服务能力。 |

鸿蒙包及设备画面位于 `harmony` 工作树的 `harmony/build/parity-022/`；安卓包与签名、测试记录位于 `<artifact-root>/android/artifacts/qinghui/1.7.8-41/`。两端同步分类使用服务端 `feature/planning-organization` 的 `a6a67b8`。本地真实 HTTP 服务验证了幂等、冲突、删除和工作区隔离。在同一隔离账号的两台模拟器上，安卓管理页改名后鸿蒙同步读回原分类 ID 和新名称。鸿蒙从管理页新建分类，安卓同步后也在管理页显示该分类。线上服务需支持 `categoryWrites` 才能接收两端分类修改。上次打开的主页、外观和字号存于各自设备。

## Android 1.7.7 试用

历史试用包 `清辉清单试用-1.7.7-40.apk`。在来源页切换搜索范围时，保留标题、输入框、键盘焦点和底栏。新增与编辑任务共用排期面板，可选择时点、跨日时间段、全天、提醒和重复。任务属性沿用设置页分组，普通任务收起空的旧关联字段。[手册第 3 页](../design/ui-guide.html#p3) · [第 9 页](../design/ui-guide.html#p9)

- 包名 `com.qinghui.tasks.trial`，版本码 40，最低 Android 8.0。覆盖 39 后打开原主页，安装时间保留。原话题附件 `<internal-evidence>` 的下载副本、成品和设备所装 APK 的 SHA-256 均为 `d9ff2dc268f399dfb01c16e783cf96585cdacb6ede4a8966efc764163e0f23c4`。
- Android 分支提交 `c73e2ad`（原页搜索）、`8fce443`（排期与属性）、`9ff6f33`（版本）和 `bae9f0e`（保留搜索专属外观，最终构建点）。145 项 JVM 测试、7 项相关设备用例通过，Lint 零错误。模拟器复核「今天」的跨范围查询、从结果返回、普通任务属性、保存单个时点和时间段，以及「最近删除 → 原筛选器 → 桌面 → 重开」。
- 设备为独立 Android API 36 模拟器 `emulator-5588`。构建、验签、功能测试及模拟器截图保存在 `<artifact-root>/android/artifacts/qinghui/1.7.7-40/evidence/`。

## Android 1.7.6 试用

历史版本 `清辉清单试用-1.7.6-39.apk`。侧栏选中的日程视图就是任务主页，选中收集箱、今天、未来 7 天、所有任务、清单、分类或自定义筛选器后，返回一次就到手机桌面。侧栏的「历史记录」包含已完成和最近删除。从管理新建清单或分类，退出管理时继续显示原主页。[界面手册第 10 页](../design/ui-guide.html#p10)

- 版本码 39，包名 `com.qinghui.tasks.trial`。在独立 API 36 模拟器上用原签名从 37 覆盖至 38 再至 39，核对首次安装时间及任务内容。39 安装文件、归档和原话题附件 `<internal-evidence>` 的下载副本 SHA-256 均为 `851d281cbf3f852ee8f8785abf3f77767c326a4c711ad02d0a1b3c459f5f941c`。
- 已在有实际任务的自定义筛选器上走通「最近删除 → 返回原筛选器 → 手机桌面 → 重开」。也在最近删除里从系统最近任务划掉应用，再经桌面启动，恢复了保存的筛选器。额外核对清单、系统筛选、分类和历史记录，详情见 `android` 分支的 `docs/android/DEVICE_ACCEPTANCE.md` 及成品同级 `evidence/`。
- 平级主页提交 `2c79304`，管理页修正 `a66e46b`，版本 `5f654e4`。144 项 JVM 单测和 4 项相关 Android 设备用例通过，Lint 零错误。
- 同话题较早的 `清辉清单试用-1.7.5-38.apk` 已修正主页返回与恢复。39 另外修正从管理新建清单或分类时切走原主页的问题。

## Android 1.7.4 试用

历史版本 `清辉清单试用-1.7.4-37.apk`，可直接覆盖 1.7.3（36）。从侧栏选择清单、分类或筛选后，一次返回恢复「今天」的标题、日期和任务。经侧栏进入设置后返回原页面。点长正文进入编辑时，面板、保存栏和当前行一起跟随键盘。设置与其他整屏入口共用转场。[设计手册第 9 页](../design/ui-guide.html#p9)　[第 10 页](../design/ui-guide.html#p10)

- 包名 `com.qinghui.tasks.trial`，版本码 37，最低 Android 8.0，沿用 36 签名。SHA-256 为 `c7a444897b57252e8a08cbee6e0ed990cdfefd697ec3866cbb8ea18d4d99d3fc`。原话题附件 `<internal-evidence>` 的下载副本与设备上安装的 APK 一致。
- 独立 API 36 模拟器完成覆盖、冷启动、侧栏切换与返回、「生活 → 设置 → 外观」逐层返回，以及 60 行任务点第 20 行编辑。144 项 JVM 单测通过，六项相关设备用例通过，Lint 零错误。原始记录在 `<artifact-root>/android/artifacts/qinghui/1.7.4-37/evidence/`。
- 导航实现 `79f9d13`，正文与键盘 `55684c8`、`0c7f5b8`，版本 `33c33a7`。常规交付只做功能验证。性能专项由需求方明确发起。

## Android 1.7.3 试用

上一版为 `清辉清单试用-1.7.3-36.apk`，可覆盖 1.7.2（35）。这一版同时包含长正文光标避让、设置五个整屏子页的前进与返回。从设置打开外观后，可用顶栏按钮返回，或从屏幕边缘拖住、回拖取消。从「我的」进入则返回「我的」。[界面规范及图解](DESIGN.md#navigation-motion)

- 版本码 36，包名 `com.qinghui.tasks.trial`，最低 Android 8.0，沿用 35 的签名。APK 的 SHA-256 为 `bbf9e7260dbd1fbbf0d463c3385ca21fdc9ab68ce62aa432b7bc8378dfa2ff66`。原话题附件 `<internal-evidence>` 回读与覆盖安装文件一致。验收材料在 `<artifact-root>/android/artifacts/qinghui/1.7.3-36/evidence/`。
- 在 API 36 模拟器上，五个入口均已打开并返回。侧滑按住时子页移动 452 px，撤回后恢复原位。关闭系统动画、经「我的」进入再返回、键盘焦点回到原按钮、两套文字布局方向以及 60 行正文的第 20 行编辑均已核验。Debug、Trial、Release、143 项 JVM、9 项定向设备检查与 Lint 通过。
- 代码 `87e3075`，版本 `4f3a544`，键盘焦点回归 `205226e`，设备记录 `ca3d3b5`，共享规范 `a50aed4`。设置转场按 Tier B 验收。大数据量下主分区和月历的已知性能结果见下一节的 35 版测量。

## Android 1.7.2 试用

试用包 `清辉清单试用-1.7.2-35.apk` 可直接覆盖 1.7.1（34）。在长描述靠下的位置点一下，键盘弹出时，正文会滚动到正在编辑的行。独立 API 36 模拟器用同一条 60 行任务作升级对照，点击第 20 行后，35 在输入第一个字前完整显示该行，后续文字插在原字符位置。

- 版本码 35，包名 `com.qinghui.tasks.trial`，原签名，最低 Android 8.0。SHA-256 为 `1c93351b115d8794fef133d084d9084a86bf259a27cfcc3e97ae807d9b168200`。原话题文件 `<internal-evidence>` 的下载副本已核对。构建和设备证据位于 `<artifact-root>/android/artifacts/qinghui/1.7.2-35/evidence/`。
- 代码 `e7bc9a3`，构建 `f7789ff`，设备记录 `fdbd39e`。Debug、Trial、Release、JVM、Lint 和 71 项设备交互通过。Release 500 条任务下快速录入的三次键盘间隙均为 0 px。主分区点击最大 487.64 ms，切换与月历展开的帧 P95 分别为 159.24 ms 和 155.16 ms，高于既定门槛。

## Android 1.7.1 试用

该批安装包为 `清辉清单试用-1.7.1-34.apk`，可直接覆盖 1.7.0（33）。在任务详情的把手或正文上拖，面板跟随手指移动。手指停住、回拖时均可控制位置，松手后按本次手势展开或收回。[设计手册第 9 页](../design/ui-guide.html#p9)

- 试用包 `com.qinghui.tasks.trial`，最低 Android 8.0，版本码 34。APK v2 签名通过。SHA-256 为 `050a34f6bfe9afa66f8ecb032a7ebc901cadfeb8fd43d1d56e3477afadf64538`。原话题附件 `<internal-evidence>` 的下载副本与设备上覆盖安装的文件一致。归档在 `<artifact-root>/android/artifacts/qinghui/1.7.1-34/`。
- 独立 API 36 模拟器上，同一个短任务在 33 上向上拖 350 px 后按住，面板位移为 0。34 上越过手势识别距离后，再上拖 230 px，面板上移 230 px。停住时位移为 0，回拖 150 px 时，面板也下降 150 px。长描述从正文起拖也能控制面板，进入全屏阅读后点文字可编辑。证据在版本目录的 `evidence/checks.json` 和 `evidence/device/`。
- 安卓修复 `cb04527`，构建 `c3754ce`，共享设计 `dbd27c2`。Debug、Trial 和 Release 构建成功，JVM 142 项、定向设备用例 8 项通过，Lint Debug 零错误。本次验证详情手势与相关回归。主分区及月历的大数据量性能沿用 1.7.0 的记录。

## Android 1.7.0 试用

历史试用包 `清辉清单试用-1.7.0-33.apk`，支持从 1.6.0（32）覆盖更新。已有任务按内容高度从底部进入阅读面板，上滑可全屏，点文字再编辑。「安排今天」在日期旁，「每周回顾」在更多菜单。筛选器开关开启时显示白色圆点。[设计手册第 9 页](../design/ui-guide.html#p9)

- `com.qinghui.tasks.trial`，最低 Android 8.0，版本码 33，2,466,902 字节，APK v2 验签通过。SHA-256 为 `fdc20410cc2f7d84bb05e60a9d429a64e13ae7e410b587a461e1d8f60f98ce0b`。飞书原话题的附件 `<internal-evidence>` 已回读取证，和设备上的签名 APK 摘要一致。
- 今天页 `c88d4f4`、开关 `34b5589`、详情 `9d365ae`、版本 `bf6c01c`、共享设计 `3c62213`。同一签名包核对了覆盖升级、长短详情、全屏阅读、文字编辑、保存与放弃，以及深色 200% 字号。单元测试 142 项通过。Lint Debug 0 个错误、98 个警告、12 条提示。设备交互 69 项通过。
- 独立模拟器的一轮 500 条任务 Release 测试中，切换主分区到内容可读中位 331.01 ms，最慢 433.22 ms，目标低于 300 ms。切换分区和展开月历的窗口帧 P95 分别为 119.98 ms 和 144.21 ms，目标不高于 25 ms。快速录入三次键盘间隙依次为 0、0、0 px。键盘贴合用例通过，导航延迟用例未通过。 记录在安卓分支的 `docs/android/DEVICE_ACCEPTANCE.md` 与版本归档 `<artifact-root>/android/artifacts/qinghui/1.7.0-33/evidence/`。

## Android 1.6.0 试用

历史试用包 `清辉清单试用-1.6.0-32.apk`。可直接覆盖 1.5.0（31）。在「管理 → 筛选器」统一查看系统项、自定义项与侧栏可见性。结果页编辑原筛选器后继续查看当前结果。显示模式、字号、品牌色和动态取色点选即生效。图解见[设计手册第 7、8 页](../design/清辉清单界面设计手册.pdf)。

- 包名 `com.qinghui.tasks.trial`，最低 Android 8.0，版本码 32，2,450,518 字节。APK v2 验签通过，SHA-256 为 `b671e548cbc90f53ff96ef22c04c0fc99760365f3c55142f8f8617d5f2b3c831`。飞书原话题附件 `<internal-evidence>` 下载文件与独立设备覆盖安装的 APK 一致。
- 安卓功能提交 `4ceef68`、`0a676ba`，试用构建提交 `22eb90c`。共享设计提交 `5be45e2`。签名包设备走查覆盖保存与取消、隐藏与恢复、收集箱、即时外观和重启。JVM 141 项通过，Lint Debug 为 0 个错误、98 个警告及 11 条提示。设备交互 68 项通过。
- 500 条任务的 Release 基准在独立模拟器上运行一轮。点击到内容可读中位 341.00 ms、最慢 408.62 ms。切换分区与展开月历的帧 P95 分别为 116.87 ms 和 142.05 ms，目标为 25 ms。快速录入三次键盘间隙为 0、0、0 px。本轮未达到项目性能目标。两项设备性能用例中，键盘贴合通过，导航用例因最慢点击超过 300 ms 失败。原始材料在 `<artifact-root>/android/artifacts/qinghui/1.6.0-32/evidence/`。

## Android 1.5.0 试用

历史试用包 `清辉清单试用-1.5.0-31.apk`，可从 1.4.6（30）直接覆盖升级。底栏「我的」与侧栏「设置」共用分组首页，外观模式、字号和品牌色可直接点选。清单的筛选和模板位于更多菜单。390dp 宽、标准字号的同一象限，短任务卡从 64dp 降至 48dp，同一批任务从完整显示 3 条增加至 5 条。设计样例见[手册第 2 页和第 7 页](../design/清辉清单界面设计手册.pdf)。

- 试用包 `com.qinghui.tasks.trial`，最低 Android 8.0，版本码 31，2,450,518 字节。v2 验签通过，SHA-256 为 `ddbdb6f93fab3899250a2d4554cb17baaf0bb2db74f025d340541f5d3a06ab27`。在独立 API 36 模拟器上从上一版覆盖安装，原合成任务和安装时间保留。飞书附件 `<internal-evidence>` 的下载副本、原文件和设备安装文件三者摘要相同。
- 矩阵 `db65437`、清单菜单 `2388504`、我的和外观 `ca645a1`、首页标签排版 `80deeb0`。共享方案 `ed8508d`，用户维护主题的规则整理已列入[路线图](ROADMAP.md#用户维护的主题)。
- 已核对两个设置入口、二级返回、直接选择色样、预览、模板与筛选，以及 200% 字号。JVM 140 项和设备交互 65 项通过，Lint 无错误。独立模拟器一轮 500 条任务 Release 基准未达到性能目标。主分区点击到可读内容中位 353.31 ms，最慢 454.03 ms。切换分区与展开月历的窗口帧 P95 分别为 136.98 ms 和 147.88 ms。快速录入三次键盘间隙为 0、0、0 px。
- 归档位于 `<artifact-root>/android/artifacts/qinghui/1.5.0-31/`。安卓分支的 `docs/android/DEVICE_ACCEPTANCE.md` 列出复验步骤及截图文件名。

## Android 1.4.6 界面试用

历史试用包 `清辉清单试用-1.4.6-30.apk`，支持 Android 8.0 及以上。试用包可覆盖 1.4.5，原版与试用版仍各自安装。导航提交 `6a51e1c`、页面与待办提交 `b24630f`、版本提交 `622fce7`。入口、返回层级与项目设计依据见[设计手册](DESIGN.md#navigation-and-input-review)。

- 归档 APK 为 2,450,518 字节，包名 `com.qinghui.tasks.trial`，版本码 30。SHA-256 为 `402d9790e46135f0c58c5da77cc844af0d771a32f2467f03b0ca4da64de29451`。独立 API 36 模拟器从已发的 29 覆盖安装，原合成任务和首次安装时间保留。APK v2 验签通过。飞书原话题文件 `<internal-evidence>` 的回读摘要与设备一致。
- 实际走通编辑待办的输入、关闭、完成，计划的选入、保存、重进与移出，以及十二个侧栏入口的原位返回。日历二级菜单用系统边缘手势逐级关闭，点击外部直接回日历。浅色标准字号下，单行任务标题与勾选中心差从 48.5 px 降到 0.5 px，待办面板与软键盘之间为 0 px。
- JVM 137 项和设备交互 63 项全部通过，Lint 无错误。独立模拟器的一轮 500 条任务 Release 基准未达到性能目标。主分区点击到内容可读最慢 966.83 ms，Tab／月历展开帧 P95 为 235.56／253.35 ms。快速录入的三次键盘间隙均为 0 px。当前交付为界面试用包。
- `<artifact-root>/android/artifacts/qinghui/1.4.6-30/` 归档安装包、七页《清辉清单安卓界面设计》PDF、侧栏中间帧、同数据改前改后截图与日志。设计契约提交 `65aad62`，安卓验收记录提交 `00d0ba1`，逐项结果见该分支的 `docs/android/DEVICE_ACCEPTANCE.md`。

## Android 1.4.5 界面试用

上一版安装包为 `清辉清单试用-1.4.5-29.apk`，Android 8.0 及以上。应用在 `android` 分支，界面提交 `499053c`，版本提交 `8ad483b`。清爽和紧凑共用任务工具栏，清单与优先级可原位收起。空标签筛选和空侧栏分组按数据出现；每周回顾以任务行打开改期。新页面与改版入口见[页面与控件规范](DESIGN.md#ui-copy-and-interaction)。

- 签名试用包为 2,450,522 字节，SHA-256 `71b0d7abdd2d6638f15cab4d756d935913d87d9282acdd17d275721177e7dcdc`，包名 `com.qinghui.tasks.trial`，版本码 29。已从已分发的 28 覆盖安装，首次安装时间与原合成任务保留。从原话题附件 `<internal-evidence>` 重新取回的文件与设备安装文件摘要相同。
- 独立 API 36 模拟器复核了任务编辑、更多属性、筛选、收集箱与优先级切换、每周回顾与空清单侧栏。此外实际打开快速录入中的首个标签创建表单，并测试清单、优先级与更多的同位置点击。390dp 宽的标准字号下，六枚编辑工具在同一行；保存任务仍可直接触达。
- Debug、Trial、Release 和两种测试 APK 均完成构建。137 项 JVM 单测全过，Lint Debug 为 0 error、97 warning、11 hint。安装包、界面评审 PDF 和设备记录归档在本机 `<artifact-root>/android/artifacts/qinghui/1.4.5-29/`。

## Android 1.4.4 界面试用

已归档的试用包为 `清辉清单试用-1.4.4-28.apk`，包名 `com.qinghui.tasks.trial`，Android 8.0 及以上。视觉提交 `2c32f29`，版本提交 `abc8b3c`。图解见安卓逐页设计方案。 [逐页设计方案](DESIGN.md#android-ui-review-144)

- 成品 2,425,138 字节，SHA-256 `3398698db67a53eb1e4c178864d53164a3ac1a1ecd72937506681ad19e6774fe`，APK v2 签名与此前试用版一致。飞书文件回执 `<internal-evidence>` 回读的字节摘要与归档、设备安装文件相同。
- 独立 API 36 设备从已分发的 1.4.2（26）直接覆盖安装，首次安装时间及原有合成任务保留。由侧栏进入设置和外观，由底栏进入矩阵和日历，实际打开任务编辑、快速录入与月视图。共用同一组日期和任务的截图在版本归档的 `evidence/`。
- Debug、Trial、Release、测试 APK 构建通过，136 项 JVM 单测通过；Lint 为 0 error、97 warning、11 hint。当轮 58 项器测有 2 项未通过，分别涉及待办入口定位和窄屏 S3 清除操作。500 条性能基准在这一版尚未运行。

## Android 1.4.3 全局布局内部回归

内部回归使用 `清辉清单试用-1.4.3-27.apk`。从「侧栏 → 设置 → 外观」选择「清爽分组」或「紧凑布局」。点「预览草稿」可先看四象限纵排、看板和日历等变化。点「应用」保存，也可以只改一个页面，例如把矩阵恢复为四格、保留其他页面的紧凑布局。矩阵与看板任务卡通过底色、色条和间距区分，键盘焦点另有提示。 [全局布局设计稿](../design/layout-preview-v2.html)

- 安卓 `2f41086` 包含外观入口修复 `d6abdd3`、卡片调整 `421343f`、深色预览前景修复 `111ebe7`、页面状态与导入上限修复 `11609ad`，以及模板和最近删除页的区块排序 `6e50d5c`。成品为 2,425,142 字节，SHA-256 为 `c8d44ebca8d1255bdb45606309ad6401ca851843dca4e1263977a936738379f6`。包名 `com.qinghui.tasks.trial`，最低 Android 8.0。v2 签名证书与旧试用包相同，包内布局目录和令牌与项目源文件一致。
- 独立 API 36 模拟器从已分发的 26 覆盖到 27，保留合成任务。由侧栏进入外观，实测草稿纵排、取消、应用和进程重启；重启后「矩阵用四格、编辑页底部保存」两项单页设置均生效。两份原始截图中，「预览场景」标题的前景从黑色变为 `#E7EBF5`，与同一深色背景 `#0E1118` 的对比度从 1.11:1 提升为 15.83:1。
- 鸿蒙使用同一份规则。`ab21000` 接入主页面，`d74d8f5` 接入二级页和浮层，`0b75482` 接入 Form Kit 正文，`3ecca79` 更新矩阵、看板和年历卡片。签名调试 HAP 已通过完整性检查，在独立 API 26 模拟器安装启动，并从正常入口核对了矩阵卡片。矩阵画面对应 `3ecca79`。最终 `8bd486b` 另接入独立浮层，归档 HAP 的 SHA-256 为 `2cb749d85f7878b121fafba52a05b38ebfbdcfa51564e91b97eff88bd6dbf7a0`。本地 Hypium 241 项通过，设备尚待复验单页覆盖、大字号和桌面卡片。

首轮 27 交互回归 58 项通过。后续 `34bda64` 深色菜单修正另存内部候选，SHA-256 为 `32e7b66b2ec517da8419b71356d2ab9a3d7cba829b46b1644040c4a94c35153d`。

已分发的 1.4.2（26）对应 `50506b1`，APK 为 2,408,754 字节。原话题下载文件和本机归档的 SHA-256 均为 `b496fc58bb05fc01e0ff708c20e9a6296095c180259c7239c886aaad0a9da240`。这份包已从正常入口实测预览、取消和应用，重启后保留了矩阵和编辑页的单独设置。深色预览的「预览场景」标题颜色在版本 27 修正。

## Android 1.4.0 首个外观试用包记录

已通知原话题暂停试用版本 24。该包可覆盖安装并启动，随后从「侧栏 → 设置 → 外观」进入时闪退。独立 API 36 模拟器的 `AndroidRuntime` 记录显示旧版主题规则的正则表达式在 Android ICU 初始化时抛出 `PatternSyntaxException`。原包与回执保留用于追溯。

- `android` 分支的 `dd02e33` 接入配置，`6c2dbb0` 接入主页面和预览，`c0c75bb` 接入二级页，`322a1e4` 接入桌面小组件。包内的页面目录与设计令牌已和 `main` 的 `6425a8a` 核对。
- APK 为 2,408,758 字节，SHA-256 为 `598ae4fcf8d49f0b3e47a2412b8f04df6c86751d8efc5286b323e51bed4cd540`。包名为 `com.qinghui.tasks.trial`，v2 签名通过，证书与 1.3.2 相同。已在独立无窗口 API 36 模拟器 `emulator-5588` 从 1.3.2（23）覆盖更新到 1.4.0（24），系统保留首次安装时间，新版启动成功。
- 两端的实际规则解析器双向交换了五份主题，涵盖布局、单页控件覆盖、显式主题色及旧版变量。两端也都拒绝了十份无效输入。Android 试用包所对应的构建通过 136 项 JVM 单测。

## Android 1.3.2 手机试用

「清辉清单试用」1.3.2（23）支持 Android 8.0 及以上，可覆盖更新 1.3.1。飞书原需求话题中的文件名为 `清辉清单试用-1.3.2-23.apk`。

- **设计与入口**　[界面设计手册](../design/ui-guide.html) 版本 `ecee623`。底栏「矩阵」的四块分区保留各自的整块底色，任务卡使用中性表面。进入「搜索」可以看到两枚等宽范围按钮，当前范围有勾选标记。每条全局命中结果单独成卡，标题和来源可一起点开。对应手册第 2–4 页。
- **构建来源**　`android` 分支 `7d05e0a` 恢复象限底色，`851a87f` 调整范围按钮，`63ecad3` 整理结果卡，`223eaf1` 与 `67ad8ac` 调整任务列表、看板和日历边界。`f3582a7` 将试用包递增至 23。
- **本地验证**　Android JVM 128 项通过，Lint 为 0 个错误。平台组件与手册页码的对应关系记录在 `android` 分支 `a228141` 的 `docs/android/COMPONENTS.md`。
- **成品核对**　APK 为 2,294,380 字节，SHA-256 为 `01d3d2d8f92eacfe4493982619cb3f07d75b023ab8b710e54c1211bae7863b2e`。成品包名为 `com.qinghui.tasks.trial`，APK v2 验签通过，证书与上一版一致。实际设备上的视觉与覆盖更新体验留待阶段回归。
- **同版鸿蒙设计实现**　`harmony` 分支的 `f890673`、`9fd5df3` 和 `7de3d6c` 分别对应四象限、搜索、列表及日历边界。对照设计稿调整了搜索页顺序，输入框在上，范围与结果依次在下。`8913ab8` 的 `docs/harmony/COMPONENTS.md` 标注各页与 ArkUI 组件的对应关系。本机 Debug HAP 构建成功，Hypium 218 项通过。手机视觉待阶段回归。

## Android 1.3.1 手机试用

`清辉清单试用-1.3.1-22.apk` 适用 Android 8.0 及以上。安装后打开「清辉清单试用」。已安装 1.3.0 的手机可直接覆盖更新。

- 应用统一了页面与控件的中性底色。日历、任务编辑、日期面板和筛选菜单使用同一套颜色，当前日期、选中项、优先级与主要操作保留各自的强调色。
- 从任务页、日历、矩阵和侧栏打开任务搜索，默认搜索当前工作区的全部清单。输入完整标题或连续几个字即可查找，切到「当前范围」可按原日期、清单或筛选条件查看。
- 本包来自 `android` 分支的 `c85dbb3`，`versionCode 22`，大小 2,294,380 字节，SHA-256 为 `d0c2aff243099ae50bca8f0c32168f24c5481a8b268512f19f9045c1a34335b3`。包名 `com.qinghui.tasks.trial`，APK v2 开发签名与 1.3.0 相同。
- 在 API 36 模拟器上覆盖安装 1.3.0 后，设备中的 APK 与飞书附件校验值一致。原试用库里的任务从周历搜索可以找到，切换到「当前范围」可排除本周以外的任务。
- 清辉蓝配色下，月历展开面板、编辑表单和周时间网格的主体取样在浅色模式均为 `#FFFFFF`，深色模式均为 `#171B24`。两种模式均保留选中和分类标记。

## Android 1.3.0 手机试用

首次独立试用包为 `清辉清单试用-1.3.0-21.apk`，版本 `1.3.0`、`versionCode 21`，支持 Android 8.0 及以上。包名为 `com.qinghui.tasks.trial`，可以和原版并存，两者分别保存本地任务。打开「今天 → 安排今天」可体验手选和排序。 [本批八项功能](adr/0002-personal-planning.md)

在 `android` 分支的试用包提交 `4f18b36` 运行 `./gradlew :app:assembleTrial`，R8 优化包输出到 `app/build/outputs/apk/trial/app-trial.apk`。本地任务可离线使用。跨端同步今日计划、模板和看板列需使用包含 `06a0981` 的服务端版本。

- APK 大小为 2,277,272 字节，SHA-256 为 `d384625706fc38581711da9eb66615400d707a6d3b8b3a8cb8d6a7f696218103`。
- 试用包通过 APK Signature Scheme v2 验签，开发证书 SHA-256 为 `b07fd47119b5d7982fe100e34606fe5c14f42b7c3d90e6f186d86e12c2236924`。
- 在 API 36 模拟器 `emulator-5556` 上，1.2.0 原版与 1.3.0 试用版同时安装。试用版启动进入主界面，设备上的 APK 与附件 SHA-256 一致，桌面「新任务」快捷方式指向试用版。
- 本次复用八项功能的阶段回归记录。500 条任务下的切页和月历展开帧耗时仍需稳定设备复核。 [阶段结果](ROADMAP.md)

## 1. 上一批集成交付（Android 1.2.0）

- 推荐安装包（R8 优化，1.2.0 / versionCode 20）：`app/build/outputs/apk/release/app-release.apk`
- Release 大小：`2,128,068` 字节（约 2.0 MiB）
- Release SHA-256：`2c4ebefc1667ca9c5e1d843ffc51ba60960aaf4011801ba65c742a75c5f113be`
- 调试 APK：`app/build/outputs/apk/debug/app-debug.apk`
- Debug SHA-256：`91da1aa077140cf8b8c31fbee647a93297bb1523faf2055a7c1f062d77766a9e`
- Harmony 模拟器调试 HAP：`4,786,494` 字节，SHA-256
  `d5c4851742d0d34654ca477967a0c7f445305a6082fb646cdb36afd03fed5e31`。
- Harmony 真机调试 HAP：`4,787,944` 字节，SHA-256
  `71ceb9f46739c1de0585b6ec3001a940a60394b890527b66bed344ca6a7cc12d`；
  使用用户华为调试证书和真机调试 Profile，仅适用于已登记设备，不是正式发布签名。
- 服务器：`server/`，Go 1.25 + GORM，生产 MySQL 8.4 / 开发 SQLite
- 外部日历：ICS / WebCal 与通用 CalDAV 连接器
- 主工程说明：`README.md`
- Agent 开发规范：`AGENTS.md`
- 用户系统设计：`docs/USER_SYSTEM.md`
- 性能红线：`docs/PERFORMANCE.md`
- 数据模型与 API：`docs/DATA_MODEL.md`、`docs/API.md`

## 2. 本次功能

- Android 品牌组件层完成全量接入：`QhButton`、`QhTextButton`、`QhIconButton`、`QhOutlinedTextField`、`QhCheckbox`、`QhSwitch`、`QhRadioButton`、`QhFilterChip`、`QhAlertDialog`、`QhDropdownMenu`、`QhTopAppBar`、`QhBottomBar`、`QhFloatingActionButton`、`QhCircularProgressIndicator`、`QhHorizontalDivider`、`QhSnackbarHost`、`QhDatePickerDialog`、`QhTimePickerDialog`。
- 主底栏、分类/筛选/日期 chip、任务完成框、设置页、快速录入、任务编辑器、重复设置、同步设置、外部日历和管理页均已迁移到自有组件。
- 原生 `DatePickerDialog`/`TimePickerDialog` 已从可达界面移除，日期和时间统一使用项目滚轮/月历选择器。
- 顶栏、弹窗、菜单、Snackbar、开关、单选和输入框不再直接显示 Material 默认皮肤；Material 只作为行为和组合底层。
- 设置页版本号改为从安装包读取，不再硬编码。
- 底栏、chip、checkbox、switch、radio、输入框、日期选择器和时间选择器均有设备回归；
  当前 Compose 交互回归 44 项，独立 R8 设备用例 2 项。
- Android 主壳已进一步拆至 1805 行，新增 `MainShellState`、任务命令规划/协调器、
  重复提醒序列化边界、`SyncController`、设置导航/文件 launcher、外部日历页面、
  启动深链、提醒权限、同步生命周期、侧栏和快捷操作弹层边界，以及 2000 行结构门禁；
  视觉、数据字段和同步语义未变。
- HarmonyOS 已提供独立 Stage 客户端，覆盖任务、快速录入、编辑器、未来视图、
  已完成策略/归档、清单/分类/标签管理、组合筛选、自定义筛选器、范围搜索、
  六种日历、矩阵、共享行为向量、代理提醒代码，以及账号/安全会话、HTTP revision
  同步、冲突、账号切换、外部日历只读层、系统分享、JSON 备份和 Form Kit 今日任务
  卡片；WorkScheduler 后台同步和真实 CalDAV 夹具端到端已接入。
- 新增双设备 HTTP 同步契约与临时 SQLite/httptest 执行器，固定 mutationId 幂等、
  revision pull、409 冲突信封、tombstone、metadata/filters 和跨工作区隔离语义。
- Harmony 已接入账号登录/注册、Asset Store 会话、schema v4 同步字段、
  metadata/pull/push/filters、409 冲突保留/解决、401 回登录和账号切换前同步。
- Harmony 已接入外部日历订阅、只读事件和独立缓存数据库；外部日程不进入任务、
  Today 或矩阵统计，退出/切换账号会清理旧缓存。
- Harmony 已接入系统分享接收扩展：纯文本、链接和 HTML 分享会打开快速录入并预填，
  保存前不自动建任务；通知深链、普通启动和分享启动使用独立队列。
- Harmony 本地 JSON 备份与 Android 格式兼容，合并导入只补入缺失 ID，并保留
  `dirty`/服务器版本重置和提醒重排语义；备份不含 Token、密码或外部日历凭据。
- Harmony 已接入 Form Kit 今日任务卡片：2×2/4×4、浅色/深色、空态、接下来、
  200% 字体和卡片深链均已设备验证；定时刷新与真机恢复仍待补测。

## 3. 验证结果

| 验收项 | 结果 |
| --- | --- |
| Android Debug / R8 Release 构建 | 通过 |
| Kotlin JVM 测试 | 105 个通过 |
| Compose UI 设备测试 | 46 个通过；R8 独立设备用例 2/2，清理数据后通过 |
| Harmony Hypium | 177 个通过，Failure 0 / Error 0 |
| 双端行为向量 | 25/25 通过；字段错误、缺 id、多 id 三个负样例均能阻断 |
| HTTP 同步契约 | 两次干净运行均 9/9 场景、32/32 步骤；失败清理通过 |
| Harmony 真实 HTTP 验收 | 临时服务/合成账号：推送、拉取、离线、双冲突、401、筛选器 tombstone、账号切换、重启恢复 |
| Harmony 外部日历验收 | 合成 ICS 13/13；真实 CalDAV 夹具主 UI 37/37、账号清理 5/5、协议 9/9；错误缓存、重启恢复和退出清理通过 |
| Harmony 后台同步 | WorkScheduler `91001` 真实系统唤醒；后台 pull 1 / push 1，revision 1→2，dirty 清零 |
| Harmony 分享与备份验收 | 系统分享面板可见、文本/链接预填和保存通过；JSON 备份导出、合并、重复导入跳过和 RDB dirty 检查通过 |
| Harmony Form Kit 验收 | 2×2/4×4、浅色/深色、空态、接下来、200% 字体、深链和任务计数刷新通过 |
| Android 外部日历真实链路 | Go 服务/临时 SQLite/合成 ICS 的 8/8 设备场景通过；任务/矩阵隔离、错误缓存和重启恢复通过 |
| Go 测试 | 14 个通过（含旧库复合主键迁移） |
| Go race detector / vet | `go test -race ./...`、`go vet ./...` 通过 |
| Go Linux 交叉编译 | `CGO_ENABLED=0 GOOS=linux GOARCH=amd64` 构建通过 |
| Android lint | 0 error，83 warning，5 hint |
| Release 设备安装 | `emulator-5556` 实际版本 `1.2.0 (20)`，冷启动正常 |
| 多用户隔离 | 通过：用户 A/B 不同工作区；B 访问 A 的任务 404；B 的收集箱和今天为空 |
| 注册与登录策略 | 通过：首个账号接管 `ws_default`；重复邮箱冲突；错误密码 401；邮箱大小写不敏感；关闭注册返回 403 |
| 会话生命周期 | 通过：退出撤销当前会话；修改密码后旧会话和旧密码失效，新密码可登录 |
| 登录限流 | 通过：同一邮箱连续 8 次失败后第 9 次返回 429 |
| CLI | 通过：`login → whoami → list → logout` 连接真实 MySQL 服务 |
| Android ↔ MySQL 同步 | 通过：登录后拉取元数据与任务，账号卡片显示正确工作区和同步结果 |
| 测试数据清理 | 通过：最终数据库 `users=0 sessions=0 tasks=0`，默认工作区未认领 |

### 3.1 500 条任务 Release 性能

设备为 `emulator-5556`（`qinghui_visual_api36`）。最终集成候选重新执行了 500 条
Release 设备用例，结果为：

| 指标 | 结果 |
| --- | --- |
| 15 次 Tab 切换，点击到辅助内容 | 中位 `240.44ms`，最大 `326.25ms` |
| Tab 窗口帧 P95 | `63.78ms` |
| 月历展开帧 P95 | `66.25ms` |
| GPU 单阶段 P95 | `26.62ms` |
| 快速录入 IME 间隙 | 单独运行 `0px`，整套用例偶发窗口状态失败 |

门禁要求点击最大 `<300ms`、Tab/展开 P95 `<=25ms`，本轮未通过。逐帧阶段显示
Compose layout P95 仅 `0.09ms`、draw P95 `15.89ms`，GPU 单阶段已超过 25ms；
当前模拟器的 guest EGL 为 `emulation`，不能作为实体机帧率结论。完整数据和原始
日志见 `docs/android/evidence/performance/500-task-2026-11-18/`，需要在实体机
或稳定硬件加速环境重建基线。

## 4. 部署与限制

本节为历史记录。主壳行数和拆分进度已被[路线图](ROADMAP.md#已知风险)取代，签名状态已被本页各版本交付记录取代。

- 生产环境必须使用 HTTPS 反向代理，数据库不要暴露公网。
- `QINGHUI_SECRET_KEY` 必须是独立随机值，用于外部日历凭据加密；不再有全局 `QINGHUI_API_TOKEN`。
- 首次部署后立即注册自己的账号；不开放新用户时设置 `QINGHUI_ALLOW_REGISTRATION=false`。
- 当前没有邮箱验证、找回密码、2FA、设备会话列表、邀请和多人工作区 UI。
- 修改密码接口已实现，但当前 Android 设置页尚未提供修改密码入口。
- iOS 仍大量使用系统默认 `TabView`、`List`、`DatePicker` 和 SF Symbols；三端一致性迁移仍在进行。
- Android 当前仍把 Material 图标作为临时图标源；接入 iOS/鸿蒙前要导出为同一套 SVG，不能改用 SF Symbols/SymbolGlyph。
- 外部日历服务端日志不记录订阅 URL 查询参数、用户名、密码或日程正文。
- 从 0.11.x 升级会先把四个元数据表的单列主键迁移为 `(workspace_id, id)`，再启动服务；升级前仍应先备份数据库。
- 从旧 Python 服务迁移前必须先备份 MySQL；Go 服务会补齐 `schema_migrations` 和外部日历表，不自动回滚旧库。
- 当前外部日历是只读；不支持从清辉清单 RSVP、修改或删除远端日程。
- `MainActivity.kt` 已降至 1805 行并通过 2000 行结构门禁；快速添加、筛选、管理
  弹层和编辑器草稿状态仍在应用壳，作为后续结构优化，禁止继续堆入新功能。
- Release 仍使用本地 debug 签名；正式分发前应配置长期签名。
- Harmony 发布签名尚未完成；调试 HAP 只能通过 `hdc` 安装，免电脑安装需要
  AGC 发布证书、发布 Profile 和邀请测试，流程见
  `docs/harmony/RELEASE_SIGNING.md`。
- iOS 客户端未完成三端一致 UI；Harmony 的后台同步和 CalDAV 夹具已实现，
  真机安装已通过，但真机通知/代理提醒、Form Kit 30 分钟定时刷新、双账号 B
  卡片和厂商省电策略仍未复验。
- HarmonyOS 模拟器的代理提醒控制名额为 0（`1700002`），需在 AGC 申请代理提醒
  权限后在真机验收通知触发、完成和稍后动作；申请文案见
  `docs/harmony/AGENT_REMINDER_APPLICATION.md`。
- Harmony M7 的全链路 UI 自动脚本未稳定收敛；核心路径已手工走查和截图，
  但不能把整条脚本标为通过。
- Harmony M8 的整轮 UI 自动脚本仍偶发被 HDC 布局转储阻塞；分阶段设备断言、
  数据库迁移和截图已通过，完整单轮自动门禁尚不稳定。

### 2026-11-27 清辉服务器首次上线

- 上线版本取自 `feature/planning-organization` 的 `06a0981`，包含手机端使用的计划、模板和看板同步接口。`go test -count=1 ./...`、`go vet ./...` 和 Linux/amd64 静态构建通过。发布包 `qinghui-linux-amd64.tar.gz` 的 SHA-256 为 `a63fb880f2432332f577dc1a418b243155afe4f6aa7e0bdd92d0e30cb7e19982`。
- 公网 HTTPS 的 `/qinghui` 转发到独立 API 容器，数据写入既有 MySQL 8.4.13 的 `qinghui` 专库。手机填写含 `/qinghui` 的地址，客户端补上 `/v1`。健康检查返回 200，验收账号登录、增量拉取和计划查询通过。原有聊天接口的未登录请求仍返回 401。首个账号通过私有入口建立，后续自助注册已关闭。
- 清辉库已纳入每日北京时间 03:30 的备份。首份归档在独立测试库中恢复，核对了 23 张表、3 项迁移、2 个账号和默认工作区的归属。外部日历加密密钥在受限备份目录和 Mac 钥匙串各保留一个恢复副本，两份都已读回并与线上密钥核对。
- 独立模拟器端到端验收使用安卓 1.7.7（40）的 `emulator-5590` 和鸿蒙 0.2.1（3）的 `127.0.0.1:15568`。安卓从收集箱创建一条未完成任务，鸿蒙拉取后改名并推送。安卓 11:44 从「同步与备份」手动拉回 1 条，列表只显示新标题，任务仍未完成，冲突为 0。公网读回确认同一任务的 ID 一致、版本从 1 升到 2。验收结束后已软删该合成任务。
- 鸿蒙 0.2.1 登录后首次返回同步页时仍显示「尚未登录」，重新进入可见「已连接」。改名后收集箱仍显示旧标题，重新打开任务详情可见新标题。推送成功时同步页游标仍显示 1，当时服务端 revision 已为 2。
- 验收账号已停用，重新登录返回 403，旧会话返回 401，有效会话数为 0。已在此状态下再次备份。本人账号从公网登录后进入默认工作区，原聊天接口使用原有凭据可正常读取模型列表。
- 飞书团队验收话题为「清辉上线验收：安卓创建任务并回读」（`<internal-evidence>`）和「清辉上线验收：鸿蒙拉取并改名」（`<internal-evidence>`）。

## 5. 数据与安全

- 任务继续以 Android SQLite 为本地事实源；配置清辉服务器后 revision 同步为主链路。
- 外部订阅与日程保存在 Go 服务端和独立 Android 缓存库，不写入任务表。
- CalDAV/ICS 订阅 URL 与凭据在服务端加密保存；客户端请求中只在新增或修改订阅时提交一次密码。
- 登录会话令牌在 Android 使用 Keystore 加密保存；密码不落盘。
- 删除订阅会删除服务端缓存的子日历、日程和本机外部日历缓存，不修改远端日历。

### 2026-11-29 CLI Go/Cobra 与管理后台

本批在隔离分支 `feat/cli-admin/complete` 完成：

- Python CLI 已移除，替换为 Go + Cobra CLI；命令按 `auth`、`task`、`metadata`、
  `config` 分组，支持 JSON、稳定错误码、`--env-file`、设备授权登录和幂等参数。
- 服务端增加实例管理员、`admin_sessions`、`audit_events`、
  `device_auth_requests`，数据库 schema 在最新主干 6 的基础上升到 7。
- React + TypeScript + Vite 管理后台已接入 `/admin`，覆盖总览、注册趋势、用户、
  CLI 调用审计、筛选和分页；构建产物通过 `go:embed` 进入同一个 Go 服务。
- `/device` 设备授权页已完成；用户邮箱密码登录成功即授权设备，CLI 自动写配置。
- 服务端构建产物改名 `qinghui-server`，CLI 保持 `qinghui`，避免同机部署冲突。
- 已重放到 `main` 的 `de41263`：管理后台迁移追加为 schema 7，保留主干项目/分类/
  标签 tombstone 与计划同步；CLI 增加 `--deadline/--clear-deadline` 适配新任务字段。

已验证：

| 项目 | 结果 |
| --- | --- |
| Go 服务测试/vet | `go test ./...`、`go vet ./...` 通过 |
| Go race | `go test -race ./...` 通过（服务端与 CLI） |
| CLI 测试/vet | `go test ./...`、`go vet ./...` 通过 |
| 前端 typecheck/test/build | `pnpm typecheck`、`pnpm test`、`pnpm build:embed` 通过 |
| Playwright | 管理员登录、总览、用户、CLI 调用、设备授权页 2/2 通过 |
| 真实 SQLite 联调 | 注册首个管理员、设备登录、CLI add/show/edit/done/undo/move/delete、幂等重放、审计查询、后台登录和页面查看通过 |
| 静态构建 | macOS arm64 与 Linux amd64 服务端/CLI 构建通过 |

未完成：

- Docker 镜像构建未在本机执行（当前环境没有 Docker CLI）。
- MySQL 8.4 升级/统计查询仍需在部署环境或独立 CI 数据库复测。
- 未做 Android/鸿蒙真实设备同步回归；当前仅验证服务器任务 API 和审计链路。
- 管理后台第一版只读，禁用用户、撤销会话和角色变更不在本批实现范围。
