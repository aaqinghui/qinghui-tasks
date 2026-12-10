# 清辉清单 HarmonyOS 任务模型

## 1. 模型

`data/TaskModels.ets` 定义任务页、日历和矩阵共用的领域模型。

### Task

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `id` | `string` | 本地稳定 ID；实例使用 `seriesId::originalDate` |
| `title` | `string` | 标题，保存前 trim 且不可为空 |
| `note` | `string` | 备注 |
| `projectId` | `string` | 清单 ID，默认 `inbox` |
| `categoryId` | `string` | 分类 ID，默认 `life` |
| `tagIds` | `string[]` | 标签 ID |
| `scheduleDate` | `string` | `YYYY-MM-DD` |
| `scheduleTime` | `string` | `HH:mm` |
| `endDate` | `string` | 结束日期 |
| `endTime` | `string` | 结束时间 |
| `url` | `string` | 链接 |
| `priority` | `string` | `none / low / medium / high` |
| `completed` | `boolean` | 完成状态 |
| `pinned` | `boolean` | 置顶 |
| `parentId` | `string` | 父任务 |
| `checklistJson` | `string` | 检查项 JSON |
| `remindersJson` | `string` | 提醒 JSON |
| `repeatJson` | `string` | 重复规则与实例状态 JSON |
| `kanbanStatus` | `string` | 看板状态 |
| `sortOrder` | `number` | 清单手动顺序，0 表示尚未排列 |
| `version` | `number` | 本地写入版本 |
| `updatedAt` | `number` | epoch milliseconds |
| `dirty` | `boolean` | 后续同步待上传 |
| `serverVersion` | `number` | 最近确认的服务器版本 |
| `serverRevision` | `number` | 最近确认的 workspace revision |
| `updatedBy` | `string` | 最近远端写入设备/主体 |
| `conflictJson` | `string` | 409 或 pull 冲突的远端快照 |
| `deleted` | `boolean` | 软删除标记 |
| `repeatSeriesId` | `string` | 派生字段，不持久化 |
| `repeatInstanceDate` | `string` | 派生字段，不持久化 |

数据库 schema 为 `5`。v1→v2 只增加 `end_time` 和 `url` 两个默认空字符串列，
对应 Android 已有字段；其余字段继续使用既有 JSON。
v2→v3 新增 `task_filters`，保存命名筛选器条件、版本和 tombstone。
v3→v4 为任务增加服务器版本、revision、更新者和冲突快照，并为筛选器增加 dirty；
v4→v5 为任务增加 `sort_order`，旧值默认 0。v1 至 v4 可直升 v5。

### 元数据

- `TaskProject`：`id`、`name`、`archived`、`updatedAt`；
- `TaskCategory`：`id`、`name`、`color`、`icon`、`updatedAt`；
- `TaskTag`：`id`、`projectId`、`name`。

检查项与提醒 JSON：

- `checklistJson`：`[{id,title,completed}]`
- `remindersJson`：`["09:30","18:00"]`
- `tagIds` 直接保存标签 ID 数组

## 2. 重复 JSON

兼容 Android 的 `repeatJson` 形状：

```json
{
  "enabled": true,
  "type": "weekly",
  "interval": 2,
  "weekDays": [1],
  "monthDays": [],
  "months": [],
  "endType": "count",
  "endCount": 6,
  "excludeDates": ["2026-11-16"],
  "instances": {
    "2026-11-09": {
      "title": "单次改期",
      "date": "2026-11-10",
      "time": "18:00",
      "completed": true
    }
  }
}
```

约定：

- `weekDays` 使用周日 `0` 到周六 `6`；
- `endType` 为 `never / date / count`；
- `monthDays` 遇到短月份时按当月最后一天；
- `excludeDates` 记录跳过的原日期；
- `instances` 以原日期为 key，覆盖单次标题、日期、时间、优先级、分类和完成；
- `instances` 中 `date: null` 或 `deleted: true` 视为删除该次；
- 清理重复时只清空系列规则，不生成未来任务记录。

## 3. 写入语义

- 新建：`version=1`、`dirty=true`、`deleted=false`；
- 编辑：`version += 1`、`updated_at=Date.now()`、`dirty=true`；
- 完成/取消完成：同一套版本递增；
- 顺延：日期改为今天、时间清空；
- 系列实例完成：只更新 `repeatJson.instances[originalDate]`；
- 系列实例改期：只写实例 override，不新增数据库任务；
- 跳过本次：写 `excludeDates` 并移除同日期实例；
- 删除系列：`deleted=1` 软删除；
- 读取默认过滤 `deleted=1`；
- 每次写入经 `TaskChangeBus` 通知 UI 和提醒服务，提醒服务重排全部受影响计划。
- 推送使用 `baseVersion=serverVersion`，不把远端版本直接覆盖本地未推送编辑；
- 推送成功后清理 dirty；若推送期间又有本地编辑，则保留 dirty 等待下一次推送；
- 409 保存 `serverEntity` 和 revision，解决前不参与 push；
- pull 到的远端实体只有在本地非 dirty 时才直接替换，否则进入冲突。

