# 清辉清单 HarmonyOS Stage 架构

## 1. 当前范围

`harmony/` 使用 ArkTS、ArkUI、Stage 模型和状态管理 V2，当前 M3 已实现：

- `RelationalStore` 任务、清单、分类和标签；
- 今天、收集箱、项目三种任务视图；
- 快速录入、任务编辑、完成撤销和软删除；
- 日/周/月/年重复规则动态投影、结束日期/次数、实例改期、完成与跳过；
- 七列日历月视图、月内任务展开和跟手单月翻页；
- 重要/紧急四象限矩阵、分类筛选和象限独立滚动；
- `Navigation` + `NavPathStack` 的设置、搜索和编辑器页面；
- 任务、矩阵、日历三页常驻切换，保留筛选、月份、展开和滚动状态；
- 跟随系统、浅色、深色三档本地外观偏好。

账号、HTTP 同步、提醒通知、Form Kit、周/三日/日/年/列表日历视图仍未实现。

## 2. 目录

| 路径 | 职责 |
| --- | --- |
| `entry/src/main/ets/entryability/` | Stage `UIAbility` 生命周期和页面装载 |
| `entry/src/main/ets/pages/Index.ets` | 应用壳、三主区、抽屉、路由和快速录入 |
| `entry/src/main/ets/pages/TaskEditorPage.ets` | 系列任务和单次实例编辑 |
| `entry/src/main/ets/pages/TaskSearchPage.ets` | 本地任务搜索 |
| `entry/src/main/ets/pages/SettingsPlaceholderPage.ets` | 外观设置入口 |
| `entry/src/main/ets/data/TaskModels.ets` | 任务、项目、分类、标签和派生实例字段 |
| `entry/src/main/ets/data/TaskLogic.ets` | 任务视图、排序、完成和软删除纯逻辑 |
| `entry/src/main/ets/data/RepeatProjection.ets` | 重复规则解析、窗口投影和实例覆盖 |
| `entry/src/main/ets/data/CalendarMatrixLogic.ets` | 月网格、任务投影和矩阵分组 |
| `entry/src/main/ets/data/TaskRepository.ets` | `RelationalStore` 读写 |
| `entry/src/main/ets/data/AppPreferences.ets` | Preferences 外观偏好 |
| `entry/src/main/ets/components/` | 自有 `Qh*`、任务、日历和矩阵组件 |
| `entry/src/main/ets/theme/` | 共享设计 token 的鸿蒙语义映射 |
| `entry/src/test/` | Hypium 纯逻辑测试 |
| `scripts/` | 构建签名、fixture seeder、任务闭环和截图脚本 |
| `docs/harmony/evidence/` | Gallery、任务和日历矩阵验收截图 |

## 3. 页面栈与状态

根页面是 `Navigation(this.pathStack)`，内层保留主应用壳：

- 底部自定义栏切换任务、矩阵、日历；
- 三个主区同时挂载在 `Stack` 中，只用 `Visibility` 和
  `accessibilityLevel('no-hide-descendants')` 控制可见性；
- 这样任务筛选、日历月份/展开日期、矩阵分类和各自滚动位置不会因为切 Tab 丢失；
- 任务编辑器、搜索和设置通过 `NavPathStack` 压栈；
- 编辑器保存或删除后 `pop(result)`，根页重新查询并刷新全部主区；
- 页面级返回顺序为快速录入 / 日历展开 / 抽屉 → 路由栈 → 主分区 → 系统桌面。

## 4. 重复任务

`RepeatProjection.ets` 是纯函数层，不依赖 UI 或数据库：

- 支持 `daily`、`weekly`、`monthly`、`yearly`，并识别旧数据的 `custom`；
- 支持 `interval`、`weekDays`、`monthDays`、`months`、结束日期和结束次数；
- 月 31 日在短月份按当月最后一天投影；
- 年重复的 2 月 29 日只在闰年出现；
- 只在查询窗口内生成 occurrence，不预生成未来任务；
- `excludeDates` 跳过单次，`instances` 覆盖标题、日期、时间、优先级、分类和完成；
- 单次改期后即使原日期在窗口外，也能从 sparse override 扫回目标窗口；
- 派生 `repeatSeriesId` / `repeatInstanceDate` 仅存在于内存，不写数据库。

