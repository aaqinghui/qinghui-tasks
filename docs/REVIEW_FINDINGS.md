# Android 高影响页面集中审查台账

审查日期：2026-12-19

参照基线：

- 旧 Android 参照仓库的 `b8104e03`（本机 checkout，不记录绝对路径）。
- Flutter：`a99b584` 加当前未提交工作区。
- 本轮性质：只读集中审查，不修改实现；审查完成后再按本台账统一修改，最后只做一次收口复查。

审查范围：

- 任务主页（今天、收集箱、未来 7 天、所有任务、清单/看板）、侧栏、任务行、快捷操作、多选、手动排序、全局搜索。
- 快速录入、任务详情（Peek / Read / Edit）、排期、重复实例、待办、标签与分类。
- 日历（月历、列表、时间轴、筛选、外部事件、展开日、抽屉手势）、矩阵、看板。
- 设置、外观、底栏页面、月视图显示、已完成、最近删除、原生外链与动态取色。
- 自动化测试、逐页验收文档与设备证据。

> 说明：审查开始前，工作区已经存在为原 3 项 P1 所做的局部在途修改（`navigation_controller.dart`、`app_shell.dart`、`task_page.dart`、`matrix_page.dart`、`calendar_page.dart`、`domain/services/matrix.dart`、`domain/services/recurrence.dart`、`tasks/project_board.dart`）。这些修改尚未完成、尚未统一验证，状态记为“部分在途”，不能视为关闭。

## 结论摘要

- P0：2 项（来自关联对话复核：备份导入可能覆盖服务器新数据、同步冲突未真正隔离）。
- P1：17 项；其中数据/重复投影/事务 6 项，回收站 1 项，任务/快速录入/详情/导航 4 项，看板 2 项，日历 3 项，外观 V2 规则 1 项。
- P2：20 项（含性能、状态恢复、细节呈现与原生边界）。
- 当前不可提交，也不能把现有工作区重新写成“Android 逐页验收通过”。
- 建议本轮先关闭所有 P1 中不影响大功能架构的项，再处理低风险 P2；外观 V2 规则、时间轴排期流程、外部事件模型扩展是否单独立项，见“范围建议”。

补录说明：2026-12-19 关联对话 `审查清辉清单 Flutter 重构质量` 的独立审查发现了两项
P0 和一组同步协议、提醒、过期判定与行为契约缺口，已追加到本台账
（R-P0-01 至 R-P1-29），本轮与上述 P1 一并集中处理。

状态口径：

- `待修`：审查有代码证据，尚未处理。
- `部分在途`：已有未验证的局部修改，需按本台账补齐。
- `本轮修`：建议纳入这次集中修改。
- `后续专项`：属于完整子系统或模型扩展，不与本轮高风险修复混做。
- `必须`：门禁或交付前必须完成。

## 第二轮集中修复与收口状态（2026-12-19）

> 说明：本节只记录 2026-12-19 第二轮的历史基线。后续整改以对应条目中补录的验证状态和 [迁移状态](MIGRATION_STATUS.md) 为准。

- 收口范围：R-P0-01/02、R-P1-01 至 R-P1-14、R-P1-18 至 R-P1-27、R-P1-29 已按本台账集中修复，配套新增/更新行为向量（87 项）、同步完整性与回显、重复/矩阵/日期/筛选/排序/组织器投影、ProjectBoard 与任务页操作、动态取色与原生边界、日历时间轴/年视图/抽屉返回与边缘拖动等测试；主机测试合计 229 项通过，`./scripts/check.sh` 与 `./scripts/check-ohos.sh`（CPF 3.44.9）均通过。
- 设备复验：最终 Android debug APK（SHA-256 `8979fffefc011f6f3c47dca54f47315ae0ec6f39192890227cece3ac11a28943`）在独立 `emulator-5558` 完成第二轮重点页面复验（备份导入 10/0、壳层/侧栏、今天/收集箱/未来 7 天、矩阵、月历/展开日/周网格/周列表/三日/日/列表/年/时间轴、快速录入、单次实例详情、我的/外观/底栏选项/月视图显示/已完成/最近删除/同步入口/关于/助手空态）。本轮设备复验与独立审查发现并修复：年视图溢出与 12 月计数、列表标签显示原始 ID、底部时段按钮被 FAB 遮挡、抽屉边缘拖动落入系统返回手势区、抽屉打开时系统返回直接退出、时间轴空槽小时取整、周列表/列表缺少日期条与切页滑动、列表模式漏掉纯外部事件周，以及年视图 200% 字号仍固定 3 列（改为 2 列并补充 390×844@200% Widget 测试）。
- R-P2-01 至 R-P2-20 中与高影响页面和本轮修改直接相关的部分（任务行/菜单/排序/筛选、已完成与回收站、外观与选项页、动态色平台边界、验收文档）已随代码和测试更新；具体残余仍以下方条目及验收表为准。
- 后续专项进展：R-P1-15（外部事件模型/缓存/只读详情/来源打开）与 R-P1-16（时间轴未安排队列与排期冲突确认）已在 `b65db5b` 补齐源码和主机/Widget 回归；R-P1-17（外观 V2 规则系统）已接入真实页面；R-P1-28（大文件职责拆分）已完成。以上均未做设备复验。
- 未复验与阻塞：当前整改分支的逐项实现与执行状态以 `docs/acceptance/ANDROID.md` 和 `docs/MIGRATION_STATUS.md` 为准（2026-12-22 主机整理后不写当前分支“通过”）；200% 字号全页扫描、TalkBack、通知/卡片/分享/SEND 系统表面、真实 HTTPS 同步与冲突、S3（ADR 0005 暂缓）、鸿蒙与 iOS 真机均未执行，不能视为全量逐页通过。

## P1：数据、重复投影与事务

### R-P1-01 重复投影按 anchor 截断，老系列在查询窗口内消失

- 现状：`RecurrenceProjector.projectRange` 从 `anchor` 开始生成，先受 `maxPerTask` 截断，再按 `rangeStart` 过滤。100 天前开始的每日任务，在“今天/未来 7 天”上限 64、月历上限 1000 时可能整段不显示；超过 5000 次的矩阵投影也会消失。
- 触发：长期每日/每周系列进入今天、未来 7 天、月历、矩阵。
- 证据：`lib/domain/services/recurrence.dart`、`lib/features/tasks/task_page.dart`、`lib/features/calendar/calendar_page.dart`、`lib/domain/services/matrix.dart`；旧端 `TaskRecurrence.kt` 的窗口扫描与限次计数逻辑。
- 期望：非限次系列从查询窗口起点扫描；限次系列仍按 anchor 计次；窗口外移动到窗口内的实例覆盖不能丢。
- 建议：重写投影日期生成器，补“100 天前每日任务出现在今天/未来/月历”“超过 5000 次”“窗口外移动 override”测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-02 `weekDays` / `monthDays` / `months` 未参与投影，weekly 编辑缺星期入口

- 现状：`_resolvedRepeatConfig` 为 weekly/custom 写入 `weekDays`，为 monthly/yearly 写入 `monthDays/months`，但 `_solarOccurrenceDates` 只按 `anchor + interval` 生成，忽略这些配置。同步来的每周 `[1,3,5]` 只在 anchor 星期出现；编辑页只有 custom 显示星期选择。
- 触发：编辑每周重复、同步多星期规则、在 ProjectBoard 为配置星期选择实例。
- 证据：`lib/domain/services/recurrence.dart`、`lib/features/tasks/task_editor_sheet.dart`；旧端 `TaskRecurrence.kt`、`RepeatSettingsSheet.kt`。
- 期望：投影与 `occurrenceAt` 统一按 `weekDays/monthDays/months` 匹配；weekly 也提供星期选择。
- 建议：抽出通用日期匹配器，补 weekly 多星期、monthly 多日期、yearly 指定月份、编辑器星期 UI 测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-03 矩阵投影会复活更早的漏做实例

