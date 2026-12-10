# 共享控制层审计

本批审计 Android 与 HarmonyOS 的“控制层”实现：时长、阈值、默认值、顺序、状态机、同步/提醒/重复/筛选语义。
目标是让 UI 可以各写各的，但这些决定只有一份来源。

## 1. 审计方法

- 三份只读盘点：Android 控制层、HarmonyOS 控制层、共享规则覆盖度对比。
- 依据源码和生产调用点，不依赖设备截图；本批未做设备验收。
- 判定口径：
  - **已共享**：读取 `QhInteractionRules` 或 `QhControlPolicy`。
  - **同值双写**：两端值相同，但各自维护，容易漂移。
  - **已分歧**：同一概念两端值或行为不同。
  - **单端缺失**：只有一端实现。

## 2. 新的共享控制层

新增 `design/parity/control-policy.json`，由 `tools/generate_control_policy.py` 生成：

- Android：`app/src/main/java/com/qinghui/tasks/interaction/QhControlPolicy.kt`
- HarmonyOS：`harmony/entry/src/main/ets/interaction/QhControlPolicy.ets`
- 两端测试：`QhControlPolicyTest.kt`、`QhControlPolicy.test.ets`

生成常量分为三类：已接线（生产代码读取）、共享契约（已声明但尚未接到所有分支）、平台机制换算（只在一端落地）。下表表示“已进入共享源”，不表示每个消费点都已接完；第 5 节列出仍未接线的项。

覆盖的内容：

| 领域 | 共享决定 |
| --- | --- |
| 提醒 | 窗口 366 天、每任务 32、稍后 10 分钟、`HH:mm` 时钟规范化、完成后同步；全局 128 是 HarmonyOS reminderAgent 平台上限，Android 不设人为上限 |
| 重复 | 最大实例 2000、扫描上限、日历展开上限 2000、支持类型含 `ebbinghaus`、艾宾浩斯间隔 |
| 默认元数据 | 工作/学习/生活三个分类，收集箱清单与颜色 |
| 同步 | 后台目标 15 分钟、平台下限（Android 15 / HarmonyOS 120）、前台节流 60 秒、拉取 200/50 页、HTTP 独占、冲突判定与本机回声确认、字段级冲突差异；推送批量/重试是 Android WorkManager 机制，HarmonyOS 单条推送 |
| 筛选 | 全部哨兵“全部”、排除 abandoned、逾期回溯 400 天/500 条、近期逾期 60 天/120 条、显示全部逾期实例、“已过期”文案 |
| 状态 | 冷启动恢复五个主分区、恢复开关、手动排序间隔 1024、完成撤销版本守卫、账号清理范围 |
| 搜索 | 全局与视图内搜索字段（标题/备注/链接/检查项/标签/看板状态）、排除外部日历、# 标签前缀 |
| 周回顾 | 排除 abandoned、未完成按标题补排序、下周窗口 7 天 |
| 排序 | 置顶在前、日期/时间/优先级/标题/创建时间顺序和未安排日期置后，由 7 条共享向量锁定 |
| 小组件 | 今天/接下来 7 天、逾期 60/400 天扫描、周卡片 5 天/4 条/5 字；HarmonyOS 周卡片标题按自身布局 |
| 呈现 | 底部表单 280ms/24dp、星期从周一开始 |
| 布局 | 大字号阈值 1.4、内联搜索 350、字号倍率 |
| 手势 | 抽屉、详情、日历滑动、长按、列表自动滚动已接线；看板/议程滚动仍待接 |
| 外部日历 | 缓存 TTL、同步窗口、读取窗口、超时、数量上限；数量上限目前由 HarmonyOS 强制 |
| 助手 | HTTP 超时、工具目录版本、列表/批量/层级/检查项上限、默认 provider/model/thinking、冲突码 |

构建门禁新增：

- `tools/generate_control_policy.py --check`：生成文件漂移即失败。
- `tools/check_control_tokens.py`：`QhMotion/QhControl/QhOpacity` 手写镜像与 `design/tokens.json` 不一致即失败，并校验表单入场时长与 `tokens.motion.sheetMs` 相同。
- `tools/check_behavior_vectors.py`：鸿蒙行为向量适配器的 SHA 与 `behavior-vectors.json` 不一致即失败。
- Android 的 `preBuild` 和鸿蒙的 `hvigorfile.ts` 都会执行这两个检查。

## 3. P0 分歧与处理

