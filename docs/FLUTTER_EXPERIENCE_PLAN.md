# 清辉清单 Flutter 体验修复与组件选型执行书

> 历史记录。以下任务、旧原生参照和包版本只对应当时实验。新功能从[现行 Flutter 规范](UI_PARITY.md)进入，组件调用查[组件目录](UI_COMPONENTS.md)。

2026-12-23 · 三轮调研合并版 · 6 条原始反馈，7 项验收

**实施状态（2026-12-23 更新）**　本批修复已在 `fix/flutter-experience` 实现并通过主机门禁，源码、测试与待设备验收项见 [MIGRATION_STATUS.md](MIGRATION_STATUS.md)。下文为冻结的调研与执行要求，原文保留。

**给执行模型**　请在清辉清单 Flutter 项目中完成第 01A 至 06 项修复、测试和交付记录。本文已经合并三轮调研并按最后一次结果裁决冲突，无需另外查找旧报告。先复现并记录失败，再修复生产代码。发现某个现象与假设不符时，按实测调整方案，继续推进其余独立项。

**产品决策**　优先使用 Flutter 官方组件和现有依赖。官方能力不足时选成熟开源组件，优先通过配置和组合完成，最后才为缺口手写最小实现。原版 Android 用于核对功能、信息、动作与返回路径。允许采用新的视觉风格，无需复刻旧组件的形状、尺寸或动效时长。保留用户的主题和布局偏好。

**本批范围**　修复七项体验问题。默认沿用 Material 3 和 go_router，不全站接入 TDesign，不重写日历，不以升级鸿蒙 SDK 作为开工条件。SDK 升级可以独立推进评估。本文为调研交接，清辉应用尚未实施这些修复。

## 00　执行总览

| 编号 | 用户遇到的问题 | 要交付的结果 | 证据状态 |
| --- | --- | --- | --- |
| 01A | 助手“工具管理”所在菜单像系统默认弹窗 | 菜单风格协调，五项操作可达 | 已定位主题差异 |
| 01B | 助手顶部白带，状态栏与页面割裂 | 背景连续，图标清晰，内容安全避让 | 已定位色差，系统效果待验 |
| 02 | 日历三点菜单几乎居中 | 两级菜单都紧邻触发按钮 | 固定偏移已确认，独立测试可复现 |
| 03 | 任务切到助手，两项短暂同时亮 | 全程仅一个选中项 | 动画重叠已定位 |
| 04 | “我的”进入设置子页时有叠影 | 前进返回连续，文字不透叠，无旧页残留 | 转场差异确认，持久残留待复现 |
| 05 | 日视图能看日程，订阅页找不到来源 | 已订阅来源可见，空态、失败和会话状态准确 | 子日历丢字段已确认，整表缺失待排查 |
| 06 | 浏览未来日期后重启仍停在那里 | 普通冷启动首次进入日历选中当地今天 | 新产品要求，旧测试冲突 |

**建议顺序**　先用合成数据复现 05，尽早区分展示与数据问题。02 和 01A 共用定位与主题验收，03 和 01B 分别检查主框架，04 限定设置路由，06 单独处理启动规则。各项可独立验证，05 的未知分支不应拖住其他工作。

**证据基线**　Flutter 仓库 `qinghui-task` 的 main 为 `618f415`，原版 Android 与服务端仓库 `qinghui-tasks` 的 main 为 `b8104e03`。路径默认相对 Flutter 根目录。下文 `K/` 指原版的 `app/src/main/java/com/qinghui/tasks/`，`server/` 也在原版仓库。行号只用于定位，实施时按当前符号复核。未确认截图安装包与服务器的实际版本，未读取用户真实订阅或凭据。

## 01A　助手“更多”菜单的样式和操作

**复现**　进入助手，点包含“工具管理”的更多菜单。图一是右上角三点对应的五项操作。左侧模型选择是另一个入口，也要回归，避免改错组件。

**原因**　`QhMenuButton` 在锚点模式使用 Flutter 的 PopupMenuButton。已有自定义的是 menuTheme，PopupMenuButton 读取 popupMenuTheme。未覆盖时使用 SDK 默认色、圆角和位置，导致菜单像系统默认弹窗并遮住标题。

**实施**

