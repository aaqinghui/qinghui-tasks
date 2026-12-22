# Android 逐页验收表

> 当前整改分支仅完成主机与 Widget 回归；`3a6810c`/`a99b584` 的两轮设备记录仅作历史基线，当前分支未重新构建或执行 Android/iOS/鸿蒙设备验收。
>
> 自动统计块由 `dart run tool/check_acceptance_docs.dart --update-summary` 生成，不要手改块内数字。

<!-- acceptance-summary:start -->
> 自动统计：场景 47｜注册动作 165｜补充交互 137｜手势 83｜系统表面 23｜跨场景观察 26
> 实现状态：待判定 0｜已实现 473｜差异 0｜未实现 7｜暂缓 1｜不适用 0
> 执行结果：未执行 403｜通过 0｜失败 0｜阻塞 77｜暂缓 1｜不适用 0
<!-- acceptance-summary:end -->

## 整改分支主机核验与状态整理（2026-12-22）

### 基线与范围

- 源码基线：`fix/review-remediation`，起始基线 `edc6255`；已包含 `b65db5b` 的外部事件模型、只读详情、来源打开与时间轴未安排队列/排期冲突实现，以及外观 V2、看板、日历展开与 `97d4d78` 的日历投影缓存/异步搜索等后续整改；当前文档提交只更新记录。
- 设备状态：当前分支未重新构建 APK，未启动 Android/iOS/鸿蒙设备或模拟器，未重跑逐页验收；首轮 `3a6810c`（APK `c2ca3febcdcc93ad5e8fe0d64fbd525a85ad1c09353fc135e2e96cd5698dc57d`）和 2026-12-19 第二轮 `a99b584`（APK `8979fffefc011f6f3c47dca54f47315ae0ec6f39192890227cece3ac11a28943`）只保留为历史基线，不能作为当前分支“通过”的依据。
- 主机门禁：`A-HOST-01` 记录当前分支 `./scripts/check.sh` 通过：Flutter 实际执行 457 项通过；测试完整性 69 个文件、448 项声明、2515 个断言、87 个行为向量、142 个交互样例；验收文档覆盖 47 个场景、165 个注册动作、137 个补充交互、26 条跨场景观察。静态分析、格式、生成物、预算、注释与隐私检查通过。主机回归不能替代真机系统验收。
- 本次表内实现状态按当前源码与主机/Widget 回归更新；执行结果只写 `未执行`、`阻塞` 或 `暂缓`，不写当前分支“通过”。外部服务、模型、权限、桌面卡片宿主等依赖仍按原阻塞原因记录；`controls` Gallery 与 `external.editColor` 保持未实现，`settings.s3` 按 ADR 0005 暂缓。
- 首轮/第二轮的证据编号继续保留在各自历史记录与下方证据索引；历史通过记录已降级为历史基线说明，当前分支需在新 APK 和独立 AVD 逐页复验后再逐项恢复“通过”。

### 当前分支主机证据

| 证据 ID | 对照内容 |
| --- | --- |
| A-HOST-01 | 当前整改分支（含 `97d4d78` 日历投影缓存/异步搜索）的全量主机门禁（457 项 Flutter 测试、448 项测试声明、2515 个断言、87 个行为向量、142 个交互样例）与源码/Widget 回归；未做设备验收 |

## 第二轮 Android 复验记录（历史构建）

### 环境与构建

- 日期：2026-12-19；同一独立临时 AVD `qh_acceptance_api36`（API 36、arm64、1170×2532、480 dpi，逻辑视口 390×844，串口 `emulator-5558`；未操作 `emulator-5554`）。
- 旧 Android 参照：`b8104e03`，包内声明 `1.11.0 (59)`；debug APK SHA-256 `664edfb82cc72b9c40e9409a26e6da7ba0db8b83790e9facc812d334f323cd1a`。
- Flutter 最终构建：以 `a99b584` 为基线叠加本轮集中修复的当前工作区，debug APK `0.1.0 (1)`，SHA-256 `8979fffefc011f6f3c47dca54f47315ae0ec6f39192890227cece3ac11a28943`。
- 合成数据：同源 `qinghui-acceptance-backup.json`（10 个任务、2 个清单、4 个分类、1 个筛选器、3 个组织器文档）；清空应用数据后经“我的 → 同步与备份 → 个人备份 → 从备份导入”的系统文件选择器导入，结果“已导入 10 个任务，跳过 0 个已存在任务”，Android 13+ 通知权限提示允许。
- 自动门禁：`./scripts/check.sh` 通过（229 项 Flutter 测试、analyze、格式、生成物、验收文档与隐私检查）；`./scripts/check-ohos.sh` 通过（CPF 3.44.9 analyze 与 229 项测试）；`./scripts/build-ohos.sh` 生成未签名 HAP；`flutter build ios --simulator --no-codesign --no-pub` 生成模拟器 `Runner.app`。

### 本轮复验范围与观察

- 壳层与侧栏：五分区底栏、FAB、页面切换；侧栏分类快捷入口、收集箱/今天/未来 7 天计数、筛选器、清单、历史记录、设置与管理入口；侧栏可通过页头按钮和距左边 30–47 dp 的横向拖动打开（`drawerEdgeDragWidth=48`），打开后系统返回先收起侧栏并留在当前页。
- 任务主页：今天（过期 1 / 今天 2 / 已完成折叠 1）、收集箱（5 条 + 已完成 1）、未来 7 天（明天 2 / 未来 7 天 1）；任务行的分类、优先级、中文标签、检查项进度、链接和到期信息；任务页 FAB 打开快速录入并继承来源“明天”日期。
- 矩阵：四象限与计数 5/1/1/2、优先级色条、卡片、页头筛选与 FAB。
- 日历：月视图（5 周网格、拉取 7 项）、点选日期内联展开（隐藏 FAB、展开日固定在目标周）；系统返回先收起展开日；更多菜单含回到今天、选择日期、搜索任务、筛选、视图与显示；月历显示与周显示子项顺序与旧端一致；列表、年、月、周网格/周列表（含周一到周日日期条与滑动切页）、3 日、日视图；列表模式含 7 天日期条，并将外部日历事件按日期与任务合并展示（纯外部事件周不再显示空态）；周时间轴固定列宽与横向滚动、三日时间轴均分列宽、当前时间红线、空槽点击新建（12月21日 18:00）、全天/夜间时段切换（底部按钮位于 FAB 下方不再被遮挡）；年视图为 12 个月份圆点矩阵，12 月计数 7 且无溢出，200% 字号下切换为两列（Widget 测试覆盖）。
- 快速录入与详情：FAB 打开快速录入并继承来源日期；重复任务进入时出现“只修改本次 / 修改整个系列”选择；单次实例编辑器包含起止日期、起止时间、全天、本次已完成、优先级、分类与清单。
- 我的与设置：本机工作区；外观页显示模式（含深色切换）、字号、品牌配色、动态取色与自定义入口；底栏页面支持隐藏与添加（隐藏助手后出现在“可添加页面”，添加后恢复）；月视图显示（每日 3/4/5/6 项、标题 4/6/8 字、农历与节气/节假日/纪念日）；已完成任务（展开/折叠/隐藏/查看）；最近删除（7/30/90 天/永久）；同步与备份页（HTTPS 与开发本机例外说明、个人备份入口、会话不落盘说明）；外部日历订阅提示需同步会话（未登录受阻）；关于对话框（版本 0.1.0、隐私说明、知道了）；助手未配置模型空态与提示词入口。
- 本轮未覆盖或保持阻塞：本地 HTTPS 服务下的登录/同步/冲突解决、外部日历新增、真实模型会话与审批、200% 字号全页面扫描、TalkBack、系统通知/桌面卡片/分享与 SEND 系统表面、S3（ADR 0005 暂缓）；iOS 与鸿蒙未启动设备。

### 本轮结论

- 以上为 `a99b584`/`8979fffe` 历史构建记录：当时高影响页面差异已集中修复，自动回归增至 229 项并全部通过，三端构建通过；当前分支的后续实现与主机回归见上节 `A-HOST-01`。
- 下方矩阵中仅本轮实际复验的条目改为“已实现｜通过”并标注 `A2-*` 证据；首轮未复验、仍存在差异/未实现/阻塞或按 ADR 暂缓的条目保持原有状态，不能视为全量逐页通过。
- 历史专项进展：R-P1-15 外部事件模型与只读详情、R-P1-16 时间轴未安排队列与排期冲突已在 `b65db5b` 补齐源码与主机/Widget 测试；R-P1-17 外观 V2 规则系统已接入真实页面；R-P1-28 大文件职责拆分已完成。以上均未做当前分支设备验收。

### 证据索引（历史构建 `a99b584` / `8979fffe…`，本地目录 `build/acceptance/android/final/`）

| 证据 ID | 对照内容 |
| --- | --- |
| A2-SETUP-01 | 最终构建哈希、清数据、合成备份导入 10/0 与通知权限 |
| A2-SHELL-01 | 五分区底栏、FAB、壳层与页面切换 |
| A2-TODAY-01 | 今天页、过期顺延、任务行信息与已完成分组 |
| A2-INBOX-01 | 收集箱筛选条、5 条任务与已完成 1 |
| A2-UPCOMING-01 | 未来 7 天分组与重复/检查项任务行 |
| A2-DRAWER-01 | 侧栏内容与计数、按钮/边缘拖动打开、返回先收起 |
| A2-MATRIX-01 | 矩阵四象限、计数、卡片与 FAB |
| A2-CAL-01 | 月历 5 周、日期展开/收起、返回先收起、菜单/子菜单 |
| A2-CAL-02 | 周网格/周列表、3 日、日、列表、年视图、时间轴与空槽新建 |
| A2-QUICK-01 | FAB 快速录入与来源日期继承 |
| A2-EDITOR-01 | 重复任务范围选择与单次实例字段 |
| A2-SETTINGS-01 | 我的页分组与各设置子页入口 |
| A2-APPEARANCE-01 | 外观页、深色模式与自定义入口 |
| A2-OPTIONS-01 | 底栏页面隐藏/添加、月视图显示、已完成、最近删除 |
| A2-BACKUP-01 | 个人备份导入 10/0 与结果提示 |
| A2-ASSISTANT-01 | 助手未配置模型空态与提示词入口 |

## 首轮 Android 执行记录（历史基线）

### 环境与构建

- 日期：2026-12-19；独立临时 AVD `qh_acceptance_api36`（API 36、arm64、1170×2532、480 dpi，逻辑视口 390×844，串口 `emulator-5558`，未操作 `emulator-5554`）。
- 旧 Android：`b8104e03` debug APK，包内声明 `1.11.0 (59)`；SHA-256 `664edfb82cc72b9c40e9409a26e6da7ba0db8b83790e9facc812d334f323cd1a`。
- Flutter：`3a6810c` debug APK，`0.1.0 (1)`；SHA-256 `c2ca3febcdcc93ad5e8fe0d64fbd525a85ad1c09353fc135e2e96cd5698dc57d`。
- 合成数据：由 `tool/build_acceptance_seed.dart` 从 `design/parity/fixtures.json` 经真实 `TaskRepository` 生成 `qinghui.tasks.backup` v1，含 10 个任务、2 个清单、4 个分类、1 个筛选器和 3 个组织器文档；Flutter 通过 `/backup` 页面和系统文件选择器正常导入成功（10 imported / 0 skipped）。旧端使用其 debug 合成种子场景。
- 统一条件：Asia/Shanghai、zh-CN、浅色/深色、系统字号 100%/200%、同一合成数据或同源场景。截图、录屏、控件树与临时文件仅保存在本机忽略目录 `build/acceptance/android/`，不提交仓库。

### 本轮结论

> 本节仅记录 `3a6810c` 首轮观察；其中右滑删除已移除，月历翻页/展开、动态取色、底栏/外观/回收站/归档等后续整改已更新源码与主机回归，当前状态见上节。

以下为当时（`3a6810c`）的历史结论：当时 Flutter 客户端尚未达到“逐页与原 Android 保持一致”的验收标准。47 个场景中，几乎所有已实现页面的布局、信息密度、标题/操作位置、组件外观与弹层形态都存在差异；任务行额外出现了旧端没有的右滑删除（`Dismissible`），月历横向翻页在旧端会翻月而在 Flutter 无效。多个旧端场景没有 Flutter 入口或仅有替代流程：外观独立页与强调色/动态取色、底栏排序/隐藏、最近删除保留期、已完成独立归档页、任务多选与批量操作、任务筛选、全局搜索双范围、月历简约/日程样式、重复设置独立 sheet、管理页部分弹窗、S3（ADR 0005 暂缓）、桌面卡片、通知与真实 TalkBack 等。

