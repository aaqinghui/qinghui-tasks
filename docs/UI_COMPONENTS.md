# Flutter 组件目录

从用户要做的事找组件。表中带链接的类指向当前 Dart 声明，标注的例子可以在真实页面或测试中找到。旧 `design/parity/components.json` 记录迁移时期的角色名，不能当作 Dart 导入清单。组件选型和外部参考见[界面规范](UI_PARITY.md)。

## 改进已有控件

查到相似组件后，对照[组件设计手册](../.agents/skills/qinghui-ui-parity/references/component-design.md)检查控件内部。观察哪些部位可触、按下时什么在动、释放后谁写入、失败怎么恢复。一个控件换到新场景有明显缺口时，在原有基础上优化并回归已有入口。

## 先试实际效果

```sh
flutter run -t tool/ui_gallery.dart
```

[组件展示页](../tool/ui_gallery.dart)是独立的开发入口。使用内存示例，不注册正式应用路由，不连接账号、数据库或服务端。打开预览设置可改变颜色、亮度、字号、可用宽度、数据量和减少动态效果。宽度受当前窗口限制。未经用户明确要求，开发代理只运行[展示页测试](../test/ui_gallery_test.dart)，不启动设备。

在「反馈 → 按钮组件」可以独立试用[工具图标、图标按钮与操作按钮](../tool/button_gallery.dart)。展示页的慢操作和失败由内存示例模拟。真实入口的工具顺序、尺寸、菜单、输入焦点与写入结果见[按钮回归](../test/button_components_test.dart)。

## 从操作找到实现

| 用户意图 | 优先复用 | 例子与限制 |
| --- | --- | --- |
| 切换主页面 | [QhBottomBar](../lib/app/app_shell.dart)、[MainMorePanel](../lib/app/main_more_panel.dart) | 由[完整启用顺序](../lib/domain/models/main_navigation.dart)计算前四个常用页与其余入口。开关面板不切页。独立示例见[一级侧滑与底栏](../tool/navigation_gallery.dart)。 |
| 切换同一级内容 | [`QhSegmented`](../lib/design/qh_segmented.dart) | [管理页](../lib/features/settings/management_page.dart)常规四段等宽，大字号按标签实测宽度调整。拖动预览，松手选择，滑出取消。条件筛选用单选项，不用导航语义。 |
| 打开、关闭一个状态 | [`QhSwitchTile`](../lib/design/qh_selection_controls.dart)、[`QhSwitch`](../lib/design/qh_selection_controls.dart) | 整行切换用前者。正文还需打开编辑页时，给尾部独立开关加上读屏名称。禁用传 `onChanged: null`。见[真实管理入口与手势回归](../test/selection_motion_test.dart)。 |
| 从设置进入子页，或当场单选 | [`QhSettingsActionRow`](../lib/design/qh_settings_components.dart)、[`QhSettingsChoiceGrid`](../lib/design/qh_settings_components.dart) | [外观页](../lib/features/settings/appearance_page.dart)。设置分组用主题 `Card` 与 [`QhSettingsActionGroup`](../lib/design/qh_group_components.dart)。保留各行的焦点和读屏节点，缩进线从标题起边绘制，手指滑出只复位。 |
| 展示标题、分区和空态 | [`QhPageHeader`](../lib/design/qh_components.dart)、[`QhGroupHeading`](../lib/design/qh_components.dart)、[`QhSectionCard`](../lib/design/qh_components.dart)、[`QhEmptyState`](../lib/design/qh_components.dart) | 标题旁可放视图切换，窄屏优先保证主内容。空态区分没有数据与筛选无结果，沿用入口的操作。[`QhGroupReveal`](../lib/design/qh_group_components.dart) 只处理主动折叠，收起时同步退出读屏和触控。 |
| 显示任务分类 | [`QhCategoryBadge`](../lib/design/qh_components.dart) | 限定为行宽的 32% 且最多 94，保留分类图标和完整读屏名称。与管理页的可编辑标签分开。见[分组与空状态示例](../tool/card_gallery.dart)和[组件回归](../test/card_components_test.dart)。 |
| 打开短操作菜单 | [`QhMenuButton`](../lib/design/qh_filter_menu_components.dart) | 传入 `PopupMenuItem` 和回调，跟随菜单位置偏好。编辑器多按钮共享锚点见[任务详情](../lib/features/tasks/task_editor_document.dart)。 |
| 选择清单、分类、标签或其他单一值 | [`QhChoiceField`](../lib/design/qh_filter_menu_components.dart) | 值使用稳定 ID，展示用名称和已有色点或图标。短菜单仅适合少数固定项，长选项走 `showChoiceSheet` 并支持搜索。 |
| 配置筛选条件 | [`QhPriorityChoices`](../lib/design/qh_task_choices.dart)、[`QhDateChoices`](../lib/design/qh_task_choices.dart)、[`QhFilterSection`](../lib/design/qh_filter_menu_components.dart) | [管理页保存](../lib/features/settings/management_editors.dart)与[任务页应用](../lib/features/tasks/task_filter_sheet.dart)共用条件。区分全部、未设置和取消。 |
| 搜索范围与分组标签 | [`QhSearchScopeControl`](../lib/design/qh_filter_menu_components.dart)、[`QhSearchScopeLayout`](../lib/design/qh_filter_menu_components.dart) | [标签管理](../lib/features/settings/management_tags.dart)按真实清单分组，使用数与标签数分别展示。组内预览按内容宽度计算。 |
| 处理任务与草稿 | [`TaskRow`](../lib/features/tasks/task_row.dart)、[`QhTaskCheckbox`](../lib/design/qh_components.dart)、[`QhDraftCheck`](../lib/design/qh_selection_controls.dart) | 列表和日历即时提交。编辑器用主题色标出草稿勾选，编辑已勾选的文字时临时收起划线，待外层保存才写入。看板由 [`ProjectBoard`](../lib/features/tasks/project_board.dart) 处理拖动、移列、重复范围与撤销。 |
| 习惯打卡与计量 | [`HabitRow`](../lib/features/habits/habit_tiles.dart)、[`HabitAction`](../lib/features/habits/habit_action.dart)、[`HabitSummary`](../lib/features/habits/habit_tiles.dart) | [习惯首页](../lib/features/habits/habit_page.dart)区分开详情、精确录入、打卡与一次加量。日历入口只看当日明细。见[独立展示](../tool/habit_preview.dart)、[连记与逐笔撤销](../test/habit_components_test.dart)及[窄屏大字回归](../test/habit_accessibility_test.dart)。 |
| 日期、时间及重复 | [排期面板](../lib/features/tasks/task_date_time_sheet.dart)、[重复规则](../lib/features/tasks/schedule_repeat_sheet.dart) | 新增和修改共享日程对象。子面板确认只更新草稿，最外层取消不写入。 |
| 显示结果与恢复 | [`CompletionSurface`](../lib/features/tasks/completion_feedback.dart)、[`TaskCompletionNotice`](../lib/features/tasks/completion_feedback.dart) | 列表完成、恢复共用 `showCompletion`，撤销按原任务及实例执行。展示页可试勾选和恢复，双向移动见[真实列表回归](../test/task_row_motion_test.dart)。普通提示用 [showQhMessage](../lib/design/qh_components.dart)。 |
| 下拉刷新 | [`TaskPullRefresh`](../lib/features/tasks/task_pull_refresh.dart) | 任务列表和空态共用。拖动、手动排序和抽屉手势需要分别核对。 |
| 按压与执行结果 | [`QhButtonMotion`](../lib/design/qh_button_feedback.dart)、[`QhButtonAction`](../lib/design/qh_button_feedback.dart) | 实心、浅底、文字、描边及图标按钮已由主题提供按压反馈。悬浮按钮单独应用。只有实际执行保存的动作才接入结果状态，开菜单和跳转不显示成功。 |
| 单行工具与输入框 | [`QhToolStrip`](../lib/design/qh_tool_buttons.dart)、[`QhToolButton`](../lib/design/qh_tool_buttons.dart)、[`QhToolIcon`](../lib/design/qh_tool_buttons.dart)、[`QhInputFocus`](../lib/design/qh_tool_buttons.dart) | [快速添加](../lib/features/tasks/quick_add_sheet.dart)保持日期、优先级、标签、清单、待办和更多六个图标。入口名称给长按提示和读屏，选中值不挤占其他目标。 |
| 基础动作、输入和确认 | [Material 兼容入口](../lib/design/material.dart) | 首选 `FilledButton`、`TextButton`、`TextField`、`AlertDialog`。普通表单用 `showModalBottomSheet` 与 `qhSheetMotion`，不再套一层通用壳。 |

