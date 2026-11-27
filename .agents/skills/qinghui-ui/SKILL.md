---
name: qinghui-ui
description: 清辉清单的页面设计与组件选用。团队新增功能页面、改版现有界面、选择按钮或弹层、评审交互或为 Android、HarmonyOS、后续 iOS 补公共组件时使用。适用于品牌界面与跨端交接。
---

# 为清辉清单搭一个页面

1. 打开[新页面设计与组件选用指南](../../../docs/UI_BUILD_GUIDE.md)。按用户要做的事选择页面形式，写清入口、主动作和返回落点。
2. 从[用途表](../../../docs/UI_BUILD_GUIDE.md#component-lookup)找对应平台的真实声明，再沿[接线目录](../../../design/parity/presentations.json)核对生产调用方、公共宿主与返回来源。在[动作表](../../../design/parity/actions.json)分别登记打开整页与在原页填写表单的动作，追到对应函数的实际分支。按[补库判断](../../../docs/UI_BUILD_GUIDE.md#reuse-or-add)决定直接复用、扩充变体、局部组合或补公共库。明确区分演示件、待移植角色与可直接调用的组件。
3. 填写[新页面开工单](../../../docs/UI_BUILD_GUIDE.md#page-brief)，对照[手册第 6 页](../../../design/ui-guide.html#p6)画正常状态及一个关键交互。已有项目页面仅在用户任务相同的地方作为参考。
4. 共享设计和组件契约由负责人在 `main` 维护。平台实现和差异记录在各自功能分支，验收沿本批改动的真实入口走一遍。分支、验收和交付遵循[项目开发约定](../../../AGENTS.md)。