- 现状：`matrixDisplayTask` 先用 `tracked()` 过滤掉 `cancelled`，再从剩余结果取 `previous.last`。昨天漏做、今天标记放弃时，会返回昨天未完成实例；旧端会先取最新可见实例（含 completed/abandoned），只有它是 open 才返回，否则扫描未来。
- 触发：系列昨天未完成、今天完成或放弃。
- 证据：`lib/domain/services/matrix.dart`；旧端 `MatrixBoard.kt`。
- 期望：先确定最新到期实例（含完成/放弃），完成或放弃后不再显示更早的漏做实例；系列结束则返回空。
- 建议：补 completed/abandoned 组合单测，并保留窗口内最早未完成实例的旧逻辑验证。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-04 矩阵未来投影上限仅约 10 年

- 现状：当前 `matrixDisplayTask` 的未来扫描窗口为 `3660` 天；旧端 `repeatMatrixNextMaxScannedDays = 100000`。15 年间隔年度任务或远期稀疏规则会丢失下一实例。
- 触发：间隔超过 10 年的年度任务、下次实例在 10 年后的稀疏规则。
- 证据：`lib/domain/services/matrix.dart`；旧端 `QhControlPolicy.kt`、`MatrixBoard.kt`。
- 期望：覆盖旧端扫描范围，或直接求下一未完成实例而不是固定 10 年窗口。
- 建议：采用窗口分块/直接求下一实例，补 15 年、99 年和远期首次实例测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-05 重复实例完成状态存在三套来源，取消完成与同步回显会失配

- 现状：完成状态同时来自 `repeatConfig.instances.completed`、根任务 `task.completed` 和 `completedOccurrences`。根任务完成后在 ProjectBoard 选择“本次实例”移到待办，投影仍会因根任务完成而留在已完成列；同步回显的 `instances.completed=true` 在取消完成后不会清除。
- 触发：已完成重复系列的单次恢复、同步回显后取消完成、ProjectBoard 完成/取消完成实例。
- 证据：`lib/domain/services/recurrence.dart`、`lib/data/repositories/task_repository.dart`、`lib/features/tasks/project_board.dart`；旧端 `TaskRecurrence.kt`、`TaskBoardMove.kt`。
- 期望：实例状态以统一来源计算，取消完成能清理覆盖并正确投影；不丢同步来的实例状态。
- 建议：统一完成状态读写/清理规则，补同步回显后取消完成、已完系列单次回待办测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-06 「顺延到今天」使用旧快照、非事务，且不维护多日跨度

- 现状：`_moveOverdueToToday` 逐项 `saveTask(task.copyWith(...))`：用页面旧快照覆盖同步中的其他字段；普通多日任务不移动 `endDate`，会留下 end 早于 due；循环项只写 `date`；逐项提交且撤销同样用旧快照，失败可能半提交。
- 触发：今天页对过期任务执行顺延，尤其多日任务或同步并发时。
- 证据：`lib/features/tasks/task_page.dart`；旧端 `TaskCommandPlanner.kt`、`rescheduledTo`。
- 期望：仓库提供批量顺延事务，读取当前行，按原跨度移动结束日期，生成可撤销结果；循环实例同步清理/移动跨度。
- 建议：单事务批量命令，补多日跨度、同步后标题不回退、失败回滚和撤销测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-07 回收站恢复到归档/缺失清单不可见或失败

- 现状：回收站恢复直接调用 `restoreFromTrash`；若原清单已归档或缺失，任务仍保留原 `projectId`，页面只把它显示成收集箱但任务不可见，或恢复直接抛错。旧端会检测原清单并在失效时让用户选择可用目标清单。
- 触发：恢复前归档/删除过来源清单。
- 证据：`lib/features/settings/trash_page.dart`、`lib/data/repositories/task_repository.dart`；旧端 `RecentlyDeletedScreen.kt`。
- 期望：原清单失效时先选目标清单，再原子恢复；无可用清单/失败有明确提示。
- 建议：增加带 destination 的恢复命令和选择器，补归档/缺失清单测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

## P1：任务、快速录入、任务详情与导航

### R-P1-08 快速录入缺少详细设置、上下文继承、标签持久化与待办编辑

- 现状：新快速录入只有分类入口，没有“详细设置”交接完整编辑器；FAB/快捷入口只传 `initialText`，未继承当前日期、清单、分类、标签等页面默认值；解析或编辑器中的新标签未完整落库；待办只能底部新增，不能修改/清空；空标题快捷入口仍打开快速录入。
- 触发：从今天/清单页录入、需要完整设置、创建新标签、修改待办、分享空文本。
- 证据：`lib/features/tasks/quick_add_sheet.dart`、`lib/app/qinghui_app.dart`、`lib/features/tasks/task_editor_sheet.dart`；旧端 `QuickAddDialog.kt`、`QuickChecklistSheet.kt`、`MainActivity.kt`。
- 期望：继承实际来源上下文；可进入完整编辑器并保留草稿；标签按当前清单落库；待办可编辑/清空；空标题进入完整编辑器。
- 建议：统一草稿初始化和标签创建路径，补来源上下文、详细设置交接、新标签、待办编辑和空标题测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-09 重复实例编辑与排期缺少完整字段

- 现状：重复实例编辑只覆盖标题、备注、日期、时间、全天，不能像旧端单次实例进入完整属性/完成/跳过流程；排期只支持单日与时间，缺少 `endDate`、`endTime`、Range/结束、全天、重复细则和清除；快速录入排期也只有单日。
- 触发：编辑重复实例、跨日/时间段任务、从快速录入设置排期。
- 证据：`lib/features/tasks/task_editor_sheet.dart`、`lib/features/tasks/quick_add_sheet.dart`；旧端 `MainActivity.kt`、`QhTaskEditor.kt`、`QuickDateTimeSheet.kt`。
- 期望：复用共享排期面板；实例编辑可保存完整字段且不误改整个系列；结束时间与跨度正确持久化。
- 建议：先统一排期草稿模型与面板，再补实例编辑字段与回归测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-10 返回优先级与搜索 origin 不符合旧端

- 现状：搜索打开时按系统返回会退回根页，而不是先关闭搜索；搜索结果的清单/标签跳转清空搜索且不恢复原视图/来源；日历展开日也未先收起。
- 触发：搜索中按系统返回、点清单/标签搜索结果后返回、日历展开日按返回。
- 证据：`lib/app/app_shell.dart`、`lib/features/tasks/task_page.dart`、`lib/features/calendar/calendar_page.dart`；旧端 `MainActivity.kt`、`QhCalendarMonthPager.kt`。
- 期望：返回按“子层 → 搜索/展开日 → 抽屉/根页”顺序处理；搜索跳转保留 origin，返回恢复原视图。
- 建议：集中导航返回栈/搜索 origin 状态，补返回和搜索结果回归测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-11 搜索遮罩 provider 与页面本地状态跨页失配

