# 清辉清单三端界面一致性方案

目标：Android、iOS、HarmonyOS 在页面结构、视觉层级、颜色、间距、圆角、
控件状态和交互反馈上保持一致，同时保留各平台的返回手势、输入法、无障碍、
通知和系统权限能力。

## 1. 结论

**不采用“所有端都使用系统默认组件”的方案，也不建议现在整体迁移到跨端 UI 框架。**

推荐方案：

> **一套共享设计令牌 + 一套组件契约 + 三端原生实现的自有组件库。**

平台 API 只作为底层能力，例如滚动、文本输入、手势、无障碍、导航栈、通知和
输入法；品牌可见的按钮、任务行、顶栏、底栏、弹窗、日历格、复选框、筛选
chip 和编辑面板全部由项目组件实现。

“一致”指布局、间距、颜色、字体层级、状态和交互反馈一致，不要求像素完全相同。
不同平台的中文字体抗锯齿、系统状态栏和键盘外观必然有差异；要求像素级一致
需要统一字体并接受更高的包体和维护成本。

### 1.1 体验一致的定义

本项目的验收目标是“用户感知一致”，不是共用 UI 代码，也不是逐像素相同。
页面结构、视觉层级、滚动规则、操作路径和状态反馈必须对应；系统键盘、
状态栏图标、权限弹窗、分享面板、文件选择器、触感强度和字体栅格化保留
平台原生差异。

完整裁决见 `docs/adr/0001-native-qh-component-parity.md`。组件清单、固定测试
数据和截图/录屏协议见 `design/parity/`。新增页面或组件必须先把语义登记到
该目录，再实现三端版本。

### 1.2 页面层边界

- 页面只允许使用平台布局原语和项目 `Qh*` 组件。
- 平台默认按钮、输入框皮肤、Tab、日期/时间选择器、弹窗、图标不得直接出现在
  品牌页面；它们只能作为 `Qh*` 内部的实现细节。
- 滚动、文本输入、IME、手势、无障碍、导航栈、数据库、网络、通知和卡片使用
  平台 SDK，不要求自绘。
- 组件差异必须通过双端截图、同手势录屏和行为断言验收；只比对静态截图不算
  完成。

## 2. 方案比较

| 方案 | 一致性 | 原生体验 | 改造成本 | 结论 |
| --- | --- | --- | --- | --- |
| 三端直接用系统默认组件 | 低 | 高 | 低 | 不可接受，当前 iOS 已出现明显差异 |
| 共享设计系统 + 三端原生实现 | 高 | 高 | 中 | **推荐** |
| Flutter/React Native/KMP 统一 UI | 最高 | 中 | 极高 | 现有 Android/iOS 需重写，HarmonyOS 生态风险高 |
| WebView 承载主界面 | 高 | 低 | 高 | 不采用，手势、性能、无障碍和卡片能力差 |

不建议为了“UI 一样”把已经可用的 Android Compose 和 iOS SwiftUI 全部推倒。
HarmonyOS 是新建端，正好从共享设计系统开始，不复制平台默认皮肤。

## 3. 当前差距

- Android：已有 `DesignSystem.kt` 的颜色/字号/形状 token，但仍有 Material 默认
  按钮、输入框、列表和弹层样式，需要逐步包成 `Qh*` 组件。
- iOS：当前大量使用 `TabView`、`List`、`ContentUnavailableView`、系统
  `DatePicker` 和 SF Symbols，属于系统默认风格，和 Android 清辉视觉差异明显。
- HarmonyOS：尚未开工，应按共享 token 和组件契约从零实现 ArkUI 组件。

因此三端一致性的第一步不是鸿蒙，而是把 Android 的现有设计语言抽成跨端契约，
然后重做 iOS 的高频页面，最后让鸿蒙按同一契约实现。

## 4. 目录和单一事实源

```text
design/
  tokens.json          # 颜色、字号、间距、圆角、控件尺寸、动效、断点
  README.md            # token 使用和生成规则
docs/
  DESIGN.md            # 页面和交互规范
  CROSS_PLATFORM_UI.md # 本文件：跨端组件与验收
```

