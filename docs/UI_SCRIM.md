# 遮罩与系统栏

本文统计 Android 与 HarmonyOS 上所有会给页面压暗的遮罩，并定义两端共用的体验契约。
新增弹层、改遮罩颜色或调整系统栏时先改本文和 `design/tokens.json`，再改两端实现。

## 1. 共同体验契约

同一个用户动作在两端必须看到同一件事：

- **一层整窗遮罩。** 遮罩属于模态宿主，不属于面板。它只改变透明度，不位移、不缩放、不裁剪。
- **遮罩先到位。** 打开时遮罩立即出现，并在 `scrimMs`（140 ms）内到达目标暗度；底部面板仍按
  `sheetMs`（280 ms）进入。慢面板升起时，背景已经是完整暗度，不再“随面板慢慢变暗”。
- **关闭顺序。** 有退出动画的宿主（任务详情）在面板退出的最后 140 ms 淡出遮罩；其余宿主关闭时
  同帧卸载遮罩和面板，不出现“面板已走、背景还暗着”的残留。拖动关闭时遮罩暗度跟随手指进度
  1:1 变化。
- **统一暗度。** 模态遮罩使用 `opacity.overlay = 0.32` 的纯黑；任务详情使用
  `opacity.taskDetailScrim = 0.28`；侧栏使用 0.32。浅色和深色主题使用同一 alpha。
  不再混用平台默认 `backgroundDimAmount = 0.6`。
- **覆盖系统栏。** 遮罩必须覆盖状态栏和底部导航栏/手势区域。两端底部面板的导航栏区域保留
  面板底色（面板已经贴底），其余区域与页面一样被压暗。
- **图标可读。** 32% 黑色遮罩下沿用主题的状态栏/导航栏图标颜色：浅色主题深色图标，深色主题
  浅色图标。遮罩不再把系统栏单独留成一条未压暗的亮色。
- **单层语义。** 每个模态宿主只绘制一份遮罩。子层叠加时允许更暗一层以表达层级，但不得出现
  某个区域完全没有遮罩、另一个区域叠了两三层的情况。
- **触摸与返回。** 遮罩拦截下方触摸；点击遮罩是否关闭由宿主规则决定；返回只关闭最上层。
- **减少动效。** 系统开启减少动态效果时直接到达终态，不播放遮罩或面板动画。
- **系统弹窗例外。** 系统权限、分享、文件选择器和输入法保持平台行为，不套品牌遮罩。

### 单一事实源

遮罩的产品决定只有一份，写在 `design/parity/interaction-rules.json` 的 `scrim.surfaces`：

| 字段 | 含义 |
| --- | --- |
| `alpha` | 引用 `opacity.overlay`（0.32）或 `opacity.taskDetailScrim`（0.28） |
| `statusBar` | 该宿主是否压暗状态栏 |
| `navigationBar` | 该宿主是否压暗底部导航/手势区 |

`tools/generate_ui_interactions.py` 把同一张表生成到两端 `QhInteractionRules`：
`scrimAlpha(surface)`、`scrimTintsStatusBar(surface)`、`scrimTintsNavigationBar(surface)` 和
`scrimMillis`。覆盖标记表示该边的背景是否随遮罩变暗。侧栏只覆盖目标页露出的部分。
Android 使用全屏窗口，鸿蒙以透明系统栏显示同一层窗口遮罩或扩展后的页内背景。图标颜色仍由主题决定。
鸿蒙页内宿主与原生窗口通过 `qhScrimColor(role)` 消费同一生成值，不另写 rgba 暗度。抽屉使用 `drawer` 角色；任务详情仍以独立的 `taskDetail` 暗度和展开进度绘制，不套普通表单遮罩。

## 2. 问题与修复结论

盘点覆盖 Android 8 类遮罩宿主和 HarmonyOS 7 类遮罩宿主。主要问题：

| 问题 | 表现 | 处理 |
| --- | --- | --- |
| 遮罩与面板共用动画 | 底部面板升起时背景逐渐变暗，半途只暗一部分 | 遮罩独立为 `scrimMs` 渐入，面板保持 `sheetMs` |
| 平台 dim 与自绘遮罩叠加 | Android 底部表单实际暗度约 71%–74% | 统一清除平台 dim，只保留 32% 自绘遮罩 |
| 系统栏未参与遮罩 | 顶部或底部留下一条亮色，鸿蒙最明显 | Android 全部改为全屏 Dialog + 自绘遮罩；鸿蒙用透明系统栏与宿主遮罩 |
| 遮罩值不一致 | Android 0.28/0.30/0.32/0.34/0x55，鸿蒙 0.64/0.72 | 统一 token：0.32，任务详情 0.28 |
| 窗口动画带着遮罩一起动 | 非 edge-to-edge 底部表单使用平台窗口动画 | 所有宿主关闭窗口动画，面板自行控制 |
| 嵌套遮罩过暗 | 两层 0.64 叠加约 0.87 | 单层降到 0.32，两层约 0.54 |