- 现状：此前只在切 tab 时清 `searchOverlayActiveProvider`，任务/矩阵/日历页的本地 `_searchOpen` 仍保留；矩阵搜索后经侧栏进收集箱会禁用任务页抽屉手势；任务搜索后切走再切回，界面仍显示搜索但手势已放行。当前在途修改已加统一关闭请求，但“搜索时再次点当前底栏项”仍未关闭，需统一验证。
- 触发：任一页面打开搜索后通过底栏、侧栏、深链、设置或搜索请求跨页。
- 证据：`lib/application/navigation_controller.dart`、`lib/app/app_shell.dart`、`lib/features/matrix/matrix_page.dart`、`lib/features/tasks/task_page.dart`、`lib/features/calendar/calendar_page.dart`。
- 期望：跨页和重复点当前 tab 都关闭搜索；provider 与页面本地状态始终一致；搜索期间抽屉边缘手势始终禁用。
- 建议：补齐同 tab 行为并补三类页面的跨页/返回/手势测试。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

## P1：看板、日历与外观

### R-P1-12 ProjectBoard 重复任务范围、原子提交与撤销不完整

- 现状：在途修改已加入“选择本次实例/整个系列”弹窗，但仍存在：单次实例先写 override 再写完成状态，两次事务/两条 outbox；撤销不校验期间同步或编辑；卡片卸载后 snackbar 回调使用已 dispose 的 `ref/context`；单日结束系列的日期选择上界错误。
- 触发：看板完成/移动循环任务、选本次后撤销、切换列表后点撤销、单日结束系列。
- 证据：`lib/features/tasks/project_board.dart`、`lib/data/repositories/task_repository.dart`；旧端 `ProjectBoard.kt`、`TaskBoardMove.kt`。
- 期望：单事务写入实例完成/看板覆盖；撤销带状态守卫；生命周期安全；取消不做任何写入。
- 建议：仓库提供原子实例移动命令；撤销通过根 messenger 与当前行校验；补本次/系列/取消、失败回滚、离页撤销测试。
- 状态：源码与主机/Widget 回归已核对。整系列移动改走仓库单事务命令并读取最新行，单次实例完成状态、看板覆盖与完成表同事务写入且仅生成一条 outbox；完成列覆盖对齐 Android `kanbanStatus`；撤销校验最新项目/字段并支持离开看板后撤销，删除/过期任务拒绝操作；重复任务保留本次/系列/取消、单日结束日期上界及无变化不写入；补失败回滚、离页撤销、范围取消、放弃系列投影与拖拽回归。全量 Flutter 实际 452 项通过；未做设备验收。

### R-P1-13 看板缺少拖拽与大字号纵向布局

- 现状：看板始终为横向 `ListView`，卡片只有 `TaskRow` 和“移到…”按钮；旧端支持跨列拖拽、命中高亮、未知列不可落点，并在大字号/外观 sections 设置下切纵向四段。
- 触发：看板拖拽、200% 字号或外观 sections。
- 证据：`lib/features/tasks/project_board.dart`；旧端 `ProjectBoard.kt`。
- 期望：保留“移到…”非手势入口，同时支持可用列拖拽与取消回弹；大字号改纵向布局。
- 建议：在完成 R-P1-12 后补拖拽/命中测试和 200% 布局测试。
- 状态：源码与主机/Widget 回归已核对。看板卡片支持列间拖拽并高亮可用落点，同列与未知来源列拒绝作为目标；未知来源列卡片保留“移到…”非手势入口并可拖出；大字号/外观 sections 纵向排列与拖拽命中已补回归。全量 Flutter 实际 452 项通过；未做设备验收。

### R-P1-14 日历展开日缺少返回收起、内联展开与 FAB 处理

- 现状：`_expandedDate` 是本地状态，面板固定占 55% 网格下方；系统返回未先收起；展开期间 FAB 仍显示；离开页面未清理；旧端用行锚点动画在所选周内展开、禁用横向 Pager、隐藏 FAB、`BackHandler` 收起。
- 触发：月历点选日期展开、系统返回、切 tab/月份、横向拖动。
- 证据：`lib/features/calendar/calendar_page.dart`、`lib/app/app_shell.dart`；旧端 `QhCalendarMonthPager.kt`、`QhCalendarMonthPage.kt`、`QhCalendarMonthGrid.kt`。
- 期望：系统返回/关闭先收起；展开保留锚点行并平移选中周；展开时 FAB/翻月行为与旧端一致。
- 建议：增加返回拦截与状态清理，补返回、切页、反向拖动和 FAB 测试。
- 状态：源码与主机/Widget 回归已核对。展开日接入共享 `QhInteractionRules.expandedMonthDate`/`monthExpansionAnchor`，保留首周锚点，展开时禁用横向翻月并隐藏 FAB；同日、关闭、系统返回、切换 tab 均收起并恢复，相邻月日期只切换月份不展开；补展开/返回/离页/锚点/相邻月回归。全量 Flutter 实际 452 项通过；未做设备验收。

### R-P1-15 外部事件字段、只读详情和来源打开缺失

- 现状：`ExternalEvent` 模型/数据库/同步客户端未承载 `url`、`sourceName` 等字段；月格任务条、选中日与时间轴事件不可点或只弹 SnackBar，无法打开统一只读详情与“打开来源”。
- 触发：外部日历有事件时查看详情、点击任务条/时间轴事件、打开来源链接。
- 证据：`lib/domain/models/external_event.dart`、`lib/data/database/qh_database.dart`、`lib/application/qinghui_sync_client.dart`、`lib/features/calendar/calendar_page.dart`；旧端 `ExternalCalendar.kt`、`ExternalCalendarScreen.kt`。
- 期望：模型/缓存/API 保留字段；所有展示入口打开同一只读详情，支持安全和规范化的来源链接。
- 建议：若本轮不做完整模型迁移，必须在验收文档保持对应项未通过/暂缓，不能写成已对齐。
- 状态：源码、主机与 Widget 回归已在 `b65db5b` 补齐（外部事件字段/缓存、只读详情与安全来源链接）；当前分支未做设备复验。

### R-P1-16 日历时间轴缺少未安排队列与排期冲突流程

- 现状：时间轴只渲染网格，空白槽直接打开任务编辑器；缺少未安排任务队列、拖放/点选排期、日期/开始时间/时长选择与“时段重叠”确认。
- 触发：时间轴排期、未安排任务入时间轴、重叠时段排期。
- 证据：`lib/features/calendar/calendar_page.dart`；旧端 `QhCalendarAgenda.kt`、`CalendarScheduling.kt`。
- 期望：保留空白槽新建入口，同时补齐未安排队列、排期选择器和冲突确认/撤销。
- 建议：属于独立排期子系统，建议后续专项；本轮验收表保持未通过/阻塞并注明缺口。
- 状态：源码、主机与 Widget 回归已在 `b65db5b` 补齐（未安排队列、排期选择器、时段重叠确认与撤销）；当前分支未做设备复验。

### R-P1-17 外观页仍非 V2 规则系统

- 现状：当前外观页只支持 `{version, themeMode, palette, textSize, dynamicColor}` 等显示字段；“页面与控件”页面只是说明和恢复显示默认，缺少旧端 V2/v1 规则的范围、控件、圆角、间距、强调色、布局、区序、草稿预览、64KiB 校验和原子应用。
- 触发：导入旧端外观规则、自定义页面/控件样式、预览或失败回滚。
- 证据：`lib/features/settings/settings_options_pages.dart`；旧端 `AppearanceSettingsScreen.kt`、`AppearanceCodec.kt`。
- 期望：兼容旧 V2/v1 规则导入导出，自定义与预览可用，应用/返回原子，超限拒绝。
- 建议：属于完整设计系统子项目；若不纳入本轮集中修复，必须在外观验收项保持差异/暂缓，不能写成通过。
- 状态：源码与主机/Widget 回归已核对。V2/v1 规则导入导出、自定义范围/控件、草稿预览、64KiB 校验和原子应用保持；补齐页面作用域到真实页面，日历页紧凑时间轴、标题对齐、月历摘要/网格区序、筛选操作位置、矩阵象限/筛选与任务分组区序生效；搜索布局按 search 页、快速添加按 today 页、编辑器/删除弹窗继承所属页作用域，当前范围搜索沿用当前页区序；全量 Flutter 实际 403 项通过（后续整改分支主机门禁 452 项通过，见 A-HOST-01）；未做设备验收。

