# Android 页面级参考端

更新时间：2026-11-17

本文件记录 HarmonyOS 对照 Android 时使用的固定数据、导航步骤、截图和已知差异。
它不替代共享契约；组件顺序仍以 `design/parity/components.json` 为准。

## 1. 参考视口

- 逻辑视口：`390 × 844dp`。
- 物理截图：`1170 × 2532px`，`density 480`。
- 截图包含系统状态栏和系统导航栏。
- 生成脚本临时设置 `wm size 1170x2532` 和 `wm density 480`，结束后恢复
  `emulator-5556` 原显示。

重复生成：

```bash
tools/qh_page_goldens.sh
```

脚本会清空 debug 包本地数据，通过 `QhGoldenSeedActivity` 读取共享 fixture
并写入当前场景任务，再启动正常业务页面。release 包不包含测试数据入口。

## 2. 固定测试数据

唯一来源：`design/parity/fixtures.json`，当前版本 `v1`。

- `dateStrategy = relative`，`baseDate = today`；`dueOffsetDays` 以 seed 当天为锚点。
- `null` 日期映射为空字符串，`0` 为今天，负数表示逾期。
- `screens` 决定每个场景写入哪些任务；`agenda` 复用 `calendar` 集合。
- 项目、分类、标签、优先级、完成态、检查项、重复规则和链接均直接映射。
- debug 副本：`app/src/debug/assets/qh_parity_fixtures.json`，与共享文件字节一致。
- release 源集不包含 fixture、`QhParityFixture` 或 `QhGoldenSeedActivity`。

可直接 seed 指定场景：

```bash
adb -s emulator-5556 shell am start -W \
  -n com.qinghui.tasks/.QhGoldenSeedActivity --es scenario today
adb -s emulator-5556 shell am start -W \
  -n com.qinghui.tasks/.QhGoldenSeedActivity --es scenario inbox
adb -s emulator-5556 shell am start -W \
  -n com.qinghui.tasks/.QhGoldenSeedActivity --es scenario editor
adb -s emulator-5556 shell am start -W \
  -n com.qinghui.tasks/.QhGoldenSeedActivity --es scenario calendar
adb -s emulator-5556 shell am start -W \
  -n com.qinghui.tasks/.QhGoldenSeedActivity --es scenario year
adb -s emulator-5556 shell am start -W \
  -n com.qinghui.tasks/.QhGoldenSeedActivity --es scenario matrix
adb -s emulator-5556 shell am start -W \
  -n com.qinghui.tasks/.QhGoldenSeedActivity --es scenario empty
```

分类：

| id | 名称 | 图标 | 用途 |
| --- | --- | --- | --- |
| `work` | 工作 | 🎯 | 今天、收集箱、矩阵、日历 |
| `study` | 学习 | 📖 | 今天、日历 |
| `life` | 生活 | ☘️ | 已完成、矩阵 |
| `finance` | 财务 | 💰 | 逾期 |

清单与标签：

- 收集箱：`#本周`、`#复盘`。
- 产品发布：`#本周`、`#设计`、`#复盘`。

本轮截图锚点：`2026-11-17`。fixture 使用相对日期；换日重新生成时只变日期，
任务 ID、顺序和字段语义不变。

- 逾期：`提交上季度报销`。
- 今天：`补充鸿蒙组件验收`、`整理本周项目计划`。
- 已完成：`预约牙科复诊`。
- 收集箱：`归档本周会议记录`，筛选条件为 `工作 · #本周`。
- 重复编辑：`每周复盘项目进度`，含日期、时间、检查清单和每周规则。
- 时间轴：17–19 日三日视图，17 日含 11:00、15:00、18:00 任务。
- 矩阵：`上线前回归检查`、`规划下季度路线`、`回复合作方邮件`、
  `整理阅读清单`，四个象限均有卡片。

## 3. 页面与导航

