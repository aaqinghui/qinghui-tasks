# 鸿蒙与安卓 1.7.7 页面、组件及验收对照

此文记录 0.1 版的设备与实现。新版入口、系统返回和外部备份进展见[鸿蒙 0.2 对照](UI_PARITY_0_2.md)。

2026 年 11 月 26 日。安卓参照为试用包 `1.7.7 (40)`、发布提交 `9ff6f33`，并纳入 `android` 分支后续修复 `bae9f0e` 的搜索专属排布。盘点从上一轮外观交接 `2595260` 到安卓分支 `d05db8d`，覆盖 `app/src/main` 的 24 个非合并提交、71 个变更文件。逐项查看了 Compose 页面调用处、共享设计契约及安卓归档截图。鸿蒙实现从 `d48e8ce` 起，主要实现为 `eeeb8ba`，系统边缘返回修复为 `50c6192`。

## 页面如何对齐

安卓列使用生产源码文件名。鸿蒙调用方和数据代码均位于 `harmony/entry/src/main/ets/`。设备栏列出本轮实际操作；在生产代码或模型中核过的行为另行标明。

| 用户操作 | 安卓参照 | 鸿蒙实现及以后可复用的入口 | 核对结果 |
| --- | --- | --- | --- |
| 从侧栏选一个日程视图作为主页 | `DrawerNavigation.kt`、`MainShellState.kt` | `Index.ets`、`TaskDrawer.ets` 和 `TaskHome.ets`。今天、未来 7 天、收集箱、所有任务、清单、分类和保存的筛选器平级，按工作区记住选择 | 在设备上分别从「生活」分类和新建筛选器进入最近删除，再返回原处；从筛选器退到桌面，结束进程后重开仍在同一筛选器。归档清单、已删除筛选器等失效引用回到今天有单测 |
| 打开全屏子页、浮层并返回来源 | `PageTransition.kt`、`SettingsShellHost.kt` | `QhChildPage` 承载全屏页面。`QhChildNavigation.ets` 按当前目的地和键盘状态协调系统边缘返回，弹层登记自己的关闭动作 | 最终包实测左、右边缘拖动、停住、取消，以及从外观长滑提交后返回「我的」。管理页的新建筛选器按一次返回关表单，第二次返回任务主页 |
| 从「我的」或侧栏进入设置 | `SettingsHome.kt`、`AppSettingsScreen.kt`、`AppPreferences.kt` | 两个入口调用 `QhSettingsHome`。账号行独立，偏好设置四项、账号与数据三项。`AppearancePage.ets` 区分点选即生效的偏好和需要应用的布局草稿 | 设备打开「我的」、账号和外观并返回。核对分组、入口标签、共享头像图标；字号、品牌、开关和草稿的绑定对照源码及外观样例 |
| 在来源页查找任务并切换范围 | `TaskPage.kt`、`GlobalTaskSearch.kt`、`CalendarPage.kt`、`MatrixPage.kt` | 来源页持有页头、底栏和查询。`QhInlineSearchBar` 提供输入与范围分段，`TaskSearchPage` 负责匹配和结果位置；任务、矩阵、日历和「我的」按各自入口调用。「我的」从侧栏搜索进入 | 实测同一「报销」在工作筛选器中无命中，切到全部清单看到「提交上季度报销」。打开详情再返回，查询和结果仍在。其他分区的入口及搜索排布按代码核对 |
| 在收集箱、普通清单或已保存筛选器中组织任务 | `TaskPageComponents.kt`、`TaskFilterNavigation.kt`、`WorkspaceManagementScreen.kt`、`ListTemplateScreen.kt` | `TaskPageHeader` 为收集箱提供筛选栏，普通清单用更多菜单进入筛选和模板，列表/看板在清单内切换。`TaskManagementPage` 和 `TaskFilterSheet` 共用保存规则，新增清单或分类保留发起时的主页 | 设备从管理中新建筛选器并作为主页打开；最终包核对取消新建表单后仍在筛选器管理。普通清单的看板、模板、编辑命名筛选器及管理后的返回按生产入口核对 |
| 阅读任务、拖动详情、点入正文输入 | `QhTaskDetailSheet.kt`、`QhCaretDocument.kt`、`QhImeReveal.kt` | `QhTaskDetailSheet` 在阅读高度和全屏之间连续拖动；`QhCaretDocument` 共用原生文本输入节点，`TaskEditorPage` 处理键盘高度、操作栏和编辑状态 | 实测手指上移 290 px 时仍按住，面板顶部从 975 移到 685 px，松手后吸附至 117 px。设备实际唤起系统输入法；长正文逐行和不同输入法的表现仍需物理机覆盖 |
| 在快速录入和编辑中设日期、提醒、待办 | `QuickDateTimeSheet.kt`、`QuickChecklistSheet.kt`、`QhTaskEditorPickers.kt` | 两个入口复用 `QuickAddDateTimeSheet`，按同一草稿处理单日、时间段、全天、重复和提醒。`QhChecklistSheet` 统一待办编辑；`TaskScheduleDraft` 校验起止及保留其余提醒 | 设备从任务详情打开日期、切换时间段并看到结束日期，核对月份日期对齐。单测覆盖跨午夜、无效日期、倒置区间及多提醒；两入口的确认与取消按代码核对 |
| 左右切换经典月历，点日期查看内容 | `CalendarMonthView.kt`、`CalendarDisplay.kt` | `CalendarMonthView.ets` 的原生 `Swiper` 给日程标题和简约圆点两种月历提供相邻月份。网格使用周横线、弱化非本月日期；点击日期由各模式展示对应任务 | 实测 11 月翻到 12 月再滑回 11 月，核对最终月视图；2026 年 11 月的起止日期与星期列相符。三页循环跨界的两个方向有单测 |
| 在矩阵里扫读和打开任务 | `MatrixBoard.kt`、`MatrixPage.kt` | `MatrixView.ets` 保留四格语义底色，收紧任务卡内边距和高度。整卡打开详情，象限标题保留名称及数量 | 在设备核对矩阵及暗色页面；卡片点击、筛选和编辑器复用按源码核对 |
| 从今天安排一天或回顾一周 | `TaskPage.kt`、`DayPlanScreen.kt`、`WeeklyReviewScreen.kt` | 「安排今天」在今天的日期行，「每周回顾」在更多菜单。`DayPlanPage` 按清单组织候选任务，`WeeklyReviewPage` 显示周区间并允许从可改期的任务行进入操作 | 从两个真实入口分别打开计划与回顾并返回；行级处理及日期范围格式按源码核对 |

