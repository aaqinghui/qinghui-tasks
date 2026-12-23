# 清辉清单 Flutter 体验回归调研

## 1. 结论与交接范围

本次只读核对了两个本地仓库、共享契约、现有测试和本机 Flutter SDK。优先恢复重复设置和会影响结果正确性的逻辑，再处理输入、菜单与消息布局。没有读取个人任务或真实对话，没有启动设备、模拟器、构建或截图。

- **Flutter 基线**　qinghui-task 的 main，提交 `667dfbb`，pubspec 为 1.11.0+59。本机 Flutter 3.50.3，框架提交 `493b58a7`。未确认用户安装包对应的提交或构建模式。
- **Android 参照**　qinghui-tasks 的本地 main，提交 `b8104e03`。下文 Android 文件相对 `app/src/main/java/com/qinghui/tasks/`，Flutter 文件相对 `lib/`。测试和设计文件从各自仓库根目录算起。
- **证据分级**　“已复现”指使用本地生产函数和合成数据验证。“源码确认”指能从调用链直接确定。“待实测”指需要设备采帧才能归因的现象。优先级是本次修复顺序建议。
- **优先级**　优先修复无法配置周期、修改日期后规则错位、历史工具结果缺失。键盘和菜单可同时建回归用例。保留已有数据、旧规则和审批逻辑，避免在视觉改动中更换 AI 运行时或改写任务引擎。

## 2. 日期、时间段与重复

**优先修复 · 源码确认**　从任务详情点“日期与时间”，Flutter 只能在面板里选一个频率。Android 点击整行后打开独立的“重复”设置面板。这个差异会影响实际保存的规则。

### 先分清三个入口
- 任务清单或日历普通任务 → 编辑 → 日期与时间。见 `features/tasks/task_editor_document.dart:390–398` 和 `task_editor_schedule_picker.dart:7–30`。与 Android `QhTaskEditor.kt:473–505` 对照。
- 快速添加也用 `task_date_time_sheet.dart`。另一个入口“只修改本次”通过 `task_occurrence_editor_sheet.dart:109–130` 传入 `allowRepeat: false`，应继续隐藏重复。清除后保留实例日期，不能改系列。
- 日历“调整排期”走 `features/calendar/calendar_schedule_actions.dart:30–50` 的另一套选择器。此次反馈中的“日期 / 时间段”对应前两条，修复不应改掉调整排期的冲突确认或撤销。

### 为什么会出现艾宾浩斯，为什么调不了周期
- Flutter `task_date_time_sheet.dart:35–51,387–404` 的 TaskSchedule 只携带 repeat 枚举，DropdownButton 遍历 `domain/models/task.dart:44–52` 的全部值，把“自定义”和“艾宾浩斯”都变成可新建选项。Android 的计算层也认识艾宾浩斯，但常用设置没有这个按钮。
- Android `RepeatSettingsSheet.kt:109–139,175–205,232–440` 只列“不重复、每天、每周、每月、每年、每年农历”。已有非常用规则显示摘要，可主动改为常用规则。保留旧数据和投影能力，日期面板和更多属性都不要直接枚举所有类型。
- 编辑时父层只在类型变化时调 `_selectRepeatKind`。同样是每周，从每周一次改为隔周，当前接口无法表达。现有“三点 → 更多属性”可调部分间隔、星期和结束条件，见 `task_editor_advanced_repeat.dart:13–207`，缺少独立月日选择。非法数字只提前返回，有输入框显示值与保存值不一致的风险。
- 快速添加 `quick_add_sheet.dart:89–104,164–199` 只取重复类型，`quick_add_draft.dart:54–83` 固定 `repeatInterval: 1`，周规则只取基准日的星期。即使只换成新弹层，保存也无法完整传递周期。不要据此推断打开已有任务就会把所有间隔改成 1。

