# 清辉清单 HarmonyOS 任务模型

## 1. 模型

`data/TaskModels.ets` 定义任务页需要的最小可扩展领域模型。

### Task

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `id` | `string` | 本地稳定 ID |
| `title` | `string` | 任务标题，保存前 trim 且不可为空 |
| `note` | `string` | 任务备注 |
| `projectId` | `string` | 清单 ID，默认 `inbox` |
| `categoryId` | `string` | 分类 ID，默认 `life` |
| `tagIds` | `string[]` | 本地标签 ID |
| `scheduleDate` | `string` | `YYYY-MM-DD` |
| `scheduleTime` | `string` | `HH:mm` |
| `endDate` | `string` | 结束日期 |
| `priority` | `string` | `none` / `low` / `medium` / `high` |
| `completed` | `boolean` | 完成状态 |
| `pinned` | `boolean` | 置顶 |
| `parentId` | `string` | 父任务 |
| `checklistJson` | `string` | 检查项序列化 |
| `remindersJson` | `string` | 提醒序列化 |
| `repeatJson` | `string` | 重复规则序列化 |
| `kanbanStatus` | `string` | 看板状态 |
| `version` | `number` | 本地写入版本 |
| `updatedAt` | `number` | epoch milliseconds |
| `dirty` | `boolean` | 后续同步待上传 |
| `deleted` | `boolean` | 软删除标记 |

### TaskProject / TaskCategory / TaskTag

- `TaskProject`：`id`、`name`、`archived`、`updatedAt`；
- `TaskCategory`：`id`、`name`、`color`、`icon`、`updatedAt`；
- `TaskTag`：`id`、`projectId`、`name`。

## 2. RelationalStore

数据库：`qinghui_tasks.db`。

表：

- `tasks`
- `projects`
- `categories`
- `tags`

索引：

- `idx_tasks_deleted`
- `idx_tasks_schedule`
- `idx_tasks_project`
- `idx_tasks_project_deleted`

首次创建数据库只写入：

- 清单：`inbox / 收集箱 / archived=0`
- 分类：`life / 生活 / #4FAF91 / ☘️`

初始化 SQL 使用 `CREATE TABLE IF NOT EXISTS` 和 `INSERT OR IGNORE`，重复进入
不会覆盖已有任务或元数据。

## 3. 写入语义

- 新建任务：`version=1`，`dirty=true`，`deleted=false`；
- 编辑任务：`version += 1`、`updated_at=Date.now()`、`dirty=true`；
- 完成/取消完成：同一套版本递增规则；
- 顺延：日期改为今天、时间清空，保留其他字段；
- 删除：`deleted=1`，不物理删除；
- 所有读取默认过滤 `deleted=1`。

## 4. 视图过滤

### 今天

- `已过期`：`!completed && scheduleDate < today`
- `今天`：`!completed && scheduleDate == today`
- `已完成`：`completed && (scheduleDate == today || updatedDate == today)`

未完成计数只统计前三段中的前两段，不包含已完成。

### 收集箱

`projectId == inbox` 的未删除任务，按未完成和已完成分组。

### 项目

`projectId == selectedProjectId` 的未删除任务，按未完成和已完成分组。

排序规则：

1. 今天任务按时间升序，无时间在后；
2. 同时间按优先级高→低；
3. 再按最近更新时间降序；
4. 其他视图按日期、优先级、更新时间排序。

## 5. 页面路径

| 入口 | 行为 |
| --- | --- |
| 底栏任务 | 当前任务视图 |
| 底栏矩阵/日历 | 页面骨架，保留选中态 |
| 抽屉收集箱 | 收集箱查询 |
| 抽屉今天 | 今天三段 |
| 抽屉项目 | 项目查询；当前无自定义项目时显示“暂无项目” |
| 顶栏搜索 | `TaskSearchPage` 本地搜索 |
| 顶栏更多 | 搜索/设置快捷入口 |
| 任务行 | `taskEditor` 路由 |
| 顶栏设置 | `settings` 路由 |

编辑器保存或删除后 `NavPathStack.pop(result)`，根页刷新任务列表。返回顺序：

1. 快速录入/抽屉；
2. 任务编辑器/搜索/设置；
3. 主分区；
4. 系统桌面。

## 6. 测试数据

设备脚本使用以下固定数据：

- 今天任务：`整理本周项目计划`
  - 备注：`把本周要交付的页面和接口列清楚。`
  - 日期：今天
  - 优先级：高
- 逾期任务：`提交上季度报销`
  - 备注：`把发票和审批记录补齐。`
  - 日期：昨天
  - 优先级：高
- 已完成任务：`预约牙科复诊`
  - 备注：`已完成`

## 7. 验收结果

### 自动检查

```bash
hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

- HAP 构建通过；
- Hypium 7 个纯逻辑用例通过；
- 构建签名脚本和验签通过。

### 设备闭环

脚本：

```bash
python3 harmony/scripts/verify-task-flow.py
```

结果：`PASS: HarmonyOS task flow, soft delete and restart persistence verified`

覆盖：

1. 空库首次启动显示空态；
2. 快速录入标题、日期、优先级并保存；
3. 今天视图首行出现任务，未完成计数更新；
4. 编辑器修改标题后列表立即更新；
5. 完成进入已完成区并显示撤销 Snackbar；
6. 撤销恢复待办；
7. 强制停止/重启后任务仍在；
8. 删除确认后列表空，重启后仍为空。

额外验证：点击“顺延”后逾期任务移动到今天，`已过期` 区段消失，未完成计数
保持 2（原今天 1 项 + 顺延 1 项），Snackbar 显示成功。

### 截图

截图目录：`docs/harmony/evidence/tasks/`。

- `today-empty.png`
- `today-task.png`
- `quick-add.png`
- `quick-add-ime.png`
- `task-editor.png`
- `completion-snackbar.png`
- `today-three-sections.png`
- `today-three-sections-expanded.png`

## 8. 已知差异

- 快速录入尚未实现自然语言解析；
- 项目/标签管理还是默认数据，新增项目 UI 留待后续；
- 编辑页尚无未保存离开确认；
- 提醒、重复、检查项字段已随任务保留，但没有对应编辑 UI；
- 矩阵与日历仍是占位页面。
