# HarmonyOS ArkUI 交互 API

2026-11-27 核对。工程的 `compatibleSdkVersion` 和 `targetSdkVersion` 均为 `26.0.0`（API 26），
本机 ETS SDK 为 `26.0.0.105`。0.2.0 的查证基线为 `c7942a7`，0.2.2 补入弹层状态归属、动画中断和跨来源验收。
[工程配置](../../harmony/build-profile.json5) · [华为开发者文档中心](https://developer.huawei.com/consumer/cn/doc/doccenter)

## 修改交互前怎么查

1. 从实际产品入口追到手势、焦点、布局或关闭动作的宿主。跨端对齐时对照 Android 生产调用，
   写清用户在按住、取消、松手和返回时看到什么，再从[鸿蒙组件目录](COMPONENTS.md)选已有的 `Qh*` 组件。
   [共享交互选件表](../UI_BUILD_GUIDE.md#interaction-ownership)
2. 在华为文档确认 API 的参数、触发时机、起始版本和设备限制，再以工程配套 SDK 的 `.d.ts`
   核对签名。框架组件声明在 `ets/component/`，Kit 声明在 `ets/kits/` 或 `ets/api/`。
   按[构建说明](BUILD.md)设置 `DEVECO_SDK_HOME` 后，可以直接复用下面的查找命令。

   ```bash
   sdk_ets="${DEVECO_SDK_HOME:?请先按 BUILD.md 设置 SDK 路径}/default/openharmony/ets"
   rg -n 'PanGestureInterface|offsetX' "$sdk_ets/component/gesture.d.ts"
   rg -n 'onGestureJudgeBegin\(|bindPopup\(|bindSheet\(|layoutWeight\(' "$sdk_ets/component/common.d.ts"
   rg -n 'onBackPressed\(|systemTransition\(|SLIDE_RIGHT' "$sdk_ets/component/nav_destination.d.ts"
   ```

3. 改动后用 `hvigorw` 构建，`hdc` 在独立设备上安装、启动并看日志。从生产入口复验受影响的
   操作。遇到新的平台约束，在本页补上官方原文链接、SDK 版本、使用位置和可复现的验证步骤，
   把设备、包版本、实际表现及待验证的情况记入相应的[验收记录](evidence/README.md)。

<a id="dialog-ownership"></a>

## 新功能如何接入弹窗和动效

从业务对象确定打开哪个视图。同一条只读记录可能从日期、搜索或通知进入，让入口只上报记录；在能够同时看到这些入口的宿主保存对象和关闭动作。例如 `Index` 只挂载一次 `QhExternalEventDialog`。各来源自己保留选中日期、原查询和滚动。需要短确认直接用 `QhDialog`，需要长正文或几个输入字段用 `QhContentDialog`。正文滚动、操作区、遮罩和返回均由组件接管。目标是系统独立窗口时用 `QhDialogWindow`，内容使用 `windowHosted`，遮罩由系统画一次。

`@BuilderParam` 传读写页面状态的正文时用 `body: () => { this.fields() }`。直接传 `this.fields` 会让 `this` 指向接收组件；嵌套内容可以编译通过，打开时才出错。表单数据或网格需预排版时，将就绪状态传给 `QhModalFrame`，让整个内容一起显现。检查器在 Hvigor 配置阶段检查正文和面板的绑定。[华为 @BuilderParam](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-Guides/arkts-builderparam/) · [生产表单](../../harmony/entry/src/main/ets/components/ExternalCalendarCreateDialog.ets)

中途可暂停或反向的位移只保存一个可见进度。拖动直接写入；松手时调用 `QhProgressMotion.settle`。ArkUI 的 `cancel()` 会额外送出一次终点帧，组件接管下一段动画前先让旧实例失效。否则用户刚回拖，上一段动画的末帧就会把页面拉回终点。月历的周行和当日内容按同一进度分配高度。[华为 Animator](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/js-apis-animator/) · [公共进度实现](../../harmony/entry/src/main/ets/components/QhProgressMotion.ets)

改动涉及同一个详情的多个入口时，用同一条合成记录、主题和逻辑尺寸，从每个入口点到详情再返回。打开后的控件树可直接比较正文、动作和实际位置。在 `harmony/` 下用 `python3 scripts/check-external-detail-sources.py 月历详情.json 搜索详情.json`。0.2.2 的原始两份控件树和月历展开、收起画面存于本机 `build/parity-022/device/`。组装新页面时查[实际组件和调用方](COMPONENTS.md)。

## 抽屉、日历与系统返回

### 拖动和手势竞争

- `PanGesture` 的 `onActionUpdate` 用于跟手更新。`GestureEvent.offsetX` 是相对按下位置的累计
  位移，单位为 vp。用初始位置加这次位移即可计算当前进度。用 `onActionEnd` 结算落点，
  `onActionCancel` 恢复起点。`UIContext.animateTo` 可用于松手吸附和按钮触发的过渡。
  [PanGesture](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-basic-gestures-pangesture/) · [GestureEvent](https://developer.huawei.com/consumer/cn/doc/harmonyOS-references/ts-gesture-common/) · [UIContext](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/arkts-apis-uicontext-uicontext/)
- `.priorityGesture` 会改变组件间的识别优先级，`.parallelGesture` 可让父子识别器同时响应。
  `.onGestureJudgeBegin` 从 API 11 可用，能按标签、触点及当前页面状态让指定手势继续系统判定
  或拒绝它。装饰层的命中范围由 `hitTestBehavior` 控制。接入前确认侧栏边缘、日期翻页、纵滚和
  长按排期分别由谁接管。
  [手势绑定](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-gesture-settings/) · [手势判定](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-gesture-customize-judge/) · [触摸测试](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-universal-attributes-hit-test-behavior/)
- **任务首页侧栏**使用 `QhDrawerHost`。侧栏和正文处于同一个水平容器，遮罩随正文移动。固定外层的 `PanGesture` 在手指按住时直接更新位移，松手时 `UIContext.createAnimator` 从当前画面吸附。吸附途中再次触摸，从已画出的位置继续。分类横条可横滚时，它自行接管手势。
  [侧栏宿主](../../harmony/entry/src/main/ets/components/QhDrawerHost.ets) · [华为 UIContext](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/arkts-apis-uicontext-uicontext/) · [松手前位置测试](../../harmony/scripts/verify-drawer-drag.py)
- **日、三日和周时间轴**使用 `QhCalendarAgenda`。与安卓 `QhCalendarAgenda.kt` 一样，横移达到 46 个逻辑像素后松手翻一页。外部日程按当前绘制行的日期查询。换页时，旧行可能再绘制一次；日期已离开投影就返回空集合。0.2.0 把旧行的日期换算成新数组的下标，导致 `Cannot read property timedEvents of undefined`。复验时左右各翻一次、短拖一次，核对日期和应用进程。
  [时间轴](../../harmony/entry/src/main/ets/components/QhCalendarAgenda.ets) · [设备脚本](../../harmony/scripts/verify-calendar-search-settings.py)

### 整屏子页返回

`Index` 将 `NavPathStack` 传给 `Navigation`，`pageMap` 构建的标准 `NavDestination` 选用
`systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)`（该枚举值从 API 15 可用）。
`onBackPressed` 返回 `true` 消费这次返回，例如关闭当前子页最上层表单，返回 `false` 交给导航栈。
在「我的」和侧栏设置各进一次外观，分别验收顶栏返回、系统左右边缘返回和回拖取消，核对来源、
子页滚动和草稿。
[应用壳源码](../../harmony/entry/src/main/ets/pages/Index.ets) · [Navigation 路由](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-navigation-jump/) · [NavDestination](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-basic-components-navdestination/)

## 锚定菜单、标签弹层与键盘

- **清单、优先级和更多**从 `QhMenuTrigger` 打开 `QhFieldMenuOverlay`。与安卓 `QhTaskEditorTopBar.kt` 一致，菜单放在编辑器顶栏下沿，清单靠左，红旗与更多靠右。详情的初始高度为四行优先级预留空间。短屏或大字号时，菜单在可用高度内滚动。点空白关闭并回到触发按钮，从「更多」进入下一层时交出焦点。系统 `bindPopup` 的 `placement` 允许随空间调整方向，适用于位置可变的浮层。
  [编辑器](../../harmony/entry/src/main/ets/pages/TaskEditorPage.ets) · [字段菜单](../../harmony/entry/src/main/ets/components/QhMenu.ets) · [华为 Popup](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-universal-attributes-popup/)
- **标签对话框**用 `QhProjectTagsDialog` 一次呈现标签、输入框和添加按钮。整张卡片构成一个渲染组，进入时只对这个组做一次轻微缩放。新增按钮紧邻名称输入框，「完成」关闭对话框。复验时打开对话框、输入标签、添加并保存任务，再次打开核对选中项。
  [标签对话框](../../harmony/entry/src/main/ets/components/QhProjectTagsDialog.ets) · [华为组件转场](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-transition-animation-component/)
- **键盘避让**由实际呈现的宿主管理。助手主会话设为 `KeyboardAvoidMode.NONE`，底栏只因子页隐藏，键盘期间保持挂载并位于键盘下方；`AgentPage` 用键盘高度计算单一内部 inset。开合动画优先读取 `keyboardWillShow` / `keyboardWillHide` 的 `KeyboardInfo.config` 曲线、时长和参数，由显示帧逐帧提交实际高度，不使用 `animateTo` 隐式补间列表布局；生命周期事件不可用时回退到 `keyboardHeightChange`。动画期间暂停程序化滚尾。外层页面、顶栏和背景不参与缩放，消息区不使用 `onAreaChange` 帧末追底。跟随最新消息时列表启用 `stackFromEnd`，尾部随视口抬升；阅读历史时关闭尾部锚定，按消息 ID 和相对视口顶部的偏移恢复阅读位置。聚焦输入框只管理焦点，不修改跟随状态。
  主对话 `TextArea` 显式使用 `stopBackPress(false)`，系统返回统一交给 `Index.onBackPress()`。
  输入框焦点仍有效时先收起键盘，关闭动画结束后清除焦点。后续返回才关闭子页或执行主分区规则。
  若关闭成功事件缺失，使用有限时兜底结束会话，避免后续返回一直被消费。
  `AgentKeyboardSession` 用同一个版本号处理关闭中重开和迟到的旧 `didHide`，新会话不会被旧动画结束。
  `bindSheet` 半模态独立使用 `SheetOptions.keyboardAvoidMode`（API 13+），
  气泡查看 `CustomPopupOptions.keyboardAvoidMode`。任务详情沿用 `QhTaskDetailSheet` 与
  `QhCaretDocument` 的正文和焦点接线。检查输入法升起中、停住后和关闭前的可见行与底部操作。
  [详情容器](../../harmony/entry/src/main/ets/components/QhTaskDetailSheet.ets) · [正文输入](../../harmony/entry/src/main/ets/components/QhCaretDocument.ets) · [UIContext 键盘避让](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/arkts-apis-uicontext-uicontext/) · [半模态](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-universal-attributes-sheet-transition/)
- **触屏与硬件键盘分开处理焦点。** 任务详情先用不可编辑的焦点占位接收初始焦点。
  `QhCaretDocument` 在只读状态关闭触摸聚焦和自动键盘，只有显式点文字后才请求输入焦点。
  编辑器菜单仅在键盘或手柄触发时把焦点移入第一项，触摸打开不移动焦点，避免长正文面板
  被系统滚抬。父手势接管任务行拖动时，行本身也不维护第二套按压底色。
  [任务行](../../harmony/entry/src/main/ets/components/QhTaskRow.ets) · [菜单宿主](../../harmony/entry/src/main/ets/components/QhMenu.ets)

### 任务详情统一宿主

任务列表、搜索结果、日历、矩阵和已完成归档都把所选任务交给 `Index` 根层的同一个
`TaskEditorPage`。它内部只挂载一份 `QhTaskDetailSheet`，负责遮罩、面板位移、返回和
输入法。子页不能另推一条任务详情路由，否则底层 `NavDestination` 的页面色会在遮罩下
露出。加载完成前详情宿主保持不可见，关闭则立即完成退出，不能等待业务数据。

## 设置靠顶、搜索整段点击与保存全宽

- **设置详情**在 `SettingsPlaceholderPage` 的顶栏下，用占剩余高度的 `Scroll` 承载外观、底栏
  页面、月视图显示和已完成任务。短内容靠顶时检查 `Scroll` 的内容对齐，可设
  `.align(Alignment.TopStart)`。`Column.justifyContent(FlexAlign.Start)` 管垂直主轴，
  `alignItems(HorizontalAlign.Start)` 管横向。四个入口分别在短内容和大字号下检查首卡位置、
  顶部间距和末项是否可滚到。
  [设置详情源码](../../harmony/entry/src/main/ets/pages/SettingsPlaceholderPage.ets) · [Scroll](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-container-scroll) · [Column](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-container-column/)
- **搜索范围**由 `QhInlineSearchBar.scopePicker` 布置。手机将两段放在输入框下方并铺满一行。可用宽度达 600vp、普通字号且选用行内排布时，两段可与输入框并排。在宽度已确定的 `Row` 中，两个直接子项
  用 `.layoutWeight(1)` 分配等宽空间，`QhChip` 内实际接收 `onClick` 的节点也要填满该段。
  同一个当前范围驱动视觉选中和 `accessibilitySelected`（API 13+）。分别点文字、两段靠中线
  及两段各自的留白，确认只切范围且保留关键词、输入焦点与搜索返回位置。
  [原页搜索栏源码](../../harmony/entry/src/main/ets/components/QhInlineSearchBar.ets) · [尺寸设置](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-universal-attributes-size) · [无障碍属性](https://developer.huawei.com/consumer/cn/doc/harmonyOS-references/ts-universal-attributes-accessibility/)
- **保存任务**从 `TaskEditorPage.editorSaveBar` 追到 `QhButton` 的点击节点。默认底部布局让按钮
  在页面边距内铺满操作行，详情宿主管理固定操作区的可用高度和安全区。点按钮左右空白应与点文字
  一样生效。分别核对键盘开关、长描述滚动、空标题禁用和保存中的防重复提交。
  [编辑器源码](../../harmony/entry/src/main/ets/pages/TaskEditorPage.ets) · [按钮源码](../../harmony/entry/src/main/ets/components/QhPrimitives.ets) · [安全区](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ts-universal-attributes-expand-safe-area/)

## 基线复验

2026-11-27 在独立 HarmonyOS 7.0.0（API 26）模拟器复验 `0.2.0 (2)`。本次重建时
`restool` 启动超时，设备验证采用此前经 `hvigorw` 构建、与 `c7942a7` 构建输入一致的
归档包。按独立模拟器重新签名并验签，`hdc` 安装、启动成功，`hilog` 读到 `EntryAbility created`。
[原构建记录](../archive/harmony/UI_PARITY_0_2.md#集中验证)

打开任务首页，将 `QH_HDC_TARGET` 指向本批独立设备，在 `harmony/` 下运行 `python3 scripts/verify-drawer-drag.py`。
打开和关闭时，手指按住横移 330px，正文在松手前各随动 330px，松手后分别停在全开和全关位置。

## 0.2.1（3）本轮设备结果

2026-11-27，独立 API 26 模拟器，390 × 844vp。以下结果来自正常入口与合成任务。

| 操作 | 观察结果 |
| --- | --- |
| 在任务首页拖开侧栏，在侧栏内向右拖动关闭 | 手指按住横移 293px，打开时交界从 0 到 293px，关闭时从 984 到 691px。两侧容器的边缘始终在采样点相接。松手后分别到达全开和全关。 |
| 在日视图左右翻页、短距离回拖 | 日期分别前进一天和返回原日，短拖保留原日，三次操作中应用进程相同。上一版在相同入口读到过期日期的 `timedEvents` 时退出。 |
| 从「我的」进入外观、底栏页面、月视图显示、已完成任务 | 标题文字下沿到首个设置文字上沿分别为 112、175、112、127px。 |
| 在任务页展开搜索，点分界两侧 | 输入框下方的两段各占 525px，在 x=585px 处相接。分别点分界两侧 3px，选择正确切换。 |
| 在任务详情点击清单、红旗和更多 | 三个菜单均开在顶栏下方。红旗底沿为 y=1695px，菜单从 y=1710px 开始，四项均可见。 |
| 从详情打开标签 | 标签、输入框、添加与「完成」在同一弹窗可见，输入框和添加按钮在同一行。 |
| 保存合成任务并重新打开 | 默认底部布局的可点击横向范围为 x=48 至 1122px，点左边距内 15px 即可保存。重新打开同一任务，优先级正确。另走通选用顶部操作布局时的保存。 |

复现日历、搜索和设置路径可运行 `scripts/verify-calendar-search-settings.py`，抽屉用 `scripts/verify-drawer-drag.py`。同批 `hvigorw` 构建和 Hypium 的 252 项测试通过。手机与模拟器使用同一份未签名 HAP 的 59 项原始内容，分别使用对应设备描述文件签名。原始日志、截图与手机包并置于本机构建目录 `harmony/build/interaction-021/`。

## 0.2.2 集中验证记录

独立 API 26 模拟器的视口为 390 × 844 vp。`harmony/build/parity-022/` 中保留本批实际截图、控件树、安装与验签日志。SHA-256 在该目录的 `payload-verification.txt`。系统动画和物理机手势图标仍需在对应设备上观察。

| 从哪里操作 | 实际观察 | 本地证据（`device/`） |
| --- | --- | --- |
| 任务主页，拖住侧栏后再松手 | 手指移动 293 px，打开时侧栏也走了 293 px；关闭时从 984 px 移到 691 px，再吸附。 | `held-drawer.log` |
| 日历→日视图；搜索→两个范围；我的→四个偏好页 | 左右翻日和短拖后进程仍在；两个范围各宽 525 px，中线两侧均可点。四个偏好页的首项靠近页头。 | `day-search-settings.log` |
| 月历→选日→收起 | 在点选前、展开途中、展开后及收起途中保存画面。当天任务与只读日程在面板顶部，收起后恢复整个同月。 | `expand.png`、`collapse.png`、`month-expanded.json` |
| 月历展开、日历搜索→外部日程 | 同一条记录的八项文字和动作位置均一致。系统返回分别恢复日期和原查询。 | `dialog-comparison.txt`、`external-calendar-detail.json`、`external-search-detail.json` |
| 我的→外部日历订阅，点击刷新、添加和取消 | 实际 ICS 来源刷新时间更新；添加时可选 ICS 或 CalDAV，取消回到原订阅。旧版缓存迁移后保留原窗口。 | `subscription-refresh.log`、`schema-before.txt`、`schema-after.txt` |
| 任务→更多→删除；生活→最近删除→恢复 | 一次点击恢复到原收集箱。返回仍在生活分类，退出并冷启动继续显示生活。随后从应用的同步入口拉到了独立客户端写入的分类。 | `trash-sync.log`、`trash-before-restore.json`、`category-home-after-trash.json` |
| 我的→关于清辉清单 | 居中弹窗一次出现，点「知道了」回原设置入口。 | `about-single-dialog.jpeg`、`about-single-dialog.json` |
| 任务详情→清单、更多和红旗，标签与保存 | 三个菜单全部位于触发按钮下方。标签输入和添加同行。保存控件宽 1074 px，点其左侧后重新打开任务，修改后的优先级已保留。 | `editor-final.log`、`editor-priority.jpeg`、`editor-tags.jpeg`、`editor-save.jpeg` |
| 安卓与鸿蒙→管理→分类→同步与备份 | 安卓将同一分类改名后，鸿蒙显示新名且 ID 相同。鸿蒙新建另一分类，安卓拉取后在管理页显示它。使用同一隔离工作区。 | `android-to-harmony.log`、`category-from-android.json`、`harmony-to-android.log`，安卓包归档中的 `evidence/category-from-harmony.xml` |