本轮没有把未执行项写成通过：仅确认了 Android `ACTION_SEND` 冷/热启动都把文本送入快速录入（`android.share.send`），其余涉及桌面卡片、通知权限/动作、WebView/安全存储、真实同步冲突、完整服务端登录切换、读屏与未触及弹窗分支的项目均保持阻塞或未实现。

### 证据索引（本地目录 `build/acceptance/android/`）

| 证据 ID | 对照内容 |
| --- | --- |
| A-SETUP-01 | 两端构建哈希、包名、独立 AVD、合成备份导入记录 |
| A-SHELL-01 | 五分区底栏、FAB、整体壳层样式与布局 |
| A-TODAY-01 | Today 页、菜单、空态、已完成分组与任务行信息 |
| A-TODAY-02 | 搜索、完成/撤销、键盘与状态变化 |
| A-INBOX-01 | 收集箱筛选条、任务行与列表布局 |
| A-UPCOMING-01 | 未来 7 天分组与任务行 |
| A-WORK-01 | 所有任务/清单页、更多菜单、长按快捷操作 |
| A-MATRIX-01 | 矩阵四象限、卡片、页头操作与 FAB |
| A-CAL-01 | 月历、日期展开、横向翻页、选中日面板 |
| A-CAL-02 | 日历视图菜单/年/周/三日/日/列表及头部操作 |
| A-AGENDA-01 | 首轮日程列表与时间轴页（legacy 日历快照） |
| A-YEAR-01 | 首轮年历页（legacy/year 快照） |
| A-FILTER-01 | 日历筛选 sheet、任务筛选缺口 |
| A-EDITOR-01 | 任务详情阅读/编辑形态、字段模型、删除/操作 |
| A-QUICK-01 | 快速录入（普通、SEND、冷/热启动） |
| A-DRAWER-01 | 侧栏内容、按住/反向取消、遮罩与宽度 |
| A-SETTINGS-01 | 设置首页网格与 Flutter 长页、子页入口 |
| A-APPEARANCE-01 | 外观独立页与 Flutter 内联设置的差异 |
| A-OPTIONS-01 | 底栏/月视图/已完成/最近删除设置页 |
| A-MANAGE-01 | 管理模式、页签、行操作与弹窗 |
| A-BOARD-01 | 看板列、卡片与移动列弹层 |
| A-PLAN-01 | 安排今天 |
| A-REVIEW-01 | 每周回顾 |
| A-TEMPLATES-01 | 清单模板 |
| A-ARCHIVE-01 | 旧端已完成独立页与 Flutter 已完成分组 |
| A-TRASH-01 | 最近删除空态、行操作与多选缺口 |
| A-SYNC-01 | 同步与备份、账号登录、S3、本地备份入口 |
| A-BACKUP-01 | 本地 JSON 备份页面/文件选择器/导入结果 |
| A-CONFLICT-01 | 旧端冲突种子；Flutter 冲突态未正常触发 |
| A-EXTERNAL-01 | 外部日历订阅页、登录门禁与操作差异 |
| A-ASSISTANT-01 | 助手空态、菜单、设置/历史/提示词/系统提示词/工具 |
| A-ABOUT-01 | 关于弹窗内容、版本与按钮 |
| A-CONTROLS-01 | 旧端 Gallery 与 Flutter 无 Gallery 路由 |
| A-DATE-01 | 日期选择器与排期日期形态 |
| A-TIME-01 | 时间选择器与时间设置形态 |
| A-REPEAT-01 | 重复设置面板形态 |
| A-STATE-01 | 浅/深色、100%/200% 字体、首屏与菜单状态 |
| A-SYSTEM-01 | Android SEND 冷/热启动、today 深链的已执行部分 |
| A-WIDGET-01 | 三张桌面卡片/宿主，未挂载所以未执行视觉验收 |
| A-SOURCE-01 | 源码与路由核对确认缺失的入口/动作 |
| A-BLOCKED-01 | 需本地 HTTPS 服务、模型服务、权限流程或未触及分支的阻塞项 |

## 勾选说明

- 每项都可用 `[ ]` → `[x]` 逐项勾选；任何 `[x]` 必须写证据编号。
- 状态矩阵中的“不适用”必须在行后写明原因，不把未覆盖项留空当作通过。
- `settings.s3` 与后台无头同步按 ADR 0005 暂缓；本地 JSON 备份仍须验收。
- 场景对应的完整代码入口见 `docs/reference/legacy/PAGE_CATALOG.md`。

<!-- scene:editor -->
## `editor` · 本地任务详情

- 呈现模型：`taskDetail` — 阅读面板以连续进度展开；进入编辑后由同一草稿持有修改和保存。
- 呈现检查点：`source`=对象标识与来源位置；`firstFrame`=阅读首帧和初始高度；`entering`=背景原位变暗，白卡独立移动；`held`=手指按住时的高度；`saving`=保存中的返回和输入；`returned`=最上层先退，来源仍处于原状态
- 旧 Android 所有者：main/java/com/qinghui/tasks/TaskEditorHost.kt；QhTaskEditor
- 旧鸿蒙所有者：pages/Index.ets；TaskEditorPage
- Flutter 对应：lib/features/tasks/task_editor_sheet.dart → showTaskEditor
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.edit.schedule -->
- [ ] `task.edit.schedule` — 编辑 → 安排日期和时间；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- action:task.edit.checklist -->
- [ ] `task.edit.checklist` — 编辑 → 待办；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- action:task.edit.showLink -->
- [ ] `task.edit.showLink` — 编辑 → 网页链接；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- action:task.edit.showReminders -->
- [ ] `task.edit.showReminders` — 编辑 → 提醒；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- action:task.field.category -->
- [ ] `task.field.category` — 任务属性 → 分类；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- action:task.field.parent -->
- [ ] `task.field.parent` — 任务属性 → 上级任务；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- action:task.field.board-column -->
- [ ] `task.field.board-column` — 任务属性 → 看板列；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 补充交互

<!-- check:editor.toggleComplete -->
- [ ] `editor.toggleComplete` — 任务详情：完成 / 恢复本次；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:editor.togglePin -->
- [ ] `editor.togglePin` — 任务详情：置顶 / 取消置顶；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- check:editor.repeat -->
- [ ] `editor.repeat` — 任务详情：完整重复设置；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-REPEAT-01
<!-- check:editor.allDay -->
- [ ] `editor.allDay` — 任务详情：全天开关；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:editor.checklist -->
- [ ] `editor.checklist` — 任务详情：添加 / 勾选 / 移除子步骤；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- check:editor.save -->
- [ ] `editor.save` — 任务详情：保存；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- check:editor.discard -->
- [ ] `editor.discard` — 任务详情：有改动时返回，保留编辑 / 放弃修改；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:editor.delete -->
- [ ] `editor.delete` — 任务详情：删除 / 确认 / 取消；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01

### 手势与返回

<!-- gesture:editor:detail-sheet-drag -->
- [ ] `任务详情面板上拖、停住、回拖与全屏切换`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- gesture:editor:nested-sheet-back -->
- [ ] `任务详情内的子面板逐层返回，保留父草稿`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- gesture:editor:keyboard-inset -->
- [ ] `键盘弹起/收起时输入行可见、面板贴合与返回行为`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:editor:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:work -->
## `work` · 侧栏日程范围

- 呈现模型：`taskHome` — 按稳定 ID 替换任务主页，返回交给系统，冷启动恢复所选范围。
- 呈现检查点：`source`=从侧栏点实际范围；`settled`=选中项、标题、结果对应；`returned`=系统返回落点；`restored`=重开后所选范围
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；TaskPageContent
- 旧鸿蒙所有者：pages/Index.ets；TaskListView
- Flutter 对应：lib/features/tasks/task_page.dart → TaskPage（清单/所有任务）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.quickActions -->
- [ ] `task.quickActions` — 长按任务 → 快捷操作；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- action:task.sort -->
- [ ] `task.sort` — 任务 → 排序；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- action:task.batchMove -->
- [ ] `task.batchMove` — 任务 → 批量移动至清单；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:task.batchDate -->
- [ ] `task.batchDate` — 任务多选 → 批量改期；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:task.batchSeries -->
- [ ] `task.batchSeries` — 批量修改 → 确认重复系列；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:task.work.open -->
- [ ] `task.work.open` — 清单 → 轻触任务行打开详情；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- action:task.work.complete -->
- [ ] `task.work.complete` — 清单 → 勾选任务完成或撤销；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- action:task.work.search -->
- [ ] `task.work.search` — 清单 → 页头搜索当前范围或全部清单；呈现：`inlineSearch`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- action:task.work.menu -->
- [ ] `task.work.menu` — 清单 → 页头更多操作；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- action:task.work.selection -->
- [ ] `task.work.selection` — 清单 → 更多操作 → 多选任务；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:task.completed.toggle -->
- [ ] `task.completed.toggle` — 任务页 → 已完成分组展开或收起；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01

### 补充交互

<!-- check:work.task.quick.edit -->
- [ ] `work.task.quick.edit` — 长按快捷操作：编辑任务；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- check:work.task.quick.pin -->
- [ ] `work.task.quick.pin` — 长按快捷操作：置顶 / 取消置顶；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- check:work.task.quick.skip -->
- [ ] `work.task.quick.skip` — 长按快捷操作：跳过本次重复实例；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:work.task.quick.delete -->
- [ ] `work.task.quick.delete` — 长按快捷操作：删除任务 / 删除重复系列；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- check:work.completed.clear -->
- [ ] `work.completed.clear` — 更多操作：清除已完成；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01
<!-- check:work.selection.exit -->
- [ ] `work.selection.exit` — 多选模式：退出多选 / 系统返回；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:work.selection.selectAll -->
- [ ] `work.selection.selectAll` — 多选模式：全选 / 取消全选；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:work:drawer-edge-drag -->
- [ ] `侧栏边缘拖动：跟手 → 停住 → 反向 → 取消/提交`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:work:task-manual-sort -->
- [ ] `任务手动拖动排序、边缘滚动、取消与非手势替代入口`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- gesture:work:task-long-press -->
- [ ] `长按任务打开快捷操作，松手后焦点与滚动保持`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- gesture:work:pull-to-refresh -->
- [ ] `下拉刷新：指示器、阻尼、取消与回落`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- gesture:work:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:assistant -->
## `assistant` · 主分区

