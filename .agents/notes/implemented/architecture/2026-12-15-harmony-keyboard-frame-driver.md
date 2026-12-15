# Agent Note: 鸿蒙最新消息键盘关闭逐帧视口驱动

Status: implemented

## Problem

真机录屏显示，跟随最新消息时关闭键盘会出现两类错误：系统返回开始后约 25ms，消息已跳到
键盘关闭后的位置；使用输入法折叠键时，新进入视口的历史消息先出现在终态，与仍在移动的
消息重叠，输入框上方出现空白。阅读历史时的两种关闭方式基本正常。

上一版在 `Index` 中用 `animateTo` 隐式补间 `AgentPage` 的底部 inset，同时
`List.stackFromEnd(true)` 会按变化后的视口重排尾部。关闭阶段视口变大时，列表布局、新进入
视口的行和 ArkUI 隐式补间没有建立在同一个逐帧几何上，形成同一列表项处于不同坐标层的
中间状态。

## Decision

- `Window.KeyboardInfo.config` 是键盘动画配置来源。`keyboardWillShow` / `keyboardWillHide`
  直接给出最终高度或关闭目标以及系统曲线、时长与参数；线性、三次贝塞尔和插值弹簧由
  `AgentKeyboardMotion` 在显示帧中求值。只有设备不提供生命周期配置时才回退到既有弹簧参数。
- `Index` 在每个 `FrameCallback` 中写入当前实际高度，不再用 `animateTo` 包裹列表布局属性。
  `AgentPage` 的单一底部 inset 与 `stackFromEnd(true)` 因此只在每帧的真实几何上排布一次，
  关闭时新进入视口的消息不会按未来终态提前落位。
- 键盘动画期间 `keyboardMotionActive` 阻止 `scheduleFollow()` 追加程序化滚尾。历史阅读的
  `stackFromEnd(false)`、消息 ID 锚点和恢复路径保持不变。
- 系统返回与输入法折叠键优先从 `keyboardWillHide` 进入同一高度驱动流程；设备不提供
  生命周期事件时回退到 `keyboardHeightChange`。返回事件只请求 `hideTextInput()`；
  `didHide` 只负责结束会话，焦点与 inset 不提前清零；中途反向时新运动从当前已渲染高度
  继续。

## Alternatives considered

- **继续用 `animateTo` 补间底部 inset** — 代码最少，也沿用了系统弹簧形状，但真机已经证明
  布局补间与列表尾部锚定会产生消息分层和提前跳转，因此不再把隐式布局动画当作视口进度。
- **把整个消息区和输入区作为固定高度图层做 transform 动画** — transform 可以避免列表逐帧
  重排，但历史阅读需要在同一会话内切换视口裁剪与锚点；把键盘动画绑定到两种布局模式会引入
  新的状态边界，且与已正常工作的历史路径冲突。
- **固定延时后滚到底部或反复切换 `RESIZE` / `NONE`** — 这些手段不能建立同一帧的唯一几何
  来源，只会用新的时序掩盖旧竞争；继续关闭。

## Consequences

- **收益**：最新态键盘升降的每一帧只有一份实际高度，列表锚定、输入区和新增可见消息共享
  同一次布局；系统返回与折叠键共用同一生命周期入口；历史锚点实现未改动。
- **代价与已知上限**：弹簧参数在平台未提供 `config` 时由纯计算求值，其停止阈值可能与不同
  设备的原生实现存在亚帧级差异；`KeyboardInfo.config` 与 `FrameCallback` 的真实设备帧同步
  仍需真机录屏确认。每帧重排延续现有聊天列表方案，不扩展到其他页面或性能专项。

## Verification

- `AgentKeyboardMotion.test.ets` 覆盖线性、三次贝塞尔、两组弹簧的单调推进/收敛，以及中途
  反向从当前高度继续；`AgentKeyboardHost.test.ets` 与 `AgentKeyboardSession.test.ets` 保持
  会话、迟到 `didHide` 和关闭高度状态回归。
- `tools/test_ui_interaction_foundation.py` 约束生产接线使用 `KeyboardInfo.config`、
  `AgentKeyboardMotion`、逐帧回调、动画期禁用程序化跟随，并保留历史锚点与遮罩断言。
- 交付前执行 Hypium、`assembleHap`、共享 UI 测试和只读审查；未取得真机授权时不将自动测试
  表述为动画已通过真机验证。
