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
| `priority` | `string` | `none / low / medium / high` |
| `completed` | `boolean` | 完成状态 |
| `pinned` | `boolean` | 置顶 |
| `parentId` | `string` | 父任务 |
| `checklistJson` | `string` | 检查项 JSON |
| `remindersJson` | `string` | 提醒 JSON |
| `repeatJson` | `string` | 重复规则与实例状态 JSON |
| `kanbanStatus` | `string` | 看板状态 |
| `version` | `number` | 本地写入版本 |
| `updatedAt` | `number` | epoch milliseconds |
| `dirty` | `boolean` | 后续同步待上传 |
| `deleted` | `boolean` | 软删除标记 |
| `repeatSeriesId` | `string` | 派生字段，不持久化 |
| `repeatInstanceDate` | `string` | 派生字段，不持久化 |

### 元数据

- `TaskProject`：`id`、`name`、`archived`、`updatedAt`；
- `TaskCategory`：`id`、`name`、`color`、`icon`、`updatedAt`；
- `TaskTag`：`id`、`projectId`、`name`。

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
- 读取默认过滤 `deleted=1`。

## 4. 视图与投影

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
- 分类筛选只接受 `all` 或具体分类 ID。

排序：

1. 日历按完成状态、时间、标题；
2. 矩阵按日期、优先级、更新时间；
3. 任务列表按日期/时间、优先级、更新时间。

## 5. 页面路径

| 入口 | 行为 |
| --- | --- |
| 底栏任务 | 当前任务视图，保留筛选和已完成展开态 |
| 底栏矩阵 | 四象限、分类筛选、独立象限滚动 |
| 底栏日历 | 月视图、前后月、日期展开 |
| 日历日期 | 月历内部展开当天任务 |
| 日历任务 | 普通任务进入编辑器；重复实例进入“仅本次”编辑器 |
| 矩阵任务卡 | 进入任务编辑器，无完成动作 |
| 抽屉收集箱/今天/项目 | 切换任务查询 |
| 顶栏搜索 | 本地标题/备注搜索 |
| 顶栏更多/设置 | 路由到搜索或设置 |
| 设置 → 外观 | 跟随系统/浅色/深色 |

编辑器和设置返回时使用 `NavPathStack.pop(result)`，根页立即重查并刷新
任务、日历和矩阵。

## 6. Fixture 与截图

业务页面测试数据只来自：

```text
design/parity/fixtures.json
```

seeder 按页面子集重置数据：

```bash
export QH_HDC_TARGET=127.0.0.1:15556
python3 harmony/scripts/seed-parity-fixture.py today
python3 harmony/scripts/seed-parity-fixture.py calendar
python3 harmony/scripts/seed-parity-fixture.py matrix
```

截图实例为 `1170×2532 / 480dpi / 390×844vp`。原始图和 390 宽图的高度都是
844，不再使用 390×659 的压扁图。

## 7. 自动检查

```bash
cd harmony
hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

结果：

- ArkTS type check 通过；
- HAP 构建通过；
- Hypium 22 个用例通过；
- 重复投影覆盖每两周、月 31 日、闰日、结束日期/次数、跨月、跳过、
  单次改期/完成和实例覆盖保留。

## 8. 设备闭环

统一 fixture 结果：

- 今天：1 个逾期、2 个今天待办、1 个已完成；
- 日历：5 个任务，今天格显示 2 条标题和 `+1`，明晚重复任务落在下一个周二；
- 矩阵：四象限各 1 项，挂起工作筛选后从 4 项变为 2 项；
- 日历 FAB 从选中日期 `2026-12-17` 打开快速录入，日期正确带入；
- 日历任务打开编辑器并保存后，展开面板立即保持最新数据；
- 跳过 12 月 1 日重复实例后，本月从 5 项变为 4 项；
- 任务/矩阵/日历切换后，矩阵“工作”筛选、日历月份和展开日期都保留。

补充交互验证：建立多个临时任务后，左下象限可独立滚动且左上象限不动；
切 Tab 再返回时滚动位置保留。该辅助数据不进入 fixture 截图。

## 9. 已知差异

- 快速录入尚未解析自然语言；
- 编辑器容器和字段密度仍待 parity P0 修复；
- 项目、标签管理仍是默认/fixture 数据；
- 编辑页没有未保存离开确认；
- 提醒和检查项 UI 尚未接入；
- 日历仅完成月视图，列表/日/三日/周/年待后续；
- 图标仍使用仓库当前临时矢量实现，共享 SVG 导出在下一波统一。