## P2：本轮建议一并修复的残差

### R-P2-01 循环实例改期不维护显式 `endDate`，DST 下跨度少算

- 证据：`lib/data/repositories/task_repository_task_organization.dart`、`lib/data/repositories/task_repository_task_commands.dart`；旧端 `TaskOrganizationPlanner.kt`。
- 动作：实例改期保留「继承／显式清空／显式日期」的区别，跨日跨度继续用 UTC 日历日差；日期改期和时间轴排期共用既有撤销写入路径，按快照区分缺失键和显式 JSON `null`。
- 状态：源码和主机回归已核对。覆盖空串与 JSON `null` 清空、继承跨度、显式日期、撤销、系列及其他实例不变。全量 325 项通过，`America/New_York` 环境定向复验 29 项通过；未做设备验收。

### R-P2-02 批量移动未清洗继承的实例标签/看板，单次移动用基任务标签覆盖实例标签

- 证据：`lib/data/repositories/task_repository_task_organization.dart`、`test/data_organization_parity_test.dart`；旧端 `TaskOrganizationPlanner.kt`。
- 动作：按目标清单的有效标签 ID 和看板列过滤；单次移动用该实例的有效值，整系列只清洗继承清单的实例覆盖，不改另设清单的实例。
- 状态：源码与主机回归已核对。目标同名标签不会自动继承；合法列保留、无效列清除、终态不重开。仅对实际移动且需清洗的实例，将旧端显式 JSON `null` 归为明确清空，不改通用投影或协议。定向 68 项、全量 329 项通过，未做设备验收。批量操作撤销仍见 R-P2-11。

### R-P2-03 高级属性页切换清单不裁剪旧标签

- 证据：`lib/features/tasks/task_editor_sheet.dart`；旧端 `QhTaskEditor.kt`。
- 动作：页头、高级属性和单次实例编辑切换清单时共用标签裁剪规则；对照 Android，仅保留目标清单有效标签 ID，不按名称串用标签。
- 状态：源码与 Widget 测试已核对。页头/高级属性切换后需显式选择目标同名标签；单次实例切换不会改变系列清单或标签。批量搬移属于 R-P2-02，本项未改。

### R-P2-04 手动排序缺父子分组/过滤子集，且可能跨组重写

- 证据：`lib/domain/services/manual_sort.dart`、`lib/data/repositories/task_repository_task_organization.dart`、`lib/features/tasks/task_group_section.dart`、`lib/features/tasks/task_page.dart`；旧端 `TaskManualOrder.kt`。
- 动作：按 manualGroup（父子、置顶、完成）计算兄弟组插入位；一次事务提交；过滤后拖拽不能移动隐藏任务；补混合组与回滚测试。
- 状态：源码与主机/Widget 回归已核对。过滤视图先按完整清单手动投影再筛可见项，隐藏父任务仍锚定子任务，重复任务的多实例按实例键保持连续并按日期排序；已完成分区同样提供同组拖拽与读屏上移/下移；相对插入在单一事务内校验并写入，空隙耗尽时才按组重排且只写变化行，补齐负值、最大安全整数、零值尾部、空操作、重复实例、混合组、跨组拒绝与回滚测试；同组读屏上移/下移与拖拽只引用同组可见邻居，单任务分组不显示拖动把手。全量 Flutter 实际 340 项通过；未做设备验收。排序撤销已在 R-P2-11 补齐。

### R-P2-05 搜索空白 Canvas、范围切换和全清单组织结果不一致

- 证据：`lib/features/tasks/task_page.dart`、`lib/features/calendar/calendar_page.dart`、`lib/features/matrix/matrix_page.dart`、`lib/application/navigation_controller.dart`。
- 动作：仅 `allLists && query.blank` 显示空白；当前范围空输入保留当前范围；矩阵/日历全清单搜索支持清单/标签结果；搜索时重复点当前 tab 也关闭搜索；补三个页面测试。
- 状态：源码与主机/Widget 回归已核对。仅全清单空输入显示空白，当前范围空输入保留当前视图，搜索时重复点当前 tab 关闭搜索；任务/日历/矩阵全清单搜索返回清单与标签结果并跳转；归档清单结果进入该清单而不跳回今天，收集箱标签结果打开收集箱并应用标签筛选；补三页回归。全量 Flutter 实际 390 项通过；未做设备验收。

### R-P2-06 月历有任务时吞掉外部日历事件

- 证据：`lib/features/calendar/calendar_page.dart`；旧端 `CalendarProjection.kt`、`ExternalCalendar.kt`。
- 动作：任务与外部事件统一排序分配可见条和 `+N` 溢出，补“1 任务 + 1 外部事件”“超过 maxTasks”测试。
- 状态：源码与主机/Widget 回归已核对。月历任务与外部事件按完成状态、时间（任务 `dueTime ?? endTime`、外部 `startTime ?? endTime`）和标题统一排序，共用可见条与 `+N` 溢出计数；补“1 任务 + 1 外部事件”、超过 maxTasks 与结束时间回退回归。全量 Flutter 实际 437 项通过；未做设备验收。

### R-P2-07 大字号、动态色与任务行视觉残差

- 证据：`lib/design/qh_components.dart`、`lib/features/tasks/project_board.dart`、`lib/features/tasks/task_row.dart`。
- 动作：`QhSegmented`、`QhSearchScopeControl` 改最小高度；看板大字号纵向；TaskRow 置顶色使用 `palette.primary`；已完成任务仍显示链接入口；补 200% 与动态色测试。
- 状态：源码与主机/Widget 回归已核对。`QhSegmented` 外层触控高度 48、可见段 36 并保留按压/焦点反馈；`QhSearchScopeControl` 选项最小高度 48 且窄内联容器不换行；看板大字号纵向排列；TaskRow 置顶使用动态 `palette.primary`，已完成任务保留链接入口；补 200% 控件/看板、动态色与行链接回归。全量 Flutter 实际 437 项通过；未做设备验收。

### R-P2-08 已完成页标签、删除确认与跳过撤销状态损失

- 证据：`lib/features/tasks/completed_archive_page.dart`、`lib/features/tasks/task_page.dart`；旧端 `CompletedTasksArchiveScreen.kt`、`MainActivity.kt`。
- 动作：传入项目标签名缓存；复用删除确认；跳过撤销只清 `deleted`，不把已改期实例的 `date` 重置回原键。
- 状态：源码与主机/Widget 回归已核对。已完成页按任务所属清单缓存标签名并回退原始 ID；归档、任务列表与日历共用同一外观作用域删除确认；跳过撤销仅清除 `deleted`，保留已改期实例 `date`，覆盖行尾菜单撤销与高级属性恢复。全量 Flutter 实际 437 项通过；未做设备验收。

### R-P2-09 原生外链、动态色平台能力与 iOS scheme 规范化