## 4. 快速录入

`data/QuickAddParser.ets` 是纯函数，输出 `ParsedQuickAdd`：

- `title`：移除日期、时间、属性 token 后的净标题；
- `dueDate`、`time`、`reminderTime`、`advanceMinutes`；
- `priority`、`tagNames`、`projectName`。

支持：

- 今天、明天、后天、今晚、周末、下周几、月底、下月日期、具体年月日；
- 中文时间、`14:30`、半小时/分钟/小时提前提醒；
- `#标签`、`@清单`、`!高 / !中 / !低 / !p1 / !p2 / !p3`。

快速录入 sheet 保存时：

- `Task.title` 使用净标题；
- `scheduleDate`、`scheduleTime` 使用有效时间 chip；
- `remindersJson` 保存提醒时刻；
- `projectId`、`tagIds`、`priority` 使用解析或手动覆盖结果；
- 描述保持独立输入。

chip 清除只抑制当前解析值，不改写用户原始输入。清除日期后该任务日期为空。

## 5. 编辑器字段

任务编辑器是 95% 高底部 Sheet，保存以下字段：

- 标题、描述、日期、时间、完成状态；
- 清单、分类、优先级；
- 检查项、标签、多提醒；
- 结束日期、结束时间、父任务、看板、链接、重复规则；
- 重复实例范围：仅本次或整个系列；
- 删除/跳过和未保存修改确认。

`remindersJson` 仍是提醒时刻的唯一业务字段。`ReminderPlan` 把
`scheduleTime` 和 `remindersJson` 去重为最多 32 个槽位/任务，并通过
`reminderAgentManager` 登记系统代理提醒。重复任务只登记共享策略的 366 天窗口内实例，
不写入数据库任务行。

通知语义：

- 通知标题：任务或重复实例标题；
- 点击：`qh_task_id` + `qh_occurrence_date` 打开对应编辑器；
- `完成`：系统关闭按钮回调，写入普通任务完成或对应重复实例完成；
- `稍后 10 分钟`：取消当前 reminderId，登记 10 分钟后的新提醒；
- 编辑、完成、取消完成、跳过、改期、删除：重新对账并取消旧 reminderId；
- 通知动作后发布任务变更事件，根页面重新查询 SQLite。

首次带提醒保存请求通知授权。拒绝或 API 不可用时任务数据照常保存，页面显示
中文状态，不崩溃、不循环重试。`url` 与 `endTime` 通过 schema v2 保存。

共享行为向量使用以下生产函数：

- `parseQuickAdd`：净标题、日期、有效提醒、优先级、标签和清单；
- `repeatOccurrences`：窗口实例、原始实例日期、标题覆盖和完成状态；
- `matrixQuadrant`：四象限；
- `buildTaskViewData` 与 `matrixQuadrant`：统一 fixture 计数；
- `calendarAgendaDateLabel` 与 `todayDisplay`：日历和今天日期文案。

导出器输出到 `docs/harmony/evidence/behavior-vectors.json`，Hypium 输入 adapter
由同一共享 JSON 生成，不在测试中复制期望值。

## 6. 视图与投影

### 今天

- 已过期：未完成且 `scheduleDate < today`；
- 今天：未完成且 `scheduleDate == today`；
- 已完成：今天完成或今天到期的已完成任务；
- 不计入未来的重复 occurrence。

### 日历

- 月网格以周一开头；
- 查询窗口内动态展开普通任务和重复任务；
- 跨日期任务覆盖每个日期；
- 今天、选中、非本月、分类圆点、任务标题条和 `+N` 均由
  `CalendarMonthData` 描述。

### 矩阵

- 重要：高/中优先级；
- 紧急：3 天内到期或已逾期；
- 已完成和软删除任务不进入矩阵；
- 分类筛选为空表示全部来源，可同时选中多个具体分类 ID。

### 未来 7 天

- 查询窗口为明天到 `today + 7`，共 7 个自然日；
- 页面与 Android 一样按“明天 / 周末 / 未来 7 天”三个活动区段展示，空区段省略，任务按日期、时间排序；
- 重复任务按窗口动态投影，逾期任务不进入未来页；
- 已完成任务与 Android 一样保留在“已完成”折叠区段。

排序：

1. 日历按完成状态、时间、标题；
2. 矩阵按日期、优先级、更新时间；
3. 任务列表按日期/时间、优先级、更新时间。

## 7. 页面路径

