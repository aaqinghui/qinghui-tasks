# Android 全局外观与布局 v2

从底栏「我的」或侧栏「设置」进入「外观」。安卓 1.5 内置清爽布局。早期导入格式和紧凑布局基底继续兼容。

## 配置和主题传递

- Gradle 将 `design/layout-v2.json` 和 `design/tokens.json` 作为只读资产打包。Android 读取 38 个场景、24 个所属页面、28 个控件角色及 13 项布局。包内只解析声明数据。
- `AppearanceCodec` 校验 UTF-8 64 KiB 上限、键与类型、枚举值、重复 JSON 键及区块完整排列。评审版六个 v1 变量转为 v2 字段。错误在草稿页显示，应用配置仍由 DataStore 提供。
- `AppearanceSettingsScreen` 独立保存草稿。显示模式、品牌、字号与动态取色点选后写入 DataStore。导入规则和布局调整独立预览，点「应用」才写入草稿。导出只包含 v2 规则。布局文件省略 `mode` 或 `brand` 时，解析器保留缺省状态，显示沿用本机偏好，重新导出仍省略。显式模式和品牌可设置回「沿用本机」。
- Compose 根部在读取偏好后创建页面。`QhResolvedAppearance` 按规则及色板变化解析一次，各原生入口通过 `QhAppearanceScene` 取得页面样式。无专属覆盖的页面继承全局，Dialog/Popup 使用当前页面的 CompositionLocal；日期、时间和重复选择器按共享目录进入编辑作用域。主区仍由 `RetainedPageHost` 保留组合与滚动状态。每个任务行只查已解析值。
- 继承顺序为预设、全局、全局控件、页面、页面控件。布局继承预设、全局和页面。显式布局、控件属性及区块次序可逐项恢复继承。改变预设保留例外。圆角与参考间距使用共享 `appearanceV2`，普通按钮默认 12/8dp，显式覆盖优先。参考间距 6/10/14dp，组件按其原有内边距偏移，触控区独立计算。
- 日期、时间、任务计数及清单内容来自生产状态。样例预览使用合成数据。外观只影响应用偏好和视图绘制，任务、账号和同步数据仍由原入口处理。

## 生产场景盘点

下表列出生产入口和相应验证方式。实测结果与证据见 [设备验收记录](../archive/android/DEVICE_ACCEPTANCE.md)。

