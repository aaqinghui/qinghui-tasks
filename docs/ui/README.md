# UI 文档入口

日常开发和评审只需要从这里进入：

- [页面目录](PAGE_CATALOG.md)：由 `python3 tools/generate_page_catalog.py` 从 `design/parity/presentations.json`、`actions.json`、`interaction-journeys.json` 生成。每个页面与场景列呈现类型、两端入口、入口/返回检查和已登记动作；没有动作的场景写“尚未登记”，组件演示等明确无产品入口的场景写“已声明无可操作入口”。
- [体验一致性](../EXPERIENCE_CONSISTENCY.md)：共同体验、状态矩阵和证据等级。
- [新页面设计与组件选用指南](../UI_BUILD_GUIDE.md)：开工单、控件来源、组件复用和补库判断。
- [双端界面基础](../UI_FOUNDATION.md)：宿主、导航和平台机制。
- [跨端组件契约](../CROSS_PLATFORM_UI.md)：组件角色、状态和平台映射。
- [界面与交互规范](../DESIGN.md)：全局视觉、文案和导航规则。
- [组件组合与交互](../../design/parity/ANATOMY.md)：槽位、事件和共享交互。
- [注册表](../../design/parity/README.md)：`presentations.json`、`actions.json`、`components.json`、`interaction-rules.json` 的维护说明。

规则：页面/动作优先改注册表，再运行 `python3 tools/generate_page_catalog.py` 更新页面目录；不要手工编辑生成文件。新增页面如果页面目录没有动作，先补 `actions.json`，否则视为契约未完成。
