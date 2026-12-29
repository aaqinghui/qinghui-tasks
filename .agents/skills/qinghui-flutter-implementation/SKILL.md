---
name: qinghui-flutter-implementation
description: 清辉清单 Flutter 功能开发、缺陷修复和架构实现的工作流。涉及生产代码或验证入口时使用。
---

# 实施流程

已有方案先核对范围、最新基线与未验证项，按[交接约定](../../../docs/AI_DEVELOPMENT.md#resume)恢复。未确定的新功能先用[产品规划](../qinghui-product-planning/SKILL.md)。只读请求不转成实现。

只要用户能看到或操作这次变化，即使需求只提业务功能，也先使用 [qinghui-ui-parity](../qinghui-ui-parity/SKILL.md)。在现有实施记录中写明所选组件、动作前后位置与一个容易破坏的体验。让测试同时检查业务结果和用户看见的结果。

**功能默认包含同步。** 每次新增、修改或移除功能时，先按[功能数据同步开发规范](../../../docs/SYNC_DEVELOPMENT.md)登记业务字段和关系。即使用户只描述本地体验，可跨端的业务数据在同一改动接通 HTTP、S3 和 WebDAV 并核对备份，覆盖清空、删除、恢复和双端往返。复用已有传输路径时用实际新功能验证。无持久化变化或仅限本机时说明依据。

1. 读 [AGENTS.md](../../../AGENTS.md)、[架构](../../../docs/ARCHITECTURE.md)和当前阶段；助手相关改动另读 [助手架构](../../../docs/ASSISTANT_ARCHITECTURE.md)。
2. 从功能入口追到本仓现有实现、状态写入者、失败/取消/返回和最近测试。跨页问题按[本地功能回归](../../../docs/TESTING.md#本地功能回归)追踪同一任务及原始实例日期，先确认页面应显示的范围。只扩读到足以动手。
3. 对行为变化先固定输入与预期；高风险数据或同步变化先让回归在生产入口失败。
   同一失败测试修复后必须保留并通过；不得删除/跳过共享行为向量或用中间状态断言替代最终数据库/另一端结果。
4. 业务规则进入领域/应用层，页面不直接写 SQLite，原生层不复制任务规则。优先复用已有组件、Repository 和命令。
5. 同步更新测试、生成物和状态文档。共享规则先改 `design/parity/*.json` 或 `tokens.json` 再生成；改动 `tools/agent-runtime/` 后运行 `./scripts/fetch-agent-runtime.sh` 重新生成并提交 `assets/agent/index.html`；运行 `./scripts/check.sh`（含契约、运行包测试、测试完整性、隐私、文件预算和注释门禁）；数据变化另跑真实 SQLite/Go 服务端测试。
6. 按[合并流程](../../../docs/AI_DEVELOPMENT.md#integration)核对交叉改动。依据授权提交，类型和范围用英文，描述可用中文。把已验证的版本、未验的构建或设备行为及剩余风险分开写。

旧原生项目只作迁移历史资料，不再作为实现参照。复用本仓数据契约、设计 JSON 和测试向量，实现符合当前 Flutter 架构。

## 注释与维护

- 超过 400 行或承载同步/迁移/跨端/原生/Agent 契约的文件写 3–6 行英文文件头；公共类型和函数用 `///` 写契约。
- 解释非显然的幂等、冲突、事务、时区/重复、缓存、恢复和手势原因；不写重复代码字面的噪声注释。
- 单文件不超过 2000 行；存量超限文件按 `tool/file_size_budgets.json` 的棘轮只减不增，新增职责抽到独立领域模块。
- 新任务在独立 worktree/分支开发（`python3 tools/agent_worktree.py start "<type>/<slug>"`，默认同级 `../worktree/<repo>/<slug>`），`main` 仅合并发布，不使用 `codex/` 分支前缀。