| 场景 | 所属页 | 生产入口、布局消费与验证 |
| --- | --- | --- |
| `editor` | `editor` | 点任务或快速录入 → 详细设置，`QhTaskEditor` 移动保存和三个属性区块。实机验证关闭、脏检查和保存 |
| `today` | `today` | 侧栏 → 今天，`TaskPageContent` 编排今天和已完成，逾期与安排入口保留。测试打开、完成和撤销 |
| `work` | `work` | 侧栏 → 普通清单，`TaskPageContent` 编排今天与其余待办。搜索和手动排序维持同一列表。验证查询和行点击 |
| `quick` | `today` | 分享文字进入 `QuickAddDialog`，保留自然语言解析和工具行。主区加号、桌面快捷入口和「新任务」改为打开 `QhTaskEditor` 创建态，与编辑任务共用同一套标题、描述和工具布局。 |
| `search` | `search` | 任一主区放大镜或侧栏搜索，`GlobalTaskSearchScreen` 及 `SearchInputAndScope` 编排范围和结果。清单结果随任务组移动，三种结果独立可点击 |
| `manage` | `manage` | 侧栏 → 管理，`WorkspaceManagementScreen` 的清单、分类、标签和筛选器。清单内正常与归档区块可换序 |
| `board` | `work` | 普通清单 → 看板，`ProjectBoard` 横向列或纵向展开，沿用列 ID 与移卡入口。验证拖放、使用「移到」及撤销 |
| `matrix` | `matrix` | 底栏矩阵，`MatrixBoard` 四格或连续四组，主题保留红、品牌、琥珀、绿的业务含义。验证点卡编辑及返回 |
| `calendar` | `calendar` | 底栏日历 → 月历，`CalendarPageContent` 编排月历摘要和网格，`QhCalendarDayCell` 决定日期对齐。实测翻月、点日、展开和收起 |
| `timeline` | `calendar` | 日历 → 日／三日／周网格，`QhCalendarAgenda` 共用小时高度与拖放坐标，定位线保留。间隔点按仍打开对应小时。验证既有日周拖放与三日点按 |
| `menu` | `work` | 普通清单或收集箱三点，`QhMenu` 锚定/底表共享动作。验证多选、排序和触发按钮焦点 |
| `todaymenu` | `today` | 今天三点，`TaskOverflowMenu` 复用 `QhMenu`。验证多选和按返回关闭 |
| `calmenu` | `calendar` | 日历三点，`QhCalendarOverflowMenu` 复用 `QhMenu`。验证菜单位置与视图摘要 |
| `caldisplay` | `calendar` | 日历三点 → 视图与显示，`QhMenu` 保留二级到一级的返回和焦点恢复 |
| `filter` | `matrix` | 矩阵漏斗，`CalendarFilterSheet` 选项可用横标签或纵向列表。清单、标签、优先级可换序，分类固定在前。验证清除、应用、重开 |
| `appearance` | `appearance` | 设置或我的 → 外观，`AppearanceSettingsScreen` 显示模式、字号、色样与高级规则。验证导入、预览、应用、取消、恢复及导出 |
| `inbox` | `inbox` | 侧栏 → 收集箱，`TaskPageContent` 的待整理与已完成。验证任务、筛选与清单顺序 |
| `upcoming` | `upcoming` | 侧栏 → 未来 7 天，`TaskPageContent` 按真实日期处理明天和周末，其他日期继续可查 |
| `plan` | `plan` | 今天 → 安排今天，`DayPlanScreen` 编排已安排和候选，保存位置可切换。验证加入、排序和保存 |
| `review` | `review` | 今天 → 每周回顾，`WeeklyReviewScreen` 在各清单内编排待跟进和已完成。验证上一周/下一周及重新安排 |
| `templates` | `templates` | 普通清单 → 清单模板／保存为模板，`ListTemplateHost` 与套用表单同作用域。选中模板后在列表内显示目标表单。按区块规则定位并滚动至表单，返回先收起表单 |
| `archive` | `archive` | 侧栏及设置 → 已完成，`CompletedTasksArchiveScreen` 分本周和更早日期。验证已有完成任务打开，取消完成仍可撤销 |
| `trash` | `trash` | 侧栏 → 最近删除，`RecentlyDeletedScreen` 展示项目、来源及恢复。原清单不可用时在同一列表内显示恢复目标区块，按规则定位并滚动到目标，返回先收起选择 |
| `settings` | `settings` | 底栏 → 我的或侧栏 → 设置，共享 `SettingsHome` 编排偏好设置、账号与数据。验证子页返回原入口 |
| `sync` | `sync` | 设置 → 同步与备份，`QhSyncSettings` 编排状态、服务与恢复。验证本地入口和弹层返回 |
| `account` | `account` | 同步与备份 → 清辉服务器，`QhSyncServerSettings` 编排账号、服务器和本机自动同步。生产页无远端设备会话管理 |
| `backup` | `backup` | 同步与备份 → S3，`QhS3Settings` 编排远端字段和本次同步状态。备份文件选取由 Android 提供 |
| `conflict` | `conflict` | 同步与备份 → 处理同步冲突，`QhSyncConflictDialog` 为每个真实冲突编排手机与远端版本。无冲突时入口隐藏 |
| `external` | `external` | 设置 → 外部日历订阅，`ExternalCalendarScreen` 编排说明与订阅；日历点外部条目进入只读详情。真实网络增删依赖测试服务器 |
| `agenda` | `calendar` | 日历列表／周列表，`CalendarPageContent` 编排所选日期与其他日程。日期标题取任务实际日期 |
| `year` | `calendar` | 日历 → 年，`QhCalendarYearView` 使用两列/三列并保留日点和月计数，大字体两列 |
| `drawer` | `drawer` | 任一主区导航按钮，`QhDrawer` 编排任务视图、清单、偏好。验证路由和设置 |
| `date` | `editor` | 编辑或快速录入 → 日期，`QhDatePickerDialog`/ `QuickDateTimeSheet`。验证选日、清除和返回 |
| `time` | `editor` | 编辑／快速录入 → 时间，`QhTimePickerDialog`/ `QhWheelPicker`。验证小时分钟与选择结果 |
| `repeat` | `editor` | 编辑、录入日期面板 → 重复设置，`RepeatSettingsSheet`。验证周期、取消和返回 |
| `confirm` | `editor` | 编辑 → 更多设置 → 删除，`QhAlertDialog` 并排/上下排列。验证取消后恢复编辑 |
| `controls` | `controls` | 生产各组件分别继承自身页面；组合状态可在外观草稿的「控件状态」查看。单选、复选、开关、输入错误和进度有原生消费者 |
| `widget` | `widget` | Android 桌面 → 清辉今日／清辉周历／清辉快速添加，`WidgetAppearance` 从 DataStore 计算内容。今日加号固定右上，周历加号固定右下。宿主负责外框、尺寸、系统交互 |

