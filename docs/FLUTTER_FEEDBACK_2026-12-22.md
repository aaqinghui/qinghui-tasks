# 清辉清单 Flutter 重构版问题调研报告

2026-12-22。调研基线为 Flutter `34221ac` 和 Android `b8104e03`。本报告记录修改前的源码与测试对照，未启动设备、安装应用、运行测试或调用真实模型。后续实施证据见 [迁移记录](MIGRATION_STATUS.md)。

以下 Android 文件路径相对上游仓库 `app/src/main/java/com/qinghui/tasks/`。Flutter 文件相对本项目。行号以调研基线为准。参照顺序见 [UI_PARITY](UI_PARITY.md) 和 [交互规则](../design/parity/interaction-rules.json)。

| 编号 | 优先级 | 问题 | 结论 |
| --- | --- | --- | --- |
| 01 | P1 | 日程月历展开及条变点 | 缺少连续动画 |
| 02 | P2 | 视图与显示 | 级联菜单与原版层级不符 |
| 03 | P2 | 助手布局和输入区 | 组件和状态呈现有差异 |
| 04 | P1 | 配置 API 后无法对话 | 多个风险点，实际故障待运行确认 |
| 05 | P1 | 任务首页右滑侧栏 | 触发区缩至左缘 48dp |
| 06 | P2 | 四象限未铺满 | 底部固定留白 112 |
| 07 | P3 | 底栏点击方形阴影 | 默认矩形点击反馈 |
| 08 | P1 | 抽屉、任务编辑和日期时间 | 布局差异及遮罩关闭新需求 |

## 01 日程月历展开动画及日程条转圆点

进入日历 → 更多 → 视图与显示 → 月视图 → 日程月历，点击中间某一天。原版以选中周为锚点，上方周向上、下方周向下移出，选中周收至顶部，下一周留在底部，中间展开当日任务。最后一周仅保留选中周。收起沿原路径倒放，直到动画结束才移除面板数据。

Android 的 `design/QhCalendarMonthPage.kt:73–175`、`design/QhCalendarMonthGrid.kt:417` 和 `design/QhCalendarMonthPager.kt` 使用同一展开进度驱动行位置、紧凑高度、面板位置和标记形状。强调动效为 260ms，紧凑行高取原行高与 76dp 较小值。日程条逐步变为圆点，多余标记淡出。

Flutter [calendar_page.dart](../lib/features/calendar/calendar_page.dart) 的 `_onDayTap` 更新选中日，约 2285–2370 行按布尔值直接切换两棵布局。`_MonthTaskMarks` 仅在单槽高度低于 4.2 时改画圆点，屏幕足够高时展开后仍显示条。

建议使用统一动画控制器和稳定周节点，逐帧插值位置、大小和标记。单独淡入任务列表无法复现原版。

验收覆盖首周、中间周、末周、五周和六周月份，以及 0%、50%、100% 时各行和圆点。快速改选不跳动，再点同日和系统返回可收起，展开期间禁止误翻月，切换月份或视图后清理状态。

## 02 日历菜单

Android `design/QhCalendarOverflowMenu.kt` 和 `design/QhMenu.kt:141–227` 维护一级与二级状态。Flutter `calendar_page.dart:1854,1907` 使用 MenuAnchor 和 SubmenuButton，两个菜单同时出现。

应在同一容器替换内容，二级顶部提供返回，保留选中标记和月历、周显示的条件选项。返回或 Escape 逐级退出，点外部关闭全部，关闭恢复触发按钮焦点。验收除能选中视图外，还要检查一级选项在二级打开时已消失。

## 03 助手页面

参照 `AgentPage.kt`、`AgentPageSections.kt:56,169`、`design/QhAgentComposerAction.kt` 和 `design/QhAgentThinkingChip.kt`。Flutter [assistant_page.dart](../lib/features/assistant/assistant_page.dart) 第 200–575 行及 _EmptyAssistant 将输入、操作区和状态分散展示。额外的聊天前缀、固定提示、换行键、普通菜单按钮和默认发送图标与原版有差异。

建议采用一个细边框圆角容器，上方为 1–5 行输入，下面左侧是可辨识的思考程度，右侧为发送或停止。未配置提示“配置模型后开始”，可用时提示“输入任务或问题”。键盘发送，输入区贴合键盘，会话保持可见。允许适当优化，须明确区分未配置、连接中、就绪、离线、生成中、失败。失败支持取回输入，浅深色均能辨认按钮。

## 04 配置 API 后无法调用模型

调用顺序为设置保存 → 系统安全存储 → AgentHostController → 隐藏 WebView → assets/agent/index.html → JavaScript 消息桥 → Dart HTTP Bridge → 模型 API → 流式回复。以下为排查项，尚无设备证据锁定故障。

1. [主清单](../android/app/src/main/AndroidManifest.xml) 未显式声明 INTERNET。Debug 和 Profile 已声明，已有 Debug 合并清单也包含。Release 可能由依赖补入，须检查最终 APK。建议主清单显式声明。Debug 故障需继续排查。
2. [agent_connectivity.dart](../lib/platform/agent_connectivity.dart) 用 1200ms TCP 建连判断在线，异常即离线。助手按钮与控制器均拦截离线发送。即使有周期重试，慢连接仍可能在真实 HTTP 发出前就被拦截。建议允许主动重试，提供连接诊断。
3. [agent_controller.dart](../lib/application/agent_controller.dart) 约 1096 行保存非当前提供商不会切换当前模型。检查活动提供商、选中模型和密钥可读性。地址变更后需重新确认凭据，保留地址绑定保护。
4. [webview_agent_runtime.dart](../lib/platform/webview_agent_runtime.dart) 依赖位于屏幕外的 1×1 WebView。检查挂载、HTML 加载、Prompt 消息桥、ready 与 agentReady、换配置后重建、旧会话隔离、[HTTP 桥](../lib/application/agent_http_bridge.dart) 请求及 SSE 分块返回。
5. 诊断区分密钥读取失败、未选模型、DNS 或超时、401/403 认证、404 接口或模型、429 额度、运行时初始化和流解析失败。禁止日志输出原始密钥、认证头或私人会话，密钥只由宿主管理。

