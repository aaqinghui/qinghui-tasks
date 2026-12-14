# Android Qh 组件基线与欠账

Android 快速录入、排期、检查项、快捷操作、任务筛选、日历与矩阵筛选和重复设置统一进入 `QhBottomFormHost`。调用方提供面板高度、遮罩和点击空白的处理。任务与日历筛选保留空白处不关闭，重复设置允许空白处返回上一层。居中确认与表单继续用 `QhAlertDialog`。月历和排期的共享决定位于 `interaction/QhInteractionRules.kt`，从[双端界面基础](../UI_FOUNDATION.md)查规则与走查入口。

更新时间：2026-12-07

[全局外观 v2 的生产入口、控件与布局盘点](APPEARANCE_V2.md)

新增和调整控件时，先读[项目的文案、层级与弹出操作规范](../DESIGN.md#ui-copy-and-interaction)。具体到任务工具栏、编辑选单、空筛选与每周回顾，实际入口和控件名见[安卓 1.4.5 页面说明](APPEARANCE_V2.md#安卓-145-的页面与控件)。

安卓 1.5 复用 `SettingsHome`、单选色样和矩阵任务卡的规则见[我的与设置](APPEARANCE_V2.md#安卓-15-的个人设置)。共享设计手册第 2 页讲矩阵，第 7 页讲设置与外观。

## 助手消息与 Markdown

助手页复用 `AgentPage.kt` 的消息容器；assistant 正文由 `QhMarkdown.kt` 按块渲染隐藏 Runtime 生成的 `v:1` AST。块级组件为标题、段落、列表、引用、代码块、表格和分隔线；行内用 `AnnotatedString` 承接粗体、斜体、删除线、行内代码和链接。

- 代码块和表格放在各自的横向滚动容器内，列宽固定，长内容不挤压气泡。
- 图片只显示 alt，不加载网络图片；HTML 作为文本；链接只打开 `http`/`https`/`mailto`，点击前再次校验。
- 消息底部不再提供常驻复制按钮；长按用户或 assistant 气泡打开窗口级 `QhContextMenu` 底部操作表，提供复制文本、复制 Markdown（仅 assistant）和选择文本。选择文本后正文才进入 `SelectionContainer`，再次长按文字选择；代码块保留自己的复制按钮。
- 等待首包时在消息列表尾部显示 `QhAgentTypingIndicator`：发送后延迟 150ms 出现，三点循环，减少动态效果时静止。
- 输入区使用 `AgentComposer`：思考程度入口为 `QhAgentThinkingChip` 紧凑胶囊，发送为 40dp、停止为 36dp 的紧凑控件，辅助控件字号固定；200% 下不撑高输入区。
- 顶栏模型名由 `QhAgentModelMenu` 承担：搜索、提供商分组、当前勾选和“助手设置”入口；窄屏走底部面板，宽屏走锚定菜单。顶栏和菜单内的模型名单行、字号固定，不随系统字体缩放，避免截断或换行。
- 助手消息内使用 `AgentThinkingRow` 显示思考过程（默认折叠）和 `AgentToolCallRow` 显示工具状态、输入/结果摘要与详情；工具结果带任务时内嵌业务卡。`current_time` 等只读工具由共享 Runtime 在调用时刻执行，不进入原生审批；读取结果按同一工具行显示摘要。
- 任务工具通过 `AgentToolExecutor`/`TaskDatabaseAgentToolStore` 读写清单项、父任务、看板状态和手动排序；`task_list` 关键词同时匹配 URL、清单项标题、标签名、清单名、分类名和看板状态值。校验失败返回稳定中文 code，不在 `AgentToolCallRow` 另写规则。
- 写工具由 `AgentApprovalSheet` 以底部面板请求审批，主视图不显示 operationId/taskId，原始参数收进“详情”；删除在面板内继续后二次确认。
- 空态提示词使用 `QhAgentPromptChip`；点击把内容填入或追加到输入框。
- 历史、助手设置、提供商、自定义提示词、自定义系统提示词和工具管理分别是覆盖底栏的真实整屏页，共用 `design/QhAssistantPage.kt` 作为页根，不使用 Dialog 或蒙层：`AgentHistoryPage.kt`、`AgentAssistantSettingsPage.kt`、`AgentProviderSettingsPage.kt`、`AgentPromptPages.kt`、`AgentSystemPromptPage.kt`、`AgentToolSettingsPage.kt`。助手设置的提供商页只列用户已添加条目，支持启用开关和新增；每个条目独立保存协议、地址、Key 和模型。模型页只显示手动添加的模型，刷新先确认再请求 Runtime；工具关闭时 `HostBridge.callTool` 返回 `TOOL_DISABLED`。
- `AgentConversationViewport.kt` 保留会话列表。会话根布局消费 IME inset，列表根据实际可见高度贴底或保留历史阅读位置。子页返回复用列表实例、滚动位置及草稿。跟随状态读取 [助手共同契约](../AGENT_PAGE_UX.md#34-输入区)。
- 流式解析由 Runtime 每 120ms 合批，页面只替换变化的 Markdown 状态；生成结束后 Runtime 再做完整解析。

## 任务详情、今天页与开关

任务列表、矩阵、搜索和日历共用 `QhTaskEditor`。打开已有任务进入阅读面板。短任务按内容取高，长任务的初始高度上限约为可用屏高的 78%。`QhTaskDetailSheet` 负责从底部滑入、上滑或点把手展开和系统栏避让。文字与既有待办在同一条纵向滚动区域内。点标题或正文，`QhTaskDetailText` 才切为可输入字段并定位光标。新建任务从主加号、桌面快捷入口和「新任务」直接进入编辑创建态；`QuickAddDialog` 只承接分享文字等外部快速捕获。详情里改动日期、标签或完成状态也会显示保存操作，退出时可继续编辑或放弃草稿。[设计手册第 9 页](../../design/ui-guide.html#p9)

今天页在日期和待完成数量旁放置「安排今天」，通过右上角更多菜单进入「每周回顾」。筛选器管理与外观设置共用 `QhSwitch`。品牌色开启轨道配白色圆点，过浅的自定义色会调深，关闭状态用中性轨道与反向圆点位置。最低点击区域为 48dp。

已有任务从把手或正文起拖时，`QhTaskDetailSheet` 用实测的半屏高度和当前可用全屏高度作为两个端点。越过系统的触摸识别距离后，每次纵向位移直接改变面板高度。手指停住时保持位置，反向拖动时沿原路返回。松手后只补完剩余距离，系统取消手势则退回半屏。全屏阅读时由正文接管纵向滚动，点文字才进入编辑。

回归用例 `detailSheetTracksTheHeldPointerAndReversesBeforeRelease` 在同一次按下期间依次检查上移、停住、回拖，再检查取消和短拉松手。签名包还从正常入口分别验证短任务把手和长任务正文。详见[安卓设备记录](../archive/android/DEVICE_ACCEPTANCE.md#detail-sheet-drag-34)。

## 编辑中的光标与可见正文

任务详情和快速录入都由 `QhInputSheetWindow` 设定输入窗口，外层 `qhInputSheetViewport` 接收一次键盘高度。快速录入随键盘托起整个面板。长正文还需要保证点中的那一行在固定工具栏上方。

1. 1.7.3 在字段里用 `LaunchedEffect(caret, viewportHeight)` 反复调用 `bringIntoView`。键盘先缩短正文，再由滚动动画追赶新的目标。旧测试在最终位置可见时就通过，因此漏掉了停顿后的第二次移动。
2. `QhCaretDocument` 是可滚动长表单的共同入口。字段只报告焦点、选区和行框，文档在自己的内容坐标系定位行框。当键盘、工具栏或可用高度变化，文档在摆放子项前直接修正本次所需的滚动距离。正在编辑的行交给文档定位，普通控件继续用平台的焦点滚动。手动阅读时保留滚动位置。
3. 仅修正光标滚动还会留下另一段移动。点半屏正文时，旧面板立即启动全屏动画，保存栏也先占位；键盘开始移动时又需要调整正文。`qhImeReveal` 使用系统输入法的实际高度和终点驱动面板顶缘与新增保存栏。点击后等待软件键盘出现的这段时间保持阅读几何位置。已展开的面板保持全屏，外接键盘可以直接编辑。
4. 从已有任务的半屏或全屏，点击靠下的一行。依次检查键盘尚未移动、上升途中、停止后和键入第一个字符的状态。输入应落在点中的行。检验键盘已经停住时，用未闪动的相邻文字对照位置。[手册第 9 页](../../design/ui-guide.html#p9)

## 设置父子页的导航组件

设置的外观、底栏页面、月视图显示、已完成任务和外部日历订阅在 `SettingsNavigationState.childPage` 登记为整屏子页，来源为设置或「我的」。`SettingsShellHost` 持有 `QhChildPageMotion`，将实际父页交给 `qhChildPageParent`、子页交给 `QhChildPageHost`。父页和新页按整屏宽度首尾相接移动：push 时父页退到 `-1×宽`，子页从 `+1×宽` 进入；pop 反向。`QhChildPageMotion.open` 会标记这次重新入场，宿主在动画前把残留 progress 归零。「我的」来源即使导航栈已清空，只要子页仍在退场就继续保留宿主，直到 `settle(0)` 和 `finishReturn()` 完成。增加同类入口时在目的地表登记页面，用宿主提供的返回动作关闭。页面自身渲染内容。同步与备份、关于等弹窗沿用独立层级。[共享导航规范](../DESIGN.md#navigation-motion)

两个画面复用同一个进度。LTR 时子页的横向位置为屏宽乘以（1 − 进度），来源页为负一屏宽乘以进度，RTL 镜像。宿主保留来源页的实际组合与列表位置，子页在退出动画结束时释放。系统边缘手势按返回进度更新，取消时保留原子页，完成后返回一次。顶栏按钮和普通系统返回走同一条路径。归档、表单保存及子页上层弹窗优先处理返回。成功返回后，焦点交回原入口。

`PageTransition` 不得再维护第二份 `retained` 状态；子页是否已经退场只由 `QhChildPageHost` 判断。否则视觉上已返回主页的透明子页仍可能继续拦截抽屉和列表手势。

`ShellPageLayers` 登记完成后，上层页面的进度才会推动它的直接来源。任何刚挂载的 `PageTransition` 子页都先按自己的进度放在屏外；完成登记后，由它推动直接来源。设置子页、管理、归档、最近删除、安排今天、周回顾和模板浏览都经过这条时序，LTR 与 RTL 首帧同样成立。JVM 回归直接使用生产 `PageTransition`，避免只测试修饰器而漏掉接线。

`QhChildPageHost` 的 `backgroundColor` 在整屏子页第一帧铺满不透明画布。设置入口必须在开始位移前提供该底色，不能等子页内容首次组合后再补背景；父页、子页仍只使用同一个 `QhChildPageMotion.progress`。

### 搜索范围和编辑排期

任务、日历和矩阵在来源页头挂载同一个 `SearchInputAndScope`。输入框和范围控件读取 `search` 页面的外观设置。切换范围时保留位置、焦点和底部导航。「全部清单」在正文使用 `WorkspaceSearchResults`，从结果进入清单或标签时保存原查询、范围和列表位置。侧栏的搜索入口沿用当前主分区。

`QhTaskEditor` 和快速录入调用 `QuickDateTimeSheet`，共享时点、跨日区间、全天、重复和首个提醒。面板关闭时丢弃未应用的排期，勾选写入编辑草稿。任务的独立截止日、多次提醒和已有关联可在「更多属性」维护，普通任务仅显示分类、截止日和提醒。已有任务调整首个提醒时保留其他提醒及旧记录附带的信息。[手册第 3 页](../../design/ui-guide.html#p3) · [第 9 页](../../design/ui-guide.html#p9)

### 侧栏与旧版全屏入口

侧栏一次点选使用与整屏子页一致的曲线和 260 ms 令牌。今天、未来 7 天、收集箱、所有任务、清单、分类和保存的筛选器都是任务主页。点选后替换当前主页，系统返回直接交给手机桌面。从「历史记录」打开已完成或最近删除，工具页的顶栏和系统返回都回到原主页。设置里的外观先退回设置。

`TaskUiStateStore` 保存最近一次任务主页、清单或筛选器标识以及筛选条件。管理页试看的结果、全局搜索跳转和历史记录保留其来源。加载清单目录后再核对标识，移除后台后也能恢复自建清单。旧记录若同时含有「今天」和保存的清单筛选器，按原来显示的任务页清理残留条件。首次使用从今天开始，原主页的清单、分类或保存的筛选器被删除时回到所有任务。

管理、归档、回收站、安排今天、周回顾和模板浏览的全屏过渡复用 `PageTransition`。菜单、底部面板、底栏和日期分页继续按其操作关系呈现。[手册第 10 页](../../design/ui-guide.html#p10)

新建清单或分类只更新管理目录。用户从侧栏点选该项目后，主壳才记录这次主页选择。

## 1. 单一来源

- 颜色、间距、圆角、控件尺寸和动效：`design/tokens.json`。
- 三端组件顺序、变体与状态：`design/parity/components.json`。
- Gallery 固定测试文案：`design/parity/gallery-data.json`。
- 页面金标共享任务、项目、分类和标签：`design/parity/fixtures.json`。
- 体验一致性裁决：`docs/adr/0001-native-qh-component-parity.md`。
- 产品界面和组件示意见 [界面设计手册](../../design/ui-guide.html)。
- Android 实现：`app/src/main/java/com/qinghui/tasks/design/`。

页面层可以使用 Compose 布局、滚动、输入、手势、无障碍和导航原语，以及
`Scaffold`、`Surface`、`Text`；品牌按钮、选择、输入、弹层、任务行、图标和
反馈必须来自 `Qh*`。

## 2. Debug-only Gallery

- 入口：`com.qinghui.tasks/.QhGalleryActivity`。
- 注册：仅 `app/src/debug/AndroidManifest.xml`。
- 数据：`app/src/debug/assets/qh_gallery_data.json`，与共享
  `design/parity/gallery-data.json` 字节一致。
- 顺序：基础按钮和菜单 → 选择控件 → 输入 → 导航 → 反馈 → 业务组件 → 日期/时间。
- 支持应用内浅色/深色切换，也跟随系统深色模式冷启动。
- 「QhMenu」示例可切换清辉蓝、海松青与 200% 字号，展示可执行与禁用操作、排序当前值、
  二级菜单与选中态。示例与页面使用同一个组件。

设备命令：

```bash
adb -s emulator-5556 install -r app/build/outputs/apk/debug/app-debug.apk
adb -s emulator-5556 shell am start -W -n com.qinghui.tasks/.QhGalleryActivity
```

## 3. 已完成组件

| 组件 | Android 实现 | 已覆盖状态 / 说明 |
| --- | --- | --- |
| `QhButton` | `QhButtons.kt` | primary 实心、secondary 品牌浅底，支持 danger、loading、pressed、disabled。统一 labelLarge，loading 保留内容宽度 |
| `QhTextButton` | `QhButtons.kt` | default、danger、pressed、disabled；统一 labelLarge |
| `QhIconButton` | `QhButtons.kt` | default、pressed、disabled，48dp 触控区 |
| `QhMenu` | `QhMenu.kt`、`QhMenus.kt` | 锚定菜单与底部操作表，操作、当前值、选中、禁用与二级菜单，行最小 48dp，文字可换行 |
| `QhFloatingActionButton` | `QhButtons.kt` | default、pressed、disabled，56dp |
| `QhChip` | `QhChip.kt` | filter、category、priority、singleChoice。singleChoice 未选项透明，可见高度 36、触控高度 48，有选中勾；支持前置色样，可换行 |
| `QhTaskCheckbox` | `QhTaskCheckbox.kt` | unchecked、checked、indeterminate、disabled、pressed；`animateCompletion` 开启任务完成填充动画，`busy` 用于完成停留期 |
| `QhCheckbox` | `QhSelection.kt` | unchecked、checked、indeterminate、disabled |
| `QhSwitch` | `QhSelection.kt` | off、on、disabled |
| `QhRadioButton` | `QhSelection.kt` | unchecked、checked、disabled |
| `QhTextField` | `QhInput.kt` | 单行、多行、focus、error、disabled |
| `QhTopAppBar` | `QhTopAppBar.kt` | root、detail、search 槽位，可控制状态栏 inset |
| `QhBottomBar` | `QhBottomBar.kt` | 2–5 项、选中、按压，可控制导航栏 inset |
| `QhDrawer` | `QhDrawer.kt` | 品牌区、分类快捷卡、路线、筛选器、清单和可移动偏好与管理区块 |
| `QhSettingsSectionTitle` / `QhSettingsSurface` / `QhSettingsIconTile` / `QhSettingsActionRow` | `QhSettings.kt` | 设置首页和子页共用的分区标题、设置卡、图标底和入口行；首页两组入口读取 `QhInteractionRules.settingsShortcutGridColumns`，当前为 3 列 |
| `QhSettingsChoiceGrid` | `QhSettingsChoiceGrid.kt` | 设置中的等权单选网格；单行 `singleChoice`，未选项透明，可见高 36、触控高 48；可选前置品牌色样 |
| `QhPageHeader` | `QhPageHeader.kt` | 状态栏底色、顶部栏外壳和底部分隔线；页面只填槽位 |
| `QhIcon` | `QhIcon.kt` | 统一默认 24dp、可覆盖尺寸、`LocalContentColor` tint 和 contentDescription |
| `QhIcons` | `QhIcons.kt` | 49 个统一 SVG 语义图标，无临时 Material 映射 |
| `QhDialog` | `QhDialogs.kt` | `QhAlertDialog`，info/confirm/danger 内容由槽位组合 |
| `QhSheet` / `QhSheetHandle` | `QhFeedback.kt` | 共享圆角、sheet 阴影；自定义面板使用 36×4 的居中 `QhSheetHandle` 与主题 Line 色 |
| `QhSnackbar` | `QhFeedback.kt` | message、action；主题 Surface、描边和品牌动作色；完成撤销 1.5 秒 |
| `QhProgress` | `QhProgress.kt` / `QhFeedback.kt` | circular、linear determinate、indeterminate |
| `QhSpinner` | `QhProgress.kt` | 直径、描边、扫过角度和周期读取 `interaction-rules.json` 生成常量；不自绘第二套规格，也不得直接使用 Material 默认进度环 |
| `QhPullToRefresh` | `QhPullToRefresh.kt` | 任务主页手动下拉同步；空列表可用；内容随下拉下移，32 高胶囊「同步中…」，阈值与阻尼来自共享交互规则；进度只在图层阶段读取；成功静默，失败主题提示；自动同步不显示 |
| `QhDivider` | `QhProgress.kt` | full、inset |
| `QhTaskRow` | `QhTaskRow.kt` | normal、selected、overdue、completed、child、external、completing；完成停留期保持行、顶部待办数和分区计数，禁止详情/快捷操作，随后收纳并显示撤销；无按压闪烁和长按震动 |
| `QhSectionHeader` | `QhTaskRow.kt` | normal、completed、expanded、collapsed、action |
| `QhMatrixQuadrant` | `QhMatrixQuadrant.kt` | 四象限卡片、独立滚动、左对齐任务卡和整卡详情入口。常态卡片用表面与色条分隔 |
| `QhCalendarMonthGrid` | `QhCalendarMonthGrid.kt` | 7 列日期格、分类圆点、任务标题条、`+N`、农历/节日与休班标记、日期点击和展开回调 |
| `QhCalendarAgenda` | `QhCalendarAgenda.kt` | 日/3 日/周时间轴、日期条、当前时间线和自动滚动、跨日任务、按起止时间占格的定时任务、空档创建和单次翻页 |
| `QhCalendarListView` | `QhCalendarList.kt` | 列表视图使用日期卡，日期与计数同组，包含只读外部日程，跨日任务按覆盖日期显示 |
| `CalendarFilterSheet` | `CalendarFilterSheet.kt` | 日历/矩阵共用底部筛选面板；内容自适应高度，大字号或长列表内部滚动；来源/分类、清单、标签、清除和应用由页面状态驱动 |
| `QhCalendarMonthPager` | `QhCalendarMonthPager.kt` | 跟手翻月、单次最多一月、可中断、扩展状态和返回恢复；与月份标题/前后按钮同步 |
| `QhCalendarMonthPage` | `QhCalendarMonthPage.kt` | 复用日期格/任务条的月页展开动画，不包含筛选或 Pager 状态 |
| `QhCalendarYearView` | `QhCalendarYearView.kt` | 3 列 × 4 行月份布局、缩略日期点、月计数、月份点击和选中日保留。常态月卡以表面色分隔 |
| `QhCalendarPageHeader` | `QhCalendarPageHeader.kt` | 抽屉、月份标题/副标题、前后月、搜索槽位和溢出菜单 |
| `QhCalendarOverflowMenu` | `QhCalendarOverflowMenu.kt` | 一级日期、搜索、筛选与当前视图，二级六种视图及适用的月历、周显示选项 |
| `QhCalendarSelectedDayTasks` | `QhCalendarSelectedDayTasks.kt` | 选中日标题、计数、添加/关闭、活动/已完成任务、空态和重复实例菜单 |
| `QhSyncSettings` | `QhSyncSettings.kt` | 清辉服务器入口、S3 入口、服务器自动同步、备份和冲突入口 |
| `QhSyncServerSettings` | `QhSyncSettings.kt` | 服务器地址、登录/注册、显示名称、密码显隐、会话状态、自动同步、错误和加载 |
| `QhS3Settings` | `QhSyncSettings.kt` | Endpoint、Bucket、对象路径、Region、Access Key、Secret 显隐、S3 自动同步、测试、保存和清除确认 |
| `QhSyncConflictDialog` | `QhSyncSettings.kt` | 手机/服务器冲突列表，保留本机、采用远端和取消 |
| `QhBackupMergeDialog` | `QhBackupMergeDialog.kt` | 导出时间、任务/分类/清单/看板/筛选器摘要，合并恢复和取消 |
| `QhManagementDialogs` | `QhManagementDialogs.kt` | 新建/编辑清单、新建/编辑分类、标签新建/重命名和通用确认弹窗 |
| `QhTaskEditor` | `QhTaskEditor.kt` | 主状态、脏检查、保存/删除/重复范围、主字段和工具区编排 |
| `QhTaskEditorTopBar` | `QhTaskEditorTopBar.kt` | 返回、清单、优先级、更多，以及高级页顶部栏；保存依外观布局移动到顶部或底部 |
| `QhTaskEditorAdvanced` | `QhTaskEditorAdvanced.kt` | 分类、父任务、结束时间、提醒、看板、链接、删除、标签和检查项编辑 |
| `QhTaskEditorPickers` | `QhTaskEditorPickers.kt` | 开始/结束日期、时间和提醒时间选择器组合 |
| `QhEmptyState` | `QhFeedback.kt` | 72 圆底、28 图标、titleMedium/bodyMedium；今天通用页不再自绘空态 |
| `QhDatePickerDialog` | `QhPickers.kt` | 全入口统一月历；跟手翻月且单次最多一月、年月快选、今天描边、可选快捷区和清除 |
| `QhTimePickerDialog` | `QhPickers.kt` | 时/分无限循环滚轮、多格惯性甩动后吸附整格、高亮行和 `HH:mm` 预览 |
| `QuickDateTimeSheet` | `QuickDateTimeSheet.kt` | 加号面板日期/时间段双页；共享月历与时间轮、时间点/范围、全天、提醒、重复和清除 |
| `QuickChecklistSheet` | `QuickChecklistSheet.kt` | 加号面板待办编辑；复用检查项编解码、勾选、删除、添加和清空 |

## 4. 第一批页面收口

以下页面不再直接导入 Material3 默认按钮、输入框、弹窗、菜单、选择控件或浮钮，
也不再直接导入 Material3 `Icon`；审计结果均为 0：

- `QuickAddDialog.kt`
- `QuickDateTimeSheet.kt`
- `QhTaskEditor.kt`
- `QhTaskEditorTopBar.kt`
- `QhTaskEditorAdvanced.kt`
- `QhTaskEditorPickers.kt`
- `TaskFilterUi.kt`
- `RepeatSettingsSheet.kt`
- `AppSettingsScreen.kt`
- `CompletedTasksArchiveScreen.kt`
- `ExternalCalendarScreen.kt`
- `MainActivity.kt` 的任务、矩阵、日历页头/抽屉及状态弹层

`QhTaskRow` 已从 `MainActivity.kt` 抽出，任务页、月历当天任务面板、日历日程列表、
任务页与日历的当前范围结果及已完成归档复用该组件。工作区搜索结果使用 `SearchResultRow`。
`QhDrawer` 已接管侧栏品牌皮肤，
`QhPageHeader` 已接管任务、矩阵、日历页头的状态栏底色和外层结构。页面仍保留
`Scaffold`、`Surface`、`Text` 等布局/语义原语，这是允许边界。

矩阵四象限已收口到 `QhMatrixQuadrant`，`MatrixBoard` 只负责分组和编排。
日程/简约月历的日期头、7 列日期格、任务条和 `+N` 已收口到
`QhCalendarMonthGrid` / `QhCalendarWeekRow` / `QhCalendarDayCell` / `LunarCalendar` /
`QhCalendarTaskMarks`。
月份 Pager、月页展开布局、筛选 Sheet 和年视图已分别收口到
`QhCalendarMonthPager`、`QhCalendarMonthPage`、`CalendarFilterSheet` 和
`QhCalendarYearView`；页头由 `QhCalendarPageHeader` / `QhCalendarOverflowMenu`
统一，选中日展开卡由 `QhCalendarSelectedDayTasks` 负责。页面只保留选中日期、
筛选状态、数据投影和回调。

### 顶栏菜单

`QhMenu` 在三点按钮旁使用现有 `QhDropdownMenu` 和菜单行。弹层共享页面的语义色、
组件圆角和字号。Compose Popup 负责从锚点定位和避让窗口边缘，菜单内容可滚动。
短菜单首选 `QhControl.menuWidth`（216dp），大字号按内容增宽至
`QhControl.menuMaxWidth`（304dp），同时受可用窗口宽度约束。
标签和值可换行，选中行使用品牌浅底、右侧勾和选中语义。按压加深选中底色，键盘
焦点边框可与选中底色同时显示，禁用行保持灰显和禁用语义。
系统返回依次退到一级和按钮，外部点击直接关闭。进入日期、排序、筛选或多选时，
焦点由对应面板或多选工具栏接管。

任务页以有效的清单排序状态填入当前值，继续复用日期、优先级、创建时间、标题和
手动排序选择。日历把视图与显示偏好交还原有页面状态维护。矩阵的漏斗直接打开日历
与矩阵共用的 `CalendarFilterSheet`，启用时同时显示强调底色、圆点和无障碍描述。
搜索状态只传给当前显示的页头，月份 Pager 继续使用原有手势启用状态。

同步设置与冲突处理 UI 位于 `QhSyncSettings.kt`，本地备份摘要弹窗位于
`QhBackupMergeDialog.kt`。页面只传服务器、S3 的初始值、
`syncing`/`syncStatus` 和回调；登录/退出、清辉/S3 同步、连接测试、
冲突解决、JSON 导入导出与合并写入由 `sync/SyncController.kt` 协调。
`sync/SyncPresentation.kt` 只保存同步 UI 状态、请求决策、错误映射和最终摘要，
不依赖 Android 或 Compose。
清单/分类/标签编辑和归档、删除确认已抽到 `QhManagementDialogs.kt`，
`WorkspaceManagementScreen` 与 `TaskFilterUi` 只负责状态和业务回调。

### 页面级组件契约

`QhCalendarAgenda` 接收 `selectedDate`、`CalendarViewMode`、任务列表和
`onSelectDate`、`onSwipeRange`、`onTaskClick`、`onAddSlot` 四类回调。
它只负责视图，不读取页面筛选器、数据库或 `MainActivity` 私有状态。

| 层级 | 最小结构 | 必须保留的状态 |
| --- | --- | --- |
| 外层 | `Surface` 背景、可选日期条、时间轴 | 当前选中日期、日/3 日/周模式 |
| 日期条 | 星期一至星期日、日期、任务圆点、选中底色 | selected、today、hasTasks |
| 时间轴 | 左侧小时标签列、横向日期列、纵向滚动 | 自动滚动位置、当前时间线 |
| 日期列 | 日期头、全天区、00–23 或 07–20 小时格 | 今天、跨日任务、空档 |
| 任务条 | 任务标题、优先级或外部日程色、点击详情 | normal、completed、external |
| 分页 | 日期条或单日时间轴横向拖动 | 达到阈值后只回调一次方向 |

外部日程的来源色只保存在 `ExternalEventOccurrence.calendarColor` 和运行期 `Task.externalCalendarColor` 中，不写回任务数据库。`asCalendarTask()` 带入该值后，月历任务条、选中日展开卡、列表任务行、日/三日/周时间轴、年视图和只读详情都从这一值取来源色；没有来源色时才回退到当前主题。订阅颜色 PATCH 成功后先在同一本机缓存事务重刷该订阅全部事件，再尝试网络刷新。全局任务搜索保持任务域边界，不把只读外部日程交给任务编辑宿主。

HarmonyOS 对齐时不要求复制 Compose 结构，但必须保留：当前时间线与附近自动定位、
任务点击、空档点击回传日期和整点时间、日期条/时间轴单次最多翻一页、浅深色和
200% 字体下增加行高且标题不横向截断。

`QhTaskEditor` 是完整页面级组件：父层只传入 `initialTask` 或固定初始值、分类/
清单/看板/父任务候选、默认字段和 `saving`，通过 `onSave` 取得
`QhTaskEditorResult`，通过 `onDelete`、`onDismiss` 和
`onProjectTagsChanged` 处理副作用。组件不读取 `MainActivity` 私有状态。

| 区域 | 最小结构 | 必须保留的状态 / 行为 |
| --- | --- | --- |
| 主顶部栏 | 返回、清单、优先级、更多 | 新建/编辑、saving |
| 主内容 | 完成、日期、时间、重复入口、标题、描述、检查项、标签 | dirty、completed、repeatEnabled |
| 底部工具 | 标签、待办入口 | 标签数、检查项数 |
| 高级顶部栏 | 返回、标题 | 单次重复实例显示“本次” |
| 底部操作 | 右侧“保存任务” | 新建/编辑/高级共用；saving 和标题为空时禁用，贴合 IME 与导航栏安全区 |
| 高级内容 | 分类、上级任务、结束日期/时间、提醒、看板、链接、删除 | 分类/清单候选、日期范围合法、提醒列表 |
| 确认层 | 删除、放弃修改、重复系列范围 | 删除系列、跳过本次、未保存修改 |

新建、普通编辑、重复系列、单个重复实例、saving、dirty、保存成功和保存失败都必须
有明确状态。HarmonyOS 可以采用自己的表单和选择器，但字段顺序、主/高级分区、
固定回调语义和 `56dp` 以上主触控区需要保持一致。

`QhTaskRow` 与 `QhSectionHeader` 是 Android 和 HarmonyOS 的共同基线：

- 任务行右侧是分类 badge，没有尾部 chevron，最小高度 56dp。
- 区段头为圆点、标题和灰色计数，不使用 check 图标或 count pill。
- 200% 字体下任务标题、备注和元信息允许换行，不靠横向挤压截断。

### QhSettings

- `SettingsHome.kt` 的快捷入口、`AppSettingsScreen.kt` 的设置选项、`AppearanceSettingsScreen.kt` 的自定义入口和 `AppearanceDraftPreview.kt` 的草稿分组统一使用 `design/QhSettings.kt`。
- `QhTaskEditorAdvanced.kt` 和 `WorkspaceManagementScreen.kt` 也复用同一组标题、卡片和入口行，不再从设置页面文件借用函数。
- 设置首页的“偏好设置”和“账号与数据”标题、全部入口名称、3 列计算均来自 `QhInteractionRules`。页面只保留 `SettingsDestination` 到共享路由键的映射。
- 设置卡中不新增 Android 页面没有的副标题或说明段。字段解释使用标题旁信息入口。

## 5. 仍需偿还

使用 `tools/qh_usage_audit.sh` 重复检查，当前结果：

- 页面层未封装的 Material3 视觉组件：`0`。
- 页面层直接导入 Material3 `Icon`：`0`，统一经 `QhIcon` / `QhIconButton`。
- 原生日期/时间选择器欠账：`0`。旧 `TaskEditorDialog` 已删除。
- 页面层直接 Material Icons 导入：`0`。
- 统一 SVG 图标：`49`，源文件在 `design/icons/svg/`。
- QhIcon 内部临时 Material 映射：`0`。
- 页面层 `MaterialTheme.colorScheme.*` 品牌取色：`0`。第一批页面已改用
  `Ink`、`Muted`、`MutedStrong`、`Blue`、`BlueSoft`、`Canvas`、
  `HighRed`、`RedSoft` 等语义 token。
- `MainActivity.kt` 已从 5324 行降至 **1805 行**，保留 Activity、主题、主壳编排、
  数据仓库接线、页面切换，以及快速添加/筛选/管理弹层和编辑器草稿状态；任务/
  矩阵/日历页内容已迁到 `TaskPage.kt`、`MatrixPage.kt`、`CalendarPage.kt`，
  投影和状态函数在对应的 `*PageState.kt`。
  本轮进一步把启动深链（`QinghuiLaunchEffects.kt`）、提醒权限
  （`QinghuiReminderAccess.kt`）、同步/账号生命周期（`QinghuiSyncLifecycle.kt`）、
  侧栏（`QinghuiDrawerSheet.kt`）和快捷操作/排序/删除弹层
  （`QinghuiShellDialogs.kt`）拆出应用壳。
- 主壳纯状态已迁到 `MainShellState.kt`：恢复任务页、主分区可见性、根分区、返回
  层级和“任务页回今天”的决策都不依赖 Compose，并由 `MainShellStateTest` 覆盖。
- 任务命令已收口到 `commands/TaskCommandPlanner.kt` 与
  `commands/TaskCommandCoordinator.kt`：完成、跳过、删除、顺延和保存的数据库、
  通知调度与失败返回由协调器执行；`MainActivity` 只发命令、刷新投影和展示反馈。
  `TaskRepository` 继续承担任务变更广播，避免出现第二套同步事件源。
- 多选和清单手动排序由任务页状态、独立列表投影及任务命令协调器接线。交互入口、
  事务、排序和同步字段见 [Android 任务整理](TASK_ORGANIZATION.md)。
- 重复规则、提醒时间序列化和对应中文文案已迁到 `TaskRepeatAndReminder.kt`；
  `CategoryChip`、已完成区段头、快捷日期面板和重复编辑范围弹窗留在
  `TaskPageComponents.kt`，继续作为跨页面 UI 组件复用。
- 同步设置、S3 配置和冲突弹窗不再使用页面私有 Composable；
  `QhSyncSettings.kt` 只接收状态和回调，token/密码不会写入日志或测试夹具。
- 同步与备份副作用已收口到 `sync/SyncController.kt`，页面只收集
  `SyncUiState` 和一次性 `SyncEvent`。控制器复用页面创建的 repository、
  元数据 Store 和设置 Store；`CreateDocument`/`OpenDocument`、备份摘要弹窗和
  文件 URI 返回处理已收口到 `SettingsShellHost.kt`，控制器通过
  `ContentResolver` 读写选中的 URI。
- 设置页、同步与备份弹层、服务器/S3/冲突子层及返回恢复由
  `SettingsNavigationState.kt` 的纯 reducer 和 `SettingsShellHost.kt` 管理；
  一次性登录完成/冲突队列清空事件只关闭对应子层，不会重置主分区。
- 外部日历列表、添加、只读详情、刷新、删除和错误反馈由
  `ExternalCalendarController.kt` / `ExternalCalendarPageHost.kt` 管理；
  订阅和事件仍使用独立 SQLite 缓存，不写入任务表，也不进入今天/矩阵统计。
- 控制器内部按职责分段：同步请求与重入排队、账号登录/退出与会话失效清理、
  S3 测试与设置、备份导入导出、冲突解决、持久状态刷新。纯规则和文案由
  `SyncPresentation.kt` 承担，并由 `SyncPresentationTest` 覆盖。
- 清单/分类/标签编辑和归档、删除确认统一使用 `QhManagementDialogs.kt`；
  保留原有字段校验、颜色/图标选择和危险色语义。
- `QhTaskEditor.kt` 已拆为状态编排主文件 729 行、顶部栏、高级面板和选择器四个文件；
  外部 props、回调和 `QhTaskEditorResult` 未改变。
- `QhGoldenSeedActivity` 只从 debug fixture asset 读取任务；共享 fixture 为 `v1`，
  副本与 `design/parity/fixtures.json` 字节一致。
- 日历/矩阵筛选 Sheet、月份 Pager、月页展开布局、年视图、页头菜单和选中日任务列表均已独立；
  `MainActivity.kt` 现在只保留页面编排、跨页面状态、过滤投影和回调。
- Gallery 与页面金标已使用真实 390×844 逻辑视口；与 HarmonyOS 同状态并排金标
  仍未完成。

设备命令、截图、自动化结果和性能观察见
`docs/archive/android/DEVICE_ACCEPTANCE.md`。

图标清单命令：

```bash
tools/qh_usage_audit.sh
```

脚本分别输出页面层直接 Material Icons 导入、QhIcon 内部临时 Material 映射、
SVG 文件数量、Gallery 数据一致性、debug Activity 注册和第一批页面 Qh 别名
接入数量。默认只审计、不阻塞；未来清零后可用
`tools/qh_usage_audit.sh --strict` 作为静态门禁。

主壳结构命令：

```bash
tools/android_main_activity_audit.sh
```

脚本校验 `MainActivity.kt` 不超过 2000 行、设置/外部日历/命令/主壳/提醒/同步/备份
边界文件存在、对应测试文件存在，任务命令仍经协调器执行，并禁止应用壳直接构造
同步客户端、外部日历客户端、设置弹层、文件 launcher、同步事件、侧栏或快捷操作
弹层，或调用 `TaskBackup.encode/decode`；当前输出为 `1805/2000 lines`。

### 设置、文件 launcher 与外部日历边界

| 责任 | Android 文件 | 约束 |
| --- | --- | --- |
| 设置导航状态与返回决策 | `SettingsNavigationState.kt` | 纯 Kotlin 栈 reducer；覆盖设置根页、同步与备份、服务器、S3、冲突和外部日历 |
| 设置页面与 launcher | `SettingsShellHost.kt` | 只持有页面级 Compose 状态；`CreateDocument`/`OpenDocument` 和备份摘要弹窗不再回到应用壳 |
| 外部日历页面接线 | `ExternalCalendarController.kt` / `ExternalCalendarPageHost.kt` | 管理列表、动作、错误提示和选中事件；独立缓存，不进入任务统计 |
| 统一页面转场 | `PageTransition.kt` | 设置、外部日历、管理、归档和公共计划页复用 `QhMotion.Emphasized`（260ms）父子整屏转场 |
| 应用壳 | `MainActivity.kt` | 只保留 Activity、主分区/任务页状态、过滤投影、快速添加/筛选/管理弹层和页面编排 |
| 应用壳生命周期 | `QinghuiLaunchEffects.kt` / `QinghuiReminderAccess.kt` / `QinghuiSyncLifecycle.kt` | 启动深链、通知权限 launcher、同步/账号事件与广播接收；应用壳只转交状态 |
| 应用壳弹层 | `QinghuiDrawerSheet.kt` / `QinghuiShellDialogs.kt` | 侧栏、快捷操作、排序、删除和重复范围选择 |

设置返回优先级固定为：已完成归档 → 设置栈顶（子层逐级退回）→ 管理页 → 搜索 →
抽屉 → 根主分区 → 任务页回到今天。外部日历从设置根页进入，返回时先回设置页，
再按设置栈返回原主分区。

### 同步与备份边界

| 责任 | Android 文件 | 约束 |
| --- | --- | --- |
| 同步 UI 状态与文案 | `sync/SyncPresentation.kt` | 纯 Kotlin；无 Context、Compose、网络或磁盘访问 |
| 网络/账号/备份副作用 | `sync/SyncController.kt` | 复用现有 Store/Repository；同一时间只跑一个同步，保留排队语义 |
| 一次性反馈与刷新 | `SyncEvent` + `SharedFlow` | 页面只消费提示、数据刷新、备份摘要、提醒授权和子页恢复事件 |
| 文件选择与权限 | `SettingsShellHost.kt` | `CreateDocument`/`OpenDocument` 留在页面级 host；不把 launcher 塞进控制器 |
| Keystore 与配置 | 现有 `HttpSettingsStore` / `S3SettingsStore` | 协议、字段和加密方式未改 |
| 通知与后台同步 | `NotificationScheduler` / `SyncWorkScheduler` | 由控制器保持原有调度时点和取消语义 |

控制器约 737 行，低于单文件 800 行建议上限，但仍是本轮最大的平台协调文件。
设置弹层显隐、子页返回和文件 launcher 已离开应用壳；外部日历 CRUD 也已收口到
独立页面级 controller。三者均未塞入 `SyncController`。

完整图标清单、用途和平台导出方式见 `docs/android/ICONS.md`。

## 6. 下一批计划

1. 再拆任务编辑器草稿状态、快速添加/筛选/管理弹层和 `MainActivity` 剩余数据刷新接线。
2. 与 HarmonyOS 使用同一组 390×844 页面金标、200% 字体和手势脚本做并排验收。
3. 按 `tools/qh_usage_audit.sh --strict` 保持五项静态欠账和 fixture 一致性为 0 欠账。
4. 将 `tools/android_main_activity_audit.sh` 纳入后续 Android 交付检查，防止
   `MainActivity.kt` 再次承担页面、同步和通知细节。

## 7. 双端差异审计

`tools/qh_parity_goldens.sh` 会生成 Gallery、今天、快速录入、任务编辑器、
空态和图标覆盖的 390 宽并排图及热图到 `docs/android/evidence/parity/`。
逐项 P0/P1/P2 结论、证据和修复建议见 `docs/android/../archive/android/PARITY_DIFF.md`。

本轮并排前先修 Android 自身三处偏离：空态统一到 `QhEmptyState`、按钮统一
`labelLarge` 且 loading 保持宽度、任务行 `AccessTime/Repeat/Checklist`
改回 QhIcon。Harmony 工作树只读，未在本轮修改。

## 8. Android 1.3.1 表面与状态用色

四套品牌共用设计令牌的 `Canvas`、`Surface` 和 `Line`。根页面外围及分组间隙使用
`Canvas`，内容卡、顶栏、抽屉和浮层使用 `Surface`。Android 自绘的普通控件统一取
`ControlSurface`，它对应 Material 的 `surfaceContainerHigh`。静态主题的
Material 容器从 Surface 和 Line 生成中性层次，动态取色直接使用系统的中性和强调角色。
保留用户已选的主题模式、品牌及动态取色开关。

| 路由或部件 | 底色与状态 |
| --- | --- |
| 今天、收集箱、未来、清单及保存的筛选器 | 分区卡与页头沿用 Surface。任务筛选面板和长按快捷操作改用 Surface。任务完成、分类、标签与拖动预览沿用语义色。 |
| 日历月、年、列表、日、3 日、周 | 月历展开、周时间轴和编辑器共用 Surface。列表内容与年历普通月份卡使用 Surface。选中月份、日期、外部日程、时间线和优先级仍有独立状态色。日历和矩阵复用同一筛选面板。 |
| 矩阵与清单看板 | 矩阵四个象限和行卡均用 Surface，语义色保留在数量标记、边线和任务色条。看板列使用 Line 容器底色，列内任务卡为 Surface；拖动目标保留品牌强调。 |
| 抽屉、设置、管理、同步与备份 | 抽屉、管理卡片、设置卡片、Qh 菜单和弹窗用 Surface，轮廓、阴影或遮罩表示层级。抽屉未选中快捷卡、设置普通图标底、同步工作区摘要改用中性控件层。管理的清单、分类、主题与图标颜色预览保留选中的颜色。 |
| 快速录入、编辑、日期、重复、待办 | 面板统一用 Surface，保留各自遮罩、分隔和输入法避让。普通日期/时间组、重复规则说明、图标选择和未选胶囊使用中性控件层，已配置的日期、提醒、循环和主要动作保留品牌色。 |
| 安排今天、清单模板、每周回顾、最近删除、已完成、外部日历与搜索 | 外围沿用 Canvas，主卡、结果列表内容和 Qh 弹层用 Surface。最近删除行提供恢复与危险删除动作，页头可进入多选并批量删除，确认和撤销沿用 Qh 弹层与 Snackbar。外部日历普通说明卡用 Surface，配置缺失提示仍用错误角色。 |
| Qh 共用控件 | 输入框、筛选 chip 和未选中的胶囊使用中性层，选中、焦点、告警和禁用各自有独立样式。填充按钮、勾选和日历日期根据实际底色取可读的前景。 |
| 启动窗口与桌面组件 | Android 日夜资源为启动底色、栏图标和三块桌面卡片配对使用 Surface、Ink、MutedStrong 和 Line。进入 Compose 后系统栏图标随应用主题偏好更新，桌面卡片读取已应用的外观快照。 |

检查从应用清单中的 Activity 与三个小组件开始，沿 `MainActivity`、`SettingsShellHost`、
`PlanningScreensHost` 和各个二级页检查 Surface、绘制背景、Material 容器及 XML
背景资源。设备覆盖和待验证项记录在 [Android 设备验收](../archive/android/DEVICE_ACCEPTANCE.md)。

桌面卡片入口与真实调用点：

| 卡片 | Provider / 正文 | 关键行为 |
| --- | --- | --- |
| 清辉今日 | `TodayTasksWidgetProvider`、`TodayTasksWidgetService`、`widget_today_tasks_scroll.xml` | 左上日期，右上加号，正文仅任务；任务变化、外观变化和约 30 分钟刷新 |
| 清辉周历 | `WeekCalendarWidgetProvider`、`widget_week_calendar.xml` | 今天起五列、每列 2–4 个任务槽和 `+N`，重叠时间强调，任务/日期/空白区/右下加号四类入口 |
| 清辉快速添加 | `QuickAddWidgetProvider`、`widget_quick_add.xml` | 点击进入今天的任务编辑创建态 |

## 9. Android 1.3.2 矩阵、搜索与控件边界

| 手册 | Android 入口与实现 |
| --- | --- |
| [第 2 页 · 象限](../../design/ui-guide.html#p2) | 底栏「矩阵」由 `MatrixBoard` 编排，`QhMatrixQuadrant` 用 `RedSoft`、`BlueSoft`、`AmberSoft`、`GreenSoft` 填满对应象限。浅色和深色均从当前主题读取，「安排时间」跟随品牌。组内任务保持中性底、完整描边、卡间距和象限色条，整卡进入详情。 |
| [第 3 页 · 搜索](../../design/ui-guide.html#p3) | 全局和页内入口共用 `SearchScopeControl`。两项等宽，保留选中语义，选中项加勾并允许标题换行增高。`GlobalTaskSearchScreen` 将任务、清单、标签组头放在卡外，`SearchResultRow` 将标题和来源放入同一点击区域。单条、末条和多条都使用完整边框与卡间距，空态、加载和命中结果共用 `Canvas`。 |
| [第 4 页 · 按钮与卡片](../../design/ui-guide.html#p4) | `qhControlOutline` 按实际合成颜色求值，与控件内外的底色比较。`QhButton` 保留实心主按钮，描边次按钮用于时间轴排期。`QhTaskRow` 使用缩进分隔，`QhTaskCheckbox` 以中性轮廓区分未选，`ProjectBoard` 以 Line 列容器和 Surface 任务卡区分。日历的时间轴、月历展开面板和年视图沿用中性底，按各自密度区分日期列、时段与任务。 |
| [第 5 页 · 弹层](../../design/ui-guide.html#p5) | 日历等页使用 `QhMenu` 锚定短菜单，底部筛选沿用 `CalendarFilterSheet`，确认场景沿用 `QhAlertDialog`。本批沿用现有弹层结构与键盘避让。 |

任务详情、范围切换、排期、拖动与完成继续调用原来的状态及回调。全局搜索的触控热区
随结果卡增高，页内结果仍随各主分区的内容样式。试用包和本轮离线验证见
[Android 设备验收](../archive/android/DEVICE_ACCEPTANCE.md#android-132-23-矩阵搜索与控件边界)。

### 助手与分组交互修正

AI 回复使用 `AgentMessageContent`，只在长按识别时启动矩形扩散。终态优先于旧审批。任务列表的 `QhSectionHeader` 将折叠操作与数量放在一起，日历保留原布局。见[共同体验](../AGENT_PAGE_UX.md)和[遮罩](../UI_SCRIM.md)。