## 局部按压和返回反馈

[`QhLocalPress` 和 `QhArrival`](../lib/design/qh_local_feedback.dart) 对应两种时机。前者由原生 InkWell 区分点击、滚动和取消，只变换内部图形。后者只在操作已确认或用户从相应明细返回后才接收新的 `QhArrivalSignal`。同一信号只播放一次，列表回收重建不重播。开发组件展示页的「反馈 → 分组与空状态 → 按压与落位」可以单独检查时长和触控。

| 场景 | 保留的动作和边界 |
| --- | --- |
| [月历日期](../lib/features/calendar/calendar_month_grid.dart) | 整格接收点击，日程条、日期附注与习惯标记保持自己的位置。换日只替换[当天内容](../lib/features/calendar/calendar_selected_day.dart)。 |
| [看板移列](../lib/features/tasks/project_board_motion.dart) | 以任务与原实例日期确定卡片。拖动和右下角按钮复用原命令，移动层不接收点击、不重复朗读。 |
| [助手结果](../lib/features/assistant/assistant_cards.dart) | 标题与摘要不参与折叠。只展开额外的任务、只读外部日程和失败条目。仅可编辑行有按压和成功反馈。 |
| [统计柱图](../lib/features/review/statistics_overview.dart) | 柱体和数值共用原点击区域。日期与数量不缩放，按周期和指标分别恢复横向滚动。 |

## 两个容易选错的场景

**列表里的开关。** 若点击整行还要编辑，两个动作分开。复用现有状态写入者，开关改变可见性，不进入编辑页。

```dart
ListTile(
  title: Text(filter.name),
  onTap: () => edit(filter),
  trailing: QhSwitch(value: visible, onChanged: setVisible),
)
```

**编辑面板里的日期。** 组件只更新本地草稿。由上层保存或应用，系统返回或取消丢弃该次变化。动效和选中几何由组件统一负责。

```dart
QhDateChoices(
  value: draftDate,
  onChanged: (date) => setState(() => draftDate = date),
)
```

## 如何维护

修改或替换共享控件时，一起更新受影响的这一行、[动效](UI_MOTION.md)和调用示例。能用一段真实代码演示的状态优先放进展示页。业务数据、跨页返回及同步仍在真实入口验证。[目录检查](../test/ui_documentation_test.dart)会校验本地链接以及用代码格式标出的 Dart 类名与源文件，不能替代编译和操作回归。