- 呈现模型：`mainTab` — 保留分区内容和滚动，仅一个选中项。
- 呈现检查点：`source`=原分区和滚动位置；`firstFrame`=单一选中态、正文即时切换；`restored`=切回来源保留位置
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；AgentPage
- 旧鸿蒙所有者：pages/Index.ets；AgentPage
- Flutter 对应：lib/features/assistant/assistant_page.dart + assistant_settings_pages.dart
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A2-ASSISTANT-01（模型未配置，仅验证空态与入口）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:agent.composer -->
- [ ] `agent.composer` — 助手会话 → 输入、发送或停止；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ASSISTANT-01
<!-- action:agent.models -->
- [ ] `agent.models` — 助手会话 → 模型菜单继承本页布局；呈现：`menu`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- action:agent.messageMenu -->
- [ ] `agent.messageMenu` — 助手消息 → 长按复制或选择文本；呈现：`inputSheet`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- action:agent.settings -->
- [ ] `agent.settings` — 助手 → 助手设置；呈现：`assistantPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ASSISTANT-01
<!-- action:agent.history -->
- [ ] `agent.history` — 助手 → 更多 → 会话历史；呈现：`assistantPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ASSISTANT-01
<!-- action:agent.prompts -->
- [ ] `agent.prompts` — 助手 → 更多 → 自定义提示词管理；呈现：`assistantPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ASSISTANT-01
<!-- action:agent.systemPrompt -->
- [ ] `agent.systemPrompt` — 助手 → 更多 → 自定义系统提示词；呈现：`assistantPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ASSISTANT-01
<!-- action:agent.tools -->
- [ ] `agent.tools` — 助手 → 更多 → 工具管理；呈现：`assistantPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ASSISTANT-01
<!-- action:agent.approval -->
- [ ] `agent.approval` — 助手写工具 → 审批面板；呈现：`inputSheet`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- action:agent.providers -->
- [ ] `agent.providers` — 助手设置 → 提供商；呈现：`assistantPage`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- action:agent.providersAdd -->
- [ ] `agent.providersAdd` — 助手设置 → 提供商 → 添加提供商；呈现：`inputSheet`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）

### 补充交互

<!-- check:agent.suggestions -->
- [ ] `agent.suggestions` — 助手空态：点击建议提示词；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ASSISTANT-01
<!-- check:agent.newConversation -->
- [ ] `agent.newConversation` — 助手：手动新建会话；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ASSISTANT-01
<!-- check:agent.retry -->
- [ ] `agent.retry` — 助手：失败后重试 / 取回输入；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.stop -->
- [ ] `agent.stop` — 助手：停止正在生成的回复；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.scrollLatest -->
- [ ] `agent.scrollLatest` — 助手：回到最新 / 阅读历史保持位置；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.copy -->
- [ ] `agent.copy` — 助手消息长按：复制 / 选择文本；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.history.rename -->
- [ ] `agent.history.rename` — 历史记录：重命名会话；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.history.delete -->
- [ ] `agent.history.delete` — 历史记录：删除会话并确认；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.provider.toggle -->
- [ ] `agent.provider.toggle` — 提供商：启停 / 切换 / 删除；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.provider.models -->
- [ ] `agent.provider.models` — 提供商：刷新远端模型 / 手动添加模型；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.prompt.crud -->
- [ ] `agent.prompt.crud` — 提示词管理：新建 / 编辑 / 删除；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.tools.toggle -->
- [ ] `agent.tools.toggle` — 工具管理：逐项启用 / 禁用 / 全部启用；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- check:agent.approval.confirm -->
- [ ] `agent.approval.confirm` — 审批面板：批准 / 取消 / 删除二次确认；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）

### 手势与返回

<!-- gesture:assistant:assistant-scroll -->
- [ ] `助手消息滚动、惯性、自动跟随与历史阅读位置`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- gesture:assistant:assistant-long-press -->
- [ ] `助手消息长按只打开一个菜单并可复制`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- gesture:assistant:keyboard-inset -->
- [ ] `键盘弹起/收起时输入行可见、面板贴合与返回行为`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- gesture:assistant:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）

<!-- scene:today -->
## `today` · 侧栏日程范围

- 呈现模型：`taskHome` — 按稳定 ID 替换任务主页，返回交给系统，冷启动恢复所选范围。
- 呈现检查点：`source`=从侧栏点实际范围；`settled`=选中项、标题、结果对应；`returned`=系统返回落点；`restored`=重开后所选范围
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；TaskPageContent
- 旧鸿蒙所有者：pages/Index.ets；TaskListView
- Flutter 对应：lib/features/tasks/task_page.dart → TaskPage（今天范围）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-TODAY-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.today.open -->
- [ ] `task.today.open` — 今天 → 轻触任务行打开详情；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01
<!-- action:task.today.complete -->
- [ ] `task.today.complete` — 今天 → 勾选任务完成或撤销；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01
<!-- action:task.today.search -->
- [ ] `task.today.search` — 今天 → 页头搜索当前范围或全部清单；呈现：`inlineSearch`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01
<!-- action:task.today.menu -->
- [ ] `task.today.menu` — 今天 → 页头更多操作；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01
<!-- action:task.overdue.postpone -->
- [ ] `task.overdue.postpone` — 今天 → 已过期 → 顺延到今天；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:task.today.plan -->
- [ ] `task.today.plan` — 今天 → 安排今天；呈现：`childPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01
<!-- action:task.today.review -->
- [ ] `task.today.review` — 今天 → 每周回顾；呈现：`childPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01

### 补充交互

<!-- check:today.plan.open -->
- [ ] `today.plan.open` — 今天页头：安排今天；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-PLAN-01
<!-- check:today.review.open -->
- [ ] `today.review.open` — 今天更多操作：每周回顾；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-REVIEW-01

### 手势与返回

<!-- gesture:today:drawer-edge-drag -->
- [ ] `侧栏边缘拖动：跟手 → 停住 → 反向 → 取消/提交`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DRAWER-01
<!-- gesture:today:task-manual-sort -->
- [ ] `任务手动拖动排序、边缘滚动、取消与非手势替代入口`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:today:task-long-press -->
- [ ] `长按任务打开快捷操作，松手后焦点与滚动保持`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:today:pull-to-refresh -->
- [ ] `下拉刷新：指示器、阻尼、取消与回落`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- gesture:today:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:inbox -->
## `inbox` · 侧栏日程范围

- 呈现模型：`taskHome` — 按稳定 ID 替换任务主页，返回交给系统，冷启动恢复所选范围。
- 呈现检查点：`source`=从侧栏点实际范围；`settled`=选中项、标题、结果对应；`returned`=系统返回落点；`restored`=重开后所选范围
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；TaskPageContent
- 旧鸿蒙所有者：pages/Index.ets；TaskListView
- Flutter 对应：lib/features/tasks/task_page.dart → TaskPage（收集箱范围）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-INBOX-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.inbox.open -->
- [ ] `task.inbox.open` — 收集箱 → 轻触任务行打开详情；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-INBOX-01
<!-- action:task.inbox.complete -->
- [ ] `task.inbox.complete` — 收集箱 → 勾选任务完成或撤销；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-INBOX-01
<!-- action:task.inbox.search -->
- [ ] `task.inbox.search` — 收集箱 → 页头搜索当前范围或全部清单；呈现：`inlineSearch`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-INBOX-01
<!-- action:task.inbox.menu -->
- [ ] `task.inbox.menu` — 收集箱 → 页头更多操作；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-INBOX-01
<!-- action:task.inbox.filter -->
- [ ] `task.inbox.filter` — 收集箱 → 筛选条；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 补充交互

<!-- check:inbox.filter.open -->
- [ ] `inbox.filter.open` — 收集箱筛选条：打开筛选；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:inbox:drawer-edge-drag -->
- [ ] `侧栏边缘拖动：跟手 → 停住 → 反向 → 取消/提交`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DRAWER-01
<!-- gesture:inbox:task-manual-sort -->
- [ ] `任务手动拖动排序、边缘滚动、取消与非手势替代入口`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:inbox:task-long-press -->
- [ ] `长按任务打开快捷操作，松手后焦点与滚动保持`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:inbox:pull-to-refresh -->
- [ ] `下拉刷新：指示器、阻尼、取消与回落`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- gesture:inbox:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:upcoming -->
## `upcoming` · 侧栏日程范围

- 呈现模型：`taskHome` — 按稳定 ID 替换任务主页，返回交给系统，冷启动恢复所选范围。
- 呈现检查点：`source`=从侧栏点实际范围；`settled`=选中项、标题、结果对应；`returned`=系统返回落点；`restored`=重开后所选范围
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；TaskPageContent
- 旧鸿蒙所有者：pages/Index.ets；TaskListView
- Flutter 对应：lib/features/tasks/task_page.dart → TaskPage（未来 7 天）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-UPCOMING-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.upcoming.open -->
- [ ] `task.upcoming.open` — 未来 7 天 → 轻触任务行打开详情；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-UPCOMING-01
<!-- action:task.upcoming.complete -->
- [ ] `task.upcoming.complete` — 未来 7 天 → 勾选任务完成或撤销；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-UPCOMING-01
<!-- action:task.upcoming.search -->
- [ ] `task.upcoming.search` — 未来 7 天 → 页头搜索当前范围或全部清单；呈现：`inlineSearch`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-UPCOMING-01
<!-- action:task.upcoming.menu -->
- [ ] `task.upcoming.menu` — 未来 7 天 → 页头更多操作；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-UPCOMING-01

### 手势与返回

<!-- gesture:upcoming:drawer-edge-drag -->
- [ ] `侧栏边缘拖动：跟手 → 停住 → 反向 → 取消/提交`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DRAWER-01
<!-- gesture:upcoming:task-manual-sort -->
- [ ] `任务手动拖动排序、边缘滚动、取消与非手势替代入口`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:upcoming:task-long-press -->
- [ ] `长按任务打开快捷操作，松手后焦点与滚动保持`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:upcoming:pull-to-refresh -->
- [ ] `下拉刷新：指示器、阻尼、取消与回落`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- gesture:upcoming:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:quick -->
## `quick` · 上下文表单

- 呈现模型：`inputSheet` — 一层底部表单持有草稿，取消恢复来源，提交成功一次。
- 呈现检查点：`source`=业务草稿与实际来源；`entering`=遮罩位置和面板初始运动；`keyboard`=可见输入行与面板位置；`applied`=应用结果已回到父草稿；`returned`=子层逐层返回，取消保留原值
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；QuickAddDialog
- 旧鸿蒙所有者：pages/Index.ets；TaskQuickAddSheet
- Flutter 对应：lib/features/tasks/quick_add_sheet.dart → showQuickAddSheet
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-QUICK-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.create.schedule -->
- [ ] `task.create.schedule` — 快速录入 → 安排日期和时间；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-QUICK-01
<!-- action:task.create.checklist -->
- [ ] `task.create.checklist` — 快速录入 → 待办；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-QUICK-01
<!-- action:task.new -->
- [ ] `task.new` — 任务／日历／快捷入口 → 快速录入；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-QUICK-01 仅对应旧构建）
<!-- action:task.new.tag -->
- [ ] `task.new.tag` — 快速录入 → 新建标签；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-QUICK-01

### 补充交互

<!-- check:quick.textInput -->
- [ ] `quick.textInput` — 快速录入：输入并解析日期、时间、标签、优先级；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-QUICK-01
<!-- check:quick.project -->
- [ ] `quick.project` — 快速录入：选择清单；实现：已实现｜执行：未执行｜证据：A2-QUICK-01
<!-- check:quick.category -->
- [ ] `quick.category` — 快速录入：选择分类；实现：已实现｜执行：未执行｜证据：A2-QUICK-01
<!-- check:quick.clear -->
- [ ] `quick.clear` — 快速录入：清除 / 关闭 / 保留草稿；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-QUICK-01
<!-- check:quick.save -->
- [ ] `quick.save` — 快速录入：保存；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-QUICK-01

### 手势与返回

<!-- gesture:quick:sheet-drag -->
- [ ] `底部面板拖动、遮罩点击与取消落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-QUICK-01
<!-- gesture:quick:keyboard-inset -->
- [ ] `键盘弹起/收起时输入行可见、面板贴合与返回行为`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-QUICK-01
<!-- gesture:quick:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:search -->
## `search` · 原位搜索

- 呈现模型：`inlineSearch` — 保留所在分区、范围、查询、结果滚动与返回来源。
- 呈现检查点：`source`=原页面、筛选与查询；`settled`=切范围只更新结果，两个区段均可点；`returned`=保留原范围或返回实际来源
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；SearchInputAndScope
- 旧鸿蒙所有者：pages/Index.ets；QhInlineSearchBar
- Flutter 对应：lib/features/tasks/task_page.dart → 内联搜索；全局搜索单独核对
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-02
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:search.scope -->
- [ ] `search.scope` — 搜索框 → 当前范围／全部清单；呈现：`inlineSearch`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:search:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:manage -->
## `manage` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；WorkspaceManagementScreen
- 旧鸿蒙所有者：pages/Index.ets；TaskManagementPage
- Flutter 对应：lib/features/settings/management_page.dart → ProjectsPage（/projects）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:manage.create.project -->
- [ ] `manage.create.project` — 管理 → 新建清单；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- action:manage.edit.project -->
- [ ] `manage.edit.project` — 管理 → 编辑清单；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- action:manage.create.category -->
- [ ] `manage.create.category` — 管理 → 新建分类；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- action:manage.edit.category -->
- [ ] `manage.edit.category` — 管理 → 编辑分类；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- action:manage.create.tag -->
- [ ] `manage.create.tag` — 管理 → 新增标签；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- action:manage.edit.tag -->
- [ ] `manage.edit.tag` — 管理 → 重命名标签；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01

### 补充交互

<!-- check:manage.section.lists -->
- [ ] `manage.section.lists` — 管理页签：清单；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- check:manage.section.filters -->
- [ ] `manage.section.filters` — 管理页签：筛选器；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- check:manage.section.categories -->
- [ ] `manage.section.categories` — 管理页签：分类；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- check:manage.section.tags -->
- [ ] `manage.section.tags` — 管理页签：标签；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MANAGE-01
<!-- check:manage.project.archive -->
- [ ] `manage.project.archive` — 清单行：归档 / 恢复；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:manage.filter.create -->
- [ ] `manage.filter.create` — 筛选器：新建；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:manage.filter.edit -->
- [ ] `manage.filter.edit` — 筛选器：编辑；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:manage.filter.delete -->
- [ ] `manage.filter.delete` — 筛选器：删除并确认；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 手势与返回

