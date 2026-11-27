# HarmonyOS ArkUI 交互 API

2026-11-27 核对。工程的 `compatibleSdkVersion` 和 `targetSdkVersion` 均为 `26.0.0`（API 26），
本机 ETS SDK 为 `26.0.0.105`。文中的生产入口以 `c7942a7` 为查证基线。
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
- **任务首页侧栏**由 `Index.homeWithDrawer` 的固定外层识别滑动，共用 `drawerProgress` 驱动正文、
  侧栏和遮罩。核对停在半途、回拖、短拖取消和快速开合，按住时三层进度应一致，关闭后正文可点。
  同时检查侧栏分类条横滚，以及全屏子页和搜索开启时的手势归属。
  [应用壳源码](../../harmony/entry/src/main/ets/pages/Index.ets) · [既有跟手验证](UI_PARITY_0_2.md#集中验证)
- **日历日／三日／周视图**从 `CalendarWorkspace.agendaView` 进入 `QhCalendarAgenda`，回调
  `onShiftPage` 把翻页交回日历宿主。保持识别手势的外层稳定，拖动只更新显示位置，松手一次只翻
  一页，取消恢复。接入 `Swiper` 时，`onGestureSwipe`（API 10+）可读跟手位移，选定页用
  `onChange`。当前时间轴的入口是 `PanGesture`。在日视图的非边缘空档验证左右各翻一次、短拖
  取消、再纵滚和长按排期。若闪退，记录滑动起区、方向、当时日期、设备版本和对应的 `hilog` 崩溃栈。
  [时间轴源码](../../harmony/entry/src/main/ets/components/QhCalendarAgenda.ets) · [日历宿主](../../harmony/entry/src/main/ets/components/CalendarWorkspace.ets) · [Swiper](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-container-swiper/)

### 整屏子页返回

`Index` 将 `NavPathStack` 传给 `Navigation`，`pageMap` 构建的标准 `NavDestination` 选用
`systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)`（该枚举值从 API 15 可用）。
`onBackPressed` 返回 `true` 消费这次返回，例如关闭当前子页最上层表单，返回 `false` 交给导航栈。
在「我的」和侧栏设置各进一次外观，分别验收顶栏返回、系统左右边缘返回和回拖取消，核对来源、
子页滚动和草稿。
[应用壳源码](../../harmony/entry/src/main/ets/pages/Index.ets) · [Navigation 路由](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-navigation-jump/) · [NavDestination](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-basic-components-navdestination/)

## 锚定菜单、标签弹层与键盘

- **红旗与清单菜单**共用 `QhMenu`。任务详情的字段菜单用 `anchored: true`，由触发控件上的
  `bindPopup` 提供浮层。`Placement.BottomLeft` 和 `Placement.BottomRight` 表示优先放在下方，
  空间不足时系统可以调整位置。`avoidTarget: AvoidanceMode.AVOID_AROUND_TARGET`（API 20+）
  允许空间不足时压缩气泡，长内容要能滚动。排查菜单朝上时，先量锚点到可见区域底边的空间，
  看详情面板初始高度、安全区和键盘。复验默认下拉位置、窄屏大字号、点外部关闭和关闭后的焦点。
  [任务编辑入口](../../harmony/entry/src/main/ets/pages/TaskEditorPage.ets) · [QhMenu 源码](../../harmony/entry/src/main/ets/components/QhMenu.ets) · [Popup 控制](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-universal-attributes-popup/)
- **编辑标签**由 `QhProjectTagsDialog` 把标签列表、名称输入和动作放进同一个面板。`transition`
  与 `TransitionEffect.combine` 可定义整块内容出现和消失的效果。打开前准备草稿和可展示项，
  检查首个可见画面中输入框与面板同时出现。再点入输入、切换焦点、收键盘和关闭，观察遮罩、
  高度和焦点是否稳定。
  [标签弹层源码](../../harmony/entry/src/main/ets/components/QhProjectTagsDialog.ets) · [组件转场](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-transition-animation-component/)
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
- **搜索范围**由 `QhInlineSearchBar.scopePicker` 布置。在宽度已确定的 `Row` 中，两个直接子项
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