### 建议实现和验收
1. 依据 `design/parity/actions.json:1137–1193,1336–1363`，日期父层点遮罩不关闭，重复子层可以点遮罩取消。Flutter 父层 `task_date_time_sheet.dart:53–67` 未覆盖 SDK 默认 isDismissible=true。重复行整行可点，打开独立底部表单，关闭、返回、取消仅丢弃子草稿。清除重复只改父草稿，父层完成后才回填编辑器，最终保存任务才写库。
2. 在新增、编辑、更多属性间共享完整规则草稿，包含类型、间隔、星期、月日、年或农历锚点、结束条件。复用 `domain/services/repeat_config_editor.dart` 和 `task_editor_draft_commit.dart`，保留未编辑的历史扩展字段、例外和实例。切换常用频率核对 Android `TaskRepeatAndReminder.kt:82–116` 的间隔重置为 1、结束改为永不、重建对应日期字段。仅打开或取消不重置。
3. 间隔 1–99，星期从周一排列且至少选一天，月日 1–31 或月末，年和农历年显示基准日期。结束条件为永不、指定日期、次数 1–9999。结束日期不得早于基准日，非法输入明确报错并禁用完成。提醒时间与重复频率分开保存。
4. 从快速新增和编辑各跑一遍，保存、退出、重开并核对实际发生日期及提醒计划。每 2 天、每 2 周一和周三共 3 次、每月 31 日均须覆盖。测试切换类型、同类型改间隔、无重复、取消、两层返回、单次实例与整个系列。Android 入口用例见 `app/src/androidTest/java/com/qinghui/tasks/InteractionRegressionTest.kt:522–529`。

### 额外发现 · 改了年重复任务的日期，规则可能还停在原日
**已复现到领域层**　以 2026-04-08 为新任务日期，已有单日年规则仍存 months=[3]、monthDays=[5]。把这组输入交给 resolveRepeatEditorConfig 和 RecurrenceProjector，查询至 2027-05-01，只得到 2027-03-05。用新锚点构造规则则得到 2026-04-08 和 2027-04-08。尚未做端到端保存验证。
- Android `QuickDateTimeSheet.kt:136–149` 在完成时调用 `TaskRepeatAndReminder.kt:156–177` 同步公历和农历年锚点。Flutter `task_editor_schedule_picker.dart:20–30` 仅改日期时不更新规则，`task_editor_sheet.dart:408–443` 判定重复未编辑后，`domain/services/task_editor_merge.dart:115–142` 沿用最新记录。归一化函数也只补缺失字段。
- 补真实编辑入口测试。仅在明确改变日期且为简单年规则时更新锚点并参加冲突合并。保留多月多日、排除日和实例，遵守 `test/repeat_config_editor_test.dart:6–30`。另测农历、闰月和超范围。不要无条件重建所有历史规则。
- 对照实验表明引擎已有能力。2026-12-07 起隔周一、三共 3 次，得到 12 月 7、9、21 日。2027 年 1 月 31 日起每月重复，得到 1 月 31 日、2 月 28 日、3 月 31 日。优先打通表单到保存的路径。

## 3. 日期页与时间段页逐项对照

**源码确认**　两个版本都采用“日期 / 时间段”双页、顶部关闭与完成、底部清除。信息顺序、空值和选择过程有明显差别。

### 日期页
- **快捷日期确有来源。** Android `QuickDateTimeSheet.kt:122–126,178–184` 传入今天、明天、下周一，`design/QhPickers.kt:181–208` 实际把它们画在月份标题上方。Android 提交 `d2935b51` 已引入。Flutter 提交 `2cead48` 在 `task_date_time_sheet.dart:240–268` 放在月历下方，插到了月历和设置行之间。按当前基线移回上方。若要按另一个发行版去掉快捷项，先确认版本。
- **空值和图标。** Android `QuickDateTimeSheet.kt:520–568,593–606` 是左侧时钟、铃铛、重复图标，中间标签，右侧弱化的“未设置 / 无 / 无”。选中后用强调色摘要，例如“每2周”。Flutter `task_date_time_sheet.dart:217–238,358–404` 把未设置放进蓝色副标题，提醒为空只剩加号，重复显示“不重复”，三行都缺左图标。“未设置”本身符合原版。
- **选择提醒。** Android 无提醒时默认打开 09:00，编辑主提醒时用 replacePrimaryReminderTime 保留其他提醒。Flutter `task_date_time_sheet.dart:170–188` 默认以任务时间或 09:00 减 10 分钟，空任务即 08:50，并在主面板逐条列出。建议主面板恢复摘要，保留多提醒的可达入口、稳定 ID 与锚点。测试主提醒改动、重复值、删除、清除和取消。
- **月历导航。** Android 点年月标题可选择年份和月份，支持左右翻月。Flutter 使用 CalendarDatePicker 且以 start 作 key。测跨月快捷选择、切换年份月份、切页返回后选中日和可见月份。通过现有组件满足交互即可。