<!-- gesture:manage:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:board -->
## `board` · 页面内部内容

- 呈现模型：`inline` — 由父页面持有选择；内部展开和滚动保留来源节点。
- 呈现检查点：`source`=父页面、选中项与滚动；`held`=可直接拖动时的中间位置；`settled`=更新后的内容和结果；`returned`=关闭或退出局部状态后恢复父页
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；ProjectBoard
- 旧鸿蒙所有者：pages/Index.ets；TaskBoardView
- Flutter 对应：lib/features/tasks/project_board.dart → ProjectBoard
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BOARD-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:board.move -->
- [ ] `board.move` — 看板 → 移动列；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BOARD-01
<!-- action:board.series -->
- [ ] `board.series` — 看板 → 移动重复任务；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 补充交互

<!-- check:board.column.choose -->
- [ ] `board.column.choose` — 任务卡：打开移动到列；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BOARD-01
<!-- check:board.column.apply -->
- [ ] `board.column.apply` — 移动到列：确认后更新列与撤销；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:board.column.cancel -->
- [ ] `board.column.cancel` — 移动到列：取消或系统返回；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 手势与返回

<!-- gesture:board:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:matrix -->
## `matrix` · 主分区

- 呈现模型：`mainTab` — 保留分区内容和滚动，仅一个选中项。
- 呈现检查点：`source`=原分区和滚动位置；`firstFrame`=单一选中态、正文即时切换；`restored`=切回来源保留位置
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；MatrixBoard
- 旧鸿蒙所有者：pages/Index.ets；MatrixView
- Flutter 对应：lib/features/matrix/matrix_page.dart → MatrixPage
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-MATRIX-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:matrix.openTask -->
- [ ] `matrix.openTask` — 矩阵 → 轻触卡片打开详情；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-MATRIX-01
<!-- action:matrix.search -->
- [ ] `matrix.search` — 矩阵 → 页头搜索；呈现：`inlineSearch`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:matrix.filter -->
- [ ] `matrix.filter` — 矩阵 → 筛选；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:matrix.addTask -->
- [ ] `matrix.addTask` — 矩阵 → 右下角 + 新建任务；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:matrix:drawer-edge-drag -->
- [ ] `侧栏边缘拖动：跟手 → 停住 → 反向 → 取消/提交`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DRAWER-01
<!-- gesture:matrix:task-long-press -->
- [ ] `长按任务打开快捷操作，松手后焦点与滚动保持`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- gesture:matrix:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:calendar -->
## `calendar` · 页面内部内容

- 呈现模型：`inline` — 由父页面持有选择；内部展开和滚动保留来源节点。
- 呈现检查点：`source`=父页面、选中项与滚动；`held`=可直接拖动时的中间位置；`settled`=更新后的内容和结果；`returned`=关闭或退出局部状态后恢复父页
- 旧 Android 所有者：main/java/com/qinghui/tasks/design/QhCalendarMonthPager.kt；QhCalendarMonthPage
- 旧鸿蒙所有者：components/CalendarMonthView.ets；QhCalendarMonthGrid
- Flutter 对应：lib/features/calendar/calendar_page.dart → CalendarPage 月视图
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:calendar.previous -->
- [ ] `calendar.previous` — 日历 → 上一个时间段；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- action:calendar.next -->
- [ ] `calendar.next` — 日历 → 下一个时间段；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- action:calendar.today -->
- [ ] `calendar.today` — 日历 → 回到今天；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- action:calendar.selectDate -->
- [ ] `calendar.selectDate` — 月历 → 轻触日期展开当天任务；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-01 仅对应旧构建）
<!-- action:calendar.openTask -->
- [ ] `calendar.openTask` — 月历当天任务 → 打开详情；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- action:calendar.completeTask -->
- [ ] `calendar.completeTask` — 月历当天任务 → 勾选完成；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- action:calendar.quickActions -->
- [ ] `calendar.quickActions` — 月历当天任务 → 长按快捷操作；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- action:calendar.addTask -->
- [ ] `calendar.addTask` — 月历当天任务 → 添加任务；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01

### 补充交互

<!-- check:calendar.mode.list -->
- [ ] `calendar.mode.list` — 日历视图：列表；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- check:calendar.mode.year -->
- [ ] `calendar.mode.year` — 日历视图：年；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- check:calendar.mode.month -->
- [ ] `calendar.mode.month` — 日历视图：月；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-01 仅对应旧构建）
<!-- check:calendar.mode.week -->
- [ ] `calendar.mode.week` — 日历视图：周；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- check:calendar.mode.threeDay -->
- [ ] `calendar.mode.threeDay` — 日历视图：3 日；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- check:calendar.mode.day -->
- [ ] `calendar.mode.day` — 日历视图：日；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- check:calendar.monthStyle.compact -->
- [ ] `calendar.monthStyle.compact` — 月历显示：简约月历；实现：已实现｜执行：未执行｜证据：A2-CAL-01
<!-- check:calendar.monthStyle.schedule -->
- [ ] `calendar.monthStyle.schedule` — 月历显示：日程月历；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-01 仅对应旧构建）
<!-- check:calendar.weekGrid -->
- [ ] `calendar.weekGrid` — 周显示：周网格；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- check:calendar.weekList -->
- [ ] `calendar.weekList` — 周显示：周列表；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- check:calendar.dayPanel.close -->
- [ ] `calendar.dayPanel.close` — 展开日期后：关闭当天面板 / 返回月历；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-01 仅对应旧构建）

### 手势与返回

<!-- gesture:calendar:drawer-edge-drag -->
- [ ] `侧栏边缘拖动：跟手 → 停住 → 反向 → 取消/提交`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DRAWER-01
<!-- gesture:calendar:month-swipe -->
- [ ] `月历横向滑动：停住、反向、取消、松手最多翻一月`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- gesture:calendar:month-expanded-hold -->
- [ ] `展开日期面板时按住、回拖与关闭后的锚点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- gesture:calendar:task-long-press -->
- [ ] `长按任务打开快捷操作，松手后焦点与滚动保持`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- gesture:calendar:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:timeline -->
## `timeline` · 页面内部内容

- 呈现模型：`inline` — 由父页面持有选择；内部展开和滚动保留来源节点。
- 呈现检查点：`source`=父页面、选中项与滚动；`held`=可直接拖动时的中间位置；`settled`=更新后的内容和结果；`returned`=关闭或退出局部状态后恢复父页
- 旧 Android 所有者：main/java/com/qinghui/tasks/CalendarPage.kt；QhCalendarAgenda
- 旧鸿蒙所有者：components/CalendarWorkspace.ets；QhCalendarAgenda
- Flutter 对应：lib/features/calendar/calendar_page.dart → 日/三日/周时间轴
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:calendar.blankSlot -->
- [ ] `calendar.blankSlot` — 日、三日和周时间轴 → 点击空档新建；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- action:calendar.slot -->
- [ ] `calendar.slot` — 日周时间轴 → 选择排期时段；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:calendar.overlap -->
- [ ] `calendar.overlap` — 排期 → 时段重叠确认；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:timeline:timeline-scroll -->
- [ ] `时间轴横向/纵向滚动、停住与边界`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:timeline:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:menu -->
## `menu` · 对象命令

- 呈现模型：`menu` — 按钮拥有锚点和焦点；依据动作和外观设置选锚定菜单或操作表。
- 呈现检查点：`source`=菜单对应记录与触发按钮；`firstFrame`=菜单的锚点与点按区域；`selected`=只作用于所选记录；`returned`=关闭后焦点和原选择
- 旧 Android 所有者：main/java/com/qinghui/tasks/TaskPage.kt；TaskOverflowMenu
- 旧鸿蒙所有者：components/TaskPageHeader.ets；QhMenu
- Flutter 对应：lib/features/tasks/task_page.dart → PopupMenuButton
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:menu.multiSelect -->
- [ ] `menu.multiSelect` — 清单更多操作 → 多选任务；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:menu.filter -->
- [ ] `menu.filter` — 清单更多操作 → 筛选／编辑筛选器；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:menu.templates -->
- [ ] `menu.templates` — 清单更多操作 → 清单模板；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- action:menu.saveTemplate -->
- [ ] `menu.saveTemplate` — 清单更多操作 → 保存为模板；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01
<!-- action:menu.sort -->
- [ ] `menu.sort` — 清单更多操作 → 排序方式；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WORK-01

### 手势与返回

<!-- gesture:menu:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:todaymenu -->
## `todaymenu` · 对象命令

- 呈现模型：`menu` — 按钮拥有锚点和焦点；依据动作和外观设置选锚定菜单或操作表。
- 呈现检查点：`source`=菜单对应记录与触发按钮；`firstFrame`=菜单的锚点与点按区域；`selected`=只作用于所选记录；`returned`=关闭后焦点和原选择
- 旧 Android 所有者：main/java/com/qinghui/tasks/TaskPage.kt；TaskOverflowMenu
- 旧鸿蒙所有者：components/TaskPageHeader.ets；QhMenu
- Flutter 对应：lib/features/tasks/task_page.dart → 今天页头更多操作
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:todaymenu.weeklyReview -->
- [ ] `todaymenu.weeklyReview` — 今天更多操作 → 每周回顾；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-01
<!-- action:todaymenu.multiSelect -->
- [ ] `todaymenu.multiSelect` — 今天更多操作 → 多选任务；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:todaymenu:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:calmenu -->
## `calmenu` · 对象命令

- 呈现模型：`menu` — 按钮拥有锚点和焦点；依据动作和外观设置选锚定菜单或操作表。
- 呈现检查点：`source`=菜单对应记录与触发按钮；`firstFrame`=菜单的锚点与点按区域；`selected`=只作用于所选记录；`returned`=关闭后焦点和原选择
- 旧 Android 所有者：main/java/com/qinghui/tasks/design/QhCalendarPageHeader.kt；QhCalendarOverflowMenu
- 旧鸿蒙所有者：components/QhCalendarHeader.ets；QhMenu
- Flutter 对应：lib/features/calendar/calendar_page.dart → _CalendarOverflowMenu
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:calmenu.today -->
- [ ] `calmenu.today` — 日历更多操作 → 回到今天；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A2-CAL-01
<!-- action:calmenu.pickDate -->
- [ ] `calmenu.pickDate` — 日历更多操作 → 选择日期；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A2-CAL-01
<!-- action:calmenu.search -->
- [ ] `calmenu.search` — 日历更多操作 → 搜索任务；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A2-CAL-01
<!-- action:calmenu.filter -->
- [ ] `calmenu.filter` — 日历更多操作 → 筛选；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A2-CAL-01
<!-- action:calmenu.display -->
- [ ] `calmenu.display` — 日历更多操作 → 视图与显示；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-01 仅对应旧构建）

### 手势与返回

<!-- gesture:calmenu:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:caldisplay -->
## `caldisplay` · 对象命令

- 呈现模型：`menu` — 按钮拥有锚点和焦点；依据动作和外观设置选锚定菜单或操作表。
- 呈现检查点：`source`=菜单对应记录与触发按钮；`firstFrame`=菜单的锚点与点按区域；`selected`=只作用于所选记录；`returned`=关闭后焦点和原选择
- 旧 Android 所有者：main/java/com/qinghui/tasks/design/QhCalendarPageHeader.kt；QhCalendarOverflowMenu
- 旧鸿蒙所有者：components/QhCalendarHeader.ets；QhMenu
- Flutter 对应：lib/features/calendar/calendar_page.dart → _CalendarOverflowMenu
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:caldisplay.views -->
- [ ] `caldisplay.views` — 视图与显示 → 日／三日／周／月视图；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- action:caldisplay.monthStyle -->
- [ ] `caldisplay.monthStyle` — 视图与显示 → 简约／日程月历；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A2-CAL-01
<!-- action:caldisplay.weekGrid -->
- [ ] `caldisplay.weekGrid` — 视图与显示 → 周网格；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）
<!-- action:caldisplay.weekList -->
- [ ] `caldisplay.weekList` — 视图与显示 → 周列表；呈现：`menu`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-CAL-02 仅对应旧构建）

### 手势与返回

<!-- gesture:caldisplay:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:filter -->
## `filter` · 上下文表单

- 呈现模型：`inputSheet` — 一层底部表单持有草稿，取消恢复来源，提交成功一次。
- 呈现检查点：`source`=业务草稿与实际来源；`entering`=遮罩位置和面板初始运动；`keyboard`=可见输入行与面板位置；`applied`=应用结果已回到父草稿；`returned`=子层逐层返回，取消保留原值
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；CalendarFilterSheet
- 旧鸿蒙所有者：pages/Index.ets；ContextFilterSheet
- Flutter 对应：lib/features/calendar/calendar_page.dart 筛选 sheet；任务筛选 sheet 待核对
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-FILTER-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.filter -->
- [ ] `task.filter` — 任务筛选；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:calendar.filter -->
- [ ] `calendar.filter` — 日历与矩阵筛选；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-FILTER-01

### 补充交互

<!-- check:filter.basic -->
- [ ] `filter.basic` — 筛选：日期、分类、清单、标签、优先级组合；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-FILTER-01
<!-- check:filter.clear -->
- [ ] `filter.clear` — 筛选：清除条件；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-FILTER-01
<!-- check:filter.apply -->
- [ ] `filter.apply` — 筛选：应用并回到父页面；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-FILTER-01

### 手势与返回

<!-- gesture:filter:sheet-drag -->
- [ ] `底部面板拖动、遮罩点击与取消落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-FILTER-01
<!-- gesture:filter:keyboard-inset -->
- [ ] `键盘弹起/收起时输入行可见、面板贴合与返回行为`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:filter:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:appearance -->
## `appearance` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/SettingsShellHost.kt；AppearanceSettingsScreen
- 旧鸿蒙所有者：pages/Index.ets；AppearancePage
- Flutter 对应：lib/features/settings/settings_options_pages.dart → AppearancePage（/appearance）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-APPEARANCE-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:settings.appearance.accent -->
- [ ] `settings.appearance.accent` — 外观 → 页面与控件 → 强调色；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:appearance.theme -->
- [ ] `appearance.theme` — 外观 → 显示模式；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-APPEARANCE-01 仅对应旧构建）
<!-- action:appearance.textSize -->
- [ ] `appearance.textSize` — 外观 → 字体大小；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A2-APPEARANCE-01
<!-- action:appearance.palette -->
- [ ] `appearance.palette` — 外观 → 品牌配色；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A2-APPEARANCE-01
<!-- action:appearance.dynamicColor -->
- [ ] `appearance.dynamicColor` — 外观 → 动态取色；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A2-APPEARANCE-01

