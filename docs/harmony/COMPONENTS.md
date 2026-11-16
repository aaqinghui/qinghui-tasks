# 清辉清单 HarmonyOS Gallery 组件

## 1. 验收基线

组件结构以 `design/parity/ANATOMY.md` 为准；颜色、字体、尺寸和动效以
`design/tokens.json` 为准；固定文案来自 `design/parity/gallery-data.json`。
页面实现只使用项目自有 `Qh*` 组件，ArkUI 平台组件仅承担输入、滚动、选择器
和导航底层行为。

## 2. 覆盖清单

| 分类 | 已覆盖组件 | 状态/说明 |
| --- | --- | --- |
| 基础 | `QhButton` | primary、secondary、danger、disabled、loading |
| 基础 | `QhTextButton` | default、disabled；危险色由 tone 扩展 |
| 基础 | `QhIconButton` | default、disabled、最小触控 48 |
| 基础 | `QhFloatingActionButton` | 56 圆形品牌按钮 |
| 选择 | `QhChip` | selected、default、disabled、48 高 |
| 选择 | `QhTaskCheckbox` | unchecked、checked、indeterminate、disabled |
| 选择 | `QhCheckbox` | unchecked、checked |
| 选择 | `QhSwitch` | on、off |
| 选择 | `QhRadioButton` | selected |
| 输入 | `QhTextField` | 单行、多行、错误、禁用 |
| 导航 | `QhTopBar` | 返回、标题、副标题、搜索、更多 |
| 导航 | `QhSegmented` | 列表、日、月 |
| 导航 | `QhBottomBar` | 任务、矩阵、日历，自定义选中指示 |
| 反馈 | `QhDialog` | 删除确认，危险操作 |
| 反馈 | `QhBottomSheet` | 快速录入、拖拽条和关闭 |
| 反馈 | `QhSnackbar` | 完成消息和撤销动作 |
| 反馈 | `QhProgress` | 线性进度和环形进度 |
| 反馈 | `QhDivider` | 细分隔线 |
| 业务 | `QhTaskRow` | normal、selected、overdue、completed |
| 业务 | `QhSectionHeader` | expanded、collapsed |
| 业务 | `QhEmptyState` | 空态图标、标题、正文 |
| 日期时间 | `QhDatePickerDialog` | 月历、月份切换、选中/今天、完成/取消 |
| 日期时间 | `QhTimePickerDialog` | 小时/分钟滚轮、选中高亮、完成/取消 |

## 3. 关键结构

### QhButton

- 主按钮：蓝底白字，48 高，14 圆角；
- 次按钮：`BlueSoft` 背景、`Ink` 文字，浅色和深色都不使用 surface+border；
- 危险按钮：`HighRed` 背景、白字；
- 禁用和加载通过透明度/指示点表达，不改变宽度。

### QhTaskRow

从左到右：

1. 40 触控区、21 内圆的完成框；
2. 标题、备注和低优先级元信息；
3. 右侧分类 badge（emoji + 分类名）；

不显示尾部 chevron。备注始终使用 `Muted`；逾期只把日期/优先级元信息标为
`HighRed`。最小高度为 56，水平/垂直内边距为 12。

### QhSectionHeader

7 直径强调色圆点、`titleMedium` 标题、`Muted` 计数、可选“展开/收起”文字
和 18 图标。不使用 check 图标或 count pill。

### QhEmptyState

72 圆形 `BlueSoft` 图标底、28 `Primary` 图标、`titleMedium` 标题、
`bodyMedium` 正文，全部居中。Gallery 固定高度 190，不占满首屏。

## 4. 截图

截图保存在 `docs/harmony/evidence/`。所有文件同时提供 1320×2232 原始图和
390 宽归一化图，文件名后缀 `-390.png`。

| 文件 | 覆盖 |
| --- | --- |
| `gallery-light.png` | 浅色顶部、按钮、主题切换 |
| `gallery-dark.png` | 深色顶部、按钮、主题切换 |
| `gallery-light-chips.png` | chips、完成框、选择控件 |
| `gallery-light-input.png` | 单行/多行/错误/禁用输入 |
| `gallery-dark-controls.png` | 深色 chips 和输入 |
| `gallery-light-nav.png` | 顶栏、分段选择、底栏 |
| `gallery-light-feedback.png` | Snackbar、进度、弹层入口 |
| `gallery-light-dialog.png` | 删除确认 Dialog |
| `gallery-light-sheet.png` | 快速录入 Sheet |
| `gallery-light-task-row.png` | 区段标题和四种任务行 |
| `gallery-dark-task-row.png` | 深色任务行和空态 |
| `gallery-light-section-empty.png` | SectionHeader 折叠态和 EmptyState |
| `gallery-light-date-picker.png` | 日期选择器 |
| `gallery-light-time-picker.png` | 时间选择器 |

截图使用 `hdc shell snapshot_display` 获取，包含系统状态栏、页面内容区和底部
系统区域，不裁剪系统 UI。手势导航条底色与系统状态栏不属于应用品牌组件，
保留平台差异。
