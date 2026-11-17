# 清辉清单 HarmonyOS 组件

## 1. 验收基线

组件结构以 `design/parity/ANATOMY.md` 为准；颜色、尺寸、字体和动效以
`design/tokens.json` 为准。业务截图数据来自 `design/parity/fixtures.json`。
页面只使用项目自有 `Qh*` 组件，ArkUI 平台组件承担滚动、手势、输入和导航底层。

## 2. 覆盖清单

| 分类 | 组件 | 状态/说明 |
| --- | --- | --- |
| 基础 | `QhButton` | primary、secondary、danger、disabled、loading |
| 图标 | `QhIcon` | 46 个共享 SVG 语义；支持主题色、24/28 尺寸和深色动态着色 |
| 基础 | `QhTextButton` | default、disabled、危险文字 |
| 基础 | `QhIconButton` | default、disabled、48 触控、可访问名称 |
| 基础 | `QhFloatingActionButton` | 56 圆形品牌按钮 |
| 选择 | `QhChip` | selected、default、disabled、48 高 |
| 选择 | `QhTaskCheckbox` | unchecked、checked、indeterminate、disabled |
| 选择 | `QhCheckbox` | unchecked、checked |
| 选择 | `QhSwitch` | on、off |
| 选择 | `QhRadioButton` | selected |
| 输入 | `QhTextField` | 单行、多行、错误、禁用 |
| 导航 | `QhTopBar` | 21/27 标题、13/18 mutedStrong 副标题 |
| 导航 | `QhBottomBar` | 任务、矩阵、日历 |
| 导航 | `QhSegmented` | 列表/日/月底层分段 |
| 反馈 | `QhDialog` / `QhSnackbar` | 确认、撤销和错误提示 |
| 反馈 | `QhBottomSheet` | 快速录入、重复设置 |
| 业务 | `QhTaskRow` | normal、overdue、completed、tint 分类 badge、重复实例跳过 |
| 业务 | `QhSectionHeader` | expanded、collapsed、顺延动作 |
| 业务 | `QhEmptyState` | `iconKind/icon` 语义图标、普通/错误 tone、72 圆底、28 图标 |
| 日期 | `QhDatePickerDialog` / `QhTimePickerDialog` | 日期时间选择 |
| 应用壳 | `TaskDrawer` | 今天、收集箱、项目、设置 |
| 任务 | `TaskListView` | 3 个连续区段 Surface、12 间距、今天/已完成 |
| 任务 | `TaskQuickAddSheet` | 自然语言解析、可编辑/清除 chips、净标题 |
| 任务 | `TaskEditorPage` | 95% 底部 Sheet、主区/高级字段、dirty 确认 |
| 任务 | `RepeatSettingsSheet` | 日/周/月/年、间隔、星期、月日、结束 |
| 日历 | `QhCalendarMonthGrid` | 7 列、今天/选中/非本月、圆点、标题条、`+N` |
| 日历 | `CalendarMonthView` | 月份标题、前后月、今天、日期展开、FAB |
| 矩阵 | `MatrixView` | 分类筛选、2×2 象限、独立滚动 |
| 矩阵 | `MatrixQuadrantView` | 象限标题、计数、独立 `Scroll` |
| 矩阵 | 任务卡 | 左对齐、左色条、整卡编辑、无完成入口 |
| 设置 | `SettingsPlaceholderPage` | 跟随系统/浅色/深色 |
| 验收 | `GalleryAbility` | 独立组件目录；无产品底栏/品牌 hero；组件、图标两种视图 |

## 3. 关键结构

### QhIcon

- 唯一页面图标入口；资源来自 `design/icons/svg`，详见 `ICON_SOURCES.md`；
- 默认 24vp，可传 16/18/20/21/22/28；
- `color` 通过图形滤镜覆盖 SVG 描边，不在资源中固化颜色；
- `QhIconButton`、`QhTaskCheckbox`、空态和底栏均复用它；
- `QhGlyph` 只保留旧名称包装，页面调用为 0。

### QhCalendarMonthGrid