### 补充交互

<!-- check:appearance.pageControls -->
- [ ] `appearance.pageControls` — 自定义：页面与控件；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:appearance.preview -->
- [ ] `appearance.preview` — 预览草稿；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:appearance.apply -->
- [ ] `appearance.apply` — 应用外观；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:appearance.reset -->
- [ ] `appearance.reset` — 恢复布局默认；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:appearance.rules -->
- [ ] `appearance.rules` — 主题规则：导入 / 导出 / 复制 / 超限错误；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:appearance:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:plan -->
## `plan` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/PlanningScreensHost.kt；DayPlanScreen
- 旧鸿蒙所有者：pages/Index.ets；DayPlanPage
- Flutter 对应：lib/features/planning/day_plan_page.dart → DayPlanPage（/day-plan）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-PLAN-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:plan.date -->
- [ ] `plan.date` — 安排今天 → 选择重复实例日；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 补充交互

<!-- check:plan.search -->
- [ ] `plan.search` — 安排今天：搜索任务或清单；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-PLAN-01
<!-- check:plan.move -->
- [ ] `plan.move` — 安排今天：上移 / 下移 / 移除；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:plan.save -->
- [ ] `plan.save` — 安排今天：保存并返回今天；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 手势与返回

<!-- gesture:plan:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:review -->
## `review` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/PlanningScreensHost.kt；WeeklyReviewScreen
- 旧鸿蒙所有者：pages/Index.ets；WeeklyReviewPage
- Flutter 对应：lib/features/review/weekly_review_page.dart → WeeklyReviewPage（/weekly-review）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-REVIEW-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:review.date -->
- [ ] `review.date` — 每周回顾 → 改期；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 补充交互

<!-- check:review.shift -->
- [ ] `review.shift` — 每周回顾：上一周 / 下一周 / 回到本周；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-REVIEW-01
<!-- check:review.openTask -->
- [ ] `review.openTask` — 每周回顾：打开任务；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 手势与返回