系统状态栏图标、手势区、键盘、权限、分享和文件选择框延续 Android 宿主绘制。页面不进 Compose 树的部分以独立系统方式检查。排序仅针对目录列出的界面区块，保留组内业务顺序、日期顺序、矩阵语义和原有只读操作。

矩阵任务卡、看板任务卡和年历月格通过表面色及间距分开，矩阵和时间轴保留语义色条。普通卡片使用零描边及零投影。得到键盘焦点时绘制焦点环，年历选中月份通过浅底与读屏状态识别。设置只在紧凑分隔规则下绘制普通行的缩进浅线。

## 控件角色盘点

| 角色 | 生效处 |
| --- | --- |
| `button`、`icon`、`fab` | `QhButtons.kt` 主次与文字按钮、编辑工具、浮动添加。圆角、选定状态、焦点和间距使用角色值 |
| `top`、`nav`、`heading` | `QhTopAppBar`、`QhBottomBar`、`QhSectionHeader` 与设置分组。页头、选中条、组标题及行内对齐 |
| `input`、`segment`、`chip` | `QhInput`、`QhChip`、`SearchScopeControl`。焦点强调色、搜索互斥组选中勾、筛选标签形状 |
| `check`、`radio`、`toggle` | `QhTaskCheckbox`、`QhSelection`。修改标记和轨道的颜色、圆角和几何，点击区由触控下限控制 |
| `card`、`row` | 任务分组、搜索结果、清单管理、设置、矩阵与看板的原生行卡和状态表面 |
| `menu`、`sheet`、`dialog` | `QhMenu`、`QhDropdownMenu`、`QhSheetSurface`、`QhAlertDialog` 及录入和筛选面板 |
| `feedback`、`progress`、`empty` | `QhSnackbar`、`QhProgress`、`QhEmptyState`。撤销动作、加载及空态的原生内容 |
| `date`、`time`、`event` | 月/年历日期、日期面板、时间轮、日历标记和时间轴日程 |
| `quadrant`、`column` | `QhMatrixQuadrant` 与 `ProjectBoard`。圆角、组间距和组头，矩阵语义底色独立保留 |
| `drawer`、`widget`、`line` | 主侧栏、三块 RemoteViews 正文、`QhHorizontalDivider` 与各列表缩进浅线 |

## 布局规则对应

