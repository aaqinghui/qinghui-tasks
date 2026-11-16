# 清辉清单 HarmonyOS Stage 架构

## 1. 当前范围

`harmony/` 使用 ArkTS、ArkUI、Stage 模型和状态管理 V2，提供已落地的任务本地闭环：

- `RelationalStore` 任务、清单、分类和标签数据；
- 今天、收集箱、项目三种任务视图；
- 快速录入、任务编辑器、完成撤销和软删除；
- `Navigation` + `NavPathStack` 的编辑器、搜索和设置页面；
- 自定义抽屉、顶栏、底栏、日期/时间选择器和 Snackbar。

账号、HTTP 同步、通知、Form Kit、月历和矩阵页面尚未实现。矩阵和日历当前只提供
可切换的页面骨架。

## 2. 目录

| 路径 | 职责 |
| --- | --- |
| `entry/src/main/ets/entryability/` | Stage `UIAbility` 生命周期和页面装载 |
| `entry/src/main/ets/pages/Index.ets` | 应用壳、任务页、抽屉和底部 Tab |
| `entry/src/main/ets/pages/TaskEditorPage.ets` | 任务编辑与软删除 |
| `entry/src/main/ets/pages/TaskSearchPage.ets` | 本地任务搜索 |
| `entry/src/main/ets/pages/SettingsPlaceholderPage.ets` | 设置入口占位页 |
| `entry/src/main/ets/data/` | 任务模型、纯逻辑和 RelationalStore 仓储 |
| `entry/src/main/ets/components/` | 可复用 `Qh*` 和任务页组件 |
| `entry/src/main/ets/theme/` | 共享设计 token 的鸿蒙语义映射 |
| `entry/src/test/` | Hypium 纯逻辑测试 |
| `scripts/` | 构建签名、静态检查、任务闭环和截图脚本 |
| `docs/harmony/evidence/` | Gallery 与任务闭环验收截图 |

## 3. 页面栈与返回顺序

根页面是 `Navigation(this.pathStack)`，内层保留主应用壳：

- 底部自定义栏切换任务、矩阵、日历；
- 任务页内再通过抽屉切换今天、收集箱和项目；
- 任务编辑器、搜索和设置通过 `NavPathStack` 压栈；
- 编辑器保存或删除后使用 `pop(result)`，根页在 `onPop` 回调里重新读取本地数据；
- 页面级 `onBackPress` 顺序为快速录入 / 抽屉 → 路由栈 → 系统返回。

主 Tab 不重建顶部和底部外壳。矩阵、日历目前复用同一外壳，只替换内容骨架和标题。

## 4. 状态管理

新组件全部使用状态管理 V2：

- `@Local` 保存页面内可变状态；
- `@Param` 接收主题、列表和固定数据；
- `@Event` 回传编辑、完成、顺延和关闭事件；
- 不把一次性事件伪装成长期 UI 状态。

任务列表由 `TaskRepository` 重新查询后写入新的 `TaskViewData`。列表通过递增
`listRevision` 重新挂载 `TaskListView`，避免同 ID 任务编辑后 `ForEach` 复用旧行；
编辑器保存后标题和列表立即刷新。

## 5. RelationalStore 数据层

数据库文件为 `qinghui_tasks.db`，`securityLevel = S2`，当前 schema 版本为 `1`。

表：

- `tasks`：任务主体、日期/时间、优先级、完成、置顶、父子关系、序列化标签/清单/
  提醒/重复字段、`version`、`updated_at`、`dirty`、`deleted`；
- `projects`：清单和归档状态；
- `categories`：分类名称、颜色和图标；
- `tags`：所属清单和标签名。

索引覆盖 `deleted`、`schedule_date`、`project_id` 和 `project_id + deleted`。
首次创建只插入默认收集箱 `inbox` 与生活分类 `life`，使用 `INSERT OR IGNORE`，
不会覆盖已有数据。后续 schema 升级继续使用 `RdbStore.version`。

所有任务写入都会更新 `updated_at`、`version`、`dirty`。删除采用
`deleted = 1` 软删除；普通列表查询始终过滤软删除记录。

## 6. 任务视图

`TaskLogic.ets` 负责不依赖 Android 的纯逻辑：

- 本地 ISO 日期和中文日期标题；
- 今天、收集箱、项目过滤；
- 优先级、时间和更新时间的稳定排序；
- 完成和软删除的版本递增；
- 今天页三项数据和未完成计数。

今天页数据分为：

1. `已过期`：未完成且日期早于今天；
2. `今天`：未完成且日期等于今天；
3. `已完成`：今天完成的记录，默认折叠。

`已过期` 区段提供“顺延”，把当前逾期任务改为今天并清空时间。

## 7. 应用壳、安全区和主题

页面窗口内容位于系统状态栏下方。任务外壳、抽屉、编辑器和搜索页统一使用
Surface 顶栏；抽屉打开时状态栏背景与抽屉 Surface 一致，视觉上连续。
底部栏位于系统手势区上方，不覆盖系统导航条。

快速录入使用 `KeyboardAvoidMode.RESIZE_WITH_CARET`。外层面板贴住窗口底部，
IME 打开后由窗口整体缩放，Sheet 底边与键盘之间无空白。

颜色、字号、间距、圆角、控件尺寸和动效继续来自 `design/tokens.json`，
页面和组件不得写裸颜色；数据层的分类颜色按数据字段保存。

## 8. 测试与证据

纯逻辑使用 `entry/src/test/LocalUnit.test.ets` + Hypium，共 7 个用例：

- 日期格式；
- 标题校验；
- 优先级排序；
- 今天三段；
- 收集箱/项目过滤；
- 完成版本递增；
- 软删除过滤。

RelationalStore 和真实交互使用
`scripts/verify-task-flow.py` 黑盒设备脚本。脚本会卸载应用、清空测试数据后重新安装，
覆盖新增、编辑、完成/撤销、软删除、重启持久化和 IME 贴底。

## 9. 已知限制

- 还没有账号、HTTP 同步、冲突处理和本地 outbox；
- 还没有通知代理提醒、后台同步和 Form Kit；
- 矩阵和日历只有页面骨架；
- 没有自然语言日期解析和复杂筛选器；
- 手势导航条区域由系统绘制，颜色不作为应用验收项；
- 搜索只覆盖当前本地任务标题和备注。
