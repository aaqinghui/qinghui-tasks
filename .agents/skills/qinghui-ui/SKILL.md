---
name: qinghui-ui
description: 清辉清单的页面设计、一致性修复与组件选用。团队新增功能页面、调查 Android 与 HarmonyOS 偏差、改版现有界面、选择按钮或弹层、评审交互或补公共组件时使用。
---

# 为清辉清单搭一个页面或修一致性问题

1. 修复已有界面、公共组件或跨端偏差时，先走[修 Bug 或修改公共组件](../../../docs/UI_BUILD_GUIDE.md#bug-fix-workflow)。把用户原话转成可观察结果，追 Android 与鸿蒙的生产链路，列出全部同类入口和受影响状态。新页面则打开[新页面设计与组件选用指南](../../../docs/UI_BUILD_GUIDE.md)，写清入口、主动作和返回落点。
2. 从[用途表](../../../docs/UI_BUILD_GUIDE.md#component-lookup)找对应平台的真实声明，再沿[接线目录](../../../design/parity/presentations.json)核对生产调用方、公共宿主与返回来源。在[动作表](../../../design/parity/actions.json)分别登记打开整页与在原页填写表单的动作，追到对应函数的实际分支。按[补库判断](../../../docs/UI_BUILD_GUIDE.md#reuse-or-add)决定直接复用、扩充变体、局部组合或补公共库。明确区分演示件、待移植角色与可直接调用的组件。
3. 修改公共组件前用生产符号搜索全部调用方。Android 是默认行为参照，需求方确认的例外先写入共享契约和复盘。分别验证普通按压、拖动、选中、菜单打开、键盘焦点、取消和返回，不用一个状态代表全部交互。
4. 新页面填写[新页面开工单](../../../docs/UI_BUILD_GUIDE.md#page-brief)，对照[手册第 6 页](../../../design/ui-guide.html#p6)画正常状态及一个关键交互。已有项目页面仅在用户任务相同的地方作为参考。
5. 共享设计和组件契约由负责人在 `main` 维护。Android 与 HarmonyOS 实现和差异记录在各自隔离分支，验收沿本批改动的真实入口走一遍。负责人直接完成两端调查、实现、自检、集成、设备操作、打包与合并，不把默认开发流程派给其他 Bot。分支、验收和交付遵循[项目开发约定](../../../AGENTS.md)及[负责人交付门禁](../qinghui-lead-implementation/SKILL.md)。