新页面可从[组件选用表](../../harmony/COMPONENTS.md)选宿主、输入、选择面板和确认动作。[架构](../../harmony/ARCHITECTURE.md#3-页面栈与状态)说明主页、来源页和前台浮层各自持有什么状态；[共享设计](../../DESIGN.md)与[跨端组件契约](../../CROSS_PLATFORM_UI.md)继续约束跨端设计。

## 怎样复查本轮证据

本机证据目录为 `harmony/build/android-parity-177/`。`device/` 内同名 JPEG 和 JSON 分别为画面与控件树。图片含小规模合成任务，按项目约定存于构建目录。安卓参照在 `<artifact-root>/android/artifacts/qinghui/1.7.7-40/evidence/device/`。

| 证据 | 本机文件及读法 |
| --- | --- |
| 最终候选与安装 | `qinghui-harmony-android177-api26.hap`。鸿蒙包 `com.qinghui.tasks`，版本 `0.1.0 (1)`，仅为独立 API 26 模拟器签名的 Debug HAP。SHA-256 `5bf7df6d09d1dbf3cd20c65d50a519f865d5d83a1803de0af3e21effe4fafb2b`。`build-final.log`、`device/install-final.log` 记录组包、验签、覆盖安装和启动；归档 HAP 和用于安装的文件哈希相同，ZIP 完整性检查通过 |
| 逻辑与共享组件资源 | `hypium-result-final.txt` 记录 248 项通过，失败、错误和跳过均为 0，其中 7 项为本轮新增回归。`check-appearance-catalog.log` 为 38 个场景、24 个页面、28 类控件、13 项排布的登记校验。其余三个检查日志包含外观规则 6 个解析、7 个拒绝、1 个旧版映射，以及 Gallery 的 30 条文案、32 个颜色值、47 个共享图标。登记数量仅说明目录覆盖范围 |
| 对齐实现 `eeeb8ba` 的设备操作 | `device/final-01-home` 至 `final-03-reopened` 看筛选器主页、系统桌面及恢复；`final-05-drag.json` 的 `whileHeld` 是松手前的位置。`final-06` 至 `final-11` 看排期、键盘和搜索结果返回。`final-12` 至 `final-14`、`final-16` 至 `final-19` 看设置、矩阵、日历、每日安排和每周回顾。`19-month-nov`、`20-month-next`、`21-month-back` 是相邻月份序列 |
| 边缘手势修正 `50c6192` 的最终包 | `device/release-02-left-cancel.json`、`release-03-right-cancel.json` 记录内容分别移动 179、172 px，取消后恢复开始位置。`release-04-left-commit.json`、`release-05-back-to-profile` 记录提交后回到「我的」；`release-06-desktop` 是系统桌面。`release-07-filter-overlay` 至 `release-09-task-source` 是新建筛选器、返回管理、再返回任务的连续画面 |

本批在开发完成后集中构建，使用一台独立的 `390vp`、API 26 鸿蒙模拟器完成走查，同一时段修正并复验了系统边缘手势。独立实例已关闭。物理机签名、真机输入法、系统通知和桌面卡片的系统级行为仍沿用各自的专项记录。本次只执行功能验证。

## 此历史批次的产品差异

0.1.0 走查时，S3 只有连接配置，思源缺少原生直连。此后 `S3SettingsPage` 和 `SiyuanSettingsPage` 已接入各自的手动交换，0.2.2 已生成目标手机的签名包。使用实际第三方账号进行公网传输仍需另行验收。[当前架构](../../harmony/ARCHITECTURE.md)