| 概念 | 审计前 | 处理 |
| --- | --- | --- |
| 提醒窗口 | Android 366 天；HarmonyOS 30 天 | 统一 366 天；HarmonyOS 仍保留 128 条全局容量上限 |
| 提醒时钟 | Android 接受 `H:mm`；HarmonyOS 只接受 `HH:mm` | 统一用生成函数规范化为 `HH:mm` |
| 重复类型 | HarmonyOS 不支持 `ebbinghaus` | 补上艾宾浩斯展开，使用共享模式 `[1,2,4,7,15]` 和 15 天后续间隔 |
| 重复上限 | Android 500 / 日历 5000；HarmonyOS 2000 / 2000 | 统一 2000 / 2000 |
| 后台同步 | Android 15 分钟；HarmonyOS 2 小时 | 共享目标 15 分钟，HarmonyOS 使用平台下限 120 分钟 |
| 同步分页 | Android 500、页数不限；HarmonyOS 200、最多 50 页 | 统一 200、最多 50 页 |
| 前台同步 | HarmonyOS 60 秒节流；Android 无 | 两端使用 60 秒节流 |
| 自动同步目标 | HarmonyOS 在 HTTP 未登录时回落 S3 | 统一为“HTTP 已配置即独占”，不再静默切换后端 |
| 首次默认元数据 | Android/服务端 3 个分类；HarmonyOS 1 个“生活” | 两端使用同一组 3 个分类和颜色 |
| 筛选哨兵 | Android `"全部"`；HarmonyOS `"all"` | 持久化边界统一为 `"全部"`，HarmonyOS 保留内部 `"all"` 并做规范化 |
| 逾期筛选 | Android 全部逾期实例；HarmonyOS 只取最近一次 | 统一为全部逾期实例，回溯 400 天、最多 500 条 |
| Abandoned | Android 排除；HarmonyOS 未排除 | 两端按共享开关排除 |
| 冷启动主分区 | Android 恢复（漏 Assistant）；HarmonyOS 总回任务 | 两端恢复五个主分区，HarmonyOS 新增持久化 |
| 大字号阈值 | Android 1.5；HarmonyOS 1.4/1.5 混用 | 统一 1.4，兼顾鸿蒙字号上限 |
| 外部日历超时 | Android 20/60 秒；HarmonyOS 15/30 秒 | 统一 20/60 秒 |
| 星期顺序 | Android 日开头；HarmonyOS 一周开头 | 重复设置统一从周一开始 |
| 底部表单入场 | Android 多数无位移；HarmonyOS 全部 280ms | 统一 280ms、24dp 入场 |

## 4. 仍然平台独立、但已受共享规则约束

这些差异属于平台机制，不是产品决定：

- 通知调度：Android AlarmManager/WorkManager；HarmonyOS reminderAgent/WorkScheduler。
- 后台周期：Android WorkManager 下限 15 分钟；HarmonyOS WorkScheduler 下限 2 小时。共享目标 + 平台下限已写入 `control-policy.json`。
- 提醒总量：HarmonyOS reminderAgent 需要 128 条平台上限；Android AlarmManager 可以逐任务调度，产品决定不设人为全局上限，避免静默丢弃提醒。
- 返回栈宿主：Compose BackHandler 与 ArkUI `onBackPress` 的注册方式不同；可见返回顺序由共享导航规范约束，注册机制留在各端宿主。
- 推送传输：HarmonyOS 逐任务 mutation 以确认每条回声，Android 按批推送；两端都保留 `syncMaxRetries` 语义，HarmonyOS 已在网络/限流/服务端错误上做重试。
- 键盘、系统权限、文件选择器、通知渠道外观。

## 5. 行为级统一进展

本批已经把以下行为拉入共享向量或共享模板：

1. **快速添加解析**：`behavior-vectors.json` 现有 34 条快速添加输入，两端逐条比对；修复了纯链接标题、中文相邻文本去词、多个 @/优先级 token、中文紧邻 #标签/@清单、数字边界、跨年中文日期、周几/周末/相对天数和提前提醒。解析代码仍是两端各自实现，但输出由同一组向量锁定。
2. **筛选**：新增 13 条匹配向量，覆盖项目/分类/标签/优先级、abandoned、完成、删除、今天/逾期/未来 7 天/无日期；Android 未保存筛选的清单页也改为按日期范围展开重复实例。
3. **搜索**：搜索字段进入 `control-policy.json`；两端全局搜索和视图内搜索读取同一字段表，HarmonyOS 视图内搜索从“标题+备注”补齐为六类字段，并统一 `#标签`、默认和自定义看板列名。
4. **周回顾**：排除 abandoned（含下周截止）、未完成标题按同一字符串序补排序、下周窗口进入共享策略；两端补齐。
5. **小组件**：今天/接下来的天数、逾期扫描窗口、周卡片天数和可见条数进入共享策略；Android 仍在三槽布局使用 6 字标题，HarmonyOS 周卡片按自身布局显示完整标题。
6. **同步摘要**：成功/失败前缀和 HTTP 摘要模板进入共享策略，两端按同一模板生成；无冲突时不再显示“0 个冲突待处理”，Android 不再显示重复数（HarmonyOS 本来不显示）。
7. **提醒完成后的同步**：HarmonyOS 用独立 workId 启动一次后台同步，Ability 已接受该 workId 并释放对应工作；Android 也按 `reminderSyncAfterComplete` 开关执行。
8. **外部日历缓存 TTL / 超时**：HarmonyOS 读取 TTL 和超时；Android 读取连接/读取超时和同步窗口。`readPastYears/readFutureYears` 仍只由 HarmonyOS 用于缓存读取；`maxEvents/maxCalendars/maxWindowDays` 已在两端强制。
9. **同步冲突**：共享 `syncPullDecision` 判定 ignore/acknowledge/conflict/apply；Android v22 增加 `updated_by` 和 `local_version`，冲突界面按 `syncConflictFields` 显示字段级差异，鸿蒙也改为调用同一判定函数。
10. **完成撤销**：Android 撤销前按 `CompletionTarget` 查系列行并比较 `localVersion`，任务被同步或编辑后提示“任务已更新，无法撤销”；重复实例也能正确撤销。
11. **账号切换清理**：`clearTaskScopedPreferences`、`reseedDefaultsAfterClear`、`cancelNotificationsAfterClear` 进入共享策略；鸿蒙清理任务筛选/日历/矩阵选择和主分区恢复点并取消提醒，Android 继续清理 `task_ui_state` 和通知。
12. **排序**：置顶、日期/时间/优先级/标题/创建时间和未安排日期置后由 7 条共享排序向量锁定；两端排序键都改为空日期最后，并把仅设置 endDate 的任务按结束日参与排序。
13. **跨午夜提前提醒**：产品决定不启用跨天提前；`明天9点 提前12小时` 保留任务和 09:00 提醒，预览显示“跨天提前提醒未启用”，不再生成错误的前一天 21:00 提醒。
14. **外部日历本地上限**：Android 现在同样读取订阅数、日历数、日程数和窗口天数上限。

