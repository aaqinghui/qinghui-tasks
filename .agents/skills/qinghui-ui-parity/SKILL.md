---
name: qinghui-ui-parity
description: 以 Android 现有页面为参照实现或修复 Flutter 页面布局和交互。涉及用户可见界面时使用。
---

# 从 Android 行为到 Flutter 页面

1. 写清用户来源页、触发动作、核心信息、成功、失败、取消、返回和重启恢复。
2. 查 [UI_PARITY](../../../docs/UI_PARITY.md)、`design/parity/presentations.json`、`actions.json`、对应 Android 页面和视觉基线行为。
3. 行为沿用 Android：入口、信息层级、文案、主要动作和返回落点不变；视觉按产品决策使用 Material 3 与 token，不要求复刻旧控件的形状、尺寸或动效时长。
4. 按组件选型顺序：官方 Material 3/已有主题组件 → 成熟开源组件（固定版本、双 SDK 验证）→ 仅因契约缺口自建。不得为旧外观重写基础组件，也不要增加第二套组件封装或主题库。
5. 用 token 定义颜色、圆角、间距、字号和动效。浅/深色、安全区、200% 字号、键盘、焦点和读屏一起实现。
6. Widget 测试覆盖入口、动作中间态、取消、返回和状态恢复。需要设备输入法、权限或系统卡片时单列证据。

不得把“组件存在”或 `flutter analyze` 通过写成界面一致。不移动用户熟悉的保存、完成、排序和返回位置。