| 页面 | 主题 | 截图 | 导航步骤 |
| --- | --- | --- | --- |
| 今天 | 浅色/深色 | `evidence/pages/today-light.png`、`today-dark.png` | 启动固定数据后默认今天 |
| 收集箱 | 浅色 | `inbox-light.png` | 固定数据直接进入收集箱，保留 `工作 · #本周` 筛选 |
| 快速录入 | 浅色/深色 | `quick-add-light.png`、`quick-add-dark.png` | FAB 或分享文本打开；标题、描述、日期与提醒 chip |
| 任务编辑器顶部 | 浅色 | `task-editor-top.png` | 打开 `每周复盘项目进度`，显示标题、描述、清单、日期和重复入口 |
| 任务编辑器高级 | 浅色 | `task-editor-advanced.png` | 任务编辑器点“更多设置” |
| 日历 | 浅色/深色 | `calendar-expanded-light.png`、`calendar-expanded-dark.png` | 月视图点击 17 日，展开当天任务 |
| 年视图 | 浅色/深色 | `calendar-year-light.png`、`calendar-year-dark.png` | 固定数据 `year` 场景，显示 12 个月任务点与计数 |
| 三日时间轴 | 浅色/深色 | `agenda-light.png`、`agenda-dark.png` | 固定数据进入 17–19 日三日视图 |
| 矩阵 | 浅色 | `matrix-light.png` | 底栏切到矩阵 |
| 设置 | 浅色/深色 | `settings-light.png`、`settings-dark.png` | 抽屉 → 设置 |
| 设置底栏顺序 | 浅色 | `settings-light-bottom.png` | 设置页向下滚动到主导航 |
| 同步设置 | 浅色 | `sync-settings-light.png` | 设置 → 同步与备份；含服务器、思源、S3 和备份分区 |
| 服务器登录 | 浅色 | `sync-server-light.png` | 同步与备份 → 配置；空表单时主按钮禁用 |
| 新建清单 | 浅色 | `manage-new-project-light.png` | 抽屉 → 管理 → 新建 |
| 新建标签 | 浅色 | `manage-new-tag-light.png` | 抽屉 → 管理 → 标签 → 新建 |
| 标签列表 | 浅色 | `manage-tags-light.png` | 保存新标签后的按清单分组列表 |
| 今天空态 | 浅色 | `today-empty.png` | 固定数据 `empty` 场景，无任务 |
| 200% 今天 | 深色 | `today-font200.png` | 系统 `font_scale=2.0` 后重开今天页 |
| 200% 矩阵 | 深色 | `matrix-font200.png` | 系统 `font_scale=2.0` 后打开矩阵 |
| 200% 月历 | 深色 | `calendar-month-font200.png` | 系统 `font_scale=2.0` 后打开未展开月历 |
| 200% 月历展开 | 深色 | `calendar-expanded-font200.png` | 放大字体后点击 17 日展开 |
| 200% 年视图 | 深色 | `calendar-year-font200.png` | 系统 `font_scale=2.0` 后进入年视图，内部滚动 |
| 200% 快速录入 | 深色 | `quick-add-font200.png` | 系统 `font_scale=2.0` 后打开快速录入 |
| 200% 时间轴 | 深色 | `agenda-font200.png` | 系统 `font_scale=2.0` 后进入三日视图 |
| 200% 编辑器 | 深色 | `task-editor-font200.png` | 系统 `font_scale=2.0` 后打开重复任务编辑器 |

Gallery 截图位于 `evidence/gallery-light.png`、`gallery-dark.png` 和
`gallery-states.png`，同样使用 390×844 逻辑视口。

Android / Harmony 并排图、差异热图和图标覆盖位于 `evidence/parity/`。
生成命令与输入配对见 `tools/qh_parity_goldens.sh`，P0/P1/P2 结论见
`docs/android/PARITY_DIFF.md`。

## 4. Qh 结构基线

- `QhDrawer` 负责侧栏品牌区、分类快捷卡、路线、筛选器、清单和管理入口。
- `QhPageHeader` 负责任务、矩阵、日历页头的状态栏底色、顶部栏外壳和底部分隔线。
- `QhIcon` 统一图标尺寸、tint 和 contentDescription；页面层直接导入 Material3
  `Icon` 的数量为 0。
- `QhTaskRow`：左侧完成框或外部日程图标，中间标题/备注/元信息，右侧分类 badge，
  没有尾部 chevron，最小高度 56dp。
- `QhSectionHeader`：圆点、标题、灰色计数；不使用 check 图标或 count pill。
- `QhMatrixQuadrant`：标题、副标题、颜色、计数、独立 LazyColumn 和整卡详情入口；
  不使用完成勾选或滑动完成。
