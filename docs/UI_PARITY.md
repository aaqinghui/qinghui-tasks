# Flutter 界面规范与交互规则

清辉清单已全面迁移到 Flutter。本仓库的 Flutter 实现是 Android、iOS、鸿蒙的唯一产品实现；
旧原生仓库（Android Kotlin、鸿蒙 ArkTS 等）仅作迁移历史资料，不再作为开发、行为或验收参照。
除主人明确要求外，不读取旧原生项目。通用交互规则见 [UI_INTERACTION_RULES.md](UI_INTERACTION_RULES.md)。

## 先找入口

| 当前要做的决定 | 查看 |
| --- | --- |
| 新功能首屏放什么，操作结束回到哪 | [用户体验原则](UI_DESIGN_PRINCIPLES.md) |
| 哪个控件能直接复用，怎样试不同数据 | [组件目录与展示页](UI_COMPONENTS.md) |
| 面板、选择和分组如何响应 | [通用交互](UI_INTERACTION_RULES.md) · [动效规范](UI_MOTION.md) |
| 如何证明用户能完成主操作 | [界面验收矩阵](TESTING.md#ui-checks) |

## 参照优先级

1. 主人本轮明确需求与体验描述。
2. 本仓当前 Flutter 实现定义功能与行为：入口、信息层级、文案、操作结果、取消、返回和状态恢复。
3. 视觉沿用本项目产品决策：Material 3 主题、`design/tokens.json` 与在用的成熟组件，不要求复刻旧控件的形状、尺寸或动效时长；允许按产品决定更新外观。
4. `design/layout-v2.json`、`design/tokens.json` 和[现行交互契约](../design/parity/README.md)约束品牌、布局和共享行为。历史清单里的角色名不一定对应 Flutter 类。
5. `docs/acceptance/` 与本仓既有截图/记录只用于核对历史行为和信息完整性，不作为像素模板；不提交个人数据或新截图到本仓库。

## 视觉特征（品牌方向参考）

- 画布为浅灰蓝 `#F7F8FB`，内容块为白色圆角卡片，正文深墨色，次要信息灰蓝。
- 默认主色为清辉蓝 `#4D6EF5`，跟随用户主题及动态取色选择。完成使用绿色，标签使用用户设置的颜色，优先级高红、中琥珀、低主题色、无灰。
- 顶部突出标题和少量常用操作。普通任务行左侧是完成控件，中间是标题、备注和日期，右侧可放分类。看板卡片优先展示标题。
- 任务页按分组卡片排列：分组标题含色点和数量，卡片内用细分隔线而不是每行独立卡片。
- 月历无传统表格式边框，日期矩阵留白较大；选中和今天分别用实心/描边蓝圆，任务用绿色小点。
- 多条件表单优先使用底部面板，短确认沿用对话框。键盘避让只消费一次，系统返回和取消共享草稿处理规则。
- 默认字体使用系统无衬线；不把所有文字硬编码为固定像素，200% 字号下信息不得重叠。

## 组件策略

选型按固定顺序进行：先查 Flutter SDK 与项目已有依赖，再用 `ThemeData`、`ThemeExtension` 与组件参数组合；确有缺口时才评估成熟开源组件。`Scaffold`、`NavigationBar`、`showMenu`、`MenuAnchor`、`PopupMenuThemeData`、`ListTile`、`BottomSheet` 等官方组件已覆盖的菜单、导航、列表和弹层不再另套一层 Qh 封装。只有以下情况自建绘制或手势：

- 平台组件无法表达已有的连续拖拽、侧栏、月历或卡片动效；
- 需要保持契约规定的紧凑布局和信息密度；
- 需要共享手势冲突、撤销反馈或无障碍语义。

### 外部参考和准入

保持 [Material 兼容入口](../lib/design/material.dart)。先确认当前 SDK、主题参数和现有组件确实不能满足必要能力，再用相同用例比较实现代价。以下链接供设计及选型参考，不自动安装，也不代表这些包已成为应用依赖。

| 场景 | 首选与备选 | 判断依据 |
| --- | --- | --- |
| 通用控件和移动交互 | [Flutter Material](https://docs.flutter.dev/ui/widgets/material)、[Cupertino 滑动分段](https://api.flutter.dev/flutter/cupertino/CupertinoSlidingSegmentedControl-class.html) | 先组合本仓主题和系统交互，注意拖动、键盘及选中语义。 |
| 中文设置行与空态 | [TDesign Flutter](https://github.com/Tencent/tdesign-flutter)，历史探针 1.1.2 | 仅当整段体验或维护量有实际收益时试点。检查标题缩放和传递插件。 |
| 多步表单或复杂选择 | [Wolt Modal Sheet 0.11.0](https://pub.dev/packages/wolt_modal_sheet/versions/0.11.0)、[dropdown_button2 3.1.0](https://pub.dev/packages/dropdown_button2/versions/3.1.0) | 验证层级返回、输入法、焦点及长列表。普通表单沿用系统底部面板。 |
| 行内多动作或容器过渡 | [flutter_slidable 4.0.3](https://pub.dev/packages/flutter_slidable/versions/4.0.3)、[animations 2.2.0](https://pub.dev/packages/animations/versions/2.2.0) | 多动作先验证与侧栏、拖动排序的手势冲突。单一滑动优先 Dismissible。 |
| 月历与时间轴 | [table_calendar 3.2.1](https://pub.dev/packages/table_calendar/versions/3.2.1)、[calendar_view 2.0.0](https://pub.dev/packages/calendar_view/versions/2.0.0) | 先核对现有跨天、重叠、农历、外部日程及无障碍能力，避免只看月历外观。 |
| 开发期状态预览 | [本地展示页](../tool/ui_gallery.dart)，可参考 [Widgetbook](https://pub.dev/packages/widgetbook) | 以真实控件和合成数据为主。工具依赖和用户数据都不进入正式应用。 |

[历史组件实验](FLUTTER_EXPERIENCE_PLAN.md)记录的是特定版本的解析、Kernel 和局部控件验证。Forui、shadcn_ui、FlexColorScheme 以及部分较新版本的弹层与动画库在当时 CPF 验证失败，不能推定当前所有版本都不支持。引入前在独立树内记录候选版、许可证、传递依赖、插件与权限、撤回方式；固定版本、核对两份锁文件，跑官方与 CPF 检查。涉及原生插件时补受影响平台构建和设备待验项。

## 对比方法

比较同一数据、日期、视口、主题和字号：先检查入口、信息层级、主要动作、取消/返回和状态转换，再检查浅深色、200% 字号、安全区与颜色间距。未经实际检查不宣称行为或视觉通过。