### 时间段页
- Android `QuickDateTimeSheet.kt:195–277,313–328,424–485` 顶部并排“日期”和“时间”摘要卡，大字号纵排。下方依次为结束日期、必要的错误提示、全天、提醒、重复。全天时显示“不设具体时间”。点击时间卡打开 `design/QhPickers.kt:471–561`，同一个对话框编辑开始、结束，实时看时长，可整体取消。
- Flutter `task_date_time_sheet.dart:121–168,270–314` 是开始日期、结束日期、全天、开始时间、结束时间和时长的纵向列表。起止时间分两次打开 showTimePicker，缺少一次确认两个端点的操作。两端已有非法时段校验，建议保留并复用共享规则。
- **默认值有分歧。** Android 未设起止时补 09:00 和 10:00，已有开始时间时只给空结束补 10:00。Flutter 首次切入按起点加一小时，可跨午夜。不要机械照搬会让下午起点立即无效的默认值。建议先保留 Flutter 的有效默认区间，作为显式产品差异记录，优先还原联动编辑。
- **验收**　初次空值为 09:00–10:00。同日 10:00–09:00 不可完成，23:30 到次日 00:30 为 1 小时。全天跨两日无具体时刻。起点改动时同日终点跟随，已有合法跨日终点保留。时间子框取消不改任一端，切页再返回保留草稿，父层清除和取消结果不同。覆盖小屏、横屏、200% 字号。

## 4. 助手回复、工具调用与发送按钮

**源码确认**　Flutter 与 Android 的本地助手运行包逐字节一致。两份 `assets/agent/index.html` 的 SHA-256 均为 `550197de65835d730496a41237ab04b3930670394ff113fca340b3f3ee1a5731`。这只能证明共享运行包一致，不能证明两端使用了相同模型、提示词、工具宿主、历史上下文或得到相同回复。

### AI 消息究竟怎么显示
- Android 仓库 `tools/agent-runtime/package.json` 使用 Pi 相关开源包和 markdown-it 15.0.3。共享 JS 生成会话快照及 Markdown 结构。Flutter 的隐藏 WebView 承载运行时，`application/agent_host_runtime_events.dart:187–212,271–315` 接收消息与 Markdown。
- `features/assistant/assistant_markdown.dart` 用项目自己的 Flutter 组件渲染段落、标题、列表、引用、代码、表格和链接，有纯文本回退。现有依赖中没有整套第三方聊天 UI，无法从代码判断作者参考过哪些界面。首选保留解析器和现有渲染，修正消息编排。
- **同一条消息的顺序反了。** Android `AgentMessageContent.kt:148–204` 是思考 → 正文 → 工具行。Flutter `assistant_transcript.dart:137–184,473–530` 在历史和流式两条路径都先画思考，再画所有工具卡，最后才画正文。多个工具会把回答挤到下面。只调整同条消息内部，不能把不同消息按类型重新排序。
- **详情层级丢失。** Android 是状态图标、中文动作、单行输入摘要、状态和箭头，按 callId 展开输入、结果、失败原因与可用参数。Flutter 直接铺满宽卡片，拼接输入和结果，最多两行，错误最多三行，缺少展开入口。建议让流式和完成态共用一套紧凑布局，用会话、消息和调用 ID 保留展开状态，避免滚动后其他调用被错误展开。窄屏让摘要先省略，大字号让状态可换行。
- **业务结果卡与工具详情要分开。** Android `AgentMessageContent.kt:367–432` 的任务卡在 expanded 条件外。旧文档 `docs/AGENT_PAGE_UX.md:63` 与此不一致，按生产路径和 `docs/AGENT_PAGE_OVERHAUL.md:212–234` 保留可直接打开的一张本地任务卡。只读外部结果不生成可打开的任务卡，删除结果只读。保留现有审批覆盖层、逐次授权和删除二次确认。展开工具绝不能触发执行或批准。
- **思考和文本操作。** Android 默认紧凑折叠，有进度或图标，存在有效时长才显示“已思考 N 秒”。Flutter 使用 ExpansionTile，消息模型不接收 thinkingMs / thinkingSeconds。当前共享快照生成函数也未固定输出时长，只在有数据时显示。核对原版长按复制文本、复制 Markdown 和选择文本，保留代码复制与安全链接。只显示运行时明确提供的可见内容。