- `QhCalendarMonthGrid`：7 列日期、今天/选中/非本月状态、分类圆点、任务标题条、
  `+N` 和日期点击回调；月份分页和展开布局仍由页面层控制。
- `QhCalendarAgenda`：可选日期条 + 时间轴；左侧小时刻度、全天区、当前时间线和
  自动滚动；任务点击、空档日期/时间回传；日期条和单日时间轴拖动单次最多翻一页。
- `QhCalendarFilterStrip`：横向来源、清单和标签筛选；页面保存选中状态。
- `QhCalendarMonthPager`：跟手翻月、单次最多一月、可中断，月页同步外部选中日期。
- `QhCalendarMonthPage`：组合现有日期格/任务条并保留展开动画，不持有 Pager 状态。
- `QhCalendarYearView`：12 个月缩略点阵、月任务计数、浅深色和月份点击；
  点击后保留原选中日，超出月长时收敛到月末。
- `QhCalendarPageHeader`：抽屉、标题/副标题、前后月和搜索槽位，浅深色与
  200% 字体保持原有两层布局。
- `QhCalendarOverflowMenu`：视图模式、月历样式、周网格和日期动作；选中态由
  check 图标表达，不新增业务选项。
- `QhCalendarSelectedDayTasks`：选中日标题/计数、添加/关闭、活动任务、已完成
  分组和空态，内部统一使用 `QhTaskRow`。
- `QhSyncSettings`：清辉服务器、思源兼容同步、S3 入口、自动同步、本地备份和冲突
  入口；子页为 `QhSyncServerSettings` / `QhS3Settings`，只接收状态和回调。
- `QhSyncConflictDialog`：手机与服务器版本并列，保留本机、采用远端和取消。
- `QhManagementDialogs`：新建/编辑清单、新建/编辑分类、标签新建/重命名和
  `QhConfirmDialog`；Workspace 管理和筛选器删除复用同一确认弹窗。
- `QhTaskEditor`：主顶部栏为返回、清单、优先级、保存、更多；主内容为完成、
  日期/时间、重复、标题、描述、检查项、标签；高级区为分类、上级任务、结束时间、
  提醒、看板、链接和删除。组件只接收固定 props 和回调，不依赖主页面私有状态。

## 5. 对比度

`QhButton` secondary 在浅色和深色都固定使用 `BlueSoft` 背景 + `Ink` 文字：

| 主题 | 背景 | 文字 | 对比度 |
| --- | --- | --- | --- |
| 浅色 | `#EDF1FF` | `#182033` | 约 `14.4:1` |
| 深色 | `#232C4C` | `#E7EBF5` | 约 `11.46:1` |

`QhTextButton` 和 `QhChip` 在首选品牌色低于 4.5:1 时回退到当前主题的 `Ink`；
`QhSnackbar` 深色 message/action 对比度约 `13.61:1` / `11.46:1`。单元测试
`QhContrastTest` 覆盖这些普通字号组合。

## 6. 200% 字体

- 今天页标题、备注和元信息允许换行；任务行不再用单行横向挤压截断文本。
- 快速录入标题在大字体下从单行切换为最多 4 行，并提高 sheet 最大高度，
  保存动作仍可滚动到达。
- 底栏、设置选项和筛选 chip 保持可点击面积。

## 7. 允许差异与已知欠账

允许差异：

- 状态栏时间、电量、信号和系统导航键。
- 字体栅格化、系统字体回退和输入法候选栏。
- 系统权限弹窗、分享面板和文件选择器。

已知欠账：

- 46 个图标全部来自 `design/icons/svg/`；QhIcon 内部临时 Material 映射为 0。
- 任务、矩阵、日历页面的具体编排仍位于 `MainActivity.kt`；共享外壳已抽成
  `QhPageHeader`，时间轴和编辑器已独立。
- 第一批页面 `MaterialTheme.colorScheme.*` 品牌取色为 0，静态审计已清零。
- `QhTaskEditor` 已拆为主状态 729 行及 TopBar/Advanced/Pickers 子组件。
- 日历页头、溢出菜单和选中日任务列表已独立；`MainActivity.kt` 只保留页面编排、
  数据投影和回调。
- 并排图已生成，但 Harmony 输入是 1320×2232 重采样到 390×659，
  尚未完成真正 390×844 逻辑视口的同状态金标和同手势录屏。
- 本轮按负责人要求未运行 500 条 Release 性能门禁。