| 键 | 原生路径 |
| --- | --- |
| `title` | `QhTopAppBar` 和主区自定义页头的标题位置 |
| `nav` | `QhBottomBar` 图标在上或图文并排，大字体与窄宽度可回到上下 |
| `actions` | 任务编辑、外观、筛选、安排今天及同步表单的主操作位置 |
| `menupos` | `QhMenu` 贴触发按钮的 Popup 或底部操作表 |
| `options` | `QhFilterSection` 横向标签或纵向选项 |
| `month` | `QhCalendarDayCell`、日期面板与 `QhCalendarYearView` |
| `matrix` | `MatrixBoard` 四象限或按组纵向列表 |
| `board` | `ProjectBoard` 横向列表或纵向分组 |
| `search` | `SearchInputAndScope` 搜索输入与范围在同栏或两行 |
| `timeline` | `QhCalendarAgenda` 日/周/三日的刻度点按、拖放坐标和定位线 |
| `divider` | `QhRowDivider` 普通列表用留白或浅色缩进分隔 |
| `dialog` | `QhAlertDialog` 普通确认操作并排或上下排列 |
| `quick` | `QuickAddDialog` 主操作在独立行或与日期工具并排 |

性能级别为 Tier A。Shared fixtures 由 `AppearanceCodecTest` 消费。设备使用同批 Debug 与 R8 Release 路径，500 条数据用合成任务。

## 安卓界面试用 1.4.4

页面源和生产入口见上表。月历以需求方认可的旧图和 `67ad8ac^` 的周分隔及选日实现为视觉基准。默认两个预设均使用居中日期、圆形选中态、淡周线和圆形月历新增按钮；逐页显式对齐、圆角及摘要排序优先。读取真实日程、月份投影、手势分页与内展开继续走同一入口。

- `QhTaskEditor` 按内容测量，并给长内容留滚动区域。普通底部保存占满可用宽度；显式顶栏保存沿用顶栏。紧凑快速录入把提交放在全部工具之后。
- `QhFilterChip` 和 `QhChip` 分开处理触控区、可见底色和文字居中。窄屏底部导航将文字放在图标下方。点击退出菜单后清除触摸焦点效果，键盘焦点环单独绘制。
- `MatrixBoard` 仅在组头显示标题与数量。页头信息按钮解释划分标准。全天任务在今天组使用组日期，定时、跨日和独立截止信息继续留在任务行。
- 设置行将当前值与名称对齐。外观的页面例外与规则输入可展开。订阅只读和同步凭证的说明放入有可访问名称的信息入口。模板去掉重复提示，恢复和删除后果仍在决策处展示。

## 安卓 1.4.5 的页面与控件

