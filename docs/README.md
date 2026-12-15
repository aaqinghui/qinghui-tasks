# 清辉清单文档导航

按问题选一行，先读对应小节。当前需求、实现证据和版本历史分开维护。开发权限和必做检查见 [AGENTS.md](../AGENTS.md)。

| 我要做什么 | 从这里开始 | 需要深入时 |
|---|---|---|
| 看产品定位、安排工作 | [产品](PRODUCT.md) · [路线图和执行队列](ROADMAP.md) | [当前交付与未验证项](DELIVERY.md) |
| 找生产入口、排查架构 | [架构与写入路径](ARCHITECTURE.md) | [开发细则与交接](AGENT_REFERENCE.md) · [分支](BRANCHING.md) |
| 改页面或交互 | [体验一致性](EXPERIENCE_CONSISTENCY.md) · [页面目录](ui/PAGE_CATALOG.md) | [选组件](UI_BUILD_GUIDE.md) · [设计](DESIGN.md) · [遮罩与系统栏](UI_SCRIM.md) |
| 查公共组件与跨端差异 | [界面分层](UI_FOUNDATION.md) · [跨端契约](CROSS_PLATFORM_UI.md) | [Android](android/COMPONENTS.md) · [鸿蒙](harmony/COMPONENTS.md) · [交互示例](../design/parity/ANATOMY.md) |
| 查助手 | [页面体验与验收](AGENT_PAGE_UX.md) | [存储与运行时协议 §11–12](AGENT_PAGE_OVERHAUL.md) · [工具与审批](AGENT_TOOL_AUDIT.md) · [架构决策](adr/0003-agent-page-architecture.md) |
| 改数据、同步或账号 | [数据模型](DATA_MODEL.md) · [HTTP API](API.md) | [工作区隔离](USER_SYSTEM.md) · [同步集成](SYNC_INTEGRATION.md) |
| 部署、维护命令行或后台 | [部署及发布手册](AGENT_RELEASE_RUNBOOK.md) | [CLI](../tools/qinghui-cli/README.md) · [管理后台](ADMIN_CONSOLE.md) |
| 查鸿蒙平台或构建 | [鸿蒙架构](harmony/ARCHITECTURE.md) · [环境和构建](harmony/BUILD.md) | [ArkUI 交互](harmony/ARKUI_INTERACTIONS.md) · [签名](harmony/RELEASE_SIGNING.md) |
| 测试与诊断 | [测试分层](TEST_AUTOMATION.md) | [共享控制](SHARED_CONTROL_AUDIT.md) · [行为向量](parity/BEHAVIOR_VECTORS.md) · [性能专项](PERFORMANCE.md) |
| 发版、核对旧包 | [发布与 CI 签名](RELEASING.md) · [版本日志](releases/) | [早期交付](archive/DELIVERY_HISTORY.md) · [历史资料](archive/README.md) |

## 维护原则

- 同一事实只在所属文档更新，其他位置链接过去。路线图记录剩余工作，交付记录写提交、验证和未测项，发布日志只写对应版本。
- 旧计划被取代后，将仍有效的边界和证据移到对应章节。历史过程可从 Git 查阅。保留独立架构决策、签名摘要和设备证据。
- 移动文件前检查脚本、源码注释和站内引用。页面目录和测试证据由原生成流程维护。不要把历史计划当成新任务。
