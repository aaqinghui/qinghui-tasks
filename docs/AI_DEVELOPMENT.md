# AI 开发工具与流程

## 仓库内工具

- `.codex/config.toml` 启动 Dart 内置 MCP：`dart mcp-server`。它提供分析器、测试、项目、运行状态和 Widget 检查工具。
- `.mcp.json` 为支持通用 MCP 配置的客户端提供同一入口。
- `.agents/skills/` 保存项目工作流：
  - `qinghui-flutter-implementation`：读契约、落代码、跑门禁。
  - [qinghui-ui-parity](../.agents/skills/qinghui-ui-parity/SKILL.md) 在新功能、界面修复和体验评审时使用，包含从使用情境到真实入口验收的路径。
  - `qinghui-review-gate`：功能收口前做只读反查。
- `scripts/bootstrap.sh` 获取锁定依赖，可选运行 `dart run tool/generate_design.dart`；`scripts/check.sh` 运行生成物检查、格式、分析和测试。
- 共享规则生成：`tool/generate_control_policy.dart`（控制策略）、`tool/generate_interaction_rules.dart`（142 项交互规则）和设计/农历生成器都必须通过 `--check`；测试完整性、隐私、文件预算和注释另有独立脚本。
- 新任务用 `python3 tools/agent_worktree.py start "<type>/<slug>"` 在仓库同级 `../worktree/<repo>/<slug>` 创建独立 worktree，`main` 只用于合并发布；分支不用 `codex/` 前缀，见 [BRANCHING.md](BRANCHING.md)。
- `design/parity/*.json` 是项目内的共享契约。跨页问题沿用[本地功能回归](TESTING.md#本地功能回归)的方法，核对同一任务和同一次重复实例。
- `qinghui-tasks` 是供外部 Agent 调用已安装 CLI 的 Skill。维护应用时使用上面的开发与评审技能，区分已发布命令和当前源码能力。

MCP 的设备列表、启动应用和截屏工具默认不用。读取本仓既有截图或验收记录不等于真机验收。

### 助手运行包

- 运行包源码在 `tools/agent-runtime/`（Pi 1.8.0，`src/*.mjs` 与 `test/*.test.mjs`）；`assets/agent/index.html` 是提交的构建产物，不手改压缩产物。
- `scripts/fetch-agent-runtime.sh`：缺少依赖时 `npm ci`，然后 `npm run build` 并写入 `assets/agent/index.html`。`scripts/check.sh` 会先执行它再跑 `npm test`；`scripts/package-flutter.sh` 打包前也会先执行，避免改过运行包源码却打进旧产物。
- 架构、工具契约、卡片协议与生命周期见 [docs/ASSISTANT_ARCHITECTURE.md](ASSISTANT_ARCHITECTURE.md)，验证分层见 [docs/TESTING.md](TESTING.md)。

## 一次功能怎样交给 AI

1. 用页面或业务场景命名目标。用户只描述想做的事也足够，开发者主动定位当前实现、同类入口与样例。涉及界面时在计划中回答[设计问题](UI_DESIGN_PRINCIPLES.md)，按[组件目录](UI_COMPONENTS.md)找复用方案，说明最容易失败的使用情境。
2. 固定输入、用户动作、预期结果、失败/取消/返回和非目标。
3. 先让测试或行为向量失败，再实现最小生产路径。
4. AI 运行格式化、分析、单测和相关 Widget 测试；数据变化另跑真实驱动与迁移测试。
5. 负责人检查差异和测试是否真的覆盖入口。设备权限、输入法、系统提醒、后台和卡片留作单独证据。

## 注释与职责约束

- 英文注释只写原因、约束和契约；超过 400 行或承担同步/迁移/跨端/原生/Agent 契约的文件写 3–6 行文件头。
- 公共模型、Repository、同步客户端、助手工具与原生桥接的公共入口写 `///` 文档注释。
- 单文件以 2000 行为约束；存量超限文件登记在 `tool/file_size_budgets.json`，只能逐步拆小。

## 旧原生仓库（仅历史资料）

清辉清单已全面迁移到 Flutter，Android、iOS 和鸿蒙共用本仓库的实现。合仓前的原生代码只作历史资料，除非明确要求研究旧版，否则不查旧项目。

- `docs/reference/legacy/` 保留迁移时的快照。现行能力查[架构](ARCHITECTURE.md)、[API](API.md)、[助手契约](ASSISTANT_ARCHITECTURE.md)和对应测试。
- 历史调研记录（如 `FLUTTER_FEEDBACK_*.md`、`REVIEW_FINDINGS.md`、`docs/history/assistant/`）
  中提到的旧端文件路径只用于理解当时结论，不构成当前实现依据。
- 任何脚本和文档都不得写入机器绝对路径。

## 提交与记录

提交示例：

```text
feat(app): 搭建清辉主题与主导航
feat(data): 增加本地任务事务与提醒计划
fix(ios): 修复键盘关闭后的焦点恢复
test(sync): 覆盖漏回执后的幂等重放
docs: 更新 M1 验证结果
```

不用中文冒号类型，例如“修复：”或“文档：”。不把未执行的真机项目写成通过。
