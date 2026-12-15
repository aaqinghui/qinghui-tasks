# 清辉清单 HarmonyOS 组件

鸿蒙底部表单通过 `QhFormHost` 和 `QhModalFrame`。遮罩用 `quickMs`（140 ms）独立渐入，卡片独立位移；系统栏保持透明，由弹层绘制跨边缘背景。等待组件就绪后安排到下一帧，继续使用路由局部的返回层。排期和主月历引用 `interaction/QhInteractionRules.ets`，任务完成和撤销以同一个实例目标提交到工作区事务。参照及设备走查阶段见[双端界面基础](../UI_FOUNDATION.md)和[遮罩与系统栏](../UI_SCRIM.md)。

## 助手消息与 Markdown

助手页复用 `AgentPage.ets` 的消息容器；assistant 正文由 `components/QhMarkdown.ets` 按块渲染共享 Runtime 生成的 `v:1` AST。块级使用原生 `Column`/`Row`/`Text` 组合，行内用 `Span`；不引入 `StyledString` 或 WebView 渲染正文。

- 代码块和表格使用横向 `Scroll` 与固定列宽；`height('auto')` 让长代码和全部表格行完整展开，不设固定高度。
- 图片只显示 alt，不加载网络图片；HTML 作为文本；链接只打开 `http`/`https`/`mailto`，点击前再次校验。
- 消息底部不再提供常驻复制按钮；长按用户或 assistant 气泡，由 `QhDialogWindow` 以窗口级底部操作表打开 `QhContextMenu`，提供复制文本、复制 Markdown（仅 assistant）和选择文本。选择文本后正文才启用 `copyOption(CopyOptions.LocalDevice)`，再次长按文字选择；代码块保留自己的复制按钮。
- 等待首包时在消息列表尾部显示 `QhAgentTypingIndicator`：发送后延迟 150ms 出现，三点循环，减少动态效果时静止。
- 输入区使用 `AgentPage.ets` 的 `composer()`：思考程度入口为 `QhAgentThinkingChip.ets` 紧凑胶囊，发送为 40vp、停止为 36vp 的紧凑控件，辅助控件字号固定；200% 下不撑高输入区。
- 顶栏模型名由 `QhAgentModelMenu.ets` 承担：搜索、提供商分组、当前勾选和“助手设置”入口；锚定用 `bindPopup`，底部布局用 `bindSheet`。顶栏和菜单内的模型名单行、字号固定，不随系统字体缩放，避免截断或换行。
- 助手消息内使用 `AgentMessageContent.ets` 的思考行（默认折叠）和工具行（状态、输入/结果摘要、详情）；工具结果带任务时内嵌业务卡。`current_time` 等只读工具由共享 Runtime 在调用时刻执行，不进入原生审批；读取结果按同一工具行显示摘要。
- 任务工具通过 `AgentToolExecutor.ets`/`TaskRepositoryAgentToolStore.ets` 读写清单项、父任务、看板状态和手动排序；`task_list` 关键词同时匹配 URL、清单项标题、标签名、清单名、分类名和看板状态值。农历重复校验直接使用 `LunarCalendar.fromSolar`，与 Android `validateLunarRepeat` 返回同一组中文错误。
- 写工具由 `AgentApprovalSheet.ets` 以底部面板请求审批，主视图不显示 operationId/taskId，原始参数收进“详情”；删除在面板内继续后二次确认。助手页不在前台时不弹审批，回到助手页后再打开。
- 空态提示词使用 `QhAgentPromptChip` 的等价组合；点击把内容填入或追加到输入框。
- 历史、助手设置、提供商、自定义提示词、自定义系统提示词和工具管理分别由 `AgentHistoryPage.ets`、`AgentAssistantSettingsPage.ets`、`AgentProviderSettingsPage.ets`、`AgentPromptPages.ets`、`AgentSystemPromptPage.ets`、`AgentToolSettingsPage.ets` 打开；根组件统一为 `QhAssistantPage`，在助手主分区内替换会话并隐藏底栏，不使用 `QhDialogWindow` 或遮罩。助手设置的提供商页只列用户已添加条目，支持启用开关和新增；每个条目独立保存协议、地址、Key 和模型。模型页只显示手动添加的模型，刷新先确认再请求 Runtime；工具关闭时 `AgentRuntimeHost.callTool` 返回 `TOOL_DISABLED`。
- 消息列表按消息 ID、Markdown 版本和工具展示状态复用。流式变化与 IME 改变视口时按 [助手共同契约](../AGENT_PAGE_UX.md#34-输入区) 贴底或保留历史阅读位置。`Index.ets` 在主会话关闭页面级避让，底栏只因子页隐藏并保持挂载；`AgentPage` 用原始键盘高度减去底部安全区和底栏占用形成唯一内部 inset，按系统开合弹簧更新。溢出列表启用 `stackFromEnd`，历史阅读不因聚焦或键盘升降被重新判作跟随，键盘变化也不再触发帧末追底。`AgentKeyboardSession` 区分主对话输入与其他输入，并处理关闭中重开、迟到 `didHide` 和有限时兜底。助手子页期间保留原列表，返回时恢复其滚动位置和草稿。输入法收起由 `Index.ets` 处理焦点和返回优先级。


## 1. 验收基线

组件结构以 `design/parity/ANATOMY.md` 为准；颜色、尺寸、字体和动效以
`design/tokens.json` 为准。业务截图数据来自 `design/parity/fixtures.json`。
页面只使用项目自有 `Qh*` 组件，ArkUI 平台组件承担滚动、手势、输入和导航底层。

新增页面时先选宿主，再选输入或操作组件。下表可直接用于页面设计与代码评审。对照安卓入口和设备证据见[本轮逐项记录](../archive/harmony/ANDROID_PARITY_1_7_7.md)。

开发手势、导航、浮层、输入或布局时，先查 [ArkUI 交互 API](ARKUI_INTERACTIONS.md) 的华为文档、
SDK 声明和生产入口，并按对应动作验收。

| 页面要完成的事 | 直接复用 | 调用方提供什么 |
| --- | --- | --- |
| 从任意来源打开全屏子页 | `Index.pageMap` 中的标准 `NavDestination`、`NavPathStack` | 路由记录来源，系统绘制页面推入、退出与边缘返回。顶层表单可拦截一次返回。 |

设置父页到外观等整屏子页使用系统 `NavigationSystemTransitionType.SLIDE_RIGHT`。在 1170×2532、390vp 视口的独立模拟器上，push 和 pop 的 80ms 中间帧都显示父页与子页按整屏宽度首尾相接移动；本批不需要自定义 ArkUI 转场。若后续更换系统版本或转场类型，需重新截取相同阶段的帧核对。
| 从不同入口显示同一组设置 | `QhSettingsHome` | 入口类型、账号和工作区、导航回调。分组和顺序只维护一处。 |
| 在当前页查找内容，随时切换搜索范围 | `QhInlineSearchBar` + `TaskSearchPage` | 手机独占一行，两个选项的点击区域各占一半。来源页保留查询、标题、底栏和返回位置。 |
| 打开可上拖阅读的任务详情 | `QhTaskDetailSheet` + `QhCaretDocument` | 正文实测高度、编辑状态、正文是否到顶、关闭时如何处理修改。标题与描述用同一组原生文本控件。 |
| 从录入或编辑修改排期和待办 | `QuickAddDateTimeSheet` / `QhChecklistSheet` | 传入草稿和确认、取消回调。页面在确认后接收起止时刻、提醒或待办条目。 |
| 编辑器顶栏下的字段菜单 | `QhMenuTrigger` + `QhFieldMenuOverlay` | 指定菜单项、对齐方向和关闭后的焦点，菜单紧贴顶栏下沿。 |
| 从列表或搜索读同一条外部日程 | `Index` → `QhExternalEventDialog` → `QhContentDialog` | 源页面传日程，保留选中行与查询。长正文在弹窗里滚动，只有来源提供 URL 才显示打开原日历。 |
| 居中表单与标签输入、只读长文 | `QhFormHost` 承载可编辑字段，`QhContentDialog` 承载只读全文；需要独立系统窗口时用 `QhDialogWindow` | 传正文构建器、可见动作与回调。系统窗口已提供遮罩。标签和表单由业务持有草稿。 |
| 可被再次触摸中断的位移动效 | `QhProgressMotion` | 组件持有一个进度，传起终点和逐帧更新。抽屉、详情、月历用它处理取消和吸附。 |
| 正文侧滑开关清单导航 | `QhDrawerHost` + `TaskDrawer` | 宿主持有手势、位移与吸附，页面提供侧栏和目标内容。 |
| 短菜单、选择面板、破坏性确认 | `QhMenu` / `QhBottomSheet` / `QhConfirmDialog` | 明确触发控件、当前选项、确认动作和关闭后的焦点；确认与取消使用文字动作。 |

见[从安卓生产入口移植](../archive/harmony/UI_PARITY_0_2.md)中的组件选择、平台参考与同批验证。

### 安卓动作对应的公共表单

生产表单通过 `components/QhFormHost.ets` 接受内容、主要动作、取消、返回焦点与可提交状态。明确传 `presentation: 'dialog'` 或 `'sheet'`。底部表单另外传 `dismissOnBackdrop`；点遮罩和系统返回有各自的行为。遮罩由 `QhModalFrame` 独立控制，不跟面板位移；贴边面板的表面延伸至手势区。默认表单使用宿主标题、可滚动正文与操作区，自带键盘工具栏的表单用 `customPanel` 传布局。嵌套日期选择器单独挂在外层表单之上，系统返回由当前最上层接收。

- 管理清单、分类和标签的表单通过 `ManagementEditorSheet` 打开居中宿主；从清单「保存为模板」通过 `SaveTemplateDialog` 居中填写，模板库保留整页导航。
- 任务排序和批量移清单用 `QhChoiceDialog`。字段级选项复用锚定 `QhMenu`。已有任务和快速新增共用排期与待办面板。排期的日历格与开始日期子层调用同一个草稿更新函数，时段子层一次提交两个时间。
- 月历和日程视图由 `CalendarWorkspace` 管理，周列表和日程列表共用 `QhCalendarListView`。完成操作从任务、日历、支持完成的搜索结果和归档回到 `Index.toggleTask`，由同一工作区事务及短提示处理撤销。
- `Index.settingsHome` 同时承接「我的」与侧栏的设置入口。同步、清辉账号、S3 和冲突使用表单；账号返回后恢复实际来源。预览使用全屏宿主。
- 页面、触发回调与调用位置登记在[操作接线表](../../design/parity/actions.json)。外部日程只读详情由同一宿主显示完整正文；新订阅表单单独登记。

## 2. 覆盖清单

| 分类 | 组件 | 状态/说明 |
| --- | --- | --- |
| 基础 | `QhButton` | primary、secondary、danger、disabled、loading |
| 图标 | `QhIcon` | 49 个共享 SVG 语义；支持主题色、24/28 尺寸和深色动态着色 |
| 基础 | `QhTextButton` | default、disabled、危险文字 |
| 基础 | `QhIconButton` | default、disabled、48 触控、可访问名称 |
| 基础 | `QhFloatingActionButton` | 56 圆形品牌按钮 |
| 选择 | `QhChip` | filter/category/priority/singleChoice；singleChoice 未选项透明，可见高 36、触控高 48，可显示前置色样和选中勾 |
| 选择 | `QhTaskCheckbox` | unchecked、checked、indeterminate、disabled；`animateCompletion` 开启任务完成填充动画，`busy` 用于完成停留期 |
| 选择 | `QhCheckbox` | unchecked、checked |
| 选择 | `QhSwitch` | on、off |
| 选择 | `QhRadioButton` | selected |
| 输入 | `QhTextField` | 单行、多行、内嵌标签、错误、禁用；密码字段由平台安全输入提供眼睛显隐 |
| 导航 | `QhTopBar` | 21/27 标题、13/18 或 11/15 mutedStrong 副标题 |
| 导航 | `QhMenu` | 锚定短菜单、当前值、单选、禁用、一级与二级 |
| 导航 | `QhBottomBar` | 任务、矩阵、日历、我的、助手，按底栏偏好显示 |
| 导航 | `QhSegmented` | 列表/日/月底层分段 |
| 反馈 | `QhDialog` / `QhConfirmDialog` / `QhSnackbar` | 说明、破坏性确认、撤销和错误提示 |
| 反馈 | `QhSpinner` | Canvas + Animator 自绘；直径、描边、扫过角度和周期读取共享交互规则；不得直接使用平台 `LoadingProgress` |
| 反馈 | `QhPullToRefresh` | 任务主页手动下拉同步；空列表可用；内容随下拉下移，32 高胶囊「同步中…」，阈值与阻尼来自共享交互规则；成功静默，失败主题提示 |
| 反馈 | `QhBottomSheet` / `QhSheetHandle` | 快速录入、重复设置；自定义底部面板使用 36×4 的居中 `QhSheetHandle` 与主题 Line 色 |
| 业务 | `QhTaskRow` | normal、overdue、completed、completing、tint 分类 badge、重复实例跳过；完成停留期禁止详情、链接、快捷操作和拖拽 |
| 业务 | `QhSearchResultCard` | 全局任务、清单和标签结果，整卡一个打开动作 |
| 业务 | `QhSectionHeader` | expanded、collapsed、顺延动作 |
| 业务 | `QhEmptyState` | `iconKind/icon` 语义图标、普通/错误 tone、72 圆底、28 图标 |
| 日期 | `QhDatePickerDialog` / `QhTimePickerDialog` | 日期时间选择 |
| 应用壳 | `TaskPageHeader` | 今天日期/计数、收集箱筛选栏、未来 7 天单行页头 |
| 应用壳 | `TaskDrawer` | 328vp、分类快捷入口、计数、筛选器、清单、居中管理入口 |
| 任务 | `TaskListView` | 18vp 区段卡、12 间距、今天/收集箱/未来 7 天/清单、已完成折叠；完成快照按视图隔离，等待刷新后释放，支持减少动态效果 |
| 任务 | `TaskQuickAddSheet` | 分享文字快速捕获、自然语言解析、可编辑/清除 chips、净标题 |
| 任务 | `TaskEditorPage` | 新建与编辑共用创建/编辑布局；按内容展开阅读、跟手拖动、就地编辑、更多属性及未保存确认 |
| 任务 | `RepeatSettingsSheet` | 日/周/月/年、间隔、星期、月日、结束 |
| 日历 | `QhCalendarMonthGrid` | 7 列、今天/选中/非本月、圆点、标题条、`+N`、农历/节日与休班标记 |
| 日历 | `QhCalendarSimpleMonthGrid` | 简约月历、分类圆点、农历/节日与休班标记、选中日期下方任务列表 |
| 日历 | `CalendarMonthView` | 日程/简约样式、月份标题、前后月、日期展开、FAB |
| 日历 | `QhCalendarAgenda` | 日/三日/周、24 小时轴、当前时间线、空档和跨日条 |
| 日历 | `QhCalendarListView` | 按月日期分组、任务状态、跨日和月横滑 |
| 日历 | `QhCalendarYearView` | 12 月点阵、任务计数、点月跳转、年横滑 |
| 日历 | `CalendarWorkspace` | 六视图选择、分类筛选、常驻视图和状态恢复 |
| 矩阵 | `MatrixView` | 全部来源/多分类筛选、2×2 象限、顶部 12vp 间距、独立滚动 |
| 矩阵 | `MatrixQuadrantView` | 象限标题、计数、独立 `Scroll` |
| 矩阵 | 任务卡 | 左对齐、左色条、整卡编辑、无完成入口 |
| 设置 | `QhSettingsHome` + `QhSettingsSectionTitle` / `QhSettingsSurface` / `QhSettingsActionRow` | 两组入口固定读取共享 3 列决策；分区标题、入口名称、已完成模式文案和页面标题来自 `interaction/QhInteractionRules.ets` |
| 设置 | `QhSettingsChoiceGrid` | 等宽单选网格；文本或前置色样，未选项透明，选中品牌浅底，36 可见高与 48 触控高 |
| 验收 | `GalleryAbility` | 独立组件目录；无产品底栏/品牌 hero；组件、图标两种视图 |
| 卡片 | `TodayTasksCard` / `WeekTasksCard` | 今日 2×2/4×4，支持桌面完成；周历 4×4，只读。左上日期、右上/右下加号、五列日程、深链和系统深浅色 |

## 3. 关键结构

### 主题与中性表面

- `Canvas` 用于页面外层、组间空隙与普通控件。主内容卡、顶栏、底栏、菜单、编辑器、录入及选择面板用 `Surface`。用 `Line`、阴影或遮罩表达层级。
- `QhChip`、`QhFilterChip`、次按钮、抽屉快捷项及设置选项默认使用中性底。原页搜索选项共用分段底，选中项显示底色和勾选。输入框的底色和静止描边保持中性，聚焦边框、光标及文字选择响应当前品牌色。
- 月历的展开面板和周时间轴（含全天行）共用当前主题的 `Surface`。矩阵的四格各用原有语义底色，任务卡使用 `Surface` 和同象限色条。日期选中、分类、优先级、已完成与当前时间线保留各自的语义色。
- `QinghuiTheme` 用 ArkUI V2 可观察状态更新品牌色，四套配色共享 `Canvas`、`Surface` 和 `Line`。应用壳订阅系统色彩模式变化，处理「跟随系统」和显式偏好，同时刷新 ArkUI 模式与系统栏。系统深色使用 `dark/element/color.json` 的启动窗口背景。 [HarmonyOS ApplicationContext](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/js-apis-inner-application-applicationcontext/)

| 生产入口 | 源码核对 |
| --- | --- |
| 任务、日历、矩阵和抽屉 | 任务分组、日历展开与时间轴、矩阵任务卡用 Surface。普通快捷项用 Canvas，选中日期、象限底色、象限色条和分类标记有独立语义。 |
| 设置、同步与备份、S3、外部日历、管理 | 设置选项默认中性，S3 说明、外部日历状态和管理回执用中性卡片。错误继续用危险提示，外部来源继续显示来源色。 |
| 任务编辑、快速录入、日期时间、重复、筛选 | 面板和操作栏用 Surface。空日期、未设时间、不重复、未选月份使用中性底，已有设置和实际选择保留品牌强调。 |
| 今天的计划、清单模板、清单看板、每周回顾、最近删除和已完成归档 | 页面外层和内容卡已有 Canvas、Surface 分工，展现动作和编辑表单复用共用控件。 |
| 菜单、确认弹窗、选择器、底部面板 | 正文用 Surface，选中和按压作用在对应行或控件上，遮罩和边界负责区分上下层。 |

### QhSettings

- `QhSettingsHome` 只映射内部路由，分区标题和页面名称从共享规则读取。两组入口各为 3 列，四项的“偏好设置”排成 3+1，不随宽度或字号在本端自行改成 2 列。
- `SettingsPlaceholderPage`、`AppearancePage`、外观草稿预览及依赖设置行样式的管理页面共用 `QhSettingsSectionTitle`、`QhSettingsSurface`、`QhSettingsIconTile` 和 `QhSettingsActionRow`。
- 设置卡外才放分区标题。卡片中不添加 Android 没有的副标题、说明段或额外帮助卡；字段解释由标题旁信息按钮打开。
- “月视图显示”包含农历与节气、节假日、纪念日三个开关，以及每天最多任务和标题最多字数两组；农历、节气、节日和休/班来自 `LunarCalendar.ets` 与共享 `lunar-calendar.json`。任务标题字号由月格宽高自动适配。“已完成任务”的三个模式标题和说明只能来自共享生成规则。
- 显示模式、字体大小、品牌配色和月历选项统一使用 `QhSettingsChoiceGrid`。品牌色样通过 `leadingColors` 传给 `QhChip`，页面不再自画选项背景、色样或勾选。
- 设置、账号和备份字段使用 `QhTextField(labelInside: true)`；无次动作的信息弹窗省略空按钮。
- 设置、同步与备份、S3、外部日历以及它们打开的滚动正文均隐藏可见滚动条。`QhContentDialog` 固定标题和操作区，只让正文滚动。
- “导出备份”和“导入备份”都使用 `QhTextButton`。同步与备份的底部主动作使用填充按钮，关闭与取消使用文字按钮。
- 已登录账号页依次显示账号身份卡、左侧账号动作、服务器与自动同步卡、同步摘要。成功摘要持久化“同步完成：服务器拉取 N、推送 N”，重开页面不靠 revision 或临时状态重建。

`a016a73` 使用 HarmonyOS 7.0.0 API 26 隔离模拟器 `qinghui_search_theme_390`
（`390×844`）以及合成任务。修前浅色截图显示，月视图展开面板带蓝色底，
周时间网格和任务编辑正文已是白底。修后打开日历搜索结果时，已观察到编辑器
正文和标题栏使用白底，「不重复」控件为中性底，已设置日期和时间保留品牌提示。
浅色抽屉的普通快捷项与「今天」选中项也有实际截图。

截图保存在本机 `harmony/build/verification/search-theme/` 下的
`before/calendar-month-expanded-light.png`、`before/calendar-week-light.png`、
`before/calendar-editor-light.png`、`after/calendar-search-editor.png` 和
`after/drawer-light.png`。同目录的 `after/build.log`、`after/sign.log` 和
`after/install.log` 记录 Hvigor Debug 组包、验签、安装及应用壳启动。

2026-11-26 11:06（北京时间）按要求停止设备走查。修后月历展开与周时间轴的
底色截图、深色和品牌切换、系统主题实时跟随、冷启动首帧及实体机仍待复验。
设置及其他次级页面以本次源码核对为记录。

### 界面设计手册与 1.3.1 反馈（历史记录）

下表记录当时的轮廓修复。新增搜索、矩阵及看板界面取用本页开头的组件和当前产品样式。

采用主分支 `44ffece` 的交互规范和 `ecee623` 的图解手册。三张反馈原图由派单话题转发，
鸿蒙的旧搜索和日历界面用本机已有合成数据截图对照。

| 位置 | 鸿蒙实现与根因 | 手册 |
| --- | --- | --- |
| 图一，矩阵四象限及各格任务卡 | `MatrixView` → `MatrixQuadrantView`。`a016a73` 把象限背景统一为 `Surface`，与任务卡同底。恢复浅深模式的 `redSoft`、`primarySoft`、`amberSoft`、`greenSoft`。卡片闭合描边，按原有色条与间距显示归属。 | [第 2 页 四象限](../../design/ui-guide.html#p2) |
| 图二，搜索范围按钮 | `TaskSearchPage.searchContent` → `QhChip`。原样式按内容取宽，未选用 `Canvas` 与细 `Line`，选中只变颜色。现在先显示输入框，再显示 48vp 起、可增高的等宽按钮，两个状态均有轮廓，选中有勾和读屏状态。 | [第 3 页 搜索](../../design/ui-guide.html#p3) |
| 图三，全局搜索任务命中行 | `TaskSearchPage.globalResults` → `QhSearchResultCard`。旧 `QhTaskRow` 无常态底，单条与末条没有行间线。任务标题和来源清单同卡，清单和标签也使用闭合卡片，各组标题留在卡外。整卡打开对应项，普通列表的完成控件用于「当前范围」。 | [第 3 页 搜索](../../design/ui-guide.html#p3) |
| 按钮、任务列表与日历 | `QhButton` 的次操作、年历月卡和时间轴任务块使用可辨认轮廓。看板列用 Line 容器、列内任务卡用 Surface。`QhTaskRow`、日历时间轴与两种月历的行列分隔用 1vp 中性线。分组和时段以留白及位置表达。 | [第 4 页 按钮与卡片](../../design/ui-guide.html#p4) |
| 菜单和弹层 | `QhMenu` 锚定顶栏动作。`QhBottomSheet`、选择器、录入和编辑共用 Surface。`QhDialog` 承载确认，正文与操作在同一层。 | [第 5 页 弹层](../../design/ui-guide.html#p5) |

`QinghuiTheme` 从既有中性色角色取交互轮廓，浅色辅助文字由 `MutedStrong` 向
`Ink` 合成。普通行间线和网格线使用 `Line`。离线按四品牌、浅深两种模式验算，
搜索按钮的轮廓至少 3.76:1，选中至少 4.62:1，全局结果卡至少 4.22:1，
矩阵任务卡至少 3.94:1，时间轴卡的两种半透明填色至少 3.30:1。

本批最终 `hvigorw assembleHap` Debug 组包通过，本机 Hypium 218/218，Gallery 检查通过。
源码检查比对了四象限原映射、输入框与范围顺序、任务/清单/标签分组及完整结果轮廓。
日志及复核脚本在本机 `harmony/build/verification/ui-boundaries/` 的
`debug-final.log`、`local-test.log`、`offline-check.log` 和 `check-ui.mjs`。
设备待集中回归，重点核对浅深色、200% 字号、键盘焦点、单条／末条及跨组结果、
详情回退和日历列线。此次离线构建使用未签名调试配置。

### QhIcon

- 唯一页面图标入口；资源来自 `design/icons/svg`，详见 `ICON_SOURCES.md`；
- 默认 24vp，可传 16/18/20/21/22/28；
- `color` 通过图形滤镜覆盖 SVG 描边，不在资源中固化颜色；
- `QhIconButton`、`QhTaskCheckbox`、空态和底栏均复用它；
- `QhGlyph` 只保留旧名称包装，页面调用为 0。

### QhMenu

- 复用 `QhIconButton`、`QhIcon` 和 `QhDivider`。ArkUI Popup 优先对齐按钮尾侧并贴近下缘，空间不足时避边并允许滚动。
- 标准字号首选宽 216vp，大字号上限 304vp，分别读取 `QhControl.menuWidth` 和 `QhControl.menuMaxWidth`。面板圆角读取 `QhRadius.lg`（16vp）。
- 使用页面 Surface、Ink、MutedStrong 和品牌色。浅色状态文字使用品牌按压色，深色状态文字用 Ink 提亮品牌色。
- 每行最小高度 48vp，标签换行，大字号时当前值换到下一行。选中同时用勾选图标和无障碍状态表达，禁用由 ArkUI 停止响应。
- 从二级返回时向一级入口请求焦点。外点或关闭一级时回到三点按钮。打开选择面板或搜索时，焦点转到目标面板或页面。
- 调试 `GalleryAbility` 的“导航控件”展示动作、当前值、可选和禁用状态。用页顶浅/深开关、示例的清辉蓝/海松青切换和系统字号查看效果。

### QhCalendarMonthGrid

- 顶部周标题固定为 `一` 到 `日`；
- 日期格显示日期、最多 3 个分类圆点，并按“每天最多任务”设置显示固定数量的任务标题；超过上限时仍显示满额任务，并在最后一行叠加 `+N`；
- 今天使用 1.5vp 描边圆，选中使用 Primary 实心圆；
- 非本月日期弱化，且不显示任务标题；
- 点击任意日期切换选中与展开；
- 展开面板在所选周与下一周之间，按视口的剩余高度分配，面板正文单独滚动；
- 当天任务、只读外历和已完成共用按可见行加载的列表。同日打开详情再返回时保留滚动锚点，换日后显示新列表；
- 五周和六周月份均使用同一月历视窗。展开和收拢保持日期行、任务正文的测量尺寸，通过位移、裁剪和透明度呈现；
- 主日历以绝对年月作为原生 Swiper 页码，预加载相邻月份，拖动跟手，松手后吸附到当前或相邻月；
- 月视图的外部日历状态使用顶栏副行。可从提示重试，更多菜单显示错误详情，刷新、成功和失败期间日历视窗尺寸保持一致。

### QhCalendarSimpleMonthGrid

- 与日程月历共用 `buildCalendarMonth` 投影；
- 日期格只显示日期和最多 3 个分类圆点；
- 下方固定显示选中日标题、任务数和任务列表；
- 日期选择不再触发月内展开；添加入口位于选中日标题右侧；
- 圆点使用分类原始色，不走低透明度背景，避免在小格中失真；
- 年月横滑同样单次最多一个月。

### QhCalendarAgenda

- 日、三日、周共用；日数由 `dates` 决定；
- 左侧时间标签 64vp，小时行 64vp，共 24 小时；
- 当天红色时间线和 6vp 圆点叠在时间网格上；
- 首次出现按当前时间向前 180vp 自动滚动，非当天则滚动到最早任务或 08:00；
- 空白小时整行点击回传 `date + HH:00`，快速录入直接显示日期和时间；
- 全天区使用连续跨日条；定时任务按开始分钟定位，并按结束时间占实际时长，跨出可视时段的区域由同一窗口函数裁剪；
- 周视图隐藏任务块时间文本，优先保留标题与点击面积；
- 外层水平手势每次只提交一页，取消时偏移回零。

### QhCalendarListView

- 列表视图使用从选中日开始的 7 天窗口；周列表使用所选 ISO 周，并按有内容的日期分组；
- 组头为“日期 + 星期 + 任务数”，不显示绿色装饰点；
- 任务行复用 `QhTaskRow`，显示完成框、标题、备注、时间、分类 tint badge；
- 同组还显示只读外部日程，列表页头与组计数使用同一窗口；
- 跨日任务在每个覆盖日期出现；
- 空月份显示 `这个月没有安排`；
- 前后月按钮和横滑均只翻一个月，滚动位置由常驻组件保留。

### QhCalendarYearView

- 3 列 × 4 行共 12 个月；
- 每卡显示月份、任务数和 7×6 日期点阵；
- 普通任务日期使用 Primary 点，外部日程日期使用对应订阅来源色，选中月使用 Primary 边框和浅底；
- 点击月卡进入月视图，保留原选中日；短月自动收敛到月末；
- 整年无任务时显示 `这一年没有安排`；
- 年视图不放 FAB，避免遮挡末行月份。

`CalendarYearMonth.taskColors` 与 `taskDays` 同索引保存来源色。订阅元数据重新拉取或单个订阅更新时，`ExternalCalendarCache` 在同一事务内把该订阅已有事件重刷为 `subscription.color`，重启和离线打开年视图仍使用同一颜色。月、展开列表、列表、日/三日/周、搜索和 `QhContentDialog` 副标题都读取 `ExternalCalendarEvent.calendarColor`，页面不得另取主题主色覆盖来源色。

### CalendarWorkspace

- 视图顺序固定为列表、年、月、周、3日、日；
- 分类筛选使用横向 chip strip，当前筛选写入 Preferences；
- 六种视图全部挂载，只切换 `Visibility` 和无障碍可达性；
- 切换视图、切 Tab 不销毁列表/时间轴滚动；
- 月视图样式、选中日期、分类和视图模式均持久化；
- 页头计数按当前视图、日期范围和分类筛选计算。
- 页头与列表的待完成数量包含只读外部日程；“待安排”“调整排期”等 secondary 按钮读取主题浅底和强调文字。

### QhTaskRow

从左到右：

1. 40 触控区、21 内圆完成框；
2. 标题、备注和可换行元信息（置顶、日期、优先级、提醒、重复、检查项、标签、链接）；
3. 分类 badge（emoji + 名称）；
4. 重复实例可选“跳过”动作。

日历展开面板复用同一行；矩阵不复用完成框，而是独立整卡点击卡片。

分类 badge 使用分类色约 11% tint 填充，无描边。区段卡使用 18vp 圆角，
header 和任务体放在同一张 Surface 内，区段间距离为 12vp。

- 普通触摸不绘制第二套按压底色，只保留 Android 已有的点击结果；选中和拖动手势
  才改变行背景。开始侧栏或排序手势时，父组件接管触点，行不能残留按下态。
- 行按压态不属于业务选中态。新增列表入口直接复用本组件，由公共组件统一点击、
  长按、选择、拖动和读屏语义。

### TaskPageHeader / TaskDrawer

- 今天页头为 56vp 标题行 + 日期/待完成行，不显示独立筛选栏；
- 收集箱把筛选栏放在页头；收集箱范围自身计入选中态与摘要。筛选面板保留「清单」组并只列收集箱，随后才是分类、标签、优先级和日期。普通清单及全部任务的筛选入口在更多菜单，已保存的筛选器提供「编辑筛选器」。普通清单在页头下方用 `QhSegmented` 切换列表与看板（轨道 Line、选中 Surface、不带勾），从更多菜单打开模板。
- 未来 7 天只显示 56vp 标题行；
- 抽屉宽 328vp，右侧 24vp 圆角；品牌区 44vp logo、搜索/设置图标；
- 分类快捷入口 68×72vp（大字号 104×92vp），横向滚动；
- 日程入口平级，保存筛选器与清单分组显示。「已完成」「最近删除」归入历史记录；
- 底部只有一个居中的“管理”入口，tune 图标 18vp。

### TaskQuickAddSheet

- 标题输入即解析；描述独立；
- 日期、时间、提醒、优先级、清单和标签以有效值 chip 展示；
- chip 可打开对应选择器，也可用 48 触控的关闭按钮单独清除；
- 清除 chip 不改原文，只抑制保存值；
- 展示净标题，保存按钮按净标题是否为空禁用；
- 手动 chip 覆盖解析值，项目/分类/优先级通过 ChoiceSheet 编辑；
- 标签可多选，保存时写入 `tagIds`；
- 快录与任务详情共用 `QhTaskToolButton`。排期摘要显示日期、时段或全天，并与安卓读取同一组规则。

### TaskEditorPage

- `QhTaskDetailSheet` 从内容高度打开。手指拖到中途停住时面板应停在同一位置，反向拖动时面板随之回移。
- 标题和正文复用 `QhCaretDocument`；只读状态不抢焦点，点进文字后才请求输入焦点并显示键盘。日期、待办和标签各有入口，重复任务支持「仅本次 / 整个系列」。
- `QuickAddDateTimeSheet` 同时用于快速录入和编辑。保存动作跟随当前外观预设，系统返回和遮罩关闭都走未保存修改判断。
- 日、三日和周时间轴空档直接新建完整编辑草稿，预填当天日期和整点。原样返回恢复时间轴位置。
- 加载完成或明确失败后才显示详情面板。任务内容变化不能先闪空面板；加载中关闭也要完成返回。
- 顶栏菜单记录打开它的输入来源。触摸只显示菜单，不请求菜单项焦点；键盘和手柄才转移焦点。
- 所有任务来源共用 `Index` 根层详情。搜索结果、日历、矩阵和已完成归档不得再推一条
  独立详情路由，也不得复制遮罩或键盘逻辑。
- `Index.onBackPress` 和 `NavDestination.onBackPressed` 都先调用同一个编辑器返回处理。
  从已完成归档打开任务时，系统返回先处理编辑器当前层。任务详情关闭后回到原列表位置，
  再次返回才离开归档页。`TaskEditorPage` 为内部表单提供自己的 `ChildNavigation`，沿用弹层的关闭回调。

### RepeatSettingsSheet

- 频率：不重复、每天、每周、每月、每年；
- 间隔：1–99；
- 每周选择周一至周日，至少保留一天；
- 每月日期 1–31，短月按最后一天；
- 结束：永不、日期、次数；
- 保存时保留已有 `instances` 和 `excludeDates`；
- 单次实例编辑器只显示系列规则，不允许直接改整个系列。

### MatrixView / MatrixQuadrantView

- 顶部横向 chips：全部来源、工作、学习、生活、财务；支持多选；
- 2×2 等高网格，四象限顶部与筛选条之间保留 12vp；
- 每个象限独立 `Scroll`，因此不会互相带动；
- 象限使用 22vp 圆角和 18% 强调色描边；
- 卡片最小 64vp，左侧 3vp 色条，标题正常两行、最大字号最多六行；
- 卡片不包含 checkbox、滑动完成或完成菜单；
- 整张任务卡进入编辑器。

## 4. 截图基线

业务 fixture 截图使用专用模拟器：

- 物理尺寸：`1170×2532`；
- density：`480`（3.0 倍）；
- 逻辑视口：`390×844vp`；
- 原图：`1170×2532`；
- 归一化图：`390×844`。

因此 48vp 控件在原图中是 144px，在归一化图中仍是 48px，不会出现审计指出的
“48vp 显示为约 40px”。

目录：`docs/harmony/evidence/calendar-matrix/`。

| 文件 | 覆盖 |
| --- | --- |
| `today-fixture-light.png` | `fixtures.screens.today` 四任务 |
| `calendar-light.png` | 月历浅色、分类圆点、标题条、`+N` |
| `calendar-dark.png` | 月历深色 |
| `calendar-expanded.png` | 月历内部展开当天任务，复用 `QhTaskRow` |
| `matrix-light.png` | `fixtures.screens.matrix` 四象限四任务 |
| `repeat-cross-month.png` | fixture 周重复在 12 月跨月投影 |

每个文件都有 `-390.png` 版本。

### M5 日历六视图

目录：`docs/harmony/evidence/calendar-views/`。

| 文件 | 覆盖 |
| --- | --- |
| `list-light` / `day-light` / `three-day-light` / `week-light` / `month-light` / `year-light` | 六视图浅色 |
| `week-dark` / `day-dark` | 时间轴深色与当前时间线 |
| `blank-slot-create-light` | 点击 13:00 空档，快速录入带入日期与时间 |
| `week-cross-day-light` / `list-cross-day-light` | 连续跨日条与日期分组 |
| `month-simple-light` | 简约月历、分类圆点和选中日列表 |
| `year-to-month-light` | 年视图点月进入月视图 |
| `list-empty-light` / `month-empty-light` / `year-empty-light` | 三类空态 |
| `list/day/three-day/week/month-font200` | 五视图 200% 字体 |
| `month-simple-font200` | 简约月历 200% 字体 |
| `year-font200-top/bottom` | 年视图内部滚动 |

### M4b 图标、Gallery 与大字体验收

目录：`docs/harmony/evidence/parity-fix/m4b/` 和
`docs/harmony/evidence/parity-fix/icons/`。

| 文件 | 覆盖 |
| --- | --- |
| `gallery-light-top/middle/bottom/end` | 浅色 Gallery 的 01–07 组件分段与末段空态 |
| `gallery-dark-top/middle/bottom/end` | 深色 Gallery 对应分段 |
| `icons/shared-icons-light` | 49/49 共享 SVG 图标总览 |
| `icons/shared-icons-dark` | 深色图标着色 |
| `today-light/dark` | 今天区段卡、页头字号、分类 tint badge |
| `quick-add-light/dark` | 快速录入解析 chips 与固定 fixture |
| `editor-light/dark` | 编辑器 Sheet、工具位、日期时间 pill |
| `today-empty-*` / `inbox-empty-*` | today、inbox 与错误态语义图标 |
| `*-font200` | 系统字体 200% 下 Gallery、今天、快速录入、编辑器、空态 |

`GalleryAbility` 不是产品页，不挂底栏和产品顶栏；浅色/深色和“组件/图标”切换
只出现在 Gallery 外壳。产品页的 `QhTopBar` 会随字体高度增长，副标题使用自适应
字号，200% 字体下不裁切标题、日期和计数。

### M12 Form Kit 卡片

目录：`docs/harmony/evidence/form-kit/`。

| 文件 | 覆盖 |
| --- | --- |
| `today-2x2-light` / `today-2x2-dark` | 2×2、逾期与今天、系统浅/深色 |
| `today-4x4-light` / `today-4x4-dark` | 4×4、八项任务 |
| `today-2x2-font200-light` | 大字体下保留日期、计数和一条完整任务 |
| `upcoming-2x2-light` | 今天为空时回退“接下来 N 项安排” |
| `empty-2x2-light` | 完全空态 |

`week_calendar` 于 2026-11-29 新增：今天起五列、每列 2–4 个任务槽、`+N` 溢出、
重叠时间强调、右下加号，以及日期/空白区深链。当前只有源码、Hypium 和 debug HAP 构建记录；
HDC 目标离线，桌面挂载与截图尚待补验。

卡片只用资源颜色和共享间距/字号/圆角语义值；不引入第二套业务数据或品牌 token。

### M4a parity fix 截图

目录：`docs/harmony/evidence/parity-fix/`：

| 文件 | 覆盖 |
| --- | --- |
| `quick-add-parsed.png` | 日期/时间/优先级/标签 chips 和净标题 |
| `editor-sheet-top.png` | 遮罩、拖拽条、顶部工具位、日期时间 pill |
| `editor-advanced.png` | 结束字段、父任务、看板、链接、重复 |
| `today-sections.png` | 连续区段 Surface、页头字号、tint 分类 badge |

原图 `1170×2532`，`-390.png` 为 `390×844`。

## 5. 历史组件截图

Gallery 与 M2 任务证据仍在 `docs/harmony/evidence/` 和
`docs/harmony/evidence/tasks/`。这些旧截图来自 `1320×2232 / 440×744vp`
实例，只保留作历史记录，不作为 390×844vp parity 金标。

## 6. M7 任务与管理组件

| 组件 | 覆盖 |
| --- | --- |
| `TaskListView` | 未来日期分组、跨日/重复实例、已完成折叠与隐藏 |
| `CompletedArchivePage` | 全部已完成、取消完成、打开编辑、空态和设置父级返回 |
| `TaskManagementPage` | 清单、分类、标签三分区及归档恢复/引用保护 |
| `ManagementEditorSheet` | 名称、标签所属清单、颜色和内置 emoji 选择 |

M7 证据目录为 `docs/harmony/evidence/tasks-meta/`，覆盖未来页浅色/深色/200% 字号、
已完成折叠/展开、归档、设置入口和三类管理页。原图为 `1170×2532`，归一化图为
`390×844`。

## 全局外观 v2 生产入口

表单动作集中回归使用 `python3 harmony/scripts/verify-action-forms.py --target "$QH_HDC_TARGET" --out /tmp/qh-action-evidence`。先指定独立验收设备；脚本补入专用合成记录，从应用入口操作，按动作保存控件树、版本与结果。

使用 `--cases list-isolation` 验证相同结构的两份清单，依次切换 A→B→A 并检查任务归属。同日排期的 `harmony/scripts/verify-same-day-schedule.py` 还接收 `--commit` 和实际安装的 `--hap`，输出可交给 `tools/ui_journeys.py date --compare` 的报告。

带固定操作区的长表单使用 `QhFormLayout` 的纵向 Flex。页头与操作区保留固有尺寸，正文超过面板上限后收缩为滚动区，短表单仍随内容取高。使用 `--cases context-filter-overflow` 从矩阵和日历分别核对长筛选的视口、操作按钮和返回。

`requestQhInputFocus` 用于用户主动开始输入。`requestQhFocus` 用于恢复来源焦点。用 `--cases checklist-editor-input checklist-quick-input` 从两个入口添加待办，直接输入到新行，再核对应用与取消。

任务检索的生产层由 `TaskSearchPage` 和 `GlobalSearchLogic` 共用字段匹配。当前范围先依实际来源投影任务，全局按完成状态与更新时间排序。可运行 `harmony/scripts/verify-search-metadata.py --target "$QH_HDC_TARGET" --out /tmp/qh-search-meta --expect hit --check-order`，分别查只存在于链接、待办标题、所属清单标签和看板列名中的合成词。

本节对应共享目录 `design/layout-v2.json` 的 38 个场景和 24 个页面作用域。区块名用于外观编辑器，生产页面继续读取实际日期、数量和数据。每个原生入口使用所属页面的作用域。实际走查和其余源码核对见[本批证据](evidence/appearance-v2/README.md)。

| 场景与所属页面 | 原生入口与区块行为 | 核对类型 |
| --- | --- | --- |
| `editor`, `confirm`, `date`, `time`, `repeat` → `editor` | 点任务进入 `TaskEditorPage`，高级设置的删除用 `QhDialog`。正文在标题和描述后排列待办、安排、标签。保存根据 `actions` 在表单顶或底。日期、时间和重复分别走 `QhPickers`、`QuickAddDateTimeSheet` 与 `RepeatSettingsSheet`。 | 编辑设备走查、控件接线 |
| `today`, `todaymenu`, `quick` → `today` | 侧栏今天、页头三点、悬浮加号。`TaskListView` 把逾期置于业务固定位置并排列今天与已完成。`TaskPageHeader` 使用 `QhMenu`；主加号、矩阵/日历新建和桌面快捷入口进入 `TaskEditorPage` 创建态，分享文字才打开 `TaskQuickAddSheet`。 | 今天设备走查、菜单与新建/分享接线 |
| `work`, `board`, `menu` → `work` | 侧栏普通清单，页头下方的列表/看板分段及三点。`TaskListView` 保留逾期与已完成的独立行为，活跃任务按照今天与稍后展示并保留父子任务一起。`TaskBoardView` 用横向列或纵向组，移动菜单和拖放都使用同一业务入口。 | 清单和看板设备走查、三点菜单接线 |
| `inbox`, `upcoming` | 侧栏收集箱与未来七天。收集箱可排待整理和已完成。未来七天按 Android 同构分为明天、周末、未来 7 天三个活动区段，空区段省略，统一显示已完成。 | 入口与数据分组接线 |
| `matrix`, `filter` → `matrix` | 底栏矩阵 → 筛选。`MatrixView` 的四象限两行两列或纵向；四种语义和打开详情保留。`ContextFilterSheet` 中来源/分类留在固定位置，清单、标签、优先级可移动与切换横向标签/纵向选项。 | 矩阵设备走查、筛选接线 |
| `calendar`, `timeline`, `year`, `agenda`, `calmenu`, `caldisplay` → `calendar` | 底栏日历 → 三点 → 视图与显示。`CalendarWorkspace` 承载两种月历、年历、日/三日/周时间轴与日程列表。月历可调整摘要和日期网格，日期顺序保持。日程列表保留更早日期，所选日期及后续日程可调组序。年历三/两列，时间轴采用 64/48vp 小时间距。`QhMenu` 两级复用同一命令与焦点返回。 | 年历和两级菜单设备走查、其余视图接线与坐标单测 |
| `search` | 页头或侧栏搜索。`TaskSearchPage` 调整范围与输入框关系及任务、标签两个区块。清单结果有独立固定入口。已有任务、清单和标签回跳与当前范围日历只读日程保留。 | 三种结果入口与排布接线 |
| `manage` | 侧栏管理 → 清单。`TaskManagementPage` 调整当前清单和归档清单，筛选器、分类和按清单分组的标签页继续通过各自标签打开。 | 入口与排布接线 |
| `plan`, `review` | 今天页头安排今天、今天或侧栏每周回顾。`DayPlanPage` 排列已安排与候选，沿用虚拟列表和保存计划。`WeeklyReviewPage` 排列跟进与已完成，下周到期是固定内容。 | 入口与排布接线 |
| `templates` | 侧栏管理或普通清单三点菜单。`ListTemplatesPage` 调整模板库与套用表单。选择后可保留库和目标表单，上移/下移保存或创建操作沿用原校验。 | 入口与排布接线 |
| `archive`, `trash` | 「已完成」从侧栏或设置进入，按本周和更早分组。长按与任务主页共用 `Index.quickActions`；点行进详情，关闭回原归档。「最近删除」恢复原清单、直接删除或撤销；页头可进入多选，行或复选框切换选中，页头提供全选/取消全选，底部批量删除并给出撤销。保留时间在设置中选择。 | 入口、回调、分组源码接线 |
| `appearance`, `settings`, `drawer` | 「我的」与侧栏设置复用 `QhSettingsHome`。点外观直接进入 `AppearancePage`，显示模式、配色、字号当页生效。「页面与控件」与「主题规则」各自展开，草稿预览占满窗口，返回继续改同一份草稿。 | 真实路由与草稿接线 |
| `sync`, `account`, `backup`, `conflict` | 从「我的」或侧栏设置点账号、同步与备份，`Index` 将表单叠在发起页上。`SyncSettingsPage` 使用 `QhFormHost` 的居中表单，清辉账号和 S3 入口在同步表单内。清辉账号、S3 和冲突从同步打开后返回该表单。导入、退出和清除 S3 会在最上层确认。 | 最终宿主和返回接线 |
| `external` | 设置 → 外部日历订阅，以及日历/搜索打开的只读详情。`ExternalCalendarPage` 排列状态和订阅列表，月历和搜索把日程交给 `Index` 的 `QhExternalEventDialog`。添加订阅使用 `QhFormHost`，详情使用 `QhContentDialog`。 | 订阅与只读详情接线 |
| `controls`, `widget`, `weekWidget` | 控件状态由外观预览与各生产场景共同覆盖。`TodayTasksCard` 与 `WeekTasksCard` 读取 Form Kit 绑定；日期、任务、加号、主题颜色、圆角和间距由应用绘制。今日加号固定右上；周历加号固定右下。桌面外框和卡片宿主交互由系统提供。 | 控件接线、旧卡片绑定单测 |

| 角色 | 样式消费位置 |
| --- | --- |
| `button`, `icon`, `fab`, `input` | `QhButton`、`QhTextButton`、`QhIconButton`、`QhFloatingActionButton`、`QhTextField`。编辑器和录入的原生文本框也消费 `input` 焦点色。 |
| `top`, `nav`, `heading`, `segment`, `chip` | `QhTopBar`、主分区页头、`QhBottomBar`、`QhSectionHeader`、`QhSegmented`、`QhChip` 和 `QhFilterChip`。 |
| `check`, `radio`, `toggle`, `progress` | 任务行及编辑待办的 `QhTaskCheckbox`、批量选择、设置单选行和 `QhSwitch`、编辑待办的 `QhProgress`。 |
| `card`, `row`, `line`, `empty` | 任务卡、搜索结果、设置、管理与各业务分组。`QhTaskRow` 按页面分隔规则绘制，`QhDivider` 和 `QhEmptyState` 消费各自角色。 |
| `menu`, `sheet`, `dialog`, `feedback` | `QhMenu` 主/二级菜单、各原生业务底部面板、`QhDialog`、`QhSnackbar` 的撤销/回执。 |
| `date`, `time`, `event`, `quadrant`, `column` | 选择日期、月历日期、时间选择与时间轴、日程条、矩阵象限和看板列。语义色保留逾期、今天定位线及各象限归属。 |
| `drawer`, `widget` | 原生侧边栏表面与选中行，Form Kit 自有正文。 |

十三项布局键的宿主分别是页头 `title`、底栏 `nav`、表单 `actions`、短菜单 `menupos`、筛选 `options`、月/年历 `month`、矩阵 `matrix`、看板 `board`、搜索 `search`、时轴 `timeline`、普通行 `divider`、确认 `dialog` 和录入 `quick`。窄屏或系统大字号可重排矩阵、年历、搜索和录入。日期网格按七列日期语义排布。系统键盘、系统权限、分享面板和桌面宿主沿用平台行为。

`5c2150a` 后的两套布局用表面与留白分隔矩阵、看板和年历卡片。矩阵色条、年历选中浅底与日程点仍可识别。矩阵任务、看板标题和月份由键盘焦点状态单独绘制轮廓。看板列为 Line 容器、列内任务卡为 Surface，列与卡靠底色、圆角和间距分开。搜索结果沿用焦点描边，设置选项使用共用标签或单选控件。

### 助手与分组交互修正

AI 回复使用 `AgentMessageContent`，只在长按识别时启动矩形扩散。终态优先于旧审批。任务列表的 `QhSectionHeader` 将折叠操作与数量放在一起，日历保留原布局。见[共同体验](../AGENT_PAGE_UX.md)和[遮罩](../UI_SCRIM.md)。