- 证据：`lib/platform/native_surfaces.dart`、`lib/features/settings/settings_options_pages.dart`、`lib/main.dart`、`ios/Runner/AppDelegate.swift`、`lib/features/assistant/assistant_markdown.dart`；旧端 `QhTaskRow.kt`、`QhMarkdown.kt`。
- 动作：支持单标签主机/`localhost:8080` 后统一解析校验；不支持动态色的平台应用草稿时夹紧能力；应用恢复时重读系统强调色；iOS 与 Android/鸿蒙统一 scheme 小写；助手链接复用安全打开通道；补三端解析测试。
- 状态：源码与主机/Widget 回归已核对。外链统一经共享规范化，支持单标签主机和 `localhost:8080`，非法 scheme 拒绝；助手 Markdown 链接复用共享通道且叶节点可点击，格式化链接合并为单一语义链接节点；不支持动态色的平台应用草稿会清除持久化开关；恢复与配置变化重读平台强调色/完整方案；三端启动 scheme 大小写归一；补回归，全量 Flutter 实际 403 项通过，未做设备验收。

### R-P2-10 设置隐藏当前 tab、设置栈与焦点恢复

- 证据：`lib/features/settings/settings_options_pages.dart`、`lib/app/app_preferences.dart`、`lib/app/app_shell.dart`、`lib/application/navigation_controller.dart`、`lib/features/settings/settings_home_page.dart`；旧端 `MainShellState.kt`、`MainActivity.kt`、`SettingsShellHost.kt`、`SettingsHome.kt`。
- 动作：隐藏当前 tab（尤其“我的”）时回退到可见根页；修正 `ProfileRootState.returnTab` 残留；评估持久化设置栈/焦点；身份行与“同步与备份”入口避免误导。
- 状态：源码与主机/Widget 回归已核对。隐藏当前主 tab 后回退可见根页并清理 `returnTab` 残留；从隐藏“我的”的抽屉仍可打开设置并返回来源页，从“我的”打开设置后隐藏她会退出设置回根页；设置子页返回恢复入口焦点；身份行进入独立的“账号设置”，同步与备份入口保留个人备份。栈/焦点补关键回归，未做设备验收；全量 Flutter 实际 390 项通过。

### R-P2-11 任务页归档过滤、未来 7 天计数、隐藏筛选器与筛选文案

- 证据：`lib/features/tasks/task_page.dart`、`lib/features/tasks/task_page_filter_actions.dart`、`lib/data/repositories/task_repository_task_organization.dart`、`lib/application/task_controller.dart`、`lib/app/app_shell.dart`、`lib/features/settings/management_page.dart`；旧端 `TaskPageProjection.kt`、`QhDrawer.kt`、`WorkspaceManagementScreen.kt`、`TaskFilterUi.kt`。
- 动作：所有任务/分类排除归档清单；未来 7 天按展开实例计数；筛选器支持隐藏；文案改“全部任务”“显示已完成”；排序/批量操作补撤销。
- 状态：源码与主机/Widget 回归已核对。所有任务/分类排除归档清单；抽屉和未来 7 天列表按窗口内开始的展开实例计数；管理页可隐藏系统/分类/筛选器；文案对齐“全部任务”“显示已完成”；排序方式切换、手动拖拽/读屏排序、批量改期和批量移动均提供撤销。组织编辑按任务合并快照，单事务校验并整批恢复；守卫包含组织字段、重复实例完成状态与修订，拒绝系列/实例混选与并发组织变更，异常时回滚且 UI 给出失败提示。全量 Flutter 实际 354 项通过；未做设备验收。

### R-P2-12 页面状态持久化与失效筛选归一化

- 证据：`lib/features/calendar/calendar_page.dart`、`lib/features/tasks/task_page.dart`、`lib/app/app_preferences.dart`、`lib/application/navigation_controller.dart`、`lib/features/matrix/matrix_page.dart`；旧端 `TaskUiStateStore.kt`、`MainActivity.kt`。
- 动作：持久化选中日期、日历模式/月历样式/周显示、任务排序与筛选；清单归档/标签删除后清理失效筛选；矩阵筛选持久化。
- 状态：源码与主机/Widget 回归已核对。日历选中日期/模式/月历样式/周显示、任务排序与筛选、矩阵筛选写入本机并在重建后恢复；清单归档（含联动清理所属清单标签）、标签删除、分类删除及无效优先级会清理或归一化任务、日历与矩阵的失效筛选并回写偏好；补重启恢复与清理回归，全量 Flutter 实际 390 项通过，未做设备验收。

### R-P2-13 矩阵排序、筛选表与投影性能

- 证据：`lib/features/matrix/matrix_page.dart`、`lib/domain/services/matrix.dart`；旧端 `MatrixBoard.kt`、`QhAppearance.kt`、`TaskUiStateStore.kt`。
- 动作：桶内排序使用 `dueDate ?? endDate`；1.75 倍字号或 sections 才改单列；筛选表高度/动作顺序对齐；投影按 tasks/today 缓存或异步化，避免每次 rebuild 重复扫描。
- 状态：源码与主机/Widget 回归已核对。桶内排序对齐 Android taskListComparator（root/子任务调度、置顶、`dueDate ?? endDate`、`dueTime ?? endTime`、空日期顺序）；矩阵仅 1.75 倍字号或 sections 切单列，移除窄宽强制单列；筛选表按内容高度和 0.84 上限，键盘开启按可用视口、保留底部安全区/关闭首焦/清除筛选与应用动作；投影按 tasks/tags/today/筛选键缓存并在任务变化时刷新。全量 Flutter 实际 425 项通过；未做设备验收。

### R-P2-14 日历页头、筛选表、列表排序与外部拉取范围

- 证据：`lib/features/calendar/calendar_page.dart`、`lib/features/calendar/calendar_agenda_task_card.dart`、`lib/features/calendar/calendar_filters.dart`、`lib/application/external_calendar_controller.dart`；旧端 `QhCalendarPageHeader.kt`、`CalendarFilterSheet.kt`、`QhCalendarListView.kt`、`MainActivity.kt`。
- 动作：200% 字号页头改紧凑/分行；去掉筛选页多余横幅，对齐排序/首焦/最大高度；列表按日期合并并分离已完成；外部日历按可见范围拉取；投影缓存/异步化。
- 状态：源码与主机/Widget 回归已核对。200% 字号页头使用紧凑两行布局；筛选弹层补齐把手并保持关闭首焦、0.84 最大高度与偏好排序；列表/周列表按日期卡片合并任务与只读外部日程并按时间排序（含仅结束时间回退），已完成任务独立分区并支持展开/折叠/隐藏，周内换日保留滚动位置并重置展开状态；外部日程按可见范围拉取，请求在途时保留最新可见范围与强制刷新并在结束后补拉，返回已覆盖范围、失败/401 会话失效与工作区切换均处理，缓存按会话代次隔离清理。本次补齐投影缓存与异步搜索：范围/单日/月网格/周列表的 `RecurrenceProjector` 结果按任务引用、过滤键、范围与 `maxPerTask` 缓存，日期分组复用缓存，外部日程按日期缓存并限制条目；搜索改为 130ms 防抖，显示“正在查找…”，查询/范围/任务/标签/关闭变化会取消或丢弃迟到结果，当前范围搜索包含匹配的只读外部日程并可打开只读详情。全量 Flutter 实际 457 项通过；未做设备验收。

### R-P2-15 看板状态条、未知列名称与移动对话框

- 证据：`lib/features/tasks/project_board.dart`、`lib/domain/services/board.dart`；旧端 `ProjectBoard.kt`。
- 动作：展示待处理列同步/冲突状态；未知列用可读名称而不是 `来源列 · id`；确认对话框/撤销并发守卫与 R-P1-12 一起收口。
- 状态：源码与主机/Widget 回归已核对。看板列待同步/失败/冲突状态与采用服务器流程已验证；未知列和内置列统一使用 Android 可读名称（含空白默认标签以及矩阵/任务搜索匹配）；高级属性可分配放弃列并保存为已取消状态；看板移动撤销在换列、移出清单、任务/实例不可用时按 Android 文案拒绝，单次实例撤销恢复原 override 与完成表快照。全量 Flutter 实际 425 项通过；未做设备验收。与 R-P1-12 相关的移动撤销范围已随该项主机回归关闭；未做设备复验。