编辑器中的“重复”面板使用同一套 `buildRepeatConfig`，保存系列时保留已有
`instances` 和 `excludeDates`。单次实例编辑打开合成 ID，保存时只回写系列 JSON，
不会生成独立模板。

## 5. 日历

`CalendarMatrixLogic.ets` 负责：

- 周一开头的 7 列月网格；
- 每月按需展开普通任务和重复任务；
- 跨日期任务写入覆盖的每个日期格；
- 每格最多显示两条标题，超出显示 `+N`；
- 分类圆点、选中/今天/非本月状态由纯数据描述。

`QhCalendarMonthGrid` 只在日期格内渲染，并负责：

- 点日期在月历卡片内部展开当天任务；
- 复用 `QhTaskRow` 完成/编辑任务；
- 重复实例提供“跳过”独立动作；
- 横向 `PanGesture` 跟手位移，超过阈值只翻一个月；
- 取消手势回弹，不连续累计跳月。

`monthData()` 每次由当前任务和月份重建，因此编辑器保存后月历立即更新。

## 6. 矩阵

象限规则与 Android 一致：

- 重要：`priority` 为高或中；
- 紧急：有日期且日期不晚于今天 + 3 天，已逾期也属于紧急；
- 未安排日期的任务不是紧急，但可以是重要。

`MatrixView` 只消费 `buildMatrixBoard` 的分组结果。四个 `MatrixQuadrantView`
是独立 V2 子组件，各自持有 `Scroll` 和按压态：

- 象限独立滚动；
- 任务卡左对齐、左侧 3vp 色条、整卡进入编辑器；
- 不渲染完成框或滑动完成；
- 分类筛选支持“全部”和 fixture 中的工作、学习、生活、财务。

## 7. 数据层

数据库文件为 `qinghui_tasks.db`，`securityLevel = S2`，schema 版本为 `1`。

表：

- `tasks`；
- `projects`；
- `categories`；
- `tags`。

索引覆盖 `deleted`、`schedule_date`、`project_id` 和
`project_id + deleted`。所有写入更新 `updated_at`、`version`、`dirty`；
删除写 `deleted = 1`。

当前 Harmony 标签表以标签 ID 为主键，fixture 中同一共享标签出现在多个项目时，
本轮只保存首次出现的元数据；任务 `tagIds` 本身完整保留。这是 M3 之后的元数据
模型收口项，不影响日历、矩阵或重复投影。

## 8. 外观和视觉

- `AppPreferences` 使用 Preferences 保存 `system / light / dark`；
- 页面和组件只从 `QinghuiTheme` 读取语义颜色、字号、间距、圆角和动效；
- 深浅主题切换同时更新页面、路由弹层和系统状态栏/导航栏颜色；
- 日历 FAB 下方预留空白带，不遮挡最后一个日期格；
- 矩阵每个象限滚动内容预留底部空间，FAB 不覆盖可点击任务卡。

## 9. 验收基线与证据

统一业务 fixture：

```text
design/parity/fixtures.json
```

`scripts/seed-parity-fixture.py` 读取 fixture，按 `today / calendar / matrix`
子集重置应用数据库；不手写业务测试任务。

截屏实例：

- 物理分辨率：`1170 × 2532`；
- density：`480`，即 `3.0 px/vp`；
- 逻辑视口：`390 × 844 vp`；
- 原始图保存为 `1170 × 2532`；
- `-390.png` 归一化后仍为 `390 × 844`，不是把高屏压扁。

当前 Hypium 共 22 个用例，覆盖任务逻辑、重复投影和日历/矩阵纯逻辑。
详细验收结果见 `CALENDAR_MATRIX.md`。

## 10. 已知限制

- 周、三日、日、年、列表日历视图尚未实现；
- 快速录入自然语言解析尚未实现；
- 编辑器仍是页面容器而不是 parity 要求的 Sheet；
- 编辑字段、区段卡、页头字号、分类 badge 语言和共享 SVG 图标仍属下一波 parity 修复；
- 矩阵 fixture 每象限只有一张卡，独立滚动通过辅助交互验证，不体现在金标截图；
- 通知、账号、HTTP 同步、冲突处理和 Form Kit 尚未接入。