### 已复现 · 长会话中仍有工具记录，早期任务卡却会消失
1. 在内存中构造 21 对 pi.assistant 与 pi.tool-result，每次 task_create 返回一个不同的合成任务。使用 Android 仓库 `tools/agent-runtime/src/snapshot.mjs:152–191,256–333` 的 toolResultsFromEntries 和 buildSnapshotMessages。得到 21 条消息，21 个内嵌 toolCalls[].result.task。旧版顶层 results 仅保留最近 20 条。
2. 交给 Flutter `domain/models/agent_conversation_models.dart:112–166,184–256` 的 AgentChatMessage.fromSnapshot。**完整快照得到 20 个非空 taskResult，第一条状态为 done，但 taskResult 为 null。** 只保留内嵌结果时得到 0 个，只有顶层结果时得到 20 个。缺的是展示关联，没有发现任务数据被删除。
3. Flutter 仅按顶层 results 的 callId 建索引。Android `AgentSnapshotParser.kt:78–113` 读取调用自身的 result。优先解析每次调用的内嵌结果，缺失时按当前会话 callId 回退旧结构。保留外层 deleted、isError、rejected 和无 task 的删除结果，不通过增加旧列表上限掩盖问题。验证 0、1、20、21 条，旧快照、两种结构并存、恢复历史和切换会话，无重复卡或跨会话串卡。
4. 对照 `AgentMessageModels.kt:32–58`，Flutter 用固定“完成或恢复任务”，未根据 task_complete 的 completed 区分动作。unknown、cancelled 等落入“等待中”。补“未完成 / 已取消”、失败优先和待审批优先级。待确认必须是匹配且尚无结果的写操作，复用 `domain/services/interaction_rules.dart:70–80`。详情只使用允许展示的参数，避免暴露凭据和内部标识。

### 发送按钮
- Android `design/QhAgentComposerAction.kt:47–84` 默认深色圆面、品牌上箭头，视觉 40 dp、图标 20 dp、触控至少 48 dp，忙时切换为文字“停止”。有按压反馈和触觉。Flutter `assistant_page.dart:640–664` 用主色 IconButton.filled 和 Material Symbols 向上箭头，忙时换方块图标。主题 `design/qh_theme.dart:421–426` 已给 48 最小尺寸，未测得点击区过小。
- 建议保留向上发送，按 `design/icons/icons.json` 的 arrow_up 与主题校准视觉中心、对比度和内外尺寸，恢复文字停止及无障碍状态。空白、未配置、离线、切换会话时禁发，等待首包或生成时允许停止。核对 `assistant_page.dart:204–208` 与 `application/agent_host_conversations.dart:7–50` 的门禁差异，避免按钮亮着但提交后才提示未就绪。按钮和键盘发送都只提交一次，保留失败后取回输入。

## 5. 助手键盘与底部导航

**源码确认布局跳变条件，实际掉帧待测。** 已配置模型，停在助手主会话，点输入框，等键盘完全打开，再按系统返回收起。分别观察会话空白、最新消息、历史阅读和正在生成四种状态。

### 底栏为什么会顿一下
- `app/app_shell.dart:70,148–199,257–273` 在键盘底部高度大于零时将底部导航设为 null，回到零再插入。Scaffold 又按默认规则调整正文高度。底栏自身的选中动画在第 510 行已经是零时长，修改选中动画无法消除这次移除和重建。
- 本机 SDK `material/scaffold.dart:1085–1091,2776–2779,2918–2920,3031` 的正文底部占用取键盘与底栏高度的较大者。简化例子，令底栏占 80，键盘高度按 0 → 10 → 40 → 100 变化。当前占用为 80 → 10 → 40 → 100，正文会先增高再缩短。关闭最后一步反向跳变。若底栏占位稳定，占用为 80 → 80 → 80 → 100。这是公式推演，实际高度和采样序列依设备而定。
- Scaffold 缩放正文时还会移除传给 body 的底部 viewInsets。助手 `assistant_page.dart:209,535–546` 又依赖这个值决定输入框最多 2 行还是 5 行，在当前层级通常读到 0。应测实际剩余高度，避免再次手动叠加整个键盘高度。
- `IndexedStack` 保留所有标签页，随可用高度变化有额外布局成本，见 SDK `rendering/stack.dart:622–651,760–765`。它只绘制当前页，不能据此断定所有页面每帧都重新构建。输入时整页 setState、流式期间反复触发 180 ms 滚动、结果卡合并任务与回收站后扫描，都值得用时间线分开测。静止会话单点聚焦并不必然触发这些路径。