以下不再列为行为缺口，只记录平台机制和既有结构债：

1. **返回栈注册**：Compose BackHandler 与 ArkUI `onBackPress` 的注册方式不同；可见返回顺序由共享导航规范约束。
2. **推送传输**：HarmonyOS 逐任务 mutation 确认回声，Android 按批推送；两端都按共享重试次数处理可重试错误。
3. **提醒总量**：Android 不设人为全局上限，HarmonyOS 使用 reminderAgent 的 128 条平台上限。
4. **MainActivity 结构债已收口**：1805 行，2000 行结构门禁通过；同步/提醒生命周期、启动深链、侧栏和快捷操作/排序/删除弹层已拆到独立文件。快速添加、筛选、管理弹层和编辑器草稿状态仍在应用壳，作为后续纯结构优化。
5. **设备验收**：未做。

行为级控制项已没有未决项；不能因为共享策略通过就声称界面已经设备验收。

## 6. 为什么会出现这些问题

不是单点疏忽，是流程缺少“控制层”这一层：

1. **规范只说了“共享决定”，没有列出控制层范围。** `AGENTS.md`、`UI_FOUNDATION.md` 和 `CROSS_PLATFORM_UI.md` 强调体验一致，但把重点放在页面、组件和交互规则上；同步、提醒、重复、筛选、默认值这些“看不见的规则”没有明确归属。
2. **生成器只覆盖 UI 交互规则。** `interaction-rules.json` 解决的是排期、月历、完成时长、文案等页面层决定；数据/同步/提醒策略没有共享 JSON，平台自然各写一份。
3. **Token 是手抄镜像，且没有漂移检查。** `QinghuiTokens.kt` 和 `QinghuiTheme.ets` 的值来自 `tokens.json`，但靠人工保持；新增 token 时没有门禁。
4. **门禁只查“有没有用 Qh 组件”和“呈现目录有没有接线”。** 它不检查同一个数值、阈值、默认值是否在两端各写一份，也不检查生成常量是否真的被消费。
5. **平台限制被写进平台代码，而不是共享目标 + 平台下限。** 例如鸿蒙字号上限、WorkScheduler 2 小时、reminderAgent 128 条；本地实现看起来合理，但用户看到的结果和 Android 不同。
6. **两端测试各自为政。** 共享 behavior vectors 只覆盖少数场景；大多数控制逻辑的测试只验证本端，无法发现跨端分歧。
7. **功能按端推进，缺少合并前的“同一动作”对照。** 每次需求都在一端先写，另一端照抄或重写；时间久了，数值和顺序就分叉了。

## 7. 流程修正

- 任何跨端控制决定先写入 `design/parity/control-policy.json` 或 `interaction-rules.json`，再由生成器产出两端代码。
- UI 布局、组件和文案可以各写各的；只要它影响用户看到的结果、顺序、默认值或数据行为，就必须进入共享源。
- 新增纯决策时同时补两端生成测试；新增常量时补 `--check` 门禁。
- 平台限制写成“共享目标 + 平台下限/上限”，不允许只在平台代码里写一个不同的值。
- 新增或修改控制逻辑时，在 PR/交付说明列出“共享源、两端消费点、测试向量”。

## 8. 验证

```sh
python3 tools/generate_control_policy.py --root . --design-root . --check
python3 tools/check_control_tokens.py
python3 tools/check_behavior_vectors.py
node harmony/scripts/export-behavior-vectors.mjs
python3 tools/behavior_vectors_compare.py --actual docs/harmony/evidence/behavior-vectors.json
python3 tools/behavior_vectors_compare.py --actual app/build/test-results/behavior-vectors-android.json
./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug
cd harmony && hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
cd harmony && hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```

本批结果为源码、单测和构建检查；设备验收未做。
