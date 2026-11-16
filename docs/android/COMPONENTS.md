# Android Qh 组件基线与欠账

更新时间：2026-11-17

## 1. 单一来源

- 颜色、间距、圆角、控件尺寸和动效：`design/tokens.json`。
- 三端组件顺序、变体与状态：`design/parity/components.json`。
- Gallery 固定测试文案：`design/parity/gallery-data.json`。
- 体验一致性裁决：`docs/adr/0001-native-qh-component-parity.md`。
- Android 实现：`app/src/main/java/com/qinghui/tasks/design/`。

页面层可以使用 Compose 布局、滚动、输入、手势、无障碍和导航原语，以及
`Scaffold`、`Surface`、`Text`、`Icon`；品牌按钮、选择、输入、弹层、任务行
和反馈必须来自 `Qh*`。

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
| `QhButton` | `QhButtons.kt` | primary、secondary、danger、loading、pressed、disabled |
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
| `QhDialog` | `QhDialogs.kt` | `QhAlertDialog`，info/confirm/danger 内容由槽位组合 |
| `QhSheet` | `QhFeedback.kt` | 顶部 28dp 圆角、拖拽条、sheet 阴影 |
| `QhSnackbar` | `QhFeedback.kt` | message、action、深色反色容器 |
| `QhProgress` | `QhProgress.kt` / `QhFeedback.kt` | circular、linear determinate、indeterminate |
| `QhDivider` | `QhProgress.kt` | full、inset |
| `QhTaskRow` | `QhTaskRow.kt` | normal、selected、overdue、completed、child、external；完成、点击编辑、长按快捷操作、重复实例菜单 |
| `QhSectionHeader` | `QhTaskRow.kt` | normal、completed、expanded、collapsed、action |
| `QhEmptyState` | `QhFeedback.kt` | empty、search-empty、error 共用插槽 |
| `QhDatePickerDialog` | `QhPickers.kt` | 月历、今天、选中、清除 |
| `QhTimePickerDialog` | `QhPickers.kt` | 时/分滚轮、选中、完成 |

## 4. 第一批页面收口

以下页面不再直接导入 Material3 默认按钮、输入框、弹窗、菜单、选择控件或浮钮；
审计结果为 0：

- `QuickAddDialog.kt`
- `TaskEditorSheet.kt`
- `TaskFilterUi.kt`
- `RepeatSettingsSheet.kt`
- `AppSettingsScreen.kt`
- `CompletedTasksArchiveScreen.kt`
- `ExternalCalendarScreen.kt`
- `MainActivity.kt` 的任务、矩阵、日历页头/抽屉及状态弹层

`QhTaskRow` 已从 `MainActivity.kt` 抽出，任务页、月历当天任务面板、日历日程区、
搜索结果和已完成归档统一调用同一组件。页面仍保留 `Scaffold`、`Surface`、
`Text`、`Icon` 等布局/语义原语，这是允许边界。

## 5. 仍需偿还

使用 `tools/qh_usage_audit.sh` 重复检查，当前结果：

- 页面层未封装的 Material3 视觉组件：`0`。
- `MainActivity.kt` 仍导入 `android.app.DatePickerDialog` /
  `android.app.TimePickerDialog`，只存在于已无调用的旧 `TaskEditorDialog`；
  下一批删除该死代码或迁到 `QhDatePickerDialog` / `QhTimePickerDialog`。
- Material 图标：`45` 个唯一图标仍直接使用。主要分布在任务行、设置、同步、
  管理页、快速录入和任务编辑器；本轮按任务要求保留，不做一次性全换。
- `MainActivity.kt` 仍承载页头、抽屉、日历投影和旧同步弹层；新增功能继续禁止
  堆入该文件。
- `QhDrawer`、`QhCalendarMonthGrid`、`QhCalendarAgenda`、`QhMatrixQuadrant`、
  `QhTaskEditor` 尚未形成独立组件 API；目前由页面级布局和 `Qh*` 基础件组合。
- 第一批页面仍有 `MaterialTheme.colorScheme.*` 取色点。它们继承
  `QinghuiTheme`，不是 Material 默认组件皮肤，但下一批应统一换成
  `Ink`、`Muted`、`Blue`、`BlueSoft`、`Canvas` 等语义 token。
- 浅色/深色截图已保存；390 宽归一化图和双端金标比对仍未完成。

设备命令、截图、自动化结果和性能观察见
`docs/android/DEVICE_ACCEPTANCE.md`。

图标清单命令：

```bash
tools/qh_usage_audit.sh
```

脚本输出文件、行号、唯一图标清单、Gallery 数据一致性、debug Activity 注册和
第一批页面 Qh 别名接入数量。默认只审计、不阻塞；未来清零后可用
`tools/qh_usage_audit.sh --strict` 作为静态门禁。

## 6. 下一批计划

1. 删除 `MainActivity.kt` 中无调用的旧 `TaskEditorDialog`，清除原生日期/时间
   选择器欠账。
2. 从仓库统一 SVG 导出 Android 图标，按使用频率替换 45 个 Material 图标。
3. 抽取 `QhDrawer`、`QhPageHeader`、`QhMatrixQuadrant`、`QhCalendarMonthGrid`
   和 `QhTaskEditor`，把组件清单扩展到页面级骨架。
4. 把第一批页面的 `MaterialTheme.colorScheme.*` 统一迁到语义 token。
5. 生成 390 宽归一化截图，与 HarmonyOS 使用同一组 Gallery 数据和手势脚本验收。