### R-P2-16 回收站批量永久删除、撤销与分页

- 证据：`lib/features/settings/trash_page.dart`、`lib/data/repositories/task_repository.dart`；旧端 `RecentlyDeletedScreen.kt`、`TaskCommandCoordinator.kt`。
- 动作：批量 purge 单事务并提供精确 tombstone 撤销；多选栏/行信息对齐；50 项分页按旧端补齐。
- 状态：每页 50 项、批量单事务与 tombstone 撤销已据现有实现与测试复核；补齐其他入口恢复/同步后移除失效选择。实际页面 Widget 测试覆盖 51 项翻页、取消确认、批量删除并撤销回回收站；多选栏与行视觉未做新一轮设备复验。

### R-P2-17 任务页完成反馈、重复行更多菜单与详情几何

- 证据：`lib/features/tasks/task_page.dart`、`lib/features/tasks/task_row.dart`、`lib/features/tasks/task_editor_sheet.dart`、`lib/design/qh_components.dart`；旧端 `TaskCompletionFeedback.kt`、`QhTaskRow.kt`、`QhTaskDetailSheet.kt`、`QhTaskEditor.kt`。
- 动作：完成反馈补乐观保留/忙碌/绿底（按成本和风险取舍）；重复行提供“跳过本次”行尾菜单；详情 Read 满高无把手、scrim 随展开淡出、未改动返回、上级任务过滤规则、看板列条件显示。
- 状态：任务列表完成反馈已接入，重复实例行尾菜单按 Android 文案/图标提供“跳过本次”，Widget 测试覆盖原位反馈、独立撤销与行尾菜单。详情几何改用 `QhInteractionRules.taskDetailCompactCap`（阅读 0.78/草稿 0.95 与状态栏上限）、实际内容测量、整卡拖动/阈值与 0..1 进度、Route 禁用内置拖拽、Read 满高无把手、状态栏/横向安全区、高级属性安全区和未改动直接关闭；遮罩与面板共用进度，完全展开后保留透明 Material 模态屏障。Widget 测试覆盖拖动高度连续、文档区拖动、取消回弹、窗口变化、点按展开、遮罩返回、减少动态效果、大字号、草稿、键盘视口和安全区；全量 Flutter 实际 425 项通过，未做设备验收。

### R-P2-18 任务详情/高级属性其他残差

- 证据：`lib/features/tasks/task_editor_sheet.dart`；旧端 `QhTaskEditorAdvanced.kt`、`QhTaskEditor.kt`。
- 动作：补看板列属性、父任务只允许顶级且非重复、文案“上级任务”、切换清单清理标签（与 R-P2-03 合并）。
- 状态：看板列按 Android 条件显示；上级仅可选择顶级、非重复、未删除的其他任务。无效的现有上级显示「上级任务不可用」，不混入候选，也不暗中清除。深色 200% 字号 Widget 测试覆盖改选和保存；跨清单标签见 R-P2-03。未做设备复验。

### R-P2-19 系统动态取色完整方案与读取时机

- 证据：`lib/main.dart`、`lib/design/qh_theme.dart`、`android/app/src/main/kotlin/com/qinghui/tasks/flutter/MainActivity.kt`、`ios/Runner/AppDelegate.swift`、`ohos/entry/src/main/ets/platform/NativeSurfacesHandler.ets`；旧端 `DesignSystem.kt`。
- 动作：Android 使用完整动态 Light/Dark scheme 而非只取一个 seed 色；配置变化/恢复时重读；iOS/鸿蒙明确标记平台不支持或实现同等能力，验收表写清边界。
- 状态：源码与主机/Widget 回归已核对。Android 宿主使用预组合 system_*_light/dark 角色返回完整 Light/Dark 动态方案（含 onSecondary/onTertiary/onError 及容器角色），Flutter 不再回退这些角色；配置变化/恢复重读；iOS 与鸿蒙验收表明确标记动态取色不适用并保持品牌配色；全量 Flutter 实际 403 项通过；未构建 APK、未做设备验收。

### R-P2-20 验收文档、测试与证据缺口

- 证据：`docs/acceptance/ANDROID.md`、`docs/acceptance/README.md`、`docs/acceptance/IOS.md`、`docs/acceptance/HARMONYOS.md`、`docs/MIGRATION_STATUS.md`、`docs/UI_PARITY.md`、`docs/TESTING.md`；旧证据仍绑定 `3a6810c` 与旧 APK 哈希，结论仍写已移除的右滑删除/无效月历翻页/动态取色未实现，且引用了未定义的 `A-AGENDA-01`、`A-YEAR-01`。
- 动作：最终构建后更新底栏/外观/回收站/归档/日历/矩阵/看板/原生通道状态；把首轮结果保留为历史基线并写入新提交/新 APK 哈希；定义或替换缺失证据 ID；跑 `dart run tool/check_acceptance_docs.dart --update-summary`、`--check`、`./scripts/check.sh`，重跑独立 Android 模拟器逐页验收后再决定哪些项可写“通过”。
- 状态：主机部分完成（2026-12-22）：整理 `docs/acceptance/` 基线与历史设备构建区分，新增 `A-HOST-01` 主机证据、拆分日期/时间/重复证据 ID，清理 Android 表实现状态且不写当前分支“通过”；同步更新台账与 `docs/MIGRATION_STATUS.md`。`dart run tool/check_acceptance_docs.dart --check` 与 `./scripts/check.sh` 通过。仍待：基于当前分支最终构建 APK、写入新 APK 哈希并在独立 Android 模拟器逐页复验后，再逐项恢复“通过”。

## 关联对话补录：同步安全、提醒、过期与行为契约

来源：关联对话 `审查清辉清单 Flutter 重构质量` 的独立代码审查与合成数据验证。
以下问题尚未在本轮修改前复验，先按“待修”集中处理。

### R-P0-01 导入旧备份后可能静默覆盖服务器新数据

- 现状：`importTasks` 把新导入任务写成 `version = 1`、`dirty = true` 并立即插入
  `operation = upsert`、`base_version = 0` 的待同步记录。同步时 `/v1/sync/pull`
  会跳过已有待发送记录的任务，随后 `/v1/sync/push` 发送基础版本 0 的普通更新；Go
  服务端对基础版本 0 的 upsert 跳过版本冲突校验，旧备份可能静默覆盖服务器上较新的内容。
- 证据：`lib/data/repositories/task_repository.dart`（`importTasks`、
  `applyRemotePage`、`_enqueue`、`pendingMutations`）；旧服务端
  `server/internal/httpapi/sync.go` 的 upsert 版本判断。
- 期望：导入的旧任务在同步时先与服务器变更核对；若服务器已有该任务，必须进入冲突或明确
  合并，不得直接发送基础版本 0 的覆盖更新。无并发编辑时新建本地任务仍应能用基础版本 0
  正常创建。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P0-02 同步冲突未真正隔离，丢失回执会留下静默分歧