- 顶部周标题固定为 `一` 到 `日`；
- 日期格显示日期、最多 3 个分类圆点、最多 2 条任务标题和 `+N`；
- 今天使用 1.5vp 描边圆，选中使用 Primary 实心圆；
- 非本月日期弱化，且不显示任务标题；
- 点击任意日期切换选中与展开；
- 展开面板在月历卡片内部，固定 210vp，列表单独滚动；
- 底部在没有展开时预留 56vp，避免 FAB 遮住最后一格；
- 水平拖动实时位移，结束后超过 54vp 只触发一个月切换；取消则回弹。

### QhTaskRow

从左到右：

1. 40 触控区、21 内圆完成框；
2. 标题、备注和非空元信息；
3. 分类 badge（emoji + 名称）；
4. 重复实例可选“跳过”动作。

日历展开面板复用同一行；矩阵不复用完成框，而是独立整卡点击卡片。

分类 badge 使用分类色约 10% tint 填充，无描边。今天区段的 header 和任务体
放在同一张 Surface 内，区段间距离为 12vp。

### TaskQuickAddSheet

- 标题输入即解析；描述独立；
- 日期、时间、提醒、优先级、清单和标签以有效值 chip 展示；
- chip 可打开对应选择器，也可用 48 触控的关闭按钮单独清除；
- 清除 chip 不改原文，只抑制保存值；
- 展示净标题，保存按钮按净标题是否为空禁用；
- 手动 chip 覆盖解析值，项目/分类/优先级通过 ChoiceSheet 编辑；
- 标签可多选，保存时写入 `tagIds`。

### TaskEditorPage

- 遮罩 + 95% 底部 Sheet，顶部 28 圆角、38×4 拖拽条；
- 顶部图标工具位：关闭、清单、优先级、保存、高级；
- 日期/时间 pill 48 高，自适应字号；完成状态为圆形 checkbox；
- 主区：标题、描述、检查项、多提醒、标签；
- 高级折叠：结束日期/时间、父任务、看板、链接、重复；
- 重复实例顶部可选“仅本次 / 整个系列”；
- 底部固定取消/保存，键盘弹出时贴 IME；
- 背景点击、顶部关闭和系统返回都走 dirty 确认。

### RepeatSettingsSheet

- 频率：不重复、每天、每周、每月、每年；
- 间隔：1–99；
- 每周选择周一至周日，至少保留一天；
- 每月日期 1–31，短月按最后一天；
- 结束：永不、日期、次数；
- 保存时保留已有 `instances` 和 `excludeDates`；
- 单次实例编辑器只显示系列规则，不允许直接改整个系列。

### MatrixView / MatrixQuadrantView

- 顶部横向分类 chips：全部、工作、学习、生活、财务；
- 2×2 等高网格；
- 每个象限独立 `Scroll`，因此不会互相带动；
- 卡片最小 64vp，左侧 3vp 色条，标题最多两行；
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

### M4b 图标、Gallery 与大字体验收

目录：`docs/harmony/evidence/parity-fix/m4b/` 和
`docs/harmony/evidence/parity-fix/icons/`。

| 文件 | 覆盖 |
| --- | --- |
| `gallery-light-top/middle/bottom/end` | 浅色 Gallery 的 01–07 组件分段与末段空态 |
| `gallery-dark-top/middle/bottom/end` | 深色 Gallery 对应分段 |
| `icons/shared-icons-light` | 46/46 共享 SVG 图标总览 |
| `icons/shared-icons-dark` | 深色图标着色 |
| `today-light/dark` | 今天区段卡、页头字号、分类 tint badge |
| `quick-add-light/dark` | 快速录入解析 chips 与固定 fixture |
| `editor-light/dark` | 编辑器 Sheet、工具位、日期时间 pill |
| `today-empty-*` / `inbox-empty-*` | today、inbox 与错误态语义图标 |
| `*-font200` | 系统字体 200% 下 Gallery、今天、快速录入、编辑器、空态 |

`GalleryAbility` 不是产品页，不挂底栏和产品顶栏；浅色/深色和“组件/图标”切换
只出现在 Gallery 外壳。产品页的 `QhTopBar` 会随字体高度增长，副标题使用自适应
字号，200% 字体下不裁切标题、日期和计数。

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