## 3. Android 清单

### 3.1 任务详情/编辑面板

- 宿主：`app/src/main/java/com/qinghui/tasks/QhTaskDetailSheet.kt`，由 `QhTaskEditor.kt` 使用。
- 入口：任务行、FAB、日历任务、看板卡片、已完成归档、Agent 结果、快速操作“编辑”。
- 实现：全屏 `Dialog` + 自绘黑色遮罩；`decorFitsSystemWindows = false`，遮罩覆盖系统栏。
- 修复前：遮罩 alpha 与面板 `reveal` 共用 280 ms 进度，半途只有一半暗度。
- 现在：遮罩使用独立的 `scrimReveal`，140 ms 到位；面板仍用 280 ms 进入；展开到全屏时遮罩按
  共享规则回到 0。

### 3.2 公共底部表单 `QhBottomFormHost`

- 宿主：`app/src/main/java/com/qinghui/tasks/QhBottomFormHost.kt`。
- 入口与调用点：

| 调用点 | 用户入口 |
| --- | --- |
| `QuickAddDialog.kt` | 分享文本、快捷方式快速录入 |
| `QuickChecklistSheet.kt` | 编辑器/快速录入的待办清单 |
| `QuickDateTimeSheet.kt` | 编辑器与快速录入的日期时间 |
| `TaskFilterUi.kt` | 任务页筛选、保存筛选器 |
| `CalendarFilterSheet.kt` | 日历/矩阵筛选 |
| `TaskQuickActionsSheet.kt` | 任务行快捷操作 |
| `RepeatSettingsSheet.kt` | 日期时间面板内的重复设置 |
| `design/QhContextMenu.kt` | 长按任务/对象的底部操作菜单 |
| `AgentApprovalSheet.kt` | Agent 工具执行审批 |
| `AgentProviderSettingsPage.kt` | Agent 提供商设置 |

- 修复前：`decorFitsSystemWindows` 由调用点决定，5 个宿主遮罩停在系统栏内；所有宿主都保留
  平台 dim，和自绘遮罩叠成约 0.71–0.74；非 edge-to-edge 宿主还带平台窗口动画。
- 现在：全部使用全屏 Dialog、自绘 32% 遮罩、`setWindowAnimations(0)`、清除平台 dim；宿主统一
  处理状态栏/导航栏/横向安全区，面板内容不再各自重复加底部 inset。

### 3.3 侧栏

- 宿主：`app/src/main/java/com/qinghui/tasks/DrawerNavigation.kt`。
- 入口：任务页、日历、矩阵、“我的”的菜单按钮和左缘手势。
- 实现：Activity 内自绘遮罩，跟随 `DrawerState.currentOffset`，覆盖状态栏和导航栏。
- 现在：暗度读取 `QhOpacity.Overlay`（0.32），不再硬编码 0.28。

### 3.4 底部操作菜单

- 宿主：`app/src/main/java/com/qinghui/tasks/design/QhMenu.kt` 的 bottom 分支。
- 入口：任务页/日历顶栏“更多”，仅当外观设置为底部菜单时。
- 修复前：只有平台 60% dim，没有自绘遮罩，状态栏图标不同步。
- 现在：全屏 Dialog 内绘制 32% `QhScrim`，清除平台 dim，关闭窗口动画，状态栏/导航栏图标按
  主题设置。

### 3.5 居中对话框（AlertDialog 家族）

- 宿主：`app/src/main/java/com/qinghui/tasks/design/QhDialogHost.kt` 的 `QhCenteredDialog`，由
  `QhAlertDialog` 统一接入；各页面继续使用 `QhAlertDialog as AlertDialog`，不再直接创建
  Material3 对话框窗口。
- 入口：任务编辑删除/丢弃确认、同步/S3/冲突、管理、外部日历、Agent、筛选器保存、日期选择等。
- 现在：全屏 `Dialog` + `decorFitsSystemWindows = false` + 自绘 32% `QhScrim`；清除平台 dim，
  遮罩同时覆盖状态栏和导航栏；窗口图标颜色读取应用主题，强制浅色/深色时不会跟随系统反转。