验收须分别覆盖 Debug 和 Release，真实配置、重启、切换模型、错误密钥、慢网络、真实流式回复和停止生成。再验证任务查询和经过审批的任务操作。模拟传输测试无法证明设备链路可用。

## 05 任务首页右滑侧栏

Android `DrawerNavigation.kt:66` 的 DismissibleNavigationDrawer 管理整个内容区域，`MainActivity.kt:1251` 限制冲突场景。Flutter [app_shell.dart](../lib/app/app_shell.dart) 第 116 行把开启范围限制为左边缘 48。侧栏和菜单按钮仍存在。

恢复普通任务列表从中部向右拖动打开，内容与遮罩跟随手指，短拖回弹，快速滑动可开合。保留左上按钮、选择清单自动收起、点遮罩和返回先关闭。纵向滚动、多选、搜索、编辑弹层、日历翻月和横向看板不能被抢手势。不要扩大所有 Tab 的手势区。

[calendar_timeline_test.dart](../test/calendar_timeline_test.dart) 约 445 行固定断言 48，建议改为真实从列表中间拖动并检查打开状态。

## 06 四象限矩阵

[矩阵页](../lib/features/matrix/matrix_page.dart) 425–446 行在普通网格和大字列表预留 112 底部空间。Scaffold 已为导航栏安排高度。参照 `MatrixBoard.kt:203`，上下小间距，左右 14dp，行列间距 10dp，两行两列等分剩余空间。悬浮按钮叠在内容上，仅在受影响列表内部预留最后一条的滚动余量。验收测量底边与导航栏的距离，保留窄屏和大字可访问布局。

## 07 底部 Tab 方形阴影

`app_shell.dart:472` 整格 InkWell 自带点击反馈，内部又有胶囊选中动画。Android `design/QhBottomBar.kt:105` 关闭默认 indication。局部关闭矩形按压高亮和水波纹，保留胶囊、文字颜色、完整触摸区、键盘焦点和读屏语义。逐个按住及连续切换 Tab 检查。

## 08-A 所有普通底部抽屉点击遮罩关闭

这是用户新增要求，优先于原版禁用背景关闭的行为。日历、矩阵和任务筛选显式禁用 isDismissible。任务详情和快速录入还有 PopScope、编辑模式和未保存拦截。详情的透明 Align 可能占满路由，需核查实际命中范围。

空白新增、只读详情、未修改编辑点击遮罩直接关闭。已有草稿建议先确认放弃，防误丢。日期时间、清单、标签和筛选只取消当前未应用的修改，多层时只关闭最上层，保留父级草稿。检查键盘打开、系统返回、拖动及取消确认路径。

## 08-B 任务编辑器

普通加号、月历展开日和时间轴走 [TaskEditorSheet](../lib/features/tasks/task_editor_sheet.dart)，Android 同样由 editor.openAt 打开任务编辑器。保留该入口和预填日期、时间、清单。独立的 [QuickAddSheet](../lib/features/tasks/quick_add_sheet.dart) 承担其他快速录入入口。

对照 `QhTaskEditor.kt:296`、`QhTaskDetailSheet.kt:167–247`、`QhTaskEditorTopBar.kt`。Android 新建不能展开，布局随内容增长，草稿上限为窗口高度 95%。已有任务从预览进入阅读或编辑，预览上限 78%，编辑跟随键盘。Flutter 新建直接使用 editHeight = availableMax，容易占满屏幕。

恢复紧凑新建、标题自动焦点、正文备注、清单、标签、时间工具和原保存位置。更多属性往返保留输入，键盘升降时操作始终可达。

## 08-C 日期与时间段面板

原版 `QuickDateTimeSheet.kt` 同时由 `QhTaskEditor.kt:475` 和 `QuickAddDialog.kt:492` 使用。Flutter 详情约 2380 行、快速录入约 922 行各有一套独立表单，主要依赖弹出日期和时间选择器。

建议共用一个约占可用高度 93% 的面板。顶部关闭、日期 / 时间段、完成。日期页内嵌月历、今天、明天等快捷日期、时间、提醒、重复。时间段页展示起止日期和时间卡片、时长、全天、提醒。已有范围自动进入时间段。支持清除、跨日、无效范围禁止完成，调整日期同步重复锚点。取消不回写父草稿。

## 实施和交接

每个独立变更单独提交。建议依次处理首页侧滑、月历动画、菜单、矩阵、底栏、遮罩、紧凑编辑器、共享日期时间、助手布局和调用链路。保留原有数据写入和审批边界。对照相同数据、日期、屏幕、主题和字号，检查动画中间帧、手势冲突、键盘、安全区、200% 字号和读屏。测试期望来自原版及上述新需求，不能把当前 Flutter 实现细节固化为标准。迁移记录分开标注源码、自动测试、构建与设备证据。
