# HarmonyOS ArkUI 交互 API

2026-11-27 核对。工程的 `compatibleSdkVersion` 和 `targetSdkVersion` 均为 `26.0.0`（API 26），
本机 ETS SDK 为 `26.0.0.105`。0.2.0 的查证基线为 `c7942a7`，下列入口已按 0.2.1 修订。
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
- **键盘避让**由实际呈现的宿主管理。`Index` 为页面配置 `UIContext.setKeyboardAvoidMode`，
  页面设置只作用于页面。`bindSheet` 半模态使用 `SheetOptions.keyboardAvoidMode`（API 13+），
  气泡查看 `CustomPopupOptions.keyboardAvoidMode`。任务详情沿用 `QhTaskDetailSheet` 与
  `QhCaretDocument` 的正文和焦点接线。检查输入法升起中、停住后和关闭前的可见行与底部操作。
  [详情容器](../../harmony/entry/src/main/ets/components/QhTaskDetailSheet.ets) · [正文输入](../../harmony/entry/src/main/ets/components/QhCaretDocument.ets) · [UIContext 键盘避让](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/arkts-apis-uicontext-uicontext/) · [半模态](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-universal-attributes-sheet-transition/)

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
[原构建记录](UI_PARITY_0_2.md#集中验证)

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