| 入口 | 行为 |
| --- | --- |
| 底栏任务 | 当前任务视图，保留筛选和已完成展开态 |
| 底栏矩阵 | 四象限、分类筛选、独立象限滚动 |
| 底栏日历 | 月视图、前后月、日期展开 |
| 日历日期 | 月历内部展开当天任务 |
| 日历任务 | 打开底部编辑器 Sheet；重复实例可选仅本次或系列 |
| 矩阵任务卡 | 打开底部编辑器 Sheet，无完成动作 |
| 抽屉收集箱/今天/未来 7 天/清单 | 切换任务查询；分类快捷入口进入收集箱分类筛选 |
| 抽屉已完成 | 打开已完成归档 |
| 抽屉我的筛选器 | 应用保存筛选器并切到全部清单范围 |
| 顶栏搜索 | 本地标题/备注搜索 |
| 顶栏三点 / 侧栏设置 | 三点进入多选任务或清单排序。设置从侧栏进入 |
| 设置 → 外观 | 跟随系统/浅色/深色 |
| 设置 → 同步与备份 | 清辉服务器登录、手动同步和冲突处理 |

编辑器是主壳 Overlay，不进入路由栈。保存/删除关闭后根页重查；系统返回先检查
dirty 状态。搜索和设置仍使用 `NavPathStack`。

## 8. Fixture 与截图

业务页面测试数据只来自：

```text
design/parity/fixtures.json
```

seeder 按页面子集重置数据：

```bash
export QH_HDC_TARGET=127.0.0.1:15556
python3 harmony/scripts/seed-parity-fixture.py today
python3 harmony/scripts/seed-parity-fixture.py quickAdd
python3 harmony/scripts/seed-parity-fixture.py editor
python3 harmony/scripts/seed-parity-fixture.py calendar
python3 harmony/scripts/seed-parity-fixture.py matrix
```

截图实例为 `1170×2532 / 480dpi / 390×844vp`。原始图和 390 宽图的高度都是
844，不再使用 390×659 的压扁图。

## 9. 自动检查

```bash
cd harmony
hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

结果：

- ArkTS type check 通过；
- HAP 构建通过；
- Hypium 73 个用例通过；
- 快速录入覆盖 15 条固定向量和边界；
- 共享行为向量覆盖 25 条跨端向量、类别数量、顺序、字段和共享输入反例；
- 提醒计划覆盖多提醒去重、过期跳过、重复首次、完成/跳过/改期、数量上限、
  固定时钟/时区、删除清理、活动稍后计划保留和通知深链映射；
- 检查项/提醒 JSON 覆盖往返、非法 JSON 和多提醒增删；
- 重复投影覆盖每两周、月 31 日、闰日、结束日期/次数、跨月、跳过、
  单次改期/完成和实例覆盖保留。

## 10. 设备闭环

统一 fixture 结果：

- 今天：1 个逾期、2 个今天待办、1 个已完成；
- 日历：5 个任务，今天格显示 2 条标题和 `+1`，明晚重复任务落在下一个周二；
- 矩阵：四象限各 1 项，挂起工作筛选后从 4 项变为 2 项；
- 日历 FAB 从选中日期 `2026-12-17` 打开快速录入，日期正确带入；
- 日历任务打开编辑器并保存后，展开面板立即保持最新数据；
- 跳过 12 月 1 日重复实例后，本月从 5 项变为 4 项；
- 任务/矩阵/日历切换后，矩阵“工作”筛选、日历月份和展开日期都保留。
- 输入“明天18:00整理本周项目计划 #本周 !高”后 chips 回显明天、18:00、
  高优先级、`#本周`，净标题为“整理本周项目计划”。
- 清除日期 chip 后保存，数据库 `schedule_date` 为空。
- 编辑器 Sheet 背景可见，结束时间、父任务、看板、链接、检查项、标签和提醒
  保存后重新打开仍在。
- 修改未保存时系统返回弹出“放弃未保存的修改？”；放弃后数据库保持原值。
- 键盘弹出时底部保存栏贴在 IME 上方。
- 200% 字体下日期/时间 pill 和保存入口可见，不截断主操作。
- 200% 字体下顶栏标题、日期、计数和 Gallery 分段说明不裁切。
- 六种日历视图标题/日期正确，日/三日/周空档创建带入 13:00。
- 日、周、月横滑单次翻一页；年视图点 11 月进入月视图并保留 17 日。
- 分类筛选“学习”把今天计数从 3 降为 1，切视图、切 Tab 和重启后保持。
- 列表滚动到“11月24日”后切月再返回，首个可见分组保持。

提醒设备验收：

