# Android Qh 组件基线与欠账

更新时间：2026-11-17

## 1. 单一来源

- 颜色、间距、圆角、控件尺寸和动效：`design/tokens.json`。
- 三端组件顺序、变体与状态：`design/parity/components.json`。
- Gallery 固定测试文案：`design/parity/gallery-data.json`。
- 体验一致性裁决：`docs/adr/0001-native-qh-component-parity.md`。
- Android 实现：`app/src/main/java/com/qinghui/tasks/design/`。

页面层可以使用 Compose 布局、滚动、输入、手势、无障碍和导航原语，以及
`Scaffold`、`Surface`、`Text`；品牌按钮、选择、输入、弹层、任务行、图标和
反馈必须来自 `Qh*`。

## 2. Debug-only Gallery

- 入口：`com.qinghui.tasks/.QhGalleryActivity`。
- 注册：仅 `app/src/debug/AndroidManifest.xml`。
- 数据：`app/src/debug/assets/qh_gallery_data.json`，与共享
  `design/parity/gallery-data.json` 字节一致。
- 顺序：基础按钮 → 选择控件 → 输入 → 导航 → 反馈 → 业务组件 → 日期/时间。
- 支持应用内浅色/深色切换，也跟随系统深色模式冷启动。

设备命令：

```bash
adb -s emulator-5556 install -r app/build/outputs/apk/debug/app-debug.apk
adb -s emulator-5556 shell am start -W -n com.qinghui.tasks/.QhGalleryActivity
```

## 3. 已完成组件

| 组件 | Android 实现 | 已覆盖状态 / 说明 |
| --- | --- | --- |
| `QhButton` | `QhButtons.kt` | primary、secondary（BlueSoft + Ink）、danger、loading、pressed、disabled |
| `QhTextButton` | `QhButtons.kt` | default、danger、pressed、disabled |
| `QhIconButton` | `QhButtons.kt` | default、pressed、disabled，48dp 触控区 |
| `QhFloatingActionButton` | `QhButtons.kt` | default、pressed、disabled，56dp |
| `QhChip` | `QhChip.kt` | filter、category、priority、selected、pressed、disabled |
| `QhTaskCheckbox` | `QhTaskCheckbox.kt` | unchecked、checked、indeterminate、disabled、pressed |
| `QhCheckbox` | `QhSelection.kt` | unchecked、checked、indeterminate、disabled |
| `QhSwitch` | `QhSelection.kt` | off、on、disabled |
| `QhRadioButton` | `QhSelection.kt` | unchecked、checked、disabled |
| `QhTextField` | `QhInput.kt` | 单行、多行、focus、error、disabled |
| `QhTopAppBar` | `QhTopAppBar.kt` | root、detail、search 槽位，可控制状态栏 inset |
| `QhBottomBar` | `QhBottomBar.kt` | 2–5 项、选中、按压，可控制导航栏 inset |
| `QhDrawer` | `QhDrawer.kt` | 品牌区、分类快捷卡、路线、筛选器、清单和底部管理入口 |
| `QhPageHeader` | `QhPageHeader.kt` | 状态栏底色、顶部栏外壳和底部分隔线；页面只填槽位 |
| `QhIcon` | `QhIcon.kt` | 统一默认 24dp、可覆盖尺寸、`LocalContentColor` tint 和 contentDescription |
| `QhIcons` | `QhIcons.kt` | 46 个统一 SVG 语义图标，无临时 Material 映射 |
| `QhDialog` | `QhDialogs.kt` | `QhAlertDialog`，info/confirm/danger 内容由槽位组合 |
| `QhSheet` | `QhFeedback.kt` | 顶部 28dp 圆角、拖拽条、sheet 阴影 |
| `QhSnackbar` | `QhFeedback.kt` | message、action、深色反色容器 |
| `QhProgress` | `QhProgress.kt` / `QhFeedback.kt` | circular、linear determinate、indeterminate |
| `QhDivider` | `QhProgress.kt` | full、inset |
| `QhTaskRow` | `QhTaskRow.kt` | normal、selected、overdue、completed、child、external；完成、点击编辑、长按快捷操作、重复实例菜单 |
| `QhSectionHeader` | `QhTaskRow.kt` | normal、completed、expanded、collapsed、action |
| `QhMatrixQuadrant` | `QhMatrixQuadrant.kt` | 四象限卡片、独立滚动、左对齐任务卡和整卡详情入口 |
| `QhCalendarMonthGrid` | `QhCalendarMonthGrid.kt` | 7 列日期格、分类圆点、任务标题条、`+N`、日期点击和展开回调 |
| `QhEmptyState` | `QhFeedback.kt` | empty、search-empty、error 共用插槽 |
| `QhDatePickerDialog` | `QhPickers.kt` | 月历、今天、选中、清除 |
| `QhTimePickerDialog` | `QhPickers.kt` | 时/分滚轮、选中、完成 |