### 第二个问题是阅读位置
- Android `MainActivity.kt:1392–1418,1471–1485` 主会话保留底栏，助手子页另行处理。`AgentPage.kt:441–446,550,795–799` 管理键盘收起后的焦点。`AgentConversationViewport.kt:37–73` 根据视口变化跟随末尾，在阅读历史时保持位置。
- Flutter `assistant_page.dart:104–114,210–222,396–406` 主要按消息数或流式内容变化滚尾，单纯视口变化没有对应分支。滚动通知按 48 判断距离，`design/parity/interaction-rules.json:675–676` 规定用户滚动结束后以 8 为阈值。实际调用共享函数验证，距底 24 时应保持阅读历史，页面公式仍会跟随。输入框持有 FocusNode，未见本页监听键盘关闭后清焦点的对应逻辑。

### 修复试验和通过标准
1. 第一组试验只在助手主会话稳定底栏占位，允许系统键盘覆盖它。优先让 Scaffold 单独负责避让，通过可用约束处理输入框高度。不要把底栏顶到键盘上方。保留设置全屏、单标签、任务多选和其他页行为，观察底部安全区变化。
2. 第二组再处理列表。用户滚动结束后才根据共享阈值切换跟随。最新模式在视口变化后贴尾，历史模式保存首个可见消息及其相对偏移。收起键盘后清焦点，点空白可收起，发送、复制和滑动不被手势拦截。流式滚尾每帧至多调度一次，用户拖动时停止抢滚。
3. Widget 测试从真实 AppShell 进入，用底部 inset 序列 0、1、24、80、160、300 再逆序，另加非零安全区。断言顶栏不动、输入框无反向跳变、末条可读、历史锚点不跳、草稿不丢、第一次返回停留在助手、第二次点击可重新输入。覆盖 8 和 9 的边界，单行、五行及横屏。测试不能替代真实输入法。

## 6. 下拉菜单的延迟和掉帧感

**源码确认默认动画有停留段，是否丢帧待测。** 任务编辑器的收集箱、小红旗、三点在 `features/tasks/task_editor_document.dart:35,90,119` 使用同一入口。默认锚点模式经 `design/qh_filter_menu_components.dart:196–270` 走 PopupMenuButton，没有传 popUpAnimationStyle。底部菜单偏好走另一套 bottom sheet。

### 为什么看起来逐项展开，关闭前还停一下
- 本机 Flutter 3.50.3 的 `packages/flutter/lib/src/material/popup_menu.dart:42–43,705–712,749–800,980–1004` 默认 300 ms。宽高分阶段变化，条目依序淡入。四个优先级选项的首项和末项约在 55 ms、218 ms 才开始淡入。这里指动画时间轴，不含触控或渲染开销。
- 完整展开后关闭，控制器从 1 退到 0，默认反向曲线只在 0 到 2/3 区间变化，`widgets/routes.dart:148` 默认反向时长同正向。理论上头约 100 ms 菜单主体保持原样，再开始收起。即使每帧准时，仍能感觉到延迟。打开途中就关闭、系统减少动效、不同 SDK 可能不同。
- Android `QhTaskEditorTopBar.kt:52–85,88–145` 用编辑器内的浮层保留顶部触发区。原版允许“打开收集箱 → 直接点红旗切换 → 再点红旗关闭”。上游 `InteractionRegressionTest.kt:277–288` 明确验证。Flutter 弹出路由有可关闭遮罩，第二次点其他触发器可能只关闭前一个菜单。需单独测这一交互，缩短动画无法单独解决。