- 全新安装首次保存带时间任务时出现通知授权弹窗；
- 授权后首次 `publishReminder` 返回 `1700002`，`getAllValidReminders()` 为 0；
- 页面显示“系统未开放代理提醒或提醒数量已达上限，任务已保存但提醒未登记。”；
- 使用与通知 `WantAgent` 相同参数冷启动应用，能够打开对应任务编辑器。
- 代理提醒受系统控制名单限制，通知触发、通知中心动作、稍后重排、改期与删除后的
  实际取消失败无法在当前模拟器验证；详见 `REMINDERS.md`。

补充交互验证：建立多个临时任务后，左下象限可独立滚动且左上象限不动；
切 Tab 再返回时滚动位置保留。该辅助数据不进入 fixture 截图。

## 11. 已知差异

- 快速录入未知标签暂不自动创建标签元数据；
- 项目、标签管理仍是默认/fixture 数据；
- 当前模拟器代理提醒控制名单未开放，真实通知触发和动作仍需获批设备；
- 周时间轴窄列长标题仍会按最大行数截断，重叠任务暂不并排分栏；
- 共享 SVG、Gallery 组件目录和空态语义图标已完成，详见 `../archive/harmony/M4B_PARITY.md`。

## 12. M7 视图、已完成与元数据

### 未来页

- 业务窗口为明天到 `today + 7`，今天由今天页独占；
- 页面按 Android 同构分为“明天 / 周末 / 未来 7 天”三个活动区段，空区段省略，任务按日期、时间排序；
- 跨日任务在窗口内只出现一次，重复任务仍按窗口动态投影；
- 逾期任务和窗口外任务不显示；已完成任务进入折叠区段。

### 已完成策略

- `show` 持续显示行；`collapse` 显示“已完成 N”并默认收起；`hide` 只从任务视图隐藏；
- 隐藏不删除任务，也不计入未完成数；Preferences 重启恢复；
- 归档页显示全部未删除的已完成任务，可取消完成、打开编辑，返回固定到设置。

### 元数据管理

- 清单新建、重命名、归档、恢复；`inbox` 不可重命名或归档，归档保留任务；
- 分类新建、重命名、颜色和内置 emoji；有任务引用时删除被阻止并显示数量；
- 标签按清单分组，新建、重命名、删除；删除在事务内清理任务和重复实例 tagId，
  任务 `version += 1`、`dirty=1`，任务本身不删除；
- 任务编辑器标签选择器按清单分组，添加/移除后保存并刷新列表 badge。

### 数据生命周期

M7 不需要新增列，schema 继续为 v2。`verify-database-lifecycle.py` 已验证：
全新安装得到 v2 四张业务表；人工构造的 v1 数据库升级到 v2 后新增 `end_time` 与 `url`，
旧任务保留。

M7 截图与手工结果见 `docs/harmony/evidence/tasks-meta/`。完整设备自动化脚本
尚在收口，未完整跑通前不得标记全量通过。

## 任务多选

在任务页打开右上角“更多操作”，选择“多选任务”。点任务行或选择框切换选中状态，
顶部显示“已选 N 项”。底部可选“改期”或“移动清单”。取消或系统返回会退出多选，
打开选择面板时返回会先关闭面板。普通浏览仍可长按任务行打开快捷操作。

- 改期使用同一天作为所选任务的新开始日期，保留各自的开始、结束时间和跨日天数。
- 移动目标包括收集箱和未归档清单。仅保留归属目标清单的标签，并清空原看板状态。
  已在目标清单的任务保持当前字段。
- 选中系列行并选择日期或清单后，需要确认“修改整个系列”。取消保留所选项，整批不写入。
  系列改期更新默认日期，例外仍保存在原日期下。移动系列时，继承系列清单的实例沿用目标清单的
  标签和看板规则，明确指定清单的实例保留原清单及其元数据。
- 今天和未来视图可选择单次实例，按该实例的原始日期保存覆盖字段。移动后可在目标清单查看
  该实例。
- 操作成功后退出多选并提供撤销。没有变化时显示反馈并保留选择，写入失败时可重试。
  撤销会保留后来编辑或产生冲突的条目。提醒登记提示与批量操作结果同时显示。

## 清单内手动排序

进入收集箱或具体清单，打开“更多操作 → 排序方式 → 手动排序”。菜单用“日期／优先级／手动”展示当前方式。
通过任务行右侧的手柄
上下拖动，插入线显示可落点。松手时保存，靠近滚动窗口边缘时列表随手指滚动。
同一清单内按父任务、置顶状态和完成状态限制落点。同分组子任务随父任务显示。跨完成或
置顶分组的子任务保留原父任务，在各自分组中显示。只有一个可拖动条目的组隐藏手柄。另行移动的重复实例以未编排状态展示。

排序方式按当前工作区与清单记忆，可切换回按日期或按优先级。进入多选时隐藏拖动手柄，
成功拖动后可撤销。移入其他清单的任务在目标清单中从未编排状态开始。