- 现状：
  1. 同一任务连续编辑产生多条 pending outbox。第一条遇到冲突后只标记该条 mutation，
     同实体后续 pending 修改仍会在下一轮推送；若其基础版本恰好等于服务器版本，会绕过
     用户冲突选择。
  2. 服务器已接受写入但客户端丢失回执、另一设备随后再编辑时，拉取跳过冲突/待发任务，
     推送得到 duplicate 回执后只清空队列、不应用服务器返回的实体，游标却已前进，本地
     停留旧版本。
  3. 同步拉取响应缺少完整性与游标校验，非法分页可能直接推进游标。
- 证据：`lib/data/repositories/task_repository.dart`（`markMutationConflict`、
  `pendingMutations`、`resolveConflictKeepingLocal`、`applyRemotePage`）；
  `lib/application/sync_controller.dart`（`_pushPending`）；
  `lib/data/sync/qinghui_sync_client.dart`（`pull`/`push`）；
  旧端 `QhControlPolicy.syncPullDecision`、`HttpPullPage.kt`、`HttpTaskPush.kt`。
- 期望：
  - 同一实体任一冲突未解决前，该实体的所有 pending 修改不得继续推送或覆盖本地。
  - 解决冲突时对整组待发记录做一致处理；保留本地时按本地/远端状态重建一个正确操作
    （upsert / delete / restore），不产生绕过冲突的第二条写入。
  - 推送成功或重放确认后校验回执并应用服务器返回实体；缺失/错位回执保留队列并报错。
  - 拉取页严格校验 revision、hasMore、changes、实体 ID/标题/正版本与页内递增顺序，
    任一不满足即拒绝整页、不推进游标。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-18 备份导入覆盖现有清单的归档、文件夹和排序属性

- 现状：`ensureProjectMetadata` 的冲突更新会改写非收集箱清单的 `archive`、`sort_order`
  和未标记本地变更的 `folder_id`；导入任务还会用默认值调用它，导致已有归档清单被恢复为
  未归档或排序/文件夹被备份旧值重置。
- 证据：`lib/data/repositories/task_repository.dart`（`ensureProjectMetadata`、
  `importTasks`）；旧端 `TaskBackupRestore.kt` 仅追加不存在的清单/文件夹。
- 期望：导入只补齐缺失元数据，不覆盖已存在清单的名称、颜色、归档、排序与文件夹；占位
  清单（名称等于 ID）只允许补齐真实名称和颜色。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-19 看板列同步字段与服务端不一致

- 现状：Flutter 发送和读取 `kanbanStatus`；服务端 `taskPatch`/`taskMap` 使用
  `kanbanColumnId`。Flutter 推送的看板列不会写入服务器，拉取/冲突快照也读不到看板列。
- 证据：`lib/data/repositories/task_repository.dart`（`_taskJson`、`_applyRemoteTask`）；
  旧服务端 `server/internal/httpapi/types.go`、`tasks.go`；旧端 `HttpTaskJson.kt`。
- 期望：同步 DTO 以 `kanbanColumnId` 为正式字段（空值发送 `null`，放弃任务同时发送
  `status = cancelled`）；读取时兼容旧 `kanbanStatus` 作为回退。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-20 标签清除不会同步到服务器

- 现状：Flutter 同步载荷只发送 `tagNames`，不发送 `tagIds`。服务端在缺少 `tagIds` 时
  先按已有标签 ID 回填，再合并名称，导致已移除的旧标签仍留在任务上。
- 证据：`lib/data/repositories/task_repository.dart`（`_taskJson`）；旧服务端
  `server/internal/httpapi/tasks.go` 的标签更新逻辑；旧端 `HttpTaskJson.kt` 总带
  `tagIds` 数组。
- 期望：每次任务 upsert 显式发送 `tagIds`（当前按本地标签名模型发送空数组）与完整
  `tagNames`，让服务端按完整集合重建标签关联；拉取时优先使用 `tagNames`，必要时用
  `tagIds` 对照本地标签元数据补全。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-21 文件夹上传能力与迁移文档表述不符

- 现状：本地新建文件夹、移动清单只标本地 dirty，不产生任何 outbox 记录；服务端只有
  `/v1/metadata` 读取文件夹，没有文件夹写接口，旧端同样只做元数据只读合并。迁移文档把
  文件夹描述为已进入完整同步链路，与实际契约不符。
- 证据：`lib/data/repositories/task_repository.dart`（`saveProjectFolder`、
  `_applyRemoteFolder`、`deleteProjectFolder`）；旧端 `HttpSyncClient.mergeFolders`；
  旧服务端路由表。
- 期望：不再虚构不存在的上传协议；本地文件夹 CRUD 保持可用，元数据拉取按旧端合并远端
  文件夹且保留本地独有文件夹；在状态文档与验收表中明确这一服务端能力边界。