页面和组件不得自行定义品牌色、圆角、阴影或动画时长。新增视觉值先进入
`design/tokens.json`，再同步到三端。

## 5. 组件契约

以下组件必须由项目自有实现，三端名称、槽位、尺寸和状态保持一致：

### 基础组件

| 组件 | 关键状态 | 说明 |
| --- | --- | --- |
| `QhButton` | default/pressed/disabled/loading | 主按钮、次按钮、文字按钮、危险按钮 |
| `QhIconButton` | default/pressed/disabled | 最小触控区 48 |
| `QhCheckbox` | unchecked/checked/indeterminate/disabled | 圆形任务完成框，禁止矩形 ripple |
| `QhSwitch` | on/off/disabled | 设置页使用 |
| `QhChip` | default/selected/pressed | 筛选、分类、优先级 |
| `QhTextField` | default/focused/error/disabled | 自绘容器，内部使用平台文本输入 |
| `QhSheet` | opening/open/closing | 底部快速录入和筛选面板 |
| `QhDialog` | open/confirm/danger | 删除、切换账号、冲突处理 |
| `QhMenu` | action/choice/submenu/disabled | 在触发按钮旁展示短菜单，读出当前值 |
| `QhToast` / `QhSnackbar` | info/success/error/action | 完成撤销和同步反馈 |

### 业务组件

| 组件 | 关键状态 | 说明 |
| --- | --- | --- |
| `QhTaskRow` | normal/overdue/completed/selected | 左侧完成框、标题、副标题、右侧属性 |
| `QhSectionHeader` | normal/collapsible | 逾期、今天、已完成 |
| `QhTopBar` | root/detail/search | 标题、返回、搜索、更多 |
| `QhBottomBar` | 2–5 items | 自定义底栏，不使用系统默认 Tab 皮肤 |
| `QhDrawer` | closed/open | 侧栏、分类卡、管理入口 |
| `QhCalendarMonthGrid` | normal/selected/today/overflow | 7 列日期格和任务条 |
| `QhCalendarAgenda` | day/week/3-day | 时间轴和空白时段新建 |
| `QhMatrixQuadrant` | high/medium/low/none | 四象限独立滚动 |
| `QhTaskEditor` | create/edit/dirty/saving | 清单、优先级、日期、标签、待办 |
| `QhEmptyState` | empty/search-empty/error | 图标、标题、说明、主操作 |

### 顶栏菜单

安卓与鸿蒙各自实现同一套行为。短菜单优先贴触发按钮下缘并对齐尾侧，靠近屏幕边界时调整位置。菜单跟随页面的 Surface、Ink、MutedStrong、品牌选中色、圆角与字号。每行至少 48 个逻辑单位，文字可换行，空间不足时允许滚动。按压、选中和禁用要能区分，读屏可获得操作名、当前值和状态。

常规 390 逻辑宽、标准字号下短菜单取 `control.menuWidth`，容器圆角取 `radius.lg`。大字号按内容和可用空间调整，宽度上限为 `control.menuMaxWidth`。当前选项用品牌浅色底和右侧勾共同标识。

- 任务页三点第一项为「多选任务」。收集箱和具体清单另有「排序方式」，摘要显示「日期」「优先级」「手动」等实际当前值。搜索用页头放大镜，设置从侧栏进入。
- 日历一级保留「回到今天」「选择日期」「搜索任务／关闭搜索」、可用时的「筛选」以及「视图与显示」。最后一项显示当前视图，二级可选六种视图。月历和周视图各以「月历显示」或「周显示」标出相关显示选项。
- 矩阵顶栏使用漏斗，一次点按打开筛选。已启用的筛选在按钮外观与读屏提示中可识别。
- 系统返回先从二级退到一级，再关闭菜单。点外部直接收起。关闭后焦点回到触发按钮，进入日期选择、排序或筛选面板时焦点交给新面板。

组件展示页覆盖浅色、深色、换品牌色和 200% 字号。保存同一场景的设备图用于批次比对。