## 4. 第一批页面收口

以下页面不再直接导入 Material3 默认按钮、输入框、弹窗、菜单、选择控件或浮钮，
也不再直接导入 Material3 `Icon`；审计结果均为 0：

- `QuickAddDialog.kt`
- `TaskEditorSheet.kt`
- `TaskFilterUi.kt`
- `RepeatSettingsSheet.kt`
- `AppSettingsScreen.kt`
- `CompletedTasksArchiveScreen.kt`
- `ExternalCalendarScreen.kt`
- `MainActivity.kt` 的任务、矩阵、日历页头/抽屉及状态弹层

`QhTaskRow` 已从 `MainActivity.kt` 抽出，任务页、月历当天任务面板、日历日程区、
搜索结果和已完成归档统一调用同一组件。`QhDrawer` 已接管侧栏品牌皮肤，
`QhPageHeader` 已接管任务、矩阵、日历页头的状态栏底色和外层结构。页面仍保留
`Scaffold`、`Surface`、`Text` 等布局/语义原语，这是允许边界。

矩阵四象限已收口到 `QhMatrixQuadrant`，`MatrixBoard` 只负责分组和编排。
日程/简约月历的日期头、7 列日期格、任务条和 `+N` 已收口到
`QhCalendarMonthGrid` / `QhCalendarWeekRow` / `QhCalendarDayCell` /
`QhCalendarTaskMarks`；月份 Pager、页头、筛选条和展开定位仍由页面层控制。

`QhTaskRow` 与 `QhSectionHeader` 是 Android 和 HarmonyOS 的共同基线：

- 任务行右侧是分类 badge，没有尾部 chevron，最小高度 56dp。
- 区段头为圆点、标题和灰色计数，不使用 check 图标或 count pill。
- 200% 字体下任务标题、备注和元信息允许换行，不靠横向挤压截断。

## 5. 仍需偿还

使用 `tools/qh_usage_audit.sh` 重复检查，当前结果：

- 页面层未封装的 Material3 视觉组件：`0`。
- 页面层直接导入 Material3 `Icon`：`0`，统一经 `QhIcon` / `QhIconButton`。
- 原生日期/时间选择器欠账：`0`。旧 `TaskEditorDialog` 已删除。
- 页面层直接 Material Icons 导入：`0`。
- 统一 SVG 图标：`46`，源文件在 `design/icons/svg/`。
- QhIcon 内部临时 Material 映射：`0`。
- `MainActivity.kt` 仍承载任务、矩阵、日历页面的具体页头槽位、日历投影和同步弹层；
  新增功能继续禁止堆入该文件。
- `QhCalendarAgenda`、`QhTaskEditor` 尚未形成独立组件 API；目前由页面级布局
  和 `Qh*` 基础件组合。
- 第一批页面仍有 `MaterialTheme.colorScheme.*` 取色点。它们继承
  `QinghuiTheme`，不是 Material 默认组件皮肤，但下一批应统一换成
  `Ink`、`Muted`、`Blue`、`BlueSoft`、`Canvas` 等语义 token。
- Gallery 与页面金标已使用真实 390×844 逻辑视口；与 HarmonyOS 同状态并排金标
  仍未完成。

设备命令、截图、自动化结果和性能观察见
`docs/android/DEVICE_ACCEPTANCE.md`。

图标清单命令：

```bash
tools/qh_usage_audit.sh
```

脚本分别输出页面层直接 Material Icons 导入、QhIcon 内部临时 Material 映射、
SVG 文件数量、Gallery 数据一致性、debug Activity 注册和第一批页面 Qh 别名
接入数量。默认只审计、不阻塞；未来清零后可用
`tools/qh_usage_audit.sh --strict` 作为静态门禁。

完整图标清单、用途和平台导出方式见 `docs/android/ICONS.md`。

## 6. 下一批计划

1. 抽取 `QhCalendarAgenda` 和 `QhTaskEditor`，把组件清单扩展到完整页面骨架。
2. 把第一批页面的 `MaterialTheme.colorScheme.*` 统一迁到语义 token。
3. 与 HarmonyOS 使用同一组 390×844 页面金标和手势脚本做并排验收。