- 卡片在遮罩内居中，长内容滚动，按钮区固定；点击遮罩、返回和取消关闭。

### 3.6 日期/时间选择器

- 宿主：`app/src/main/java/com/qinghui/tasks/design/QhPickers.kt`，三个选择器统一走
  `QhCenteredDialog`。
- 现在：与 3.5 共用整窗遮罩和系统栏图标规则，不再保留平台 32% dim 或系统栏内窗口。日期时间
  选择器从任务详情/快速录入叠在底部表单上时，状态栏和导航栏一起压暗。

### 3.7 底部操作菜单

- `design/QhMenu.kt` 与 `design/QhAgentModelMenu.kt` 的底部模式：全屏 Dialog、自绘 `QhScrim`、
  清除平台 dim，并把面板背景延伸到导航栏后面，只给内容加 `navigationBarsPadding()`，符合
  `bottomMenu.navigationBar = false`。

### 3.8 锚定菜单与下拉菜单

- `design/QhAnchoredMenuWindow.kt`：全屏透明窗口，显式清除平台 dim，同步宿主图标颜色；无遮罩，
  保持设计。
- `design/QhMenus.kt` 的 `DropdownMenu`：Popup，无遮罩，不覆盖系统栏，保持设计。

### 3.9 全屏草稿预览

- `appearance/AppearanceDraftPreview.kt`：全屏不透明页面，平台 dim 实际不可见；本次不改。

## 4. HarmonyOS 清单

### 4.1 公共模态宿主 `QhModalFrame`

- 宿主：`harmony/entry/src/main/ets/components/QhModalFrame.ets`，遮罩为 `QhModalBackdrop.ets`。
- 使用方：`QhFormHost`、`QhContentDialog`、`QhDialog`、`QhConfirmDialog`、`QhChoiceDialog`、
  `QhDatePickerDialog`、`QhTimePickerDialog` 及所有页面表单。
- 入口：快速录入、筛选、日期时间、重复、待办、标签、排期、管理编辑、同步/S3 表单、Agent 会话
  与设置、外部日历、最近删除、模板等。
- 修复前：遮罩和面板共用同一个 `animateTo(280 ms)`，遮罩跟着面板慢慢变暗；居中对话框没有入场
  动画；遮罩只覆盖页面内容区。
- 现在：遮罩使用独立的 `QhProgressMotion`，140 ms 渐入；面板按 `sheetMs` / `standardMs` 独立
  进入；居中对话框也有淡入。遮罩使用 `background(..., { ignoresLayoutSafeAreaEdges })` 向上下
  安全区绘制，并移除了会让扩展区域被离屏画布裁掉的 `renderGroup`。底部面板只扩展下边背景，
  操作内容继续留在安全区内。

### 4.2 任务详情

- 宿主：`harmony/entry/src/main/ets/components/QhTaskDetailSheet.ets`。
- 修复前：遮罩 alpha 由面板 `revealProgress` 驱动；单独改状态栏颜色，不改导航栏，关闭时还会
  还原成打开时的旧主题值。
- 现在：新增独立 `scrimProgress`（140 ms），共享规则仍为 `0.28 × scrim × (1 - expansion)`；
  遮罩与面板分别用背景安全区扩展覆盖上下边，避免被父层裁剪。

### 4.3 侧栏

- 宿主：`harmony/entry/src/main/ets/components/QhDrawerHost.ets`。
- 实现：32% 遮罩跟随拖动进度，位于目标页内，随抽屉面板边缘一起揭示。
- 面板与目标页遮罩各自用背景安全区扩展覆盖上下两条边，手势进度同时决定遮罩暗度与露出
  宽度。

### 4.4 底部操作菜单

- 宿主：`harmony/entry/src/main/ets/components/QhMenu.ets` 和
  `QhAgentModelMenu.ets` 的 `bindSheet` 分支。
- 修复前：系统 mask 使用 0.64/0.72，状态栏不参与。
- 现在：mask 使用 0.32 token；由系统 sheet 自身绘制和收回遮罩。

### 4.5 系统自定义对话框

- 宿主：`harmony/entry/src/main/ets/components/QhDialogWindow.ets`，`promptAction.openCustomDialog`。
- 入口：设置/“我的”的“关于清辉清单”，以及 Agent 的审批、删除、上下文和思考等系统窗口；
  支持居中、全屏和底部三种模式。