同一颜色角色贯穿主分区、抽屉、设置、管理与二级业务页。共用组件负责卡片、输入、选中项和弹层的底色，页面从当前主题取值。盘点时从共用组件追到实际入口，并检查各页面自绘的区域。 [全应用表面和状态用色](DESIGN.md#21-语义颜色)

### 搜索任务

从任务、日历、矩阵或侧栏的通用「搜索任务」入口进入时，默认显示「全部清单」。在当前工作区用完整标题或连续片段就能找到任务，忽略输入首尾空白。全局结果独立于当前日期、清单和页面筛选，沿用既有的删除、账号及数据边界。

用户可主动切换到「当前范围」，此时使用进入搜索时的页面、日期和筛选条件。切换范围保留输入；打开命中任务再返回时恢复查询和所选范围，退出搜索回到原页面。

### 任务多选与清单内排序

任务页从操作菜单进入“多选任务”。点任务行切换选中状态，操作栏显示所选数量、改期和移动清单。
返回或取消退出选择模式。改期保留时间与跨日时长，移动清单使用任务自己的稳定 ID。任务行在
普通浏览状态仍可长按打开快捷操作。成功后提供撤销，失败后保留选择，方便用户重试。

在具体清单的“手动排序”模式下，从行内拖动手柄调整同组顺序，松手时保存。开启多选后，
行内操作以选择任务为主。排序持久化、跨端同序和旧数据约定见 `docs/DATA_MODEL.md`。

### 平台原生但仍需品牌化的部分

- 系统权限弹窗、分享面板、文件选择器、输入法键盘保持原生；
- 系统返回手势、状态栏/导航栏安全区、触觉反馈按平台实现；
- 通知和桌面卡片使用各平台能力，但颜色、字体层级和图标遵循 token。

## 6. 图标和字体

### 图标

- 仓库维护一套统一 SVG 图标源，统一 24×24 网格、线宽和圆角；
- Android 导出 vector drawable，iOS 导出 asset catalog，HarmonyOS 导出 media 资源；
- Android 当前 Material 图标作为临时源；接入 iOS/HarmonyOS 前导出为同一套 SVG，
  不在产品 UI 改用 SF Symbols 或 SymbolGlyph；
- 系统权限弹窗等不可控界面除外。

### 字体

如果要求高一致性，三端应打包同一套 OFL/开源中文字体并做字形子集。
如果暂不打包统一字体，至少固定字号、行高、字重和截断规则，并在视觉验收中
把字体差异标记为已知偏差。禁止一端使用系统圆体、另一端使用衬线体。

## 7. 平台映射

### Android

- 底层：Compose 基础组件、`BasicTextField`、`Canvas`、`LazyColumn`、手势和
  WindowInsets；
- 自有层：`ui/components/Qh*.kt`，只读取 `DesignSystem.kt` 生成的 token；
- Material3 只作为主题宿主和少量无障碍语义，不作为视觉默认来源；
- 禁止在页面直接使用 `Color(0x...)`、Material 默认按钮和默认 TopAppBar。

### iOS

- 底层：SwiftUI 的 `Text`、`ScrollView`、`LazyVStack`、`Canvas`、`Shapes`、
  `TextField` 和手势；
- 自有层：`QinghuiDesignSystem.swift` + `Qh*` View；
- 不再用默认 `List`、`TabView`、`NavigationStack` 的视觉皮肤承载主界面，
  只保留导航和可访问性能力；
- SF Symbols 不在产品界面使用，改用同一套导出 SVG。

### HarmonyOS

- 底层：ArkUI 基础组件、`Navigation`/`NavPathStack`、`Tabs`、`Grid`、
  `List`、`Swiper`、`TextInput`；
- 自有层：`QinghuiTheme.ets` + `Qh*` 组件；
- `Tabs` 只负责页面组织，Tab 条使用自定义组件；
- 不使用系统默认按钮、列表和弹窗皮肤作为品牌界面；
- 详细技术栈见 `docs/HARMONYOS.md`。

## 8. 验收机制

### 8.1 Token 门禁

- `tokens.json` 是唯一源文件；
- 生成或同步各端 token 后，CI 检查生成文件是否过期；
- 静态检查禁止页面层出现裸颜色、裸圆角、裸动画时长。

建议检查：

```bash
rg -n 'Color\(0x|\.blue\b|Color\.Blue|RoundedCornerShape\([0-9]' \
  app/src/main/java ios/QinghuiTasks/Sources harmony/entry/src/main/ets
```

豁免文件只允许是各端 token/theme 文件。

### 8.2 视觉金标

固定同一组测试数据和逻辑尺寸（建议 390×844），三端各保存：

1. 今天空态；
2. 收集箱列表；
3. 快速录入；
4. 任务编辑器；
5. 日程月历展开；
6. 周时间轴；
7. 四象限；
8. 设置页。

颜色、间距、圆角和控件高度必须一致；文字抗锯齿和系统字体允许容差。
每次 UI 里程碑生成金标截图，不用真实用户数据；截图保存在本地或 CI 外部制品，不提交到 Git。

### 8.3 交互验收

- 返回栈、键盘避让、滚动位置、筛选状态的语义一致；
- 最小触控 48；
- 200% 字体下主要标题和按钮不截断；
- 颜色不是唯一状态表达；
- TalkBack/VoiceOver/鸿蒙无障碍描述一致。

## 9. 迁移顺序

### 阶段 A：契约

- 冻结 `design/tokens.json`；
- 定义 `Qh*` 组件清单、状态和尺寸；
- 建立裸样式检查。

### 阶段 B：三端基础组件

- Android 抽出 `QhButton`、`QhCheckbox`、`QhTextField`、`QhChip`、`QhSheet`；
- iOS 建立同名 SwiftUI 组件；
- HarmonyOS 建立同名 ArkUI 组件；
- 三端先做静态组件预览页比对。

### 阶段 C：高频页面

- 今天、收集箱、快速录入、任务编辑器、设置；
- 完成 Android/iOS 视觉统一后，再把同一组件契约用于鸿蒙。

### 阶段 D：日历和矩阵

- 月历、周视图、四象限；
- 重复任务投影和日期切换性能测试。

### 阶段 E：平台能力

- 通知、后台同步、桌面卡片、系统权限；
- 只要求品牌视觉一致，不要求系统弹窗和键盘外观一致。

## 10. 禁止事项

- 页面直接使用各平台默认品牌色或默认组件皮肤；
- 三端各自维护一套无法对应的颜色/圆角常量；
- 为了统一 UI 把整个应用迁移到未验证的跨端框架；
- 使用 WebView 承载任务列表和编辑器；
- 把系统状态栏、键盘、权限弹窗的外观当作品牌 UI 验收项；
- 在未完成三端视觉金标前声称“界面已一致”。

## 11. 当前进度

2026-11-17，Android 品牌组件层已完成第一轮基础落地，但页面层仍在收口：

- `design/tokens.json` 与 `QinghuiTokens.kt` 打通间距、圆角、控件尺寸和动效；
- 底栏、chip、任务完成框、按钮、文字按钮、图标按钮、输入框、开关、复选、单选、
  下拉菜单、弹窗、进度条、分隔线、顶栏、FAB、Snackbar、日期选择器和时间选择器
  均已接入 `Qh*` 组件；
- 主底栏、分类/筛选/日期 chip、任务完成框、设置页、快速录入、任务编辑器、重复设置、
  同步设置、外部日历和管理页已迁移；
- 原生 `DatePickerDialog`/`TimePickerDialog` 已从可达界面移除，改为自有日期/时间选择器；
- 设备测试扩展到 22 项，覆盖底栏、chip、checkbox、switch、radio、输入框和日期/时间选择器。

代码抽查确认页面层仍有 Material 按钮、图标按钮、输入框、弹层和 45 个 Material
图标直接使用；部分 `Qh*` 仍是 Material 行为包装。因此当前状态应标记为
“基础组件完成、页面层收口中”，不能把 Android 现状直接当作鸿蒙视觉基线。

HarmonyOS 环境已具备 CLI、API 26 SDK 和可截图模拟器，下一阶段从 Stage 骨架
与 `Qh Gallery` 开始。iOS 尚未开始按该契约迁移；产品图标仍使用 Android
Material 图标源，接入 iOS/HarmonyOS 前必须导出为同一套 SVG 资源，不能改用
SF Symbols 或 SymbolGlyph。