1. 单层操作菜单优先沿用现有入口，用 PopupMenuThemeData 统一表面色、圆角、文字、阴影和选中态。先试 PopupMenuPosition.under。若需要精确对齐，采用 02 的 showMenu 定位。选用 MenuAnchor 时由 MenuThemeData 与 MenuItemButton 负责样式。
2. 保留“历史记录、助手设置、自定义提示词管理、自定义系统提示词、工具管理”的顺序及对应页面。核对未配置模型时历史入口的可用状态，原版此时禁用。将操作图标与现有图标体系对齐，保留长文案可读性。
3. 保留 `menupos` 的锚点和底部两种展示。核实助手正文是否继承 assistant 页外观作用域，避免只有底栏继承。若动共享菜单，连带回归模型选择、思考档位、历史列表、任务行、快速添加和编辑器。

**验收**　通过“助手更多操作”打开，分别检查五个动作。选择后菜单关闭且只打开对应页面一次。系统返回、点外部和 Escape 能正确关闭并恢复焦点。普通与 200% 字号下无截断或不可达项目。两种外观偏好、深浅色均有效。

**代码与测试**　`lib/features/assistant/assistant_page.dart:242–304`、`lib/features/assistant/assistant_model_menu.dart:84`、`lib/design/qh_filter_menu_components.dart:195–271`、`lib/design/qh_theme.dart:466–477`、SDK `material/popup_menu.dart:1657,1858–1867`。对照 `K/AgentPage.kt:551–615`、`K/design/QhMenu.kt:168,207–269`。扩展 `test/assistant_settings_test.dart`、`test/appearance_wiring_test.dart`。

## 01B　状态栏与标题背景连续

**复现**　助手页关闭菜单和打开菜单时分别观察系统时间、电量背后的区域与模型标题之间的色带。遍历任务、矩阵、日历、我的、助手五个 Tab，并从设置子页返回。

**原因**　AppShell 给顶部安全区单独铺 palette.surface，助手标题只有 Padding 和 Row，透出 Scaffold 的 canvas。两种颜色产生白带。截图足以说明色差，无法单独证明系统窗口关闭了边到边显示。其他常规页头大多已有 surface，先查再改。