页面设计依据见[文案、层级与弹出操作](../DESIGN.md#ui-copy-and-interaction)及[图解手册](../../design/ui-guide.html)。在原有 38 个场景目录中，本批修改编辑、快速录入、菜单、筛选、抽屉、搜索、每周回顾、清单管理、待办、重复和备份。其它场景仍按上表登记实际入口与核查方式。

| 产品入口 | Compose 实现与行为 |
| --- | --- |
| 任务 → 打开任务；快速添加 | 任务标题旁放完成状态。两页共用 `TaskToolButton`，空属性显示有可访问名称的图标，选定日期、时间、截止和重复值就近显示。图标长按显示名称；大字或长值可换行。保存位置遵循已应用布局。 |
| 编辑 → 清单／优先级／更多 | `QhTaskEditorHeader` 与 `EditorMenuOverlay` 共用当前选单状态。三个触发器在同一窗口，可原位收起、直接切换、点选或用返回键关闭。更多先列操作，任务属性和删除确认各有自己的返回层。 其它常规下拉使用可取得焦点的 `QhDropdownMenu`；选单外的同一次点按由当前选单处理。快速录入的清单、优先级与更多可在原位置再点收起，空标签菜单仍有新建入口。 |
| 今天或侧栏 → 每周回顾 | `WeeklyReviewScreen` 的日期条可前后翻周。日期跨月、跨年时补足必要部分。任务按清单和状态分组；可改期行整行打开选择器，读屏提供改期动作。完成记录保留实际完成日期。 |
| 侧栏、矩阵／日历筛选、标签管理、任务待办 | `QhDrawer`、`CalendarFilterSheet` 仅在有内容时显示对应清单或标签分组。标签与待办可以直接创建第一项，已存在的项目继续显示。 |
| 搜索、重复设置、同步与备份 | `HeaderSearchField` 就地提示可查范围，无命中才显示结果状态。`RepeatSettingsSheet` 通过信息按钮说明重复机制。S3 连接方法可按需查看，已存在的备份状态与清除凭据的影响仍可读取。 |

## 安卓 1.4.6 的侧栏与输入

- 侧栏由 `DrawerNavigationHost` 同时承载清单导航和目标页，两层水平移动。`DrawerNavigation` 记住进入任务、搜索、设置、管理、已完成和最近删除的来处。设置子页沿原设置栈返回，清单与分类沿任务入口回原侧栏。底栏主动换分区会离开该路径。抽屉滚动位置属于同一列表实例。
- `QhMenu` 统一管理一级和二级选项。锚定菜单由 `QhAnchoredMenuWindow` 接受 Android 窗口的返回请求，选择子项、点外部和系统返回各自按原交互执行。
- `QhInputSheetWindow` 定义输入面板的窗口行为。编辑和快速录入共享 `QuickChecklistSheet`。键盘和系统栏在最外层消耗一次，按完成才把待办合回草稿。任务行由 `QhTaskRow` 对齐整组内容；安排页对候选任务按来源清单归组。
- 管理页保留筛选的实际条件，类别行省去逐项重复的解释。账号、S3 和备份保留状态和错误提示，连接顺序和技术说明由信息按钮打开。页面结构与新增页面的审查方法见[项目设计规范](../DESIGN.md#ui-copy-and-interaction)。


## 安卓 1.5 的个人设置

- `MainSection.Profile` 与侧栏共用 `SettingsHome`。首页按「偏好设置」「账号与数据」分组，图标和名称共用一个触控区。账号入口使用真实本机会话，离线时显示「本机工作区」。四列随字号和可用宽度减少，底栏留在主分区。
- `SettingsNavigationState` 记住打开子页的入口，配置变化后恢复。底栏路线退回「我的」，侧栏路线先回设置首页，再返回侧栏。外观、底栏、月视图和已完成策略均有独立详情。既有日历显示值和已完成归档入口继续复用。
- `ProfileSettingsMigration` 在 DataStore 的首次读取中一次性升级。旧底栏显示全部三个分区时，在已有顺序末尾加「我的」。原先主动隐藏过分区或只使用一个分区的用户保留其选择，可在「底栏页面」添加。尚未自定义的紧凑布局恢复清爽，保留独立的品牌、明暗、字体以及动态取色。已有页面或控件例外时保留完整主题。升级后仍能导入使用紧凑基底的文件。
- `AppearanceSettingsScreen` 将模式、字号、品牌统一成可换行的单选，勾标与读屏选中状态一致。色样直接使用主题本身的主色；手动选品牌会关闭动态取色。1.5.0 的显示选项在点「应用」后保存。自 1.6.0 起，点选即生效。规则省略模式或品牌时沿用接收设备设置。
- `TaskPageHeader` 把清单的筛选范围、模板与保存当前清单模板集中到更多菜单。`QhMatrixTaskCard` 的短任务整卡最小 48dp，间距 4dp，长标题与大字号可增高。矩阵顶栏提供搜索及筛选。

## 安卓 1.6 的即时显示设置

「我的 → 外观」和「侧栏 → 设置 → 外观」共用同一页。选项的勾标随持久化的显示值更新。在支持动态取色的系统上，手动选品牌会同时关闭动态取色，颜色立即可见。主题规则和页面布局继续使用草稿。调整基本显示、离开页面或取消规则，均保留用户此前明确选择的显示值。

`AppPreferences.updateDisplay` 在一次 DataStore 事务中读取已应用配置、只更新用户刚点选的字段。写入作用域由设置容器持有。导入的布局、控件例外及页面顺序由显式应用操作提交。回归覆盖「导入紧凑主题草稿 → 点深色 → 返回」，检查原布局与新显示模式。