<!-- gesture:review:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:templates -->
## `templates` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/PlanningScreensHost.kt；ListTemplateHost
- 旧鸿蒙所有者：pages/Index.ets；ListTemplatesPage
- Flutter 对应：lib/features/templates/list_templates_page.dart（/templates）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TEMPLATES-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:template.browse -->
- [ ] `template.browse` — 清单菜单 → 模板库；呈现：`childPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TEMPLATES-01
<!-- action:template.save -->
- [ ] `template.save` — 清单菜单 → 保存为模板；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- action:template.apply -->
- [ ] `template.apply` — 模板库 → 套用并填写目标清单；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 补充交互

<!-- check:templates.apply.confirm -->
- [ ] `templates.apply.confirm` — 模板库：填写新清单名与基准日并创建；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:templates.cancel -->
- [ ] `templates.cancel` — 模板库：取消保存 / 取消套用；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 手势与返回

<!-- gesture:templates:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:archive -->
## `archive` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；CompletedTasksArchiveScreen
- 旧鸿蒙所有者：pages/Index.ets；CompletedArchivePage
- Flutter 对应：lib/features/tasks/completed_archive_page.dart → CompletedArchivePage（/completed）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-ARCHIVE-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.archive.quickActions -->
- [ ] `task.archive.quickActions` — 已完成归档 → 长按快捷操作；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:archive.openTask -->
- [ ] `archive.openTask` — 已完成 → 轻触任务打开详情；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:archive.completeTask -->
- [ ] `archive.completeTask` — 已完成 → 取消完成并回到任务页；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 补充交互

<!-- check:archive.quick.edit -->
- [ ] `archive.quick.edit` — 已完成长按：编辑任务；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:archive.quick.restore -->
- [ ] `archive.quick.restore` — 已完成长按：恢复未完成；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:archive.quick.delete -->
- [ ] `archive.quick.delete` — 已完成长按：删除；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:archive:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:trash -->
## `trash` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/PlanningScreensHost.kt；RecentlyDeletedScreen
- 旧鸿蒙所有者：pages/Index.ets；RecentlyDeletedPage
- Flutter 对应：lib/features/settings/trash_page.dart → TrashPage（/trash）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TRASH-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:trash.chooseDestination -->
- [ ] `trash.chooseDestination` — 最近删除 → 原清单失效 → 选择目标和返回；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:trash.delete -->
- [ ] `trash.delete` — 最近删除 → 删除 → 确认 → 撤销；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TRASH-01
<!-- action:trash.batchDelete -->
- [ ] `trash.batchDelete` — 最近删除 → 多选 → 全选 → 批量删除 → 撤销；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:trash.restore -->
- [ ] `trash.restore` — 最近删除 → 恢复任务；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TRASH-01

### 补充交互

<!-- check:trash.selection.enter -->
- [ ] `trash.selection.enter` — 最近删除：进入多选；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:trash.selection.exit -->
- [ ] `trash.selection.exit` — 最近删除：退出多选 / 系统返回；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:trash.selection.selectAll -->
- [ ] `trash.selection.selectAll` — 最近删除：全选 / 取消全选；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:trash.undo -->
- [ ] `trash.undo` — 最近删除：删除后撤销；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:trash.showMore -->
- [ ] `trash.showMore` — 最近删除：显示更多；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:trash:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:settings -->
## `settings` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；SettingsHome
- 旧鸿蒙所有者：pages/Index.ets；QhSettingsHome
- Flutter 对应：lib/features/settings/settings_home_page.dart → SettingsHomePage
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:settings.openAppearance -->
- [ ] `settings.openAppearance` — 设置 → 外观；呈现：`childPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
<!-- action:settings.openMainTabs -->
- [ ] `settings.openMainTabs` — 设置 → 底栏页面；呈现：`childPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
<!-- action:settings.openCalendarDisplay -->
- [ ] `settings.openCalendarDisplay` — 设置 → 日历显示；呈现：`childPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
<!-- action:settings.openCompletedOptions -->
- [ ] `settings.openCompletedOptions` — 设置 → 已完成选项；呈现：`childPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
<!-- action:settings.openRecentlyDeletedOptions -->
- [ ] `settings.openRecentlyDeletedOptions` — 设置 → 最近删除选项；呈现：`childPage`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
<!-- action:settings.openExternal -->
- [ ] `settings.openExternal` — 设置 → 外部日历；呈现：`childPage`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A2-SETTINGS-01（需服务端会话）
<!-- action:settings.openAccount -->
- [ ] `settings.openAccount` — 设置 → 账号与服务器；呈现：`formDialog`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A2-SETTINGS-01（账号表单位于同步与备份页，服务端流程未执行）
<!-- action:settings.openSync -->
- [ ] `settings.openSync` — 设置 → 同步与备份；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
<!-- action:settings.openAbout -->
- [ ] `settings.openAbout` — 设置 → 关于；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）

### 补充交互

<!-- check:settings.identity -->
- [ ] `settings.identity` — 设置页身份行：打开账号与服务器；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
<!-- check:settings.group.preferences -->
- [ ] `settings.group.preferences` — 偏好设置分组：外观 / 底栏页面 / 月视图显示 / 已完成任务 / 最近删除；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
<!-- check:settings.group.account -->
- [ ] `settings.group.account` — 账号与数据分组：同步与备份 / 外部日历订阅 / 关于清辉清单；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）

### 手势与返回

<!-- gesture:settings:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:sync -->
## `sync` · 居中表单

- 呈现模型：`formDialog` — 从当前来源打开；保存提交既有草稿，取消或返回回到来源。
- 呈现检查点：`source`=触发动作和已有值；`firstFrame`=正文与动作区一次出现；`waiting`=慢响应或保存中所见；`applied`=同一次提交只执行一次；`returned`=取消或返回原入口
- 旧 Android 所有者：main/java/com/qinghui/tasks/SettingsShellHost.kt；QhSyncSettings
- 旧鸿蒙所有者：pages/Index.ets；SyncSettingsPage
- Flutter 对应：lib/features/settings/sync_page.dart → SyncPage（/sync）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对）；A2-SETTINGS-01（已核对登录表单与个人备份入口；服务端流程未执行）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:settings.sync -->
- [ ] `settings.sync` — 设置 → 同步与备份；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）

### 补充交互

<!-- check:sync.backup.export -->
- [ ] `sync.backup.export` — 本地备份：导出 JSON；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:sync.backup.import -->
- [ ] `sync.backup.import` — 本地备份：导入 JSON；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-BACKUP-01 仅对应旧构建）
<!-- check:sync.backup.importCancel -->
- [ ] `sync.backup.importCancel` — 本地备份：文件选择取消 / 确认取消；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:sync.backup.invalid -->
- [ ] `sync.backup.invalid` — 本地备份：无效或损坏文件错误；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:sync.backup.oversize -->
- [ ] `sync.backup.oversize` — 本地备份：超大文件拒绝；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:sync.backup.duplicate -->
- [ ] `sync.backup.duplicate` — 本地备份：相同 ID 重复导入跳过；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:sync.backup.rollback -->
- [ ] `sync.backup.rollback` — 本地备份：导入失败整事务回滚；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 手势与返回

<!-- gesture:sync:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:account -->
## `account` · 居中表单

- 呈现模型：`formDialog` — 从当前来源打开；保存提交既有草稿，取消或返回回到来源。
- 呈现检查点：`source`=触发动作和已有值；`firstFrame`=正文与动作区一次出现；`waiting`=慢响应或保存中所见；`applied`=同一次提交只执行一次；`returned`=取消或返回原入口
- 旧 Android 所有者：main/java/com/qinghui/tasks/SettingsShellHost.kt；QhSyncServerSettings
- 旧鸿蒙所有者：pages/Index.ets；SyncSettingsPage
- Flutter 对应：lib/features/settings/sync_page.dart（账号与服务器需和旧端逐项核对）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SYNC-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:settings.account -->
- [ ] `settings.account` — 设置 → 清辉服务器；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SYNC-01
<!-- action:account.firstLoginMerge -->
- [ ] `account.firstLoginMerge` — 清辉服务器 → 登录后选择本机任务处理方式；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:account.switchConfirm -->
- [ ] `account.switchConfirm` — 清辉服务器 → 切换账号前确认；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:account.logoutConfirm -->
- [ ] `account.logoutConfirm` — 清辉服务器 → 退出前确认；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:account.offlineLogout -->
- [ ] `account.offlineLogout` — 清辉服务器 → 旧服务器不可用时退出；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:account.offlineSwitch -->
- [ ] `account.offlineSwitch` — 清辉服务器 → 旧服务器不可用时切换账号；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 补充交互

<!-- check:account.login -->
- [ ] `account.login` — 登录已有账号；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SYNC-01
<!-- check:account.register -->
- [ ] `account.register` — 注册首个账号；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SYNC-01
<!-- check:account.passwordVisibility -->
- [ ] `account.passwordVisibility` — 密码显示 / 隐藏；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SYNC-01

### 手势与返回

<!-- gesture:account:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:backup -->
## `backup` · 居中表单

- 呈现模型：`formDialog` — 从当前来源打开；保存提交既有草稿，取消或返回回到来源。
- 呈现检查点：`source`=触发动作和已有值；`firstFrame`=正文与动作区一次出现；`waiting`=慢响应或保存中所见；`applied`=同一次提交只执行一次；`returned`=取消或返回原入口
- 旧 Android 所有者：main/java/com/qinghui/tasks/SettingsShellHost.kt；QhS3Settings
- 旧鸿蒙所有者：pages/SyncSettingsPage.ets；S3SettingsPage
- Flutter 对应：lib/features/settings/backup_page.dart（本地备份）；S3 页面未实现
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-BACKUP-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:settings.s3 -->
- [ ] `settings.s3` — 设置 → S3 存储；呈现：`formDialog`；实现：暂缓｜执行：暂缓｜证据：ADR 0005

### 补充交互

<!-- check:backup.local.export -->
- [ ] `backup.local.export` — 独立 /backup 页：导出备份；实现：已实现｜执行：未执行｜证据：A2-BACKUP-01
<!-- check:backup.local.import -->
- [ ] `backup.local.import` — 独立 /backup 页：导入备份；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-BACKUP-01 仅对应旧构建）
<!-- check:backup.local.cancel -->
- [ ] `backup.local.cancel` — 独立 /backup 页：取消导出或导入；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:backup.local.invalid -->
- [ ] `backup.local.invalid` — 独立 /backup 页：无效/损坏/超大文件错误；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- check:backup.local.duplicate -->
- [ ] `backup.local.duplicate` — 独立 /backup 页：重复导入及数据空间轮换；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 手势与返回

<!-- gesture:backup:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:conflict -->
## `conflict` · 选择与确认

- 呈现模型：`choiceDialog` — 一个模态宿主负责遮罩、焦点、返回和单次确认。
- 呈现检查点：`source`=初始确认目标或选择值；`firstFrame`=标题与可执行动作；`applied`=单次确认的结果；`returned`=取消或系统返回保持旧值
- 旧 Android 所有者：main/java/com/qinghui/tasks/SettingsShellHost.kt；QhSyncConflictDialog
- 旧鸿蒙所有者：pages/SyncSettingsPage.ets；QhFormHost
- Flutter 对应：lib/features/settings/sync_page.dart → 冲突列表与处理弹窗
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CONFLICT-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:settings.conflicts -->
- [ ] `settings.conflicts` — 设置 → 同步冲突；呈现：`choiceDialog`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）

### 手势与返回

<!-- gesture:conflict:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:external -->
## `external` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/ExternalCalendarPageHost.kt；ExternalCalendarScreen
- 旧鸿蒙所有者：pages/Index.ets；ExternalCalendarPage
- Flutter 对应：lib/features/calendar/external_calendars_page.dart
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EXTERNAL-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:external.editColor -->
- [ ] `external.editColor` — 外部日历 → 编辑来源颜色；呈现：`choiceDialog`；实现：未实现｜执行：阻塞｜证据：A-SOURCE-01

### 补充交互

<!-- check:external.refresh -->
- [ ] `external.refresh` — 外部日历页：手动刷新；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）
<!-- check:external.toggle -->
- [ ] `external.toggle` — 订阅卡：启停只读订阅；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）
<!-- check:external.delete -->
- [ ] `external.delete` — 订阅卡：删除并确认；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）

### 手势与返回

<!-- gesture:external:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:agenda -->
## `agenda` · 页面内部内容

- 呈现模型：`inline` — 由父页面持有选择；内部展开和滚动保留来源节点。
- 呈现检查点：`source`=父页面、选中项与滚动；`held`=可直接拖动时的中间位置；`settled`=更新后的内容和结果；`returned`=关闭或退出局部状态后恢复父页
- 旧 Android 所有者：main/java/com/qinghui/tasks/CalendarPage.kt；QhTaskRow
- 旧鸿蒙所有者：components/CalendarWorkspace.ets；QhCalendarListView
- Flutter 对应：lib/features/calendar/calendar_page.dart → 日程列表模式
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-AGENDA-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:agenda.openTask -->
- [ ] `agenda.openTask` — 日程列表 → 打开任务；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-AGENDA-01
<!-- action:agenda.completeTask -->
- [ ] `agenda.completeTask` — 日程列表 → 勾选完成；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-AGENDA-01
<!-- action:agenda.quickActions -->
- [ ] `agenda.quickActions` — 日程列表 → 长按快捷操作；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-AGENDA-01
<!-- action:agenda.addTask -->
- [ ] `agenda.addTask` — 日程时间轴 → 空白时段添加任务；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-AGENDA-01

### 补充交互

<!-- check:agenda.quick.edit -->
- [ ] `agenda.quick.edit` — 日程长按：编辑任务；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-AGENDA-01
<!-- check:agenda.quick.pin -->
- [ ] `agenda.quick.pin` — 日程长按：置顶 / 取消置顶；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-AGENDA-01
<!-- check:agenda.quick.skip -->
- [ ] `agenda.quick.skip` — 日程长按：跳过本次；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- check:agenda.quick.delete -->
- [ ] `agenda.quick.delete` — 日程长按：删除；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-AGENDA-01

### 手势与返回

<!-- gesture:agenda:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:year -->
## `year` · 页面内部内容

- 呈现模型：`inline` — 由父页面持有选择；内部展开和滚动保留来源节点。
- 呈现检查点：`source`=父页面、选中项与滚动；`held`=可直接拖动时的中间位置；`settled`=更新后的内容和结果；`returned`=关闭或退出局部状态后恢复父页
- 旧 Android 所有者：main/java/com/qinghui/tasks/CalendarPage.kt；QhCalendarYearView
- 旧鸿蒙所有者：components/CalendarWorkspace.ets；QhCalendarYearView
- Flutter 对应：lib/features/calendar/calendar_page.dart → 年视图
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-YEAR-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:year.selectMonth -->
- [ ] `year.selectMonth` — 年历 → 轻触月份回到月历；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-YEAR-01

### 手势与返回

<!-- gesture:year:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:drawer -->
## `drawer` · 侧栏

- 呈现模型：`drawer` — 一个进度驱动内容与遮罩，拖动可暂停和反向。
- 呈现检查点：`source`=原任务主页；`held`=侧栏、正文和遮罩同进度；`cancelled`=回拖取消位置；`settled`=点范围后的主页；`returned`=系统返回正确层级
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；DrawerNavigationHost
- 旧鸿蒙所有者：pages/Index.ets；TaskDrawer
- Flutter 对应：lib/app/app_shell.dart → _QinghuiDrawer
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-DRAWER-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:drawer.open -->
- [ ] `drawer.open` — 任务页／日历／矩阵页头 → 打开侧栏；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-DRAWER-01 仅对应旧构建）
<!-- action:drawer.systemViews -->
- [ ] `drawer.systemViews` — 侧栏 → 收集箱、今天、未来 7 天；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-DRAWER-01 仅对应旧构建）
<!-- action:drawer.all -->
- [ ] `drawer.all` — 侧栏 → 所有任务；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- action:drawer.category -->
- [ ] `drawer.category` — 侧栏 → 分类快捷入口；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- action:drawer.project -->
- [ ] `drawer.project` — 侧栏 → 我的清单；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- action:drawer.filter -->
- [ ] `drawer.filter` — 侧栏 → 我的筛选器；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- action:drawer.completed -->
- [ ] `drawer.completed` — 侧栏 → 已完成；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- action:drawer.trash -->
- [ ] `drawer.trash` — 侧栏 → 最近删除；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- action:drawer.settings -->
- [ ] `drawer.settings` — 侧栏 → 设置；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- action:drawer.management -->
- [ ] `drawer.management` — 侧栏 → 管理；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- action:drawer.search -->
- [ ] `drawer.search` — 侧栏 → 搜索任务；呈现：`drawer`；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01

### 补充交互

<!-- check:drawer.system.today -->
- [ ] `drawer.system.today` — 侧栏系统入口：今天；实现：已实现｜执行：未执行｜证据：A2-DRAWER-01
<!-- check:drawer.system.inbox -->
- [ ] `drawer.system.inbox` — 侧栏系统入口：收集箱；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-DRAWER-01 仅对应旧构建）
<!-- check:drawer.system.upcoming -->
- [ ] `drawer.system.upcoming` — 侧栏系统入口：未来 7 天；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-DRAWER-01 仅对应旧构建）
<!-- check:drawer.folder.collapse -->
- [ ] `drawer.folder.collapse` — 侧栏文件夹：折叠 / 展开；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

### 手势与返回

<!-- gesture:drawer:drawer-edge-drag -->
- [ ] `侧栏边缘拖动：跟手 → 停住 → 反向 → 取消/提交`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对）；A2-DRAWER-01（已验证 30–47 dp 边缘拖动打开；停住与反向帧未采证）
<!-- gesture:drawer:drawer-cancel -->
- [ ] `侧栏反向拖回取消与松手落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对）；A2-DRAWER-01（未完成回拖取消中途帧采证）
<!-- gesture:drawer:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-DRAWER-01 仅对应旧构建）

<!-- scene:date -->
## `date` · 选择与确认

- 呈现模型：`choiceDialog` — 一个模态宿主负责遮罩、焦点、返回和单次确认。
- 呈现检查点：`source`=初始确认目标或选择值；`firstFrame`=标题与可执行动作；`applied`=单次确认的结果；`returned`=取消或系统返回保持旧值
- 旧 Android 所有者：main/java/com/qinghui/tasks/QuickDateTimeSheet.kt；QhDatePickerDialog
- 旧鸿蒙所有者：components/QuickAddDateTimeSheet.ets；QhDatePickerDialog
- Flutter 对应：任务编辑/计划页使用 showDatePicker
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DATE-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:schedule.date -->
- [ ] `schedule.date` — 排期 → 选择日期；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DATE-01

### 手势与返回

<!-- gesture:date:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:time -->
## `time` · 选择与确认

- 呈现模型：`choiceDialog` — 一个模态宿主负责遮罩、焦点、返回和单次确认。
- 呈现检查点：`source`=初始确认目标或选择值；`firstFrame`=标题与可执行动作；`applied`=单次确认的结果；`returned`=取消或系统返回保持旧值
- 旧 Android 所有者：main/java/com/qinghui/tasks/QuickDateTimeSheet.kt；QhTimePickerDialog
- 旧鸿蒙所有者：components/QuickAddDateTimeSheet.ets；QhTimePickerDialog
- Flutter 对应：任务编辑/排期补丁调用 showTimePicker
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TIME-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:schedule.time -->
- [ ] `schedule.time` — 排期 → 选择时间；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TIME-01

### 手势与返回

<!-- gesture:time:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:repeat -->
## `repeat` · 上下文表单

- 呈现模型：`inputSheet` — 一层底部表单持有草稿，取消恢复来源，提交成功一次。
- 呈现检查点：`source`=业务草稿与实际来源；`entering`=遮罩位置和面板初始运动；`keyboard`=可见输入行与面板位置；`applied`=应用结果已回到父草稿；`returned`=子层逐层返回，取消保留原值
- 旧 Android 所有者：main/java/com/qinghui/tasks/QuickDateTimeSheet.kt；RepeatSettingsSheet
- 旧鸿蒙所有者：components/QuickAddDateTimeSheet.ets；RepeatSettingsSheet
- Flutter 对应：lib/features/tasks/task_editor_sheet.dart 与排期面板
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-REPEAT-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:date.repeat -->
- [ ] `date.repeat` — 日期面板 → 重复；呈现：`inputSheet`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-REPEAT-01

### 手势与返回