- 修复前：系统 mask 0.64/0.72，系统栏不参与。
- 现在：全部模式使用 `LevelMode.EMBEDDED + ImmersiveMode.EXTEND`，使对话框遮罩与覆盖层
  能覆盖状态栏和导航栏；mask 为 0.32。底部模式占满窗口并由内部 Stack 贴底，菜单背景扩展
  到手势区，禁用外层四角裁剪。

### 4.6 未使用遮罩的层

- `QhFieldMenuOverlay`（编辑器顶栏下拉）：透明点击区，无遮罩。
- `bindPopup` 锚定菜单：`mask` 透明，无遮罩。
- 原位搜索、页面级覆盖、Snackbar、下拉刷新、看板拖拽卡片：不是遮罩。
- 系统权限、分享、文件选择器、输入法：保持系统原生。

### 4.7 Gallery

- `harmony/entry/src/main/ets/pages/Gallery.ets` 的演示面板使用公共 `QhModalBackdrop`，随 token
  自动变为 0.32；Gallery 的系统栏也改由 `QhSystemBarScrim` 管理。

## 5. 系统栏实现

### Android

- Activity 使用 `enableEdgeToEdge()`，页面自己绘制状态栏底色。
- 所有自绘遮罩放在全屏 Dialog 或 Activity 根层，直接压暗页面绘制的状态栏/导航栏区域。
- 自绘遮罩的宿主关闭平台 dim 和窗口动画；平台 dim 的对话框统一由主题改为 0.32。
- `values-v27` 的导航栏颜色改为透明，避免弹层获得焦点时把底部导航栏重新刷成实色。

### HarmonyOS

- 原有逐帧合成系统栏颜色的方案已被透明系统栏取代。系统栏只按主题更新图标，底色由内容下方的 Surface 提供。抽屉的移动边界及右侧遮罩扩展到上下系统区，不能把整个状态栏染成单色。
- 窗口底色与应用 Surface 同步，避免非沉浸布局下系统栏露出默认浅灰。公共顶栏和底栏分别只把
  Surface 背景扩展到上、下安全区，标题与触控内容保持原位。
- 窗口对话框（我的、侧栏设置的关于和助手长按菜单）使用嵌入式沉浸覆盖层；底部模式的面板
  背景延伸到手势区。页内 `QhModalFrame`、任务详情和抽屉通过
  `ignoresLayoutSafeAreaEdges` 明确扩展遮罩或表面背景，不再依赖 `expandSafeArea` 在嵌套层
  中自行生效。系统 sheet 仍由 ArkUI 管理自己的遮罩；未改变系统权限弹窗。

## 6. 时序

| 动作 | 遮罩 | 面板 |
| --- | --- | --- |
| 打开底部面板 | 0 → 目标暗度，`scrimMillis = 140 ms` | 位移进入，`sheetMs = 280 ms` |
| 打开居中对话框 | 0 → 目标暗度，140 ms | 淡入，`standardMs = 180 ms` |
| 打开任务详情 | 0 → 0.28，140 ms | 位移进入，280 ms |
| 关闭任务详情 | 最后 140 ms 淡出 | 位移退出，280 ms |
| 拖动侧栏/任务详情 | 跟随手指进度 | 跟随手指进度 |
| 减少动态效果 | 直接终态 | 直接终态 |

## 7. 已知边界

- 嵌套弹层仍会叠两层遮罩（0.32 + 0.32 ≈ 0.54），用于表达层级；已从原来的约 0.87 降下来。
  实际存在嵌套的入口：
  - 任务详情 → 日期时间 → 重复设置/日期/时间/提醒；
  - 任务详情 → 待办、标签、筛选器、删除确认；
  - 快速录入 → 日期时间、待办、标签、日期/时间/提醒；
  - 筛选面板 → 删除筛选器确认；
  - 排期面板 → 日期/时间选择器；
  - 管理页 → 编辑器 → 筛选面板；
  - 同步/S3 页面在说明、确认和表单之间整页替换。
- 鸿蒙系统弹层由 ArkUI 管理 mask 动效。透明栏、背景安全区扩展和嵌入式覆盖层的最终合成
  仍需真机逐帧观察。
- 系统权限、分享、文件选择器和输入法保持平台原生外观。
- 本批未做设备验收；构建和自动测试结果见交付说明。

## 8. 验证

```sh
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
./gradlew :app:lintDebug
python3 tools/check_qh_visual_ownership.py
cd harmony && hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
cd harmony && hvigorw test --mode module -p product=default -p module=entry@default --no-daemon
```
