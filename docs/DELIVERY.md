# 清辉清单交付记录

最近正式版见 [1.11.0 更新日志](releases/v1.11.0.md)。[1.10.0 及更早记录](archive/DELIVERY_HISTORY.md)单独存放。打包与签名查[发布规范](RELEASING.md)和[鸿蒙构建](harmony/BUILD.md)。候选结果只对相应提交有效。

## 保存、矩阵与助手草稿修复 · 未发布

基线 `10f2e952`，分支 `fix/review-six`。本批核对了上轮提交审查的 2 项 P1 和 4 项 P2，3 名只读审查者复核 `10f2e952..975db826`，助手补丁另复核至 `b5106fc8`。未遗留已知 P0/P1。

- 安卓在页面重建时保留快建和编辑保存操作，恢复后只处理一次结果（`975db826`）。跨清单移动与标签或看板列修改冲突时保留草稿（`c960be28`）。
- 双端矩阵按下一次可执行日程查找长周期任务（`9d8d0c8d`），前向扫描受 100000 天和 2000 个实例上限约束。安卓切换工作区时重载矩阵筛选（`217cee21`）。
- 安卓助手按工作区保留内存草稿（`3277ccd2`、`c8f2c067`）。复核发现的订阅间隙丢失失败事件问题已由 `b5106fc8` 修复。缺少请求标识的提交前拒绝依赖宿主一次只允许一笔发送。
- 安卓单测 429/429，鸿蒙 Hypium 622/622，Debug APK 和 HAP 构建通过。安卓 Lint 0 错误、129 警告、14 提示。共享 UI 测试 35/35，两端各 165 个动作接线、页面目录、视觉归属和控制策略检查通过。共享向量共 87 项，独立比较器两端各通过 68/68 项，取代本页旧批次的向量数量。
- 重建测试模拟宿主移除与重新挂载，未验证进程终止恢复，未做设备验收。下方真机反馈仍需独立复查。

## 2026-12-15 真机反馈 · 仍待解决

用户试用 `15b7544b` 后反馈鸿蒙助手键盘开合仍闪烁，消息菜单底部、外部日历顶部、同步与备份上下系统区仍不连贯。下方修正记录只证明源码和自动检查状态。复查路径见[路线图](ROADMAP.md#下一轮体验工作的建议)。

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

## 1.11.0 后的早期候选

以下为阶段性证据。助手手动键盘补偿已被后续实现取代，最新问题见本文开头。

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