<!-- gesture:repeat:sheet-drag -->
- [ ] `底部面板拖动、遮罩点击与取消落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- gesture:repeat:keyboard-inset -->
- [ ] `键盘弹起/收起时输入行可见、面板贴合与返回行为`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- gesture:repeat:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:confirm -->
## `confirm` · 选择与确认

- 呈现模型：`choiceDialog` — 一个模态宿主负责遮罩、焦点、返回和单次确认。
- 呈现检查点：`source`=初始确认目标或选择值；`firstFrame`=标题与可执行动作；`applied`=单次确认的结果；`returned`=取消或系统返回保持旧值
- 旧 Android 所有者：main/java/com/qinghui/tasks/QhTaskEditor.kt；AlertDialog
- 旧鸿蒙所有者：pages/TaskEditorPage.ets；QhDialog
- Flutter 对应：任务编辑/回收站等页面内的 AlertDialog
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.delete.confirm -->
- [ ] `task.delete.confirm` — 任务编辑 → 删除任务／跳过本次 → 确认；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01

### 手势与返回

<!-- gesture:confirm:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:controls -->
## `controls` · 组件演示

- 呈现模型：`gallery` — 固定样例用于检查视觉状态。
- 呈现检查点：`source`=演示入口；`settled`=组件默认、选中及禁用状态
- 旧 Android 所有者：debug/java/com/qinghui/tasks/QhGalleryActivity.kt；QhButton
- 旧鸿蒙所有者：pages/Gallery.ets；QhButton
- Flutter 对应：无 Gallery 路由（未见 lib/app/router.dart 对应入口）
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：未实现｜执行：阻塞｜证据：A-CONTROLS-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

- 注册表未登记该场景的可操作动作；仍须检查补充交互和可见控件。

### 补充交互

<!-- check:controls.themeToggle -->
- [ ] `controls.themeToggle` — Gallery：切换浅色 / 深色；实现：未实现｜执行：阻塞｜证据：A-SOURCE-01
<!-- check:controls.paletteToggle -->
- [ ] `controls.paletteToggle` — Gallery：切换品牌配色；实现：未实现｜执行：阻塞｜证据：A-SOURCE-01
<!-- check:controls.datePicker -->
- [ ] `controls.datePicker` — Gallery：打开日期选择器；实现：未实现｜执行：阻塞｜证据：A-SOURCE-01
<!-- check:controls.timePicker -->
- [ ] `controls.timePicker` — Gallery：打开时间选择器；实现：未实现｜执行：阻塞｜证据：A-SOURCE-01
<!-- check:controls.deleteDialog -->
- [ ] `controls.deleteDialog` — Gallery：打开删除确认弹窗；实现：未实现｜执行：阻塞｜证据：A-SOURCE-01

### 手势与返回

- 本场景无独立页面内手势；仍核对系统入口和返回约定。

<!-- scene:widget -->
## `widget` · 桌面卡片

- 呈现模型：`systemWidget` — 使用系统卡片生命周期，通过产品入口落到对应任务。
- 呈现检查点：`source`=系统卡片入口与对象；`settled`=已到达对应任务或快速录入；`returned`=按平台返回约定结束
- 旧 Android 所有者：main/AndroidManifest.xml；.TodayTasksWidgetProvider
- 旧鸿蒙所有者：../resources/base/profile/form_config.json；./ets/widgets/TodayTasksCard.ets
- Flutter 对应：android/app/src/main/kotlin/com/qinghui/tasks/flutter/QinghuiWidget.kt、QuickAddWidget.kt
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WIDGET-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:widget.openToday -->
- [ ] `widget.openToday` — 今天小组件 → 打开今天；呈现：`systemWidget`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WIDGET-01
<!-- action:widget.quickAdd -->
- [ ] `widget.quickAdd` — 今天小组件 → 快速录入；呈现：`systemWidget`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WIDGET-01
<!-- action:widget.openTask -->
- [ ] `widget.openTask` — 今天小组件 → 打开任务；呈现：`systemWidget`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WIDGET-01

### 补充交互

<!-- check:widget.today.taskComplete -->
- [ ] `widget.today.taskComplete` — 今日卡：勾选完成任务并刷新计数；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- check:widget.today.empty -->
- [ ] `widget.today.empty` — 今日卡：空态与长标题截断；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）

### 手势与返回

<!-- gesture:widget:widget-resize -->
- [ ] `桌面卡片缩放到最小/常用/最大尺寸后的布局`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）

<!-- scene:weekWidget -->
## `weekWidget` · 桌面卡片

- 呈现模型：`systemWidget` — 使用系统卡片生命周期，通过产品入口落到对应任务。
- 呈现检查点：`source`=系统卡片入口与对象；`settled`=已到达对应任务或快速录入；`returned`=按平台返回约定结束
- 旧 Android 所有者：main/AndroidManifest.xml；.WeekCalendarWidgetProvider
- 旧鸿蒙所有者：../resources/base/profile/form_config.json；week_calendar
- Flutter 对应：android/app/src/main/kotlin/com/qinghui/tasks/flutter/WeekCalendarWidget.kt
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WIDGET-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:weekWidget.openCalendar -->
- [ ] `weekWidget.openCalendar` — 周历小组件 → 打开日历；呈现：`systemWidget`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WIDGET-01
<!-- action:weekWidget.quickAdd -->
- [ ] `weekWidget.quickAdd` — 周历小组件 → 快速录入；呈现：`systemWidget`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-WIDGET-01

### 补充交互

<!-- check:weekWidget.openDay -->
- [ ] `weekWidget.openDay` — 周历卡：点击日期打开对应日视图；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- check:weekWidget.openTask -->
- [ ] `weekWidget.openTask` — 周历卡：点击任务打开详情；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- check:weekWidget.overflow -->
- [ ] `weekWidget.overflow` — 周历卡：超过上限显示 +N / 更多；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）

### 手势与返回

<!-- gesture:weekWidget:widget-resize -->
- [ ] `桌面卡片缩放到最小/常用/最大尺寸后的布局`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）

<!-- scene:externalEvent -->
## `externalEvent` · 只读详情

- 呈现模型：`readDialog` — 各来源交给同一个宿主展示，保留全文与来源；关闭回到原记录。
- 呈现检查点：`source`=从两个真实入口打开同一对象；`firstFrame`=来源及完整正文；`settled`=长正文可读到末尾；`returned`=关闭回原查询、列表或日期
- 旧 Android 所有者：main/java/com/qinghui/tasks/ExternalCalendarPageHost.kt；ExternalEventDetailDialog
- 旧鸿蒙所有者：pages/Index.ets；QhExternalEventDialog
- Flutter 对应：lib/features/calendar/calendar_page.dart → 外部日程只读详情
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EXTERNAL-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:external.read -->
- [ ] `external.read` — 日历与搜索 → 只读订阅日程全文；呈现：`readDialog`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）

### 手势与返回

<!-- gesture:externalEvent:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:subscriptionCreate -->
## `subscriptionCreate` · 居中表单

- 呈现模型：`formDialog` — 从当前来源打开；保存提交既有草稿，取消或返回回到来源。
- 呈现检查点：`source`=触发动作和已有值；`firstFrame`=正文与动作区一次出现；`waiting`=慢响应或保存中所见；`applied`=同一次提交只执行一次；`returned`=取消或返回原入口
- 旧 Android 所有者：main/java/com/qinghui/tasks/ExternalCalendarScreen.kt；AddExternalCalendarDialog
- 旧鸿蒙所有者：pages/ExternalCalendarPage.ets；ExternalCalendarCreateDialog
- Flutter 对应：lib/features/calendar/external_calendars_page.dart → 表单区
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EXTERNAL-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:external.create -->
- [ ] `external.create` — 订阅 → 添加外部日历；呈现：`formDialog`；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）

### 手势与返回

<!-- gesture:subscriptionCreate:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:tags -->
## `tags` · 选择与确认

- 呈现模型：`choiceDialog` — 一个模态宿主负责遮罩、焦点、返回和单次确认。
- 呈现检查点：`source`=初始确认目标或选择值；`firstFrame`=标题与可执行动作；`applied`=单次确认的结果；`returned`=取消或系统返回保持旧值
- 旧 Android 所有者：main/java/com/qinghui/tasks/QhTaskEditor.kt；QhTaskEditorTagDialog
- 旧鸿蒙所有者：pages/TaskEditorPage.ets；QhProjectTagsDialog
- Flutter 对应：lib/features/tasks/task_editor_sheet.dart → 标签 chips/输入
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:task.edit.tags -->
- [ ] `task.edit.tags` — 编辑 → 标签；呈现：`formDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01

### 手势与返回

<!-- gesture:tags:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:settingsOptions -->
## `settingsOptions` · 整屏子页

- 呈现模型：`childPage` — 压入来源栈，系统返回或顶栏返回归还原页面，允许撤回返回手势。
- 呈现检查点：`source`=实际父页与触发控件；`firstFrame`=新页的标题、正文和安全区；`held`=手势中页面位移；`cancelled`=撤回仍留在子页；`returned`=原来源、焦点与滚动恢复
- 旧 Android 所有者：main/java/com/qinghui/tasks/SettingsShellHost.kt；SettingsOptionsScreen
- 旧鸿蒙所有者：pages/Index.ets；SettingsPlaceholderPage
- Flutter 对应：lib/features/settings/settings_options_pages.dart → MainTabsSettingsPage / CalendarDisplaySettingsPage / CompletedOptionsPage / TrashOptionsPage
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-OPTIONS-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:settingsOptions.mainTabs -->
- [ ] `settingsOptions.mainTabs` — 底栏页面 → 排序、隐藏、添加；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01（已复验隐藏/添加，排序待复验）
<!-- action:settingsOptions.calendarDisplay -->
- [ ] `settingsOptions.calendarDisplay` — 日历显示 → 农历、节假日、纪念日、每日上限、标题字数；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01（已打开页面，未逐项切换）
<!-- action:settingsOptions.completed -->
- [ ] `settingsOptions.completed` — 已完成选项 → 显示策略与查看入口；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01（已打开页面，未切换策略/进入归档）
<!-- action:settingsOptions.recentlyDeleted -->
- [ ] `settingsOptions.recentlyDeleted` — 最近删除选项 → 保留天数；呈现：`inline`；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01（已打开页面，未切换保留期）

### 补充交互

<!-- check:settingsOptions.mainTabs.reorder -->
- [ ] `settingsOptions.mainTabs.reorder` — 底栏页面：上移 / 下移；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01
<!-- check:settingsOptions.mainTabs.remove -->
- [ ] `settingsOptions.mainTabs.remove` — 底栏页面：移除（至少保留一项）；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-OPTIONS-01 仅对应旧构建）
<!-- check:settingsOptions.mainTabs.add -->
- [ ] `settingsOptions.mainTabs.add` — 底栏页面：添加隐藏页面；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-OPTIONS-01 仅对应旧构建）
<!-- check:settingsOptions.calendar.lunar -->
- [ ] `settingsOptions.calendar.lunar` — 日历显示：农历与节气；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01
<!-- check:settingsOptions.calendar.holidays -->
- [ ] `settingsOptions.calendar.holidays` — 日历显示：节假日；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01
<!-- check:settingsOptions.calendar.observances -->
- [ ] `settingsOptions.calendar.observances` — 日历显示：纪念日及联动禁用；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01
<!-- check:settingsOptions.calendar.maxTasks -->
- [ ] `settingsOptions.calendar.maxTasks` — 日历显示：每天最多任务；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01
<!-- check:settingsOptions.calendar.titleChars -->
- [ ] `settingsOptions.calendar.titleChars` — 日历显示：标题最多字数；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01
<!-- check:settingsOptions.completed.openArchive -->
- [ ] `settingsOptions.completed.openArchive` — 已完成任务：查看已完成任务；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01
<!-- check:settingsOptions.recentlyDeleted.retention -->
- [ ] `settingsOptions.recentlyDeleted.retention` — 最近删除：7 / 30 / 90 天 / 永久；实现：已实现｜执行：未执行｜证据：A2-OPTIONS-01

### 手势与返回

<!-- gesture:settingsOptions:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:about -->
## `about` · 选择与确认

- 呈现模型：`choiceDialog` — 一个模态宿主负责遮罩、焦点、返回和单次确认。
- 呈现检查点：`source`=初始确认目标或选择值；`firstFrame`=标题与可执行动作；`applied`=单次确认的结果；`returned`=取消或系统返回保持旧值
- 旧 Android 所有者：main/java/com/qinghui/tasks/SettingsShellHost.kt；AlertDialog
- 旧鸿蒙所有者：pages/Index.ets；QhDialog
- Flutter 对应：lib/features/settings/settings_home_page.dart → showAboutDialog
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:about.close -->
- [ ] `about.close` — 关于 → 知道了；呈现：`choiceDialog`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SETTINGS-01 仅对应旧构建）