- 状态：已实现[文件夹同步](SYNC_INTEGRATION.md#flutter-文件夹同步)。历史问题以上述旧版行为为基线。服务端通过 `project-folder-sync` 声明写入能力，Flutter 在服务端支持时补传，未升级时保留本机修改。证据见 `test/folder_sync_test.dart`、`server/internal/httpapi/folder_sync_test.go` 和 `tool/sync_smoke.dart`。

### R-P1-22 保留本地删除冲突时误生成 upsert

- 现状：`resolveConflictKeepingLocal` 对任务统一用默认 `_saveTask`（operation 为
  upsert）。本地已删除或彻底删除的任务选择保留本地后，会被重新当作普通更新推送。
- 证据：`lib/data/repositories/task_repository.dart`（`resolveConflictKeepingLocal`、
  `_saveTask`）；旧服务端 `sync.go` 的 delete/restore 分支。
- 期望：按处理后的本地状态重建单一操作：仍删除/彻底删除 → `delete`（彻底删除带
  `purgedAt`）；本地已恢复且服务器为软删除 → `restore`；服务器已彻底删除而本地想恢复
  → 保留冲突并给出可理解错误，不能生成注定被拒的恢复；其余 → `upsert`。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-23 永久删除撤销发送 restore，服务端会拒绝

- 现状：批量永久删除后的“撤销”调用 `_saveTask(..., operation: 'restore')`，但任务只是
  从 trash 被标记 `purgedAt`，撤销应回到最近删除而非恢复为活动任务；服务端也明确拒绝
  恢复已彻底删除的任务。
- 证据：`lib/data/repositories/task_repository.dart`（`restorePurgedTasks`）；旧服务端
  `sync.go` 的 `errTaskPurged`；旧端 `TaskOutbox.clearTrashPurge`。
- 期望：撤销永久删除仅清除 `purgedAt`、保留 `deletedAt`，以软删除 `delete` 变体同步；
  仅当当前 tombstone 仍与撤销快照完全一致时才撤销，防止覆盖期间发生的同步或编辑。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-24 助手 HTTP 桥未与授权模型端点比对

- 现状：WebView 可传入任意 HTTPS URL，宿主用当前 API Key 注入 Authorization 后直接
  请求；只要地址为 HTTPS 且不是回环限制即可通过，缺少对已授权 provider base URL 的
  同源/路径前缀校验。
- 证据：`lib/application/agent_http_bridge.dart`、`lib/platform/webview_agent_runtime.dart`；
  旧端模型连接器按配置端点发起请求。
- 期望：宿主把当前 provider 的授权 base URL 传入桥接层；请求 scheme、主机、端口一致且
  路径位于授权 base path 之下才允许注入密钥；缺失或非法授权地址时 fail-closed。
  禁止自动跟随重定向。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-25 提醒规则相对旧端出现回归

- 现状：`ReminderPlanner.upcoming` 只遍历 `task.reminders`，忽略任务日程时间
  （`dueTime` 优先，其次 `endTime`）且不把两者合并去重、限制 32 条。结果：15:00 任务
  加提前 30 分钟提醒只生成 14:30；手动设置 15:00 无额外提醒完全不提醒；只设置结束日期和
  结束时间也不提醒。现有测试还把第一种错误行为写成了预期。
- 证据：`lib/domain/services/reminder_planner.dart`、`test/reminder_planner_test.dart`；
  旧端 `NotificationScheduler.kt` 的 `normalizedReminderTimes`、`Task.kt` 的
  `reminderDate/scheduleTime`。
- 期望：
  - 提醒时间 = 日程时间（`dueTime` 为空时取 `endTime`）+ 额外提醒时间，规范化、去重、
    最多 32 条。
  - 仅设置结束时间时，提醒锚定到结束日期（否则锚定日程日期，`dueDate` 为空时取
    `endDate`）。
  - `taskStates` 同样把仅有日程时间、重复实例覆盖时间的任务视为需要保留状态。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-26 今天页过期任务窗口与跨日判断回归

- 现状：今天页先整体扫描最近 60 天，只要存在任意过期结果就不再扩大到 400 天，导致 90 天
  前的过期任务在同时存在昨天过期任务时消失；过期判定只看 `dueDate < today`，昨天开始、
  明天结束的跨日任务被误判为过期。
- 证据：`lib/features/tasks/task_page.dart`（`_viewTasks`）；旧端
  `TaskDayLogic.kt` 的 `overdueTaskOccurrences`。
- 期望：普通任务与重复系列分开处理；普通任务按结束日期判断；重复系列按系列逐个使用
  “最近 60 天（最多 120 实例）→ 无结果再回看 400 天（最多 500 实例）”策略；过期判断以
  实例结束日期早于今天为准；按系列取最新过期实例并排序。与今日计划去重规则保持一致。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-27 行为契约未作为常规回归测试运行

- 现状：`design/parity/behavior-vectors.json` 已迁入且与旧端一致，但常规 Flutter 测试
  没有直接消费它。关联对话独立验证发现：quickAdd 4 项不一致（空标题回退原文）、
  filter 1 项不一致（已删除任务未隐藏）、sort 1 项不一致（标题未用中文拼音排序）、
  syncPull 9 个应拒绝响应中 7 个被接受。
- 证据：`design/parity/behavior-vectors.json`、`test/`、`lib/domain/services/quick_add_parser.dart`、
  `lib/domain/services/task_filter.dart`、`lib/features/tasks/task_page.dart`、
  `lib/data/sync/qinghui_sync_client.dart`。
- 期望：新增读取行为向量文件的自动化测试，覆盖 quickAdd、repeat、matrix、views、
  dateLabels、filters、sorting、syncPull 八类；逐项修正不一致，并让测试随常规
  `flutter test` 运行。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

### R-P1-28 大文件职责集中的可维护性风险

- 现状：`task_repository.dart`、`task_editor_sheet.dart`、`calendar_page.dart`、
  `agent_controller.dart` 均超过数千行，单个文件混合多种业务职责；关联对话建议先修
  正确性，再按职责逐步拆分，不在本轮做全仓大重构。
- 证据：关联对话行数统计与当前仓库。
- 期望：本轮先抽出可独立测试的纯领域模块（同步拉取校验、排序、日期/过期规则、中文
  排序），关闭正确性缺口后再评估同步/备份/任务命令拆分；不得以拆分名义引入大范围回归。
- 状态：职责拆分已完成。原先超过 800 行的 14 个非生成 Dart 文件全部回到默认上限内；当前最大 794 行。SQLite 仓库的公开方法和事务入口保留，任务、元数据、备份、同步、回收与账本实现按职责分文件；日历、编辑器、任务页和助手保留原入口，把投影、动作、界面组件、会话与工具处理分开。执行全量主机门禁与 Android Debug 构建，不把源码拆分当作设备通过。

### R-P1-29 关联对话复核验证结论

- 现状：关联对话的独立验证结果（quickAdd 30/34、repeat 6/6、matrix 7/7、日期文案
  6/6、filter 12/13、sort 6/7、views 2/2、syncPull 7/9 非法响应被接受）已在
  R-P1-27 等条目中拆解；其中 repeat/matrix 的当前工作区修复已在本轮前完成，需在新
  测试体系下重新确认。
- 期望：收口复查时重新运行全部行为向量与同步/备份回归，不接受“测试通过但行为错误”。
- 状态：已关闭：第二轮集中修复及后续收口回归已覆盖（主机门禁与 87 项行为向量见 `docs/MIGRATION_STATUS.md` 与 `A-HOST-01`）；当前分支未做设备复验。

## 自动化测试补账

在最终统一修改后，至少补以下回归：

1. `test/recurrence_test.dart`：100 天前每日任务进入今天/未来/月历；超过 5000 次；限次计数；weekly `weekDays`、monthly `monthDays`、yearly `months`；`occurrenceAt`；排除日期与窗口外移动 override。
2. `test/matrix_projection_test.dart`（或扩展现有测试）：最新 completed/abandoned 不复活旧实例；15 年/99 年远期实例；`endDate` 排序；40+ 每日系列的投影性能/不丢实例。
3. ProjectBoard Widget 测试：本次/整个系列/取消；完成与移动；单事务失败回滚；撤销并发与离页撤销；单日结束系列日期边界；200% 布局。
4. 搜索/导航 Widget 测试：跨 tab、侧栏、深链、设置关闭搜索；重复点当前 tab；当前范围空输入、全清单组织结果；返回优先级与 origin 恢复；日历展开日返回。
5. 数据/事务测试：批量顺延跨度/旧快照/回滚/撤销；循环实例改期 `endDate` 与 DST；批量移动清理实例标签/看板；手动排序父子分组/过滤子集/单事务；完成状态同步回显与取消完成。
6. 快速录入/编辑器测试：来源上下文继承、详细设置交接、新标签落库、待办编辑/清空、空标题、实例完整编辑、结束时间/跨度。
7. 日历/回收站/已完成测试：任务与外部事件合并溢出；外部事件详情点击；回收站恢复目标；批量 purge 撤销；已完成标签/删除确认/跳过撤销保留改期日期。
8. 原生边界测试：`http/https`、单标签主机、`localhost:8080`、非法 scheme、`mailto` 安全策略、三端链接 scheme 规范化、动态色不支持平台与恢复重读；并补对应原生编译门禁。

## 范围建议

建议按以下顺序在一次集中修改中处理：

1. 先修数据/投影/事务 P1（R-P1-01 至 R-P1-07）和矩阵/看板重复状态，避免在错误数据上继续做 UI。
2. 再修快速录入、任务详情、返回/搜索与日历展开日（R-P1-08 至 R-P1-14）。
3. 评估 R-P1-15（外部事件模型）、R-P1-16（时间轴排期/冲突）、R-P1-17（外观 V2）三项大功能是否本轮并入；若本轮不并入，保持验收表为差异/暂缓，不伪装成完成。
4. 一并处理低风险 P2（R-P2-01 至 R-P2-14 中可独立验证的项），最后补测试与验收文档。
5. 全部修改完成后只运行一次全量门禁、构建独立 Android APK 并重新逐页验收；最后再做一次针对完整台账的收口复查，不再边审边改。

## 当前工作区约束

- 不提交当前不完整修改；不推送，不改写已有提交。
- Git 提交类型/scope 使用英文 Conventional Commits，例如 `fix(tasks): ...`、`test(acceptance): ...`。
- 截图、录屏、APK、合成/真实任务数据仍只保留在本机 `build/acceptance/android/` 等忽略目录。
- 任何未重新构建/设备执行的项目保持“未执行/阻塞/差异”，不得按源码存在写成通过。