**实施**　让助手顶部与状态栏背板共享同一语义底色。优先复用 [AppBar.systemOverlayStyle](https://api.flutter.dev/flutter/material/AppBar/systemOverlayStyle.html) 处理图标明暗。主框架和页头只由一处消费顶部 inset。无 AppBar 的自定义页头再考虑 AnnotatedRegion。保留时间和电量，不直接移除 SafeArea，也不全局强制白底或透明。按现有遮罩契约核对抽屉、搜索、对话框、底部菜单和键盘。

**验收**　Widget 测试注入非零顶部安全区，断言背景连续、标题未被裁切、上下没有重复留白。切 Tab、进出子页、浅深色及动态配色均无突变。系统图标对比度、刘海与横屏边到边效果单列设备证据。

**代码与测试**　`lib/app/app_shell.dart:45,153–181`、`lib/features/assistant/assistant_page.dart:231–244`、`lib/design/qh_theme.dart:338`、`lib/design/qh_components.dart:40`、`lib/features/matrix/matrix_page.dart:366`、`lib/features/calendar/calendar_page.dart:543–552`。对照 `K/MainActivity.kt:143`、`K/design/QhTopAppBar.kt:32–48`、`design/parity/interaction-rules.json:68–73`。 建议在主框架 Widget 测试中补顶部 inset 用例。

## 02　日历两级下拉菜单跟随三点按钮

**复现**　用户描述涉及日视图，图二实际是“月视图 → 日程月历”的二级菜单。两处都测。通过 `calendar-overflow-menu` 打开“日历视图与更多”，点 `calendar-view-display-menu` 进入“视图与显示”。左侧三横线是抽屉。图中按钮中心与菜单右边相距约 300 个截图像素，不能直接当 Flutter 布局值。

**原因**　一级与二级共用 MenuAnchor。当前 `Offset(-188, 4)` 与按内容变化的 IntrinsicWidth 组合，菜单宽度一变就偏离按钮。单换一个负数无法兼顾不同字体、层级和屏宽。

**实施**

1. 首选 [showMenu 的 positionBuilder](https://api.flutter.dev/flutter/material/showMenu.html)。取实际按钮 RenderBox 与同一 Navigator 的 Overlay，在 Overlay 坐标系换算按钮底边，以按钮宽度构造定位矩形，垂直间隙取 QhSpacing.xxs。每次布局更新重新计算。不要用屏幕宽度减去猜测的菜单宽度。
2. 右上锚点在空间充足的中文布局下，菜单右边对齐按钮触控框右边。空间不足时允许避让安全区、翻到上方或滚动。方向变化时按逻辑尾边对齐。仅切换二级内容不能导致菜单漂到中央。
3. 原有 LocalHistoryEntry、FocusNode 与两级返回链需要保留等价行为。若现有 [MenuAnchor](https://api.flutter.dev/flutter/material/MenuAnchor-class.html) 更利于维持层级，可以保留，以同一几何断言决定。避免弹层路由和原历史项各处理一次返回。保留筛选标记、搜索分支、勾选、月历样式、周网格与周列表。底部菜单偏好另测，不强制使用锚点。

**验收**　实际测菜单表面矩形，空间充足时两级尾边与按钮尾边差建议 ≤ 1 个逻辑像素。按 360 × 800、100% 和 200% 字号重现附录样例，再测窄屏、横屏和受限高度。二级返回一级，再返回关闭。点外部关闭、焦点归位。切换视图后再次打开勾选正确，筛选与搜索仍可用。

**代码与测试**　`lib/features/calendar/calendar_overflow_menu.dart:39–92,131–155,326–340`、`lib/features/calendar/calendar_page.dart:392–416`、SDK `material/menu_anchor.dart:3442–3513`。对照 `K/design/QhCalendarOverflowMenu.kt:33–105`、`K/design/QhAnchoredMenuWindow.kt:60–79`。扩展 `test/calendar_projection_search_test.dart`、`test/calendar_timeline_test.dart:570`。 另测 `test/calendar_filter_ui_test.dart`。

## 03　底栏切换过程中只亮一个 Tab

**复现**　从任务点击助手，观察切换首帧和中间帧，再反向切换及快速连续点三项。仅在动画结束后查选中索引会漏掉该问题。

**原因**　业务状态只有一个选中值。原 _QhBottomBarItem 的两个 AnimatedContainer 同时进行 180 ms 背景淡出和淡入。现有 InkWell 已禁用水波与按压高亮。换成默认 NavigationBar 也可能出现两个指示器同时过渡。

**实施**　首选 [NavigationBar](https://api.flutter.dev/flutter/material/NavigationBar-class.html) 与 NavigationDestination。把 selectedIndex 映射到实际可见且排序后的 Tab，先设 `animationDuration: Duration.zero`。保留一个可见 Tab 时隐藏底栏、键盘与多选工具栏切换、宽屏横排偏好和“我的”返回状态。标准组件若无法保留必要的横排布局，复用现有布局并让旧项首帧清除背景，仅新项按 token 进入。不要另写一套导航组件。

**验收**　点击后检查首帧、50 ms、90 ms 和稳定帧。旧项背景消失，目标项是唯一选中，图标、文字和读屏 selected 一致。检查实际指示器或受控绘制结果，不能只看控制器目标值。再测快速切换、重排、隐藏当前项、重复点击、横排、字体放大与底部安全区。

**代码与测试**　`lib/app/app_shell.dart:241–251,502–512,539–573`、`lib/application/navigation_controller.dart:62–86`、`design/tokens.json:289`。对照 `K/design/QhBottomBar.kt:85–102`。可复用 `test/settings_navigation_test.dart` 的底栏入口。

## 04　“我的”进入设置子页时消除叠影

**复现**　从“我的”分别进入外观、底栏页面、月视图显示、同步与备份、外部日历订阅，再从抽屉进入设置走同一路径。区分进入动画时可见旧文字、动画结束后仍残留、重复打开与掉帧。“关于清辉清单”按设计是对话框。

**证据**　普通子页使用 context.push 和 GoRoute builder。调研机 Flutter 3.50.3 的 Android 普通前进路径采用 FadeForwards，约 450 ms，子页从约四分之一屏偏移处淡入。原版约 260 ms，父子页同步横移。差异可解释叠影感，尚未证实动画结束后仍透底。父页保存在返回栈是正常需求。

**实施**

1. 临时用已有 go_router 的 NoTransitionPage 对照。关闭动画后仍异常时，检查路由入栈次数、重复点击、未关闭菜单或 Overlay、目标页 Scaffold 及背景是否完整覆盖。确认实际平台与构建 SDK。不要把停用所有页面动效当成默认交付。
2. 若只在转场中透叠，限于相关全屏设置路由，用 [CustomTransitionPage](https://pub.dev/documentation/go_router/latest/topics/Transition%20animations-topic.html) 组合 SDK SlideTransition，保证新页内容区域不透明。检查父页的次级动画、顶部背板、底栏和返回动画。避免父子同时淡出淡入。允许不同的自然过渡，无需硬编码旧时长。
3. 保留我的 Tab 与抽屉两种来源、返回栈、滚动、入口焦点和系统预测返回。不要销毁父页来遮掩残影。

**验收**　前进与后退都检查首帧、25%、50%、75% 和结束帧。两页可并排，文字不能透叠，接缝无闪白，旧页不可误点。结束后读屏只访问目标页，单次返回恢复原入口、滚动和焦点。补快速连点、手势取消、减少动态效果和隐藏“我的”时的抽屉入口。

**代码与测试**　`lib/features/settings/settings_home_page.dart:35–45,58–119,161`、`lib/app/router.dart:19–76`、`lib/app/qinghui_app.dart:442–463`。SDK `material/page_transitions_theme.dart:380–404,470,500–510,764`、`material/predictive_back_page_transitions_builder.dart:63–96`。对照 `K/SettingsShellHost.kt:312–340`、`K/design/QhChildPageHost.kt:72–84,103–145`。扩展 `test/settings_navigation_test.dart:64–175`。

## 05　日视图能看日程，订阅页找不到来源

**复现**　从日视图打开一条标有“外部日历 · 只读”的事件，核对来源。再走“我的 → 外部日历订阅”。在合成测试数据中区分登录提示、只有新增表单、父订阅存在但缺子项、列表为空、手动刷新后才出现。普通任务也会出现在日历里。

**已确认**　两页共用 externalEventsProvider，日历消费 events，管理页消费 subscriptions。管理页由 sync.authenticated 整页分支控制。初次构建可能有事件缓存却没有有效会话，会话切换又另有清缓存逻辑。已登录时新增表单在前，订阅非空才渲染“已订阅日历”。服务端返回子日历 `calendars[]`，Flutter 只保留父级字段，事件则单独带 calendarName。可以解释父订阅下缺少“工作”“家庭”等名称，尚不能证明用户的全部父订阅丢失。

**按实际分支修复**

| 观察结果 | 先核对 | 修复方向 |
| --- | --- | --- |
| 只看到登录提示 | 区分断网、未登录、401、切号及缓存归属 | 可确认归属且会话允许时显示只读缓存，失效或归属不明时隔离并明确提示 |
| 能取到父项，首屏只有表单 | 对照 Provider 条数和滚动后列表 | 列表或状态优先，新增移入单独入口 |
| 父项可见，具体日历名称缺失 | 核对订阅下的 calendars、事件的 subscriptionId 与 calendarId | 补 DTO、解析、缓存和子项展示，保留禁用及无事件日历 |
| 父项为空，事件非空 | 区分合法空数组、缺字段、错误类型、过滤无 ID 项、旧缓存及服务端差异 | 非法响应明确报错并保留有效缓存，不把事件名称拼成可删除订阅 |
| 列表成功，事件请求失败 | 当前逻辑等待两次成功才发布列表，刷新异常可能只写入状态 | 分开反馈订阅写入、列表加载和事件刷新结果，保留下次重试入口 |

**数据与界面约束**

1. 在同一服务器、账号、工作区、请求代次下，比较 GET `/v1/external-calendars` 的父子项数与 GET `/v1/external-events` 的事件数，再查解析、缓存、Provider 与实际渲染。用合成 ID 比对关联。禁止记录令牌、原始响应、订阅 URL 和真实日程。不要清库或让用户重复订阅来验证。
2. 用 ListTile、ExpansionTile、SwitchListTile 等现成控件展示父订阅、子日历名称、只读或隐藏状态。首屏区分加载、合法空、失败、未登录及旧数据。保留现有启停、刷新、添加、删除确认和取消。新增成功而刷新失败应说明“已添加，刷新失败”，避免重复创建。
3. 若拆分列表与事件更新，保护事件覆盖区间的一致性，阻止旧代次回包覆盖新空间。退出登录、401、切号或切工作区不能泄露旧数据。若新增缓存字段或表，先补旧库迁移、事务回滚与重启测试。外部日历继续独立只读，不进入任务表、统计和同步日志。不要持久化凭据或带密钥的 URL。

**验收**　真实入口覆盖单个 ICS、一个 CalDAV 下两个不同名子日历、停用、已订阅但零事件、未登录、有效会话断网、首次加载、合法空数组、异常响应、分步失败和切号迟到回包。返回日视图核对同源事件。若仍无法复现全部父项消失，单列缺少的证据，不能仅凭子项修复关闭整个问题。

**代码与测试**　`lib/features/calendar/external_calendars_page.dart:82–120,205–273`、`lib/features/calendar/calendar_page.dart:220–240`、`lib/application/external_calendar_controller.dart:83–130,214–303`、`lib/data/sync/qinghui_sync_client.dart:444–466,502–535`、`lib/data/repositories/external_calendar_repository.dart:19–39,104–133`、`lib/domain/models/external_event.dart:55`。对照 `server/internal/httpapi/external.go:22–38,348–371`、`K/ExternalCalendarScreen.kt:135–202,409–441`。

**测试入口**　复用 `test/calendar_timeline_test.dart:92–140` 的合成事件，增加从“我的”进入订阅页的跨页测试。扩展 `test/sync_client_test.dart:219`、`test/external_calendar_controller_test.dart:277–338`、`test/external_calendar_repository_test.dart`，验证页面、控制器和缓存三层。

## 06　重新打开应用后，日历默认选中今天

**用户新要求**　在日历选了明年 1 月的日期，退出应用再打开，第一次进入日历应显示设备当地今天。原版 Android 和 Flutter 都会恢复上次日期，此处按用户新要求改变行为。

| 进入方式 | 期望选中日期 |
| --- | --- |
| 普通冷启动，上次在日历 | 当地今天 |
| 冷启动先到任务，跨午夜才第一次点日历 | 首次进入时的当地今天 |
| 同一次使用切 Tab、设置返回或短暂回前台 | 保留正在查看的日期 |
| 卡片、快捷操作或原生命令明确指定日期 | 指定日期和指定视图优先，后续回调不覆盖 |

**实施**　这里将“退出后重新打开”按新应用会话处理，保留用户短暂切后台时的位置。停止把 `calendar.selected_date` 作为普通启动输入，兼容已有旧值。日期与显示偏好分开，避免 build 中反复持久化临时浏览位置。保留启动 Tab、calendar.mode、calendar.month_style、calendar.week_grid 和筛选条件。

AppShell 使用 IndexedStack，可能提前挂载未展示的日历。将普通初始化限定在本次会话首次实际进入，处理 calendarFocusProvider 明确跳转的优先级。一次同步选中日期、可见月份、周或日标题、展开状态、事件查询区间和 calendarSelectedDateProvider。检查日历新增任务默认日期，防止首帧闪过旧月份。不要在每次切 Tab 或 resumed 时强制回今天。

**验收**　固定本地日期为 2026-12-23，预置旧值 2027-01-15。销毁旧组件树与 Provider 容器，复用同一偏好重建，断言选中 12 月 23 日且新增任务默认同日。选未来日期后同次切走切回仍保留，再冷启动回今天。另测跨年跨午夜、模式与筛选保留、周列表以及明确日期跳转。

**旧测试处理**　现有“日历选中日期、模式与周显示在重启后恢复”明确要求恢复旧日期。其二次 _pumpApp 可能沿用旧 State。先按新要求改写冲突的日期预期并看到失败，保留原模式、月历样式、周列表和真实导航断言。不得删除、跳过或放宽整条测试。

**代码与测试**　`lib/features/calendar/calendar_page.dart:108–130,170–190,220–240,281–290`、`lib/features/calendar/calendar_navigation.dart:7–15`、`lib/app/app_shell.dart:171–178,203–205`、`lib/app/qinghui_app.dart:173–190,251–261`、`lib/application/navigation_controller.dart:62–86,441–485`、`test/filter_persistence_test.dart:21–46,353–409`。对照 `K/TaskUiStateStore.kt:92–96,132`。

## A　组件选型与自建边界

**固定顺序**　先查 Flutter SDK 和项目已引入的依赖，再看成熟开源库。能用主题、参数和既有组件组合完成就直接用。自建前记录评估过的方案、不可满足的具体必要能力以及验证办法。不要仅为了统一调用格式给每个基础组件再套一层 Qh。旧的通用封装随页面变更逐步减少，保留必要的外观偏好、业务状态及无障碍处理。

| 场景 | 默认选择 | 何时考虑其他方案 |
| --- | --- | --- |
| 全局外观、页头、基础控件 | Material 3、ThemeData、AppBar、Checkbox、SegmentedButton | 品牌语义使用现有 token，成熟组件的默认形状和动画可保留 |
| 菜单、列表、弹层 | showMenu、MenuAnchor、ListTile、showModalBottomSheet | 多步骤弹层考虑 Wolt Modal Sheet，复杂选择才考虑 dropdown_button2 |
| 底栏和页面转场 | NavigationBar、go_router、SlideTransition | 现成能力确有缺口时局部适配，避免增加全局路由系统 |
| 任务滑动 | 单一操作用 Dismissible，多操作评估 flutter_slidable | 检查与抽屉、拖动及撤销冲突，始终保留非手势入口 |
| 日历 | 简单选日先用 CalendarDatePicker，月历可试 table_calendar，时间轴可试 calendar_view | 必须保留跨天、重叠、农历、节假日、外部日程、展开与拖动规则 |
| 设置列表与空态 | 优先 Flutter 标准列表组件 | 确实减少维护量时按整页试用 TDesign 的 TCellGroup、TCell、TEmpty |

**成熟度判定**　看维护记录、升级破坏性、中文与大字号、键盘和读屏、三端构建、依赖体积、许可证及维护成本。下载量或 UI 演示不能替代项目验证。使用现有 `lib/design/material.dart` 作为兼容入口，避免混用两份 Material 类型。保留一套品牌主题来源，不新增第二套跨端通用组件库。

**TDesign 的最终定位**　1.1.2 是备选。上轮单独解析引入了含自身在内的 18 个包，包含 image_picker。测试样例的 TTabBar 选中语义仍需补验。TNavBar 默认限制标题字号到 1.34 倍，[更新日志](https://pub.dev/packages/tdesign_flutter/changelog) 预告 1.2.0 计划要求 Flutter 3.50。若试点，固定已验证版本，核对插件注册、授权范围、外观与无障碍收益，试点失败可以撤下。

## B　现成组件的实测证据

**独立 Widget 试验**　官方 Flutter 3.50.3 与鸿蒙 CPF Flutter 3.44.9 各跑 16 项主机探针。每套比较 3 种底栏和 5 种菜单，分别使用 100% 和 200% 字号。共 32 项执行完成，包含故意保留问题的对照组。使用临时工程与测试字体，视口 360 × 800，设备像素比 1。按钮右边为 352，底边为 88。下表为菜单表面的逻辑坐标。

| 菜单方案 | 100% 右边 | 200% 右边 | 观测 |
| --- | --- | --- | --- |
| MenuAnchor 固定左移 188 | 246.5 | 308.5 | 随菜单宽度漂移 |
| MenuAnchor 无偏移 | 360 | 360 | 贴屏边，与触控框差 8 |
| PopupMenuButton 设为 under | 352 | 352 | 右边对齐，样例顶部为 80 |
| showMenu 配 positionBuilder | 352 | 352 | 右边对齐，顶部为 92，间隔 4 |

showMenu 样例对两行内容做过几何断言，未覆盖完整二级返回链。TDesign 气泡仅验证文字可见和右界，未测同类表面坐标，故不并入上表。

**底栏中间帧**　从第一项切到第五项后推进 50 ms。默认 NavigationBar 旧项与新项指示器动画值为 0.90 和 0.10。禁用切换动画后为 0 和 1，检测到一个选中语义。数值表示动画进度，不等于像素亮度。TDesign 样例选中图标只有一个，但图标对应语义节点为 Tristate.none。

**包版本验证**　基于对应项目锁文件，逐包在临时目录试算依赖并导入公共入口和代表性类型，编译 Dart Kernel。10 个包的 12 个版本都能解析依赖，官方 SDK 通过 12 个，CPF 通过 7 个。仅供选型，不能作为批量安装清单。

| 候选版本 | 官方 | CPF | 主许可 | 用途或风险 |
| --- | --- | --- | --- | --- |
| [tdesign_flutter 1.1.2](https://pub.dev/packages/tdesign_flutter/versions/1.1.2) | 通过 | 通过 | MIT | 可试设置行和空态，暂不全站引入 |
| [forui 0.25.0](https://pub.dev/packages/forui/versions/0.25.0) | 通过 | 失败 | MIT / OFL | 平台枚举未覆盖，暂缓 |
| [shadcn_ui 0.59.0](https://pub.dev/packages/shadcn_ui/versions/0.59.0) | 通过 | 失败 | MIT | 平台枚举未覆盖，暂缓 |
| [flex_color_scheme 8.4.0](https://pub.dev/packages/flex_color_scheme/versions/8.4.0) | 通过 | 失败 | BSD-3 | 主题包的 flex_adaptive.dart:399 等处失败 |
| [flutter_slidable 4.0.3](https://pub.dev/packages/flutter_slidable/versions/4.0.3) | 通过 | 通过 | MIT | 多操作滑动行，先测与抽屉手势冲突 |
| [wolt_modal_sheet 0.11.0](https://pub.dev/packages/wolt_modal_sheet/versions/0.11.0) | 通过 | 通过 | MIT | 多步骤弹层，普通弹层继续用 SDK |
| [wolt_modal_sheet 0.12.0](https://pub.dev/packages/wolt_modal_sheet/versions/0.12.0) | 通过 | 失败 | MIT | 传递依赖 material_ui 编译失败 |
| [table_calendar 3.2.1](https://pub.dev/packages/table_calendar/versions/3.2.1) | 通过 | 通过 | Apache-2.0 | 紧凑月历或选日，不覆盖完整日程视图 |
| [calendar_view 2.0.0](https://pub.dev/packages/calendar_view/versions/2.0.0) | 通过 | 通过 | MIT | 月、周、日时间轴候选，先测重叠与跨天 |
| [dropdown_button2 3.1.0](https://pub.dev/packages/dropdown_button2/versions/3.1.0) | 通过 | 通过 | MIT | 复杂下拉选择，三点操作菜单优先用 SDK |
| [animations 2.2.0](https://pub.dev/packages/animations/versions/2.2.0) | 通过 | 通过 | BSD-3 | 预制动效备选，当前转场问题无需先引入 |
| [animations 3.0.0](https://pub.dev/packages/animations/versions/3.0.0) | 通过 | 失败 | BSD-3 | 传递依赖 material_ui 编译失败 |

[Wolt 的说明](https://pub.dev/packages/wolt_modal_sheet/changelog) 建议沿用 SDK 内置 Material 的应用保留 0.11.x。本项目上轮 Wolt 0.12.0 与 animations 3.0.0 在 CPF 解出 material_ui 1.2.0，随后在平台枚举分支编译失败。实际引入前核对所选版本、字体和传递依赖的许可。上述试验没有运行清辉应用，不能代替项目入口测试、完整构建和设备验收。

## C　鸿蒙升级路径与风险

**允许升级，独立验证。** 以下为 2026-12-23 核对的发行状态。实施时重新查远端正式标签和锁定提交，不能永久把 3.44.9 当作上限。项目规则要求正式基线使用 CPF 稳定标签。不要在现有 SDK 上直接运行全局升级。

- **已用基线**　Android/iOS 使用官方 Flutter 3.50.3 与 Dart 3.14.3。鸿蒙使用 [CPF](https://gitcode.com/CPF-Flutter/flutter_flutter/tags) 3.44.9+ohos-1.0.0，提交 fda3a43c，Dart 3.12.2。调研时它是已核对的最新 CPF 正式标签。
- **下一候选**　[CPF 3.47.9 Beta](https://raw.gitcode.com/CPF-Flutter/flutter_flutter/raw/f536f956d3cf61404aa9191ea5fedb111f47b66f/CHANGELOG_OHOS.md) 可隔离验证新版依赖，包含 intl 0.20.3 的可用性。当前 CPF 的 intl 0.20.2 与 [table_calendar 3.3.0](https://pub.dev/api/packages/table_calendar/versions/3.3.0) 的要求存在冲突。
- **后续方向**　[CPF 3.50.0 预览版](https://raw.gitcode.com/CPF-Flutter/flutter_flutter/raw/6a06546f5753d1f8f8e30b7d59e3a8a376b5e0a9/CHANGELOG_OHOS.md) 有鸿蒙适配的 material_ui 模板，现有项目不会自动继承。[OH-Flutter](https://gitcode.com/oh-flutter/flutter_flutter) 有 3.50.0+ohos-1.4.3 标签，属于另一发行方，涉及切换引擎与插件来源，不直接替换正式基线。

**升版本仍需验证**　已查 [CPF 3.47.9](https://raw.gitcode.com/CPF-Flutter/flutter_flutter/raw/f536f956d3cf61404aa9191ea5fedb111f47b66f/packages/flutter/lib/src/foundation/platform.dart) 和 [CPF 3.50.0](https://raw.gitcode.com/CPF-Flutter/flutter_flutter/raw/6a06546f5753d1f8f8e30b7d59e3a8a376b5e0a9/packages/flutter/lib/src/foundation/platform.dart) 都保留 TargetPlatform.ohos。Forui 0.28.1、shadcn_ui 0.61.2、FlexColorScheme 9.0.0 的发布源码仍有只枚举上游平台的 switch。模板引用的 [CPF 适配包快照](https://raw.gitcode.com/CPF-Flutter/flutter_packages/raw/2be094dd03fff4f68ab8da5243731df8ea7cd8d1/packages/material_ui/pubspec.yaml) 为 1.9.0，[shadcn_ui 0.61.2](https://pub.dev/api/packages/shadcn_ui/versions/0.61.2) 要求 ^1.11.1。这些是源码与依赖检查，未在预览 SDK 上实编。

**独立升级任务**　平行安装候选 SDK 并保留已知可用版本。检查双锁、平台分支、Material 类型、WebView、SQLite、提醒、卡片与外观偏好，再跑全套测试及未签名 HAP 构建。正式采纳时同步核对 `docs/adr/0002-dual-flutter-toolchain.md`、`scripts/check-ohos.sh`、CI、锁文件与回退方案。不要绕过版本检查、改 Pub 缓存或为迁移删除测试。

## D　执行与交付检查表

1. **工作区**　先读 AGENTS.md，核对 `pwd`、`git status --short --branch`、`git worktree list`。复用合规独立树，或从最新 main 用 `python3 tools/agent_worktree.py start "fix/flutter-experience"` 创建，然后在新树执行 `python3 tools/agent_worktree.py check`。不覆盖已有修改，不直接在 main 实现。
2. **契约**　按范围加载 qinghui-flutter-implementation、qinghui-ui-parity。核对 `design/README.md`、`docs/UI_PARITY.md`、`design/parity/presentations.json`、`design/parity/actions.json` 和受影响的 Android 生产入口。落实用户的新视觉优先级时，同步修订仍要求强制复刻旧视觉的规则与项目 UI 技能，保留数据、无障碍和回归约束。必要品牌值从 `design/tokens.json` 或生成物读取，禁止手改生成文件。
3. **先写失败用例**　高风险数据与交互回归先从实际入口证明失败，保留同一用例直至通过。测试覆盖深浅色、200% 字号、窄屏、安全区、键盘、触控、系统返回、焦点、读屏、加载、空态和失败。动画必须检查中间帧。数据变更补迁移、崩溃恢复、重复响应、冲突和账号隔离等适用场景。
4. **验证**　先跑针对性测试，再跑 `./scripts/check.sh`。双工具链检查使用 `FLUTTER_OHOS=<cpf>/bin/flutter OHOS_COMMAND_LINE_TOOLS=<tools> ./scripts/check-ohos.sh`，未签名 HAP 使用同样变量运行 `./scripts/build-ohos.sh`。按影响补 Android/iOS 构建，iOS 构建前先 pod install。若新增依赖，重新生成并验证 `pubspec.lock` 与 `pubspec.lock.ohos`。
5. **审查与提交**　功能批次完成时加载 qinghui-review-gate，大改动安排独立只读审查，先关闭 P0/P1。每个独立变更形成一个逻辑提交，采用 Conventional Commits。不推送、不改写已有提交，不提交截图、个人数据、凭据或构建产物。
6. **交付证据**　在 `docs/MIGRATION_STATUS.md` 分开记录源码、自动测试、构建与设备结果。未经用户明确授权不启动真机、模拟器，不安装、不截图。没有设备证据的项目保留“待设备验收”。对无法复现的分支写明已排除条件、剩余假设和下一步验证方式。

**最终回复模板**　逐项列出编号、复现结论、所做修改、对应测试、结果与提交。另列新增依赖及理由、完整检查与构建结果、仍需设备验证的内容。不要以本报告中的独立试验替代修复后的项目验证。
