# 清辉清单 HarmonyOS 组件

## 1. 验收基线

组件结构以 `design/parity/ANATOMY.md` 为准；颜色、尺寸、字体和动效以
`design/tokens.json` 为准。业务截图数据来自 `design/parity/fixtures.json`。
页面只使用项目自有 `Qh*` 组件，ArkUI 平台组件承担滚动、手势、输入和导航底层。

## 2. 覆盖清单

| 分类 | 组件 | 状态/说明 |
| --- | --- | --- |
| 基础 | `QhButton` | primary、secondary、danger、disabled、loading |
| 基础 | `QhTextButton` | default、disabled、危险文字 |
| 基础 | `QhIconButton` | default、disabled、48 触控、可访问名称 |
| 基础 | `QhFloatingActionButton` | 56 圆形品牌按钮 |
| 选择 | `QhChip` | selected、default、disabled、48 高 |
| 选择 | `QhTaskCheckbox` | unchecked、checked、indeterminate、disabled |
| 选择 | `QhCheckbox` | unchecked、checked |
| 选择 | `QhSwitch` | on、off |
| 选择 | `QhRadioButton` | selected |
| 输入 | `QhTextField` | 单行、多行、错误、禁用 |
| 导航 | `QhTopBar` | 菜单/返回、标题、副标题、搜索、更多 |
| 导航 | `QhBottomBar` | 任务、矩阵、日历 |
| 导航 | `QhSegmented` | 列表/日/月底层分段 |
| 反馈 | `QhDialog` / `QhSnackbar` | 确认、撤销和错误提示 |
| 反馈 | `QhBottomSheet` | 快速录入、重复设置 |
| 业务 | `QhTaskRow` | normal、overdue、completed、重复实例跳过 |
| 业务 | `QhSectionHeader` | expanded、collapsed、顺延动作 |
| 业务 | `QhEmptyState` | 空态标题、正文和操作 |
| 日期 | `QhDatePickerDialog` / `QhTimePickerDialog` | 日期时间选择 |
| 应用壳 | `TaskDrawer` | 今天、收集箱、项目、设置 |
| 任务 | `TaskListView` | 逾期、今天、已完成三段 |
| 任务 | `TaskQuickAddSheet` | 标题、描述、清单、分类、日期、时间、优先级 |
| 任务 | `TaskEditorPage` | 系列/单次实例编辑、重复设置、软删除/跳过 |
| 任务 | `RepeatSettingsSheet` | 日/周/月/年、间隔、星期、月日、结束 |
| 日历 | `QhCalendarMonthGrid` | 7 列、今天/选中/非本月、圆点、标题条、`+N` |
| 日历 | `CalendarMonthView` | 月份标题、前后月、今天、日期展开、FAB |
| 矩阵 | `MatrixView` | 分类筛选、2×2 象限、独立滚动 |
| 矩阵 | `MatrixQuadrantView` | 象限标题、计数、独立 `Scroll` |
| 矩阵 | 任务卡 | 左对齐、左色条、整卡编辑、无完成入口 |
| 设置 | `SettingsPlaceholderPage` | 跟随系统/浅色/深色 |

## 3. 关键结构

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

## 5. 历史组件截图

Gallery 与 M2 任务证据仍在 `docs/harmony/evidence/` 和
`docs/harmony/evidence/tasks/`。这些旧截图来自 `1320×2232 / 440×744vp`
实例，只保留作历史记录，不作为 390×844vp parity 金标。