### 影响范围与实施建议
1. 先做默认和 AnimationStyle.noAnimation 对照，分开测打开、点外部、选择、系统返回。再比较用现有 QhMotionMs.quickMs 和立即响应的反向曲线。若无动画时仍慢，测清单项构建、IntrinsicWidth、锚点布局、键盘焦点切换和被覆盖页面。避免用延时器修补。
2. 如果路由遮罩阻挡同排切换，优先验证官方 MenuAnchor、MenuController 和外部点击处理。用实际入口测试决定方案，不能假设换组件就更快。保留焦点归位、Escape、同键收起、禁用项、勾选、删除确认和顶部菜单返回优先级。
3. **影响范围分开测。** 共享 QhMenuButton 有 13 处调用，含编辑器、快速添加、任务行及助手。日历 `features/calendar/calendar_overflow_menu.dart:48–94` 直接 showMenu，保留两级定位和返回。任务首页 `features/tasks/task_page_chrome.dart:35` 用 MenuAnchor。表单 DropdownButtonFormField 和日期的 DropdownButton 也独立。不要全局关闭所有动画，保留 menupos=bottom 偏好。
4. 用 3 项和 100 项清单、有键盘与无键盘分别验证。菜单不漂移，点一下切换，连续点击不重复执行命令，收起后焦点返回，键盘不意外反复开合。用中间帧和实际矩形断言，不能只等 pumpAndSettle 结束。

## 7. 执行顺序与验证清单

### 给执行模型的任务说明
请按当前 Android 生产路径修复清辉清单 Flutter 版。以本报告给出的提交作为调查基线，先核对当前分支差异。每个独立改动先在真实入口写失败测试，再修代码并原样保留验收。建议依次拆成以下提交。

1. **重复与日期数据。** 打通规则草稿、快速新增和编辑保存，补齐年锚点回归，保护复杂旧规则和单次实例。再恢复日期行、独立重复面板、时间段联合编辑和分层取消。
2. **助手工具结果。** 先以 21 条任务结果、内嵌与旧版结构、状态及删除/只读样例锁定消息解析。随后统一流式与历史的正文顺序、紧凑工具行、思考、任务卡和发送/停止。不要改变审批权限、运行包或模型提示词。
3. **助手键盘。** 先稳定主会话底栏和键盘避让，再修跟随、历史锚点和焦点。关注输入和生成时的布局成本，给出修复前后相同条件下的数据。
4. **菜单。** 先测编辑器三个真实入口的开启、关闭与单击切换，再以不同菜单实现为单位推广。已稳定的日历定位、底部菜单偏好和辅助技术入口都要保留。

### 自动化与设备证据
- 日期重点参考 `test/repeat_config_editor_test.dart`、`test/recurrence_test.dart`、`test/task_editor_merge_test.dart`、`test/occurrence_ui_test.dart`。现有领域用例不能证明日期面板可完成整套操作。建议追加新增与编辑共用的入口测试，检查保存重读和提醒计划。
- 助手参考 `test/assistant_page_test.dart`、`test/assistant_markdown_test.dart`、`test/agent_controller_test.dart`、`test/interaction_contract_test.dart`。现有助手测试明确依赖结果卡直接打开任务及删除二次确认，继续保留。补覆盖同条消息同时有思考、正文、多个调用的真实快照，测顺序、展开、流式转完成、历史恢复、重开会话与错误恢复。
- 菜单参考 `test/appearance_wiring_test.dart`、`test/task_detail_scrim_test.dart`、`test/task_page_actions_test.dart`。全部交互覆盖浅深色、200% 字号、窄屏横屏、安全区、返回、键盘和读屏。使用现有 Material 3、语义图标和设计令牌。
- **性能实测方案**　设备获明确授权后，同机同刷新率用 profile 模式比较基线和修复。冷开单列，预热后每个场景重复 20 次。分别记录点击到首次可见变化、完成时间、UI 与光栅线程 P95、超预算帧比例和最长连续超预算帧。60 Hz 每帧约 16.7 ms，120 Hz 约 8.3 ms。结合 DevTools 时间线与系统输入法轨迹，区分设计等待、布局跳变和真实丢帧。不要把 100 ms 理论停留写成实测丢帧。
- **交付约束**　遵守仓库 AGENTS.md，独立 worktree，按职责提交，不推送。改动后执行 `./scripts/check.sh`、项目 UI 与审查流程，更新 `docs/MIGRATION_STATUS.md`，分别列源码、自动测试、构建和设备证据。未获用户明确许可不启动设备、安装或截图。
- **本次实际验证**　两个仓库均只读，核对了 Git、SDK、设计契约、Android 生产实现和测试。上游 `node test/snapshot.test.mjs` 通过。在内存中用 Node 和 Dart VM 运行合成快照、跟随阈值及重复投影实验。未运行 Flutter Widget 套件、全量 check、构建或真实设备测试。