### 手势与返回

<!-- gesture:about:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:workspaceResults -->
## `workspaceResults` · 原位搜索

- 呈现模型：`inlineSearch` — 保留所在分区、范围、查询、结果滚动与返回来源。
- 呈现检查点：`source`=原页面、筛选与查询；`settled`=切范围只更新结果，两个区段均可点；`returned`=保留原范围或返回实际来源
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；WorkspaceSearchResults
- 旧鸿蒙所有者：pages/Index.ets；TaskSearchPage
- Flutter 对应：lib/features/tasks/task_page.dart 内联搜索结果；跨清单结果待核对
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-02
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:search.openTask -->
- [ ] `search.openTask` — 搜索结果 → 打开任务；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-02
<!-- action:search.openList -->
- [ ] `search.openList` — 搜索结果 → 打开清单；呈现：`taskHome`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01
<!-- action:search.openTag -->
- [ ] `search.openTag` — 搜索结果 → 打开标签；呈现：`taskHome`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SOURCE-01

### 手势与返回

<!-- gesture:workspaceResults:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

<!-- scene:shell -->
## `shell` · 主分区

- 呈现模型：`mainTab` — 保留分区内容和滚动，仅一个选中项。
- 呈现检查点：`source`=原分区和滚动位置；`firstFrame`=单一选中态、正文即时切换；`restored`=切回来源保留位置
- 旧 Android 所有者：main/java/com/qinghui/tasks/MainActivity.kt；RetainedPageHost
- 旧鸿蒙所有者：pages/Index.ets；Navigation
- Flutter 对应：lib/app/app_shell.dart → AppShell
- 前置数据：同源版本化合成验收包；相对日期、Asia/Shanghai、zh-CN，按本场景切换预设状态。

### 页面整体

- [ ] 页面整体｜实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SHELL-01 仅对应旧构建）
- [ ] 视觉：信息层级、排布、触达位置、文案、图标、颜色、间距、圆角、阴影、反馈
- [ ] 状态矩阵：
  - [ ] 空（不适用须写原因）
  - [ ] 加载（不适用须写原因）
  - [ ] 错误（不适用须写原因）
  - [ ] 取消（不适用须写原因）
  - [ ] 返回（不适用须写原因）
  - [ ] 浅色（不适用须写原因）
  - [ ] 深色（不适用须写原因）
  - [ ] 100%（不适用须写原因）
  - [ ] 200%（不适用须写原因）
  - [ ] 键盘（不适用须写原因）
  - [ ] 长文本（不适用须写原因）
  - [ ] 多条（不适用须写原因）
- [ ] 附加专项：
  - [ ] 离线 / 慢响应 / 重试
  - [ ] 杀进程冷重启 / 状态恢复
  - [ ] 时区 / DST / 跨午夜
  - [ ] 减少动效 / 动画过程中返回
  - [ ] 读屏语义与 TalkBack（无法验证时记阻塞）

### 注册动作

<!-- action:shell.bottomBar -->
- [ ] `shell.bottomBar` — 底栏 → 切换任务、矩阵、日历、我的、助手；呈现：`mainTab`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SHELL-01 仅对应旧构建）
<!-- action:shell.fab -->
- [ ] `shell.fab` — 右下角 + → 新建任务；呈现：`taskDetail`；实现：已实现｜执行：未执行｜证据：A2-SHELL-01

### 补充交互

<!-- check:shell.bottomBar.tasks -->
- [ ] `shell.bottomBar.tasks` — 底栏第 1 项：任务；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SHELL-01 仅对应旧构建）
<!-- check:shell.bottomBar.matrix -->
- [ ] `shell.bottomBar.matrix` — 底栏第 2 项：矩阵；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SHELL-01 仅对应旧构建）
<!-- check:shell.bottomBar.calendar -->
- [ ] `shell.bottomBar.calendar` — 底栏第 3 项：日历；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SHELL-01 仅对应旧构建）
<!-- check:shell.bottomBar.mine -->
- [ ] `shell.bottomBar.mine` — 底栏第 4 项：我的；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SHELL-01 仅对应旧构建）
<!-- check:shell.bottomBar.assistant -->
- [ ] `shell.bottomBar.assistant` — 底栏第 5 项：助手；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-SHELL-01 仅对应旧构建）
<!-- check:shell.fab.tasks -->
- [ ] `shell.fab.tasks` — 任务分区右下角 +：快速添加任务；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A2-QUICK-01 仅对应旧构建）
<!-- check:shell.fab.calendar -->
- [ ] `shell.fab.calendar` — 日历分区右下角 +：带今天日期的快速添加；实现：已实现｜执行：未执行｜证据：A2-SHELL-01

### 手势与返回

<!-- gesture:shell:system-back -->
- [ ] `系统返回、顶栏返回与预测性返回的层级和落点`；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

## 跨场景交互观察

### `account`

<!-- journey:account:0 -->
- [ ] 已登录时等待服务器校验期间仍显示当前账号；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）
<!-- journey:account:1 -->
- [ ] 旧账号的迟到响应不能修改新会话；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）
<!-- journey:account:2 -->
- [ ] 关闭后回实际来源；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未搭本地 HTTPS 服务）

### `detail`

<!-- journey:detail:0 -->
- [ ] 日历、搜索和归档打开同一任务；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- journey:detail:1 -->
- [ ] 背景原位变暗白卡独立上移；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01
<!-- journey:detail:2 -->
- [ ] 子表单优先返回并恢复原来源；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-EDITOR-01

### `schedule`

<!-- journey:schedule:0 -->
- [ ] 同日时间段的开始日提前后，两端同时移动结束日；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）
<!-- journey:schedule:1 -->
- [ ] 先关闭子选择器，再返回排期；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DATE-01
<!-- journey:schedule:2 -->
- [ ] 取消保留父草稿；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-DATE-01

### `assistant`

<!-- journey:assistant:0 -->
- [ ] 列表在尾部时点输入，键盘升起途中和停稳后均可见长回复末尾；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:1 -->
- [ ] 向上阅读历史时点输入，键盘升起和收起保持阅读位置；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:2 -->
- [ ] 收起键盘使列表已经回到末尾时，再次点输入仍能看到末尾；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:3 -->
- [ ] 系统返回收起键盘期间标题栏固定，收起后仍在当前会话且草稿保留；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:4 -->
- [ ] 惯性滚动时进入历史记录或助手设置，返回首帧沿用退出时的位置和草稿；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:5 -->
- [ ] 输入为空时发不了；200% 字号下停止文字仍能读清，两个状态均可被读屏识别；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:6 -->
- [ ] 全局仍用锚定、仅给助手设置底部菜单后，助手模型菜单从底部打开，关闭返回模型按钮；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:7 -->
- [ ] 轻触和滑过回复不弹菜单；长按后只打开一个消息菜单，可复制，关闭不改变列表位置；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:8 -->
- [ ] 审批窗口打不开时保留原操作并可重试或拒绝；删除确认须等审批面板消失，不叠两层；切换页面不留旧窗口；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:9 -->
- [ ] 安卓删除确认按返回或取消后，回到原操作审批且不执行；再次进入确认并双击确认，只执行一次；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- journey:assistant:10 -->
- [ ] 同一主题的浅色、深色、只覆盖助手三组状态分别核对状态文案对比度、面板遮罩和导航栏边缘；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）

### `calendar`

<!-- journey:calendar:0 -->
- [ ] 五周到五周与五周到六周的手指停住位置；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- journey:calendar:1 -->
- [ ] 借位日期只切月；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01
<!-- journey:calendar:2 -->
- [ ] 展开换选保留首次锚周；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-CAL-01

### `completion`

<!-- journey:completion:0 -->
- [ ] 普通任务与重复实例分别勾选；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-02
<!-- journey:completion:1 -->
- [ ] 撤销只反转本次操作；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-TODAY-02
<!-- journey:completion:2 -->
- [ ] 超时后任务保持完成；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BLOCKED-01（未完成中途帧采证）

## 系统表面与原生能力

<!-- surface:android.widget.today.layout -->
- [ ] `android.widget.today.layout` — 今日卡：默认/缩放尺寸、标题、任务列表、空态和截断；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.today.refresh -->
- [ ] `android.widget.today.refresh` — 今日卡：任务变化、日期、时间与时区变化后的刷新；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.today.openToday -->
- [ ] `android.widget.today.openToday` — 今日卡：点击主体打开「今天」；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.today.quickAdd -->
- [ ] `android.widget.today.quickAdd` — 今日卡：点击加号打开快速录入；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.today.taskOpen -->
- [ ] `android.widget.today.taskOpen` — 今日卡：点击任务打开任务详情；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.today.taskComplete -->
- [ ] `android.widget.today.taskComplete` — 今日卡：勾选完成任务后刷新计数；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.week.layout -->
- [ ] `android.widget.week.layout` — 五日周历卡：日期、任务、空态、长标题和溢出 +N；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.week.refresh -->
- [ ] `android.widget.week.refresh` — 五日周历卡：任务、日期、时间与时区变化后的刷新；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.week.openCalendar -->
- [ ] `android.widget.week.openCalendar` — 五日周历卡：根区域与日期点击打开周历或日视图；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.week.quickAdd -->
- [ ] `android.widget.week.quickAdd` — 五日周历卡：加号打开快速录入；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.week.taskOpen -->
- [ ] `android.widget.week.taskOpen` — 五日周历卡：任务点击打开对应任务或日期；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.widget.quickAdd -->
- [ ] `android.widget.quickAdd` — 快捷添加卡片（未登记）：2x2 布局、点击打开快速录入；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-WIDGET-01（未挂载桌面卡片宿主）
<!-- surface:android.notification.permission -->
- [ ] `android.notification.permission` — 通知权限：首次请求、拒绝、拒绝后引导系统设置、重新开启；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未做权限/通知设备验收）
<!-- surface:android.notification.exactAlarm -->
- [ ] `android.notification.exactAlarm` — 精确闹钟权限：允许、拒绝、权限变化后重登记；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未做权限/通知设备验收）
<!-- surface:android.notification.delivery -->
- [ ] `android.notification.delivery` — 通知发送：定时、渠道、声音、锁屏、重启后恢复、跨午夜/时区；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未做权限/通知设备验收）
<!-- surface:android.notification.actions -->
- [ ] `android.notification.actions` — 通知动作：完成、稍后、旧版本/旧数据空间拒绝、切换任务后不串账；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未做权限/通知设备验收）
<!-- surface:android.share.send -->
- [ ] `android.share.send` — Android SEND：分享纯文本/URL，冷启动与热启动进入快速录入；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前整改分支主机回归；历史设备证据 A-SYSTEM-01 仅对应旧构建）
<!-- surface:android.share.processText -->
- [ ] `android.share.processText` — Android PROCESS_TEXT：划词处理文本进入快速录入；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未做权限/通知设备验收）
<!-- surface:android.deeplink.view -->
- [ ] `android.deeplink.view` — qinghui:// 深链：today/calendar/quick-add/task 等冷热启动、非法参数和旧数据空间；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-SYSTEM-01（仅验证 today 热启动）
<!-- surface:android.shortcut.quickAdd -->
- [ ] `android.shortcut.quickAdd` — 应用快捷方式：快速添加；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（未做权限/通知设备验收）
<!-- surface:android.saf.backup -->
- [ ] `android.saf.backup` — 系统文件选择器：导出、导入、取消、无权限、损坏/超大文件；实现：已实现｜执行：未执行｜证据：A-HOST-01（当前分支源码/主机核对，未做设备复验）；历史基线 A-BACKUP-01（Flutter 导入成功，其余分支未验）
<!-- surface:android.webview.assistant -->
- [ ] `android.webview.assistant` — 助手 WebView：首次加载、JS prompt 桥、流式渲染、IndexedDB/localStorage 持久化与丢失回退；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
<!-- surface:android.keystore.credentials -->
- [ ] `android.keystore.credentials` — Android Keystore：模型密钥保存、读取、清除、锁屏/不可用错误且不落日志；实现：已实现｜执行：阻塞｜证据：A-HOST-01（当前分支源码/主机核对）；A-BLOCKED-01（无本地模型服务）
