# 新页面设计与组件选用指南

拿到一个新功能，先写出「谁从哪里进来，要对什么对象做什么」。例如「从我的进入，保存经常使用的地点，之后能找到并修改」。拿这句话选页面、选组件，再画正常状态和最容易出错的一步。[手册第 6 页有这条路径的图解](../design/ui-guide.html#p6)。

设置、完成归档和六种日历视图在 2026-11-28 做过一次从生产入口到公共宿主的跨端复盘，根因与后续门禁见[设置与日历跨端偏差复盘](UI_PARITY_REVIEW_2026-11-28.md)。

## 新页面从入口搭起

用 `python3 tools/ui_journeys.py <场景名>` 查询安卓参考版本、两端入口和需要观察的阶段。使用同组数据的设备报告可逐阶段比较。确定性规则、原生宿主与后续差异走查见[双端界面基础](UI_FOUNDATION.md)。

先在[呈现与接线目录](../design/parity/presentations.json)找用户的动作。每条记录给出两端实际调用公共组件的文件及符号，路径分别从 Android 的 `app/src/` 和鸿蒙的 `harmony/entry/src/main/ets/` 起算。`controls` 指向 Gallery；桌面卡片指向系统注册项。点开已有产品入口，再沿回调读到最后一个宿主。开发者在其中补本页内容和回调。

| 要决定的事 | 由谁负责 | 新入口如何接入 |
| --- | --- | --- |
| 点一个对象可以做什么 | 领域层区分可写任务、只读外部日程、配置和历史记录。页面传对象或稳定 ID | 搜索、日历列表和时间轴选同一只读日程，都交给应用级事件详情宿主。正文、来源、打开链接和关闭行为只实现一次。 |
| 视图从哪里进、回到哪里 | 壳层保存日程主页、主分区和来源栈。编辑草稿由会话持有 | 按 `taskHome`、`mainTab`、`childPage`、`taskDetail` 或 `inlineSearch` 选入口。多来源复用同一目的地，关闭时将滚动、查询和焦点交还实际来源。 |
| 弹层如何进入和关闭 | 平台的窗口或模态宿主拥有唯一遮罩、返回和入场进度 | 居中可编辑表单在安卓用 `QhAlertDialog` 内容槽，在鸿蒙用 `QhFormHost` 的 dialog 形式；鸿蒙只读全文使用 `QhContentDialog`。简单确认用 `QhConfirmDialog` / `QhDialog`。选择日期与时间用库里的选择器。业务只提供标题、内容和动作。鸿蒙表单由公共宿主接收空白点击，系统窗口和系统菜单由系统绘制遮罩。 |
| 菜单位置、手势和点击反馈 | 锚定命令由菜单取得触发器位置，拖动由组件单独持有当前进度 | 表面、遮罩、标题随同一进度变化。手指接管时打断吸附，从当前可见位置继续。点击确认、真正拖动、松手吸附各自有可观察的结果。 |
| 哪些状态在别的设备出现 | 数据协议区分工作区记录、设备偏好及临时草稿 | 分类和名称属于工作区，同步要覆盖新建、改名、删除和旧服务端。抽屉开合、上次选中的主页和外观偏好属于本机。 |

**接入实例**　假设从清单和搜索新增「查看订阅说明」。两个调用者都只上报所选订阅，由同一个详情宿主生成可滚动全文。空说明省略该段，长说明能读到末尾；关闭后搜索词、范围及结果位置仍在。确实需要新的呈现形式时，先约定状态归属、进入方式、取消方式及输入输出，再给每端加一个有真实调用方的适配器。未来 iOS 可以沿用同一行的行为与测试数据，另填 SwiftUI 的生产入口。

**验收**　构建会核对场景登记、生产调用点与少数关键宿主的归属。功能验收另取同一份数据，从两个来源走一次目标动作及返回；可交互动画在手指按住和回拖时观察，自动动画保留起始、中间与结束画面。记录里把源码接线、行为实测与尚待观察的项分别标出。一批功能集中验证一次。

### 从已调好的安卓动作接入表单

从同一份安卓试用代码打开入口、回调、状态分支和最终宿主。把动作登记在 [actions.json](../design/parity/actions.json)，每个平台按顺序写生产文件、函数、可选的分支或回调范围以及必须执行的调用。场景自身入口写 `sceneRoot`，构建同时比对场景呈现和动作终点。例如「清单 → 模板库」走整页；「同一清单 → 保存为模板」在当前清单弹出居中表单。两条动作分别登记。Android 的路径从 `app/src/main/java/com/qinghui/tasks/` 起算，鸿蒙从 `harmony/entry/src/main/ets/` 起算。

鸿蒙可编辑表单复用 `QhFormHost`。居中表单传 `presentation: 'dialog'`，短表单底部面板传 `presentation: 'sheet'`。业务组件持有草稿、校验和保存回调，通过 `body: () => { this.fields() }` 传内容。普通表单用宿主的标题和主次操作；有独立工具栏、键盘布局或可变高度的面板可传 `customPanel: true`。每个底部表单显式传 dismissOnBackdrop。点空白的结果从安卓面板根布局读取，系统返回独立关闭最上层，关闭后回实际触发器。只读详情沿用 `QhContentDialog`；跟手阅读面板由 `QhTaskDetailSheet` 驱动。

集中回归从同一初始状态操作。表单至少验证取消保留原值、保存只执行一次、最内层返回、从两个来源打开。直接拖动增加按住和回拖断言。新页面至少登记一个生产动作；仅有展示或仍沿用场景级检查的既有入口列在 sceneOnly。两端构建检查已登记动作以及鸿蒙生产表单的调用者；设备证据另记实际验证的用户路径。

## 1. 先选页面，再选控件

| 用户要做的事 | 优先采用 | 开工前要决定 |
| --- | --- | --- |
| 反复切换一组同级内容 | 主页面或同页分段选择 | 平级且高频的目的地可占主导航。注明选中项、返回和重新打开的落点。 |
| 浏览一批记录、看详情、编辑多项资料 | 可返回的整屏子页 | 顶栏标对象和动作，列表保留滚动位置。保存成功回来源，失败留在原处继续改。 |
| 对当前对象选一个命令 | 按钮旁的菜单 | 触发器要指向具体对象。可直接完成的动作当场执行，需填写资料的动作再进入编辑。 |
| 在当前上下文改少量相关值 | 短表单面板 | 初始值来自对象，输入先写草稿。约定应用、取消、系统返回、键盘出现时各发生什么。 |
| 决定一件有明确后果的事情 | 确认弹窗 | 写清对象和后果，按钮用「移除」「放弃修改」这类动词。普通勾选和可立即撤销的操作优先就地反馈。 |
| 切一个独立开关、确认轻量结果 | 行内开关、行内提示或 Snackbar | 即时生效的开关直接操作。能撤销的动作给撤销入口，输入错误留在对应字段旁。 |

页面草图标出标题、内容组、首要动作和必要的次要动作。同类行以标题和摘要的对齐方式组织，按下时给出反馈。同组行共用一个表面，用组间距分开不同内容。若用户要拖动整块内容或在一条记录内操作多个字段，可让它成为独立卡片。独立主按钮用填充和动词，次要命令用文字或带动作名的图标。键盘焦点出现时再显示清晰的焦点轮廓。正文只解释用户此刻需要做的决定。[视觉层级与文案](DESIGN.md#ui-copy-and-interaction) · [返回与转场](DESIGN.md#navigation-motion)

<a id="interaction-ownership"></a>

### 从安卓现有功能移植一个交互

从真实入口找到 Android 中按钮的回调，继续跟到展示内容的宿主和返回动作。写出操作对象、弹出位置、拖动什么、取消后回到哪里，再选组件。主色、圆角和字体取当前组件的角色令牌。

| 新功能中的动作 | 宿主与状态归属 | 集中走查时看什么 |
| --- | --- | --- |
| 在同级标签间切换 | 导航保存唯一的当前项。图标颜色、指示器和读屏选中态都从这个值派生。 | 连点两项，底栏只亮一项，切回时保留滚动。 |
| 展开覆盖在当前页上的导航 | 抽屉用同一个拖动进度驱动面板、正文和遮罩，收起结束后释放遮罩。选择主页时保存它的标识。 | 在内容区起拖，停住、回拖、松手。关闭最后一帧仍能看见来源页。 |
| 进入下一层整屏内容 | 路由栈保存来源。鸿蒙使用标准 `NavDestination` 的系统转场，安卓复用 `QhChildPageHost`。只有位于最上层的临时表单或菜单先消费返回。 | 顶栏和系统边缘都能返回。半途撤回仍留在子页，从两个来源打开分别返回。 |
| 在某个按钮上选一项 | 使用 `QhMenu` 锚定触发按钮，传稳定 ID 和当前值。字段菜单独立于通用更多菜单的外观偏好。 | 在列表中打开一行的菜单，核对动作对象。触屏关闭后轮廓消退，键盘仍能看见焦点。 |
| 看说明，或编辑相关字段 | 说明用单个居中对话框。日期等联动字段共用一份草稿，首屏内容就绪后一同出现。 | 看出现途中的一帧，正文、工具和遮罩齐备。系统返回先关最内层，取消后回到原值。 |

例如新增「提醒方式」，如果只需选「通知」或「静音」，给字段菜单传两项即可。如果要编辑多个提醒时间，复用时间面板。已有公共实现缺少某个必需事件时才扩展接口，两端在相同的生产入口接入后更新组件表。

<a id="component-lookup"></a>

## 2. 按用途找现成组件

清辉已有自己的 `Qh` 组件库，安卓基于 Compose，鸿蒙基于 ArkUI。品牌按钮、菜单和弹窗从下表取。键盘、系统权限和文件选择由系统呈现。表内是功能分支的**实际声明名**。安卓文件从 `app/src/main/java/com/qinghui/tasks/design/` 找，鸿蒙文件从 `harmony/entry/src/main/ets/components/` 找。页面层组合已有组件，状态和事件由调用方传入。

iOS 的[现有编辑页](../ios/QinghuiTasks/Sources/QinghuiTasksApp/TaskEditorView.swift)使用 SwiftUI 确认对话框。第一次接新功能时，只移植这条路径用到的品牌组件。沿用相同的文案、取消规则、焦点与状态规格，完成后补上 iOS 调用名。

| 需要的界面元素 | Android · Compose | HarmonyOS · ArkUI | 使用要点 |
| --- | --- | --- | --- |
| 提交、次操作、纯图标入口 | `QhButtons.kt` 中的 `QhButton`、`QhTextButton`、`QhIconButton` | `QhPrimitives.ets` 中的同名组件 | 主按钮给当前主要动作，取消可用文字按钮。纯图标要有可读动作名。 |
| 可输入的名称、说明或地址 | `QhInput.kt` 中的 `QhOutlinedTextField` | `QhPrimitives.ets` 中的 `QhTextField`，设置与同步表单传 `labelInside` | 传入当前值和变更回调。标签放进输入容器，页面不再重复标题。调用方持有草稿，字段就近展示校验失败原因。 |
| 开关、多选、单选、可选标签 | `QhSelection.kt` 中的 `QhSwitch`、`QhCheckbox`、`QhRadioButton`、`QhFilterChip` | `QhPrimitives.ets` 中的同名组件 | 独立开关用 Switch，选一个用 Radio，多选用 Checkbox，短筛选项可用 Chip。选中态要能看见、能读出。 |
| 标题、子页的进入与返回 | `QhTopAppBar.kt` 的 `QhTopAppBar`，`QhChildPageHost.kt` 的 `QhChildPageHost` | `QhNavigation.ets` 的 `QhTopBar`，路由沿用 `pages/Index.ets` 的 `Navigation` / `NavPathStack` | 顶栏返回与系统返回走同一来源。中途取消返回，应停在当前页。 |
| 记录列表、分组、空态 | `QhTaskRow.kt` 的 `QhSectionHeader`，`QhFeedback.kt` 的 `QhEmptyState` | `QhBusiness.ets` 中的同名组件 | 任务才使用 `QhTaskRow`。普通记录用标题、摘要、尾部操作组合，空态有明确的下一步。 |
| 设置分区、卡片、入口行和等权选项 | `design/QhSettings.kt` 的 `QhSettingsSectionTitle`、`QhSettingsSurface`、`QhSettingsIconTile`、`QhSettingsActionRow`；等权选项沿用 `QhChip(singleChoice)` 组合 | `components/QhSettings.ets` 的 `QhSettingsSectionTitle`、`QhSettingsSurface`、`QhSettingsIconTile`、`QhSettingsActionRow`、`QhSettingsChoiceGrid` | 设置首页两组入口一律读取 `QhInteractionRules.settingsShortcutGridColumns`。显示模式、字号、品牌和月历选项使用等宽网格及 `singleChoice`，页面不另画背景或尺寸。 |
| 当前对象的更多操作 | `QhMenu.kt` 的 `QhMenu` | `QhMenu.ets` 的 `QhMenu` | 把命令与目标记录绑定。打开菜单时保留当前选择，关闭后焦点回触发器。 |
| 移除、放弃等二选一确认 | `QhManagementDialogs.kt` 的 `QhConfirmDialog`。需要自定义内容可查 `QhDialogs.kt` 的 `QhAlertDialog` | `QhFeedback.ets` 的 `QhDialog` | 组件接收文案和回调，页面决定是否显示、取消与提交。没有取消动作的说明只显示确认键，不保留空按钮。鸿蒙由宿主负责模态遮罩与返回。 |
| 打开可滚动的只读详情 | `QhAlertDialog` 提供正文，外部事件统一由 `ExternalCalendarPageHost` 展示 | `QhContentDialog` 提供正文槽和底部动作，外部事件由 `Index` 调用 `QhExternalEventDialog`。订阅的新增表单另经 `ExternalCalendarCreateDialog` 进入 `QhFormHost` | 列表和搜索把同一记录交给公共入口。关闭时回原列表项或原查询，较长正文独立滚动。 |
| 选日期或时间 | `QhPickers.kt` 的 `QhDatePickerDialog`、`QhTimePickerDialog` | `QhPickers.ets` 中的同名组件 | 传已有值，只在确认后写回。取消回到原字段。 |
| 短操作反馈、忙碌中 | `QhFeedback.kt` 的 `QhSnackbar`，`QhSnackbar.kt` 的 `QhSnackbarHost`。`QhProgress.kt` 的 `QhCircularProgressIndicator` | `QhFeedback.ets` 的 `QhSnackbar`，`QhPrimitives.ets` 的 `QhProgress` | 正在提交时防止重复触发。结果可撤销时，把对应操作接到提示上。 |
| 自定义表单底部面板 | `QhFeedback.kt` 的 `QhSheetSurface` 提供外观和内容槽，呈现、返回和键盘由宿主处理 | `QhFormHost.ets` 的 `QhFormHost` 提供内容槽、主次动作和模态返回，支持底部与居中形式 | 选择安卓相同动作的实际宿主。在业务组件内保管草稿，复用宿主遮罩与转场。 |

**点击与滑动也随组件复用。** 按钮交给现有组件处理按压、松手和禁用。长列表交给平台滚动容器，子页交给对应导航宿主，返回时恢复原行位置。只有新增直接拖动的对象才另定拖动轴、边界和松手落点，并观察手指按住时的画面。

**设置页面复用规则。**

- 设置首页和设置子页先复用 `QhSettings*`。页面层只提供数据、选中态和事件，不重画分区标题、卡片圆角、图标底、操作行或尾部箭头。
- 设置入口列数由 `design/tokens.json` 的 `control.settingsShortcutColumns` 决定，并两端通过 `QhInteractionRules.settingsShortcutGridColumns(itemCount)` 计算。当前固定为 3 列，四项目录排成三列加一项。
- 设置首页两个分区标题和全部生产入口名称由 `design/parity/interaction-rules.json` 的 `settings.home` 生成。页面内部路由可以不同，显示名称统一调用 `QhInteractionRules.settingsHomeSectionTitle` 和 `settingsHomeLabel`。
- 显示模式、字体大小、品牌配色、月历密度、标题字数和字号等一组等权选项必须进入 `QhSettingsChoiceGrid`。等权选项的可见表面和触控高度都为 48，未选项透明，选中项使用品牌浅底；品牌色样通过 `leadingColors` 传入。页面不得用 Filter chip、裸 `Select` 或自制 Rectangle 重建同类选择。
- 设置、账号和备份字段优先使用 `QhTextField(labelInside: true)`。空值且未聚焦时标签以正文大小作为容器内占位，聚焦或有值后上浮，容器保持稳定高度；标签、值、帮助和错误都由输入容器组织，字段外不重复同名小标题。
- 说明文字以 Android 生产界面为准。只有同一选项在 Android 已存在的说明才能显示，不能因为字段难理解而另加页内副标题、卡片头或帮助段。操作解释放入标题旁的信息按钮。
- 居中表单和正文弹层复用各自公共宿主。鸿蒙的 `QhContentDialog`、`QhFormHost` 滚动区固定关闭可见滚动条，页面不得重新打开 `BarState.Auto`。
- 信息、同步说明和只读详情没有次操作时传空次动作，公共宿主必须省略该按钮。页面不得保留空按钮或另加一层自绘遮罩。
- 同一组次要动作使用同一按钮变体。同步页的“导出备份”和“导入备份”都使用文字按钮，不把其中一个改成填充按钮或输入框底色。
- 已完成模式的标题和说明只从 `design/parity/interaction-rules.json` 的 `settings.completedModes` 生成，页面不得复制中文文案。
- 已登录账号页按账号身份卡、切换/退出动作行、服务器与自动同步卡、同步摘要排列。两个账号动作都从左侧开始；同步完成摘要写入本机，重开账号和同步页仍显示服务端拉取与推送数量。
- “本周/更早”分组只调用 `QhInteractionRules.completedInCurrentWeek`。页面不再各自比较日期字符串，周起点、时区和完成时间回退只由共享规则维护。

**日历页面复用规则。**

- 日、三日和周视图复用 `QhCalendarAgenda`。定时任务按开始分钟定位并按结束时间占格；日视图不重复日期行，三日和周日期头使用数字星期，周范围标题允许完整显示。
- 列表视图复用 `QhCalendarListView` 的日期卡结构。日期与计数同组，不显示绿色装饰点；页头计数和列表都包含同一筛选范围内的只读外部日程。
- 年视图复用 `QhCalendarYearView` 的 3 列 × 4 行月份布局。月、列表和年视图的外部日程计入共享投影，任务与外部日程仍保持不同领域和只读行为。
- “待安排”“调整排期”等二级主动作使用当前主题的 secondary 按钮。页面不得用中性灰或页面私有背景覆盖主题。

查实际调用时，从任一工作树执行以下命令。前两行能看到定义和生产调用方，后两行指向平台组件展示页，便于核对适用的状态。

```sh
git grep -n 'QhConfirmDialog(' android -- app/src/main
git grep -n 'QhDialog({' harmony -- harmony/entry/src/main/ets/pages
git ls-tree -r --name-only android -- app/src/debug/java/com/qinghui/tasks/QhGalleryActivity.kt
git ls-tree -r --name-only harmony -- harmony/entry/src/main/ets/pages/Gallery.ets
python3 tools/test_ui_interaction_foundation.py
python3 tools/check_ui_presentations.py android
python3 tools/check_ui_presentations.py harmony
```

<a id="reuse-or-add"></a>

## 3. 找不到完全合适的组件怎么办

| 遇到的情况 | 具体做法 | 下一位开发者在哪里找到它 |
| --- | --- | --- |
| 语义、操作和状态都相同 | 直接使用现有组件。文案、数据、启用状态和回调由页面提供。 | 上表中的声明与现有调用点。 |
| 行为相同，只缺一种确有用途的表现 | 先查已有变体与主题角色，例如危险按钮。确实缺少时才给原组件补一个命名变体，已有调用保留原默认值。 | 原组件 API、组件状态清单和 Gallery 中同一组示例。 |
| 只有本功能需要这种内容排列 | 在功能目录组合一个局部组件，使用业务名称，如 `PlaceRow`。让标题、地址、点击行和点菜单能独立验证。 | 功能页面和本端组件文档。 |
| 多处需要同一行为，或首次就需要两端统一的新交互 | 先确定真实调用方。另一端已有同用途契约就按原契约移植。遇到新的共同需求，把输入、内容槽、事件、状态归属和读屏行为写清，建立一个公共组件并接回真实调用处。 | 共享契约、组件目录、两端平台文档及 Gallery。组件只暴露值与事件，数据读写留在功能中。 |

**可编辑面板的公共接口**　若两个入口都需要承载不同表单，可共用标题、正文槽和底部操作槽。业务页保管草稿和验证结果，公共宿主管打开、关闭、返回、焦点回送和键盘避让。将按住拖到一半、反向拖回、松手吸附写成行为，再让两个入口使用同一实现。一个平台只有同名演示件时，先补齐这些能力，再列为可复用。

例如扩展公共按钮，两端分别在 `design/QhButtons.kt` 和 `components/QhPrimitives.ets` 补实现。新建有状态的公共容器时，在两端的 `design/` 和 `components/` 建独立文件，对外使用契约约定的事件。

**登记位置**　新共享控件在 [组件目录](../design/parity/components.json)登记标识、变体与适用状态，在[结构与交互](../design/parity/ANATOMY.md)描述槽位和事件。现有 `button`、`row`、`dialog` 等外观角色直接继承。新页面、场景或确需新增的角色登记在[外观目录](../design/layout-v2.json)，共用取值查[设计令牌](../design/tokens.json)。平台实现入口分别写在 `android` 的 `docs/android/COMPONENTS.md` 和 `harmony` 的 `docs/harmony/COMPONENTS.md`。一个普通按钮调用无需新建目录项。

<a id="worked-example"></a>

## 4. 从零搭一个「常用地点」页面

以下为新功能示例，图中的地点均为示例数据。设定为「我的」下可重复打开的地点簿。列表有一个「添加」入口，每行显示名称和地址。点整行打开编辑，点该行的更多菜单只操作这一条。

| 从哪里做到哪里 | 怎样组合 | 在正常入口应看到什么 |
| --- | --- | --- |
| 我的 → 地点簿 | 子页宿主 + 顶栏 + 局部地点行。菜单给「移除」，地址放在名称下。 | 首次的空态与已有记录共用顶栏「添加」。多条连续排列，列表返回「我的」。 |
| 添加或点行 → 编辑 → 保存 | 子页内组合两个项目输入框，分别标「名称」「地址」。顶栏放保存。编辑用本页草稿。 | 保存成功回原列表并显示新值。保存失败保留输入，取消保留原值。 |
| 办公室 → 更多 → 移除 | 用下方两端已有的确认框，传入同一对象、后果和动作名。 | 取消回原行，记录仍在。确认只移除「办公室」，保留其他地点。 |

两段示例都放在确认框的内容构建处。`place` 是打开菜单时选定的记录，含 `id` 和 `name`。页面提供关闭和移除回调，成功后更新列表，失败时保留记录。

```kotlin
QhConfirmDialog(
    title = "移除${place.name}？",
    message = "将从常用地点列表移除「${place.name}」。",
    confirmLabel = "移除",
    destructive = true,
    onDismiss = closeDialog,
    onConfirm = { removePlace(place.id) },
)
```

```typescript
QhDialog({
  dark: this.dark,
  title: `移除${place.name}？`,
  body: `将从常用地点列表移除「${place.name}」。`,
  confirmLabel: '移除', cancelLabel: '取消', confirmTone: 'danger',
  onCancel: () => this.closeRemoveDialog(),
  onConfirm: () => this.removePlace(place.id)
})
```

<a id="page-brief"></a>

## 5. 下一个需求可以直接填这张开工单

```text
用户从 ______ 进入，要对 ______ 完成 ______。
页面形式 ______。进入方式 ______，返回落点 ______，要恢复的状态 ______。
从上到下的区域 ______。首要动作 ______，次要动作放 ______。
每个动作选什么组件（本次涉及的平台）______。
直接复用 ______，局部组合 ______，需补库的能力及真实调用方 ______。
数据由 ______ 持有。保存成功 ______，取消 ______，出错后 ______。
从正常入口验证 ______。需要观察的按住、松手、键盘或返回中间状态 ______。
```

负责人把填好的开工单、正常状态和关键交互的示意图放在同一版设计中。实现时先打开列出的组件声明与调用点。验收以本次实际受影响的用户操作为单位，使用少量合成数据检查，再把可复用的新能力写回这里。
