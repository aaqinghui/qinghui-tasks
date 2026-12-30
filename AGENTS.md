# 清辉清单 Flutter Agent 入口

本文件是常驻规则。实现或审查前先判断任务是否涉及 UI、数据、原生能力或工具链，只读对应文档。

## 从一句需求开始

- **在推荐路线之前先验证前提。** 先用不含方案名的一句话说清用户要的结果。用户因某个顾虑提出的办法先当候选，明确指定的限制才固定。涉及平台、依赖、重写、数据归属或主流程时，主动查现有能力，按同一标准对比原提议与最强替代，说明推荐、代价和会使判断改变的证据。不要只在用户举例的项目中排名。关键前提改变时，在继续投入前[重新判断](docs/AI_DEVELOPMENT.md#decision)。明确的小修不额外加流程。

- 先辨清用户要的是解释、调研、原型、方案、实现还是合并。问原因只解释，只读请求不改文件。已授权的连续工作做到约定终点，无需逐阶段再请示。推送、发布、安装和破坏性操作分别确认授权。
- 新能力、行为含糊或跨模块变更先用 [产品规划技能](.agents/skills/qinghui-product-planning/SKILL.md)。明确小改动直接执行，缺陷先复现，延续任务先看最新交接。详见[工作流与验收示例](docs/AI_DEVELOPMENT.md)。不支持技能自动加载的客户端直接按链接读 Markdown 即可。
- 默认自行决定可逆且符合既有约定的细节。主流程分歧、不可恢复的数据影响或隐私授权不清时，先查证，再一次问清真正影响结果的选择，附推荐理由。其余独立工作继续。

## 1. 工作方式

- 每次新增或修改功能时，先按[功能数据同步开发规范](docs/SYNC_DEVELOPMENT.md)识别持久化数据和操作。即使需求未提同步，也对可跨端业务数据在同一变更内实现 HTTP、S3 与 WebDAV 双向同步、检查个人备份兼容并验证另一端结果。隐私资料按授权分组处理，设备专属或纯显示项记录排除理由。缺一端不能报完工。

- 连续实现默认直接推进，遇到影响交付范围的歧义或不可逆删除时再询问。调研、评审只读；实现才改文件。
- 每个独立变更形成一个逻辑提交。提交信息使用英文 Conventional Commits，例如 `feat(tasks): 支持左滑删除`、`fix(android): 修复提醒恢复`、`docs: 更新迁移记录`、`test(data): 覆盖事务重放`。类型和 scope 用英文，冒号后的描述可用中文；不要用“修复：”“文档：”作为类型。
- 不提交凭据、个人任务、截图、签名材料、构建产物或 `.dart_tool`。不推送、不改写已有提交。
- 修改前核对 `pwd`、`git status --short --branch`、`git worktree list`。主检出只用于合并和发布，不直接在 `main` 改动；从最新 `main` 用 `python3 tools/agent_worktree.py start "<type>/<slug>"` 创建独立 worktree（默认位于仓库同级 `../worktree/<repo>/<slug>`，不依赖 Codex），进入后运行 `python3 tools/agent_worktree.py check`。已在合规独立树（含宿主托管的外部树）则直接沿用，不覆盖用户已有修改。见 [docs/BRANCHING.md](docs/BRANCHING.md)。
- 修改生产行为前，先读本仓现有 Flutter 实现、[设计契约](design/README.md)和受影响测试。清辉清单已全面迁移到 Flutter：本仓是 Android、iOS、鸿蒙的唯一实现，旧原生仓库仅作迁移历史资料，不再作为开发、行为或验收参照；除主人明确要求外，不读取旧原生项目。视觉样式按产品决定采用 Material 3 或经选型验证的开源组件。
- 高风险数据、同步、原生边界或交互回归必须先在实际入口写出失败测试或失败行为向量，再修生产代码，并保留同一测试直到通过；禁止删除、跳过或放宽验收样例来换取绿灯。
- 用户未明确要求时不启动真机、模拟器、截图或安装应用。可以读取本仓既有截图、验收记录和设计契约。

## 2. 产品与 UI

- 本地优先：不需要账号和网络也能新增、修改、完成、删除、提醒和恢复。同步失败不能把已提交的本地写入显示成失败。
- 页面入口、信息层级、文案、主要动作和取消/返回/状态恢复以本仓当前 Flutter 实现和主人本轮需求为准；组件外观与动效可采用 Flutter Material 3 或经选型验证的开源组件。通用交互规则见 [docs/UI_INTERACTION_RULES.md](docs/UI_INTERACTION_RULES.md)。
- 优先使用 Flutter Material 3 和合适的成熟组件库；只在视觉、手势、动效或平台语义无法满足契约时自建。不要为了“统一”重新实现按钮、弹层、菜单、输入框和基础图标，也不要为对齐旧外观重写官方组件。候选库须固定版本、通过双 SDK 验证并遵守 [组件选型原则](docs/UI_PARITY.md)。
- 所有品牌颜色、圆角、间距、字号和动效常量来自 `design/tokens.json` 或其生成物。不得在页面散落裸色值和魔法尺寸。
- 新页面或交互要同步覆盖：浅/深色、200% 字号、安全区、键盘、返回、空态、加载、错误和读屏语义。滑动手势必须有非手势入口。
- 需求即使只写功能，涉及用户可见变化也要先加载 [qinghui-ui-parity](.agents/skills/qinghui-ui-parity/SKILL.md)，按[设计原则](docs/UI_DESIGN_PRINCIPLES.md)走一遍来源、首屏主动作、结果去向、误操作恢复和真实数据规模。查[现行组件和示例](docs/UI_COMPONENTS.md)，涉及位置或时序再查[动效规范](docs/UI_MOTION.md)。小改动在现有计划说明关键决定即可，复杂交互先试可操作原型。
- 交付前按 [UI 验收](docs/TESTING.md#ui-checks)从真实入口检查受影响场景。新增公共行为时同步示例与回归；只改动本次范围，发现其他问题单独记录。

## 2.1 代码注释与文件职责

- 注释服务于下一次修改代码的人和 AI，只写“为什么、约束、契约、迁移”，不重复代码字面。注释使用英文，用户可见文案仍用中文。
- 超过 400 行的文件，以及同步、迁移、跨端契约、原生桥接、Agent 工具文件：文件头用 3–6 行说明职责、关键不变量、对应另一端实现或共享契约路径。
- 公共领域模型、数据接口、同步协议、原生桥接和 Agent 工具入口使用 Dart `///` 文档注释，写清单位、空值语义、副作用和错误行为。
- 非显然的边界、失败降级、幂等、版本兼容、时区/重复规则、事务/回滚、缓存覆盖、账号隔离、状态恢复和手势冲突，在代码旁解释设计原因与改坏后的后果。
- 不写显而易见的赋值、布局行或 getter 注释；不写会随代码失效的行号和“当前实现”。改动非显然逻辑却没有对应注释，视为未完成。
- 单文件以不超过 2000 行为约束；超过 2000 行的存量文件登记在 `tool/file_size_budgets.json`，只允许逐步下降，新增或继续增长会被 `./scripts/check.sh` 拒绝。新增职责优先拆到独立纯函数模块，不要继续向巨型 Repository/页面堆代码。

## 3. 数据和平台边界

- Dart 应用层是任务数据的唯一业务写入者。页面、同步、助手工具和原生命令最终进入同一条命令路径。
- SQLite 事务同时写入业务变更、同步待发送记录以及命令回执或 Agent 操作账本。`mutationId` 必须在首次提交时生成并持久化。
- 区分本地数据集、服务器实例、账号、工作区和写入者代次。切换后，迟到回调不能修改新数据空间。
- 原生扩展不打开任务库。提醒只登记 Dart 生成的计划；卡片读取版本化只读快照；通知和卡片动作写带稳定 ID 的意图，不由原生层实现另一套任务规则。
- 凭据只进系统安全存储，不进入备份、日志或 WebView 页面。模型密钥不暴露给页面脚本。
- 外部日历是独立只读缓存，不进入任务表、统计或任务同步日志。
- 具体不变量见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) 和迁入的[数据模型](docs/reference/legacy/DATA_MODEL.md)。

## 4. 工具链与验证

- 使用固定工具链；不要随手执行全局 Flutter 升级。当前官方工具以 `flutter --version` 和锁文件为准。鸿蒙正式基线只能是 CPF 稳定标签，不跟预览分支。
- 鸿蒙未签名 HAP 用 `FLUTTER_OHOS=<cpf>/bin/flutter OHOS_COMMAND_LINE_TOOLS=<tools> ./scripts/build-ohos.sh` 验证；iOS 固定使用 CocoaPods，构建前先 `pod install`，见 [ADR 0004](docs/adr/0004-ios-cocoapods.md)。
- 受支持的最低 SDK 决定语言和依赖上限。当前使用直接 SQLite：`sqlite3` 2.x 与 `sqlite3_flutter_libs` 2.x，不用 Drift 代码生成；升级前必须核对鸿蒙原生库支持，不直接随 pub 更新到 3.x/current。原因见 [ADR 0001](docs/adr/0001-direct-sqlite.md)。
- 每次实现后运行 `./scripts/check.sh`。UI 变化另检查受控字体金图或 Widget 测试；数据/同步变化必须覆盖崩溃重放、重复回执、冲突和切号。不能用 Widget 测试代替真机系统验收。
- `./scripts/check.sh` 同时运行控制策略/交互规则生成物校验、87 项行为向量、142 项交互样例、测试完整性、隐私路径、文件大小预算与注释约束；不要只跑局部 `flutter test` 就宣称完成。
- 助手运行包源码在 `tools/agent-runtime/`；改动后运行 `./scripts/fetch-agent-runtime.sh` 重新生成并提交 `assets/agent/index.html`，`./scripts/check.sh` 与 `./scripts/package-flutter.sh` 会自动构建。不要手改压缩产物。
- 共享规则修改顺序：先改 `design/tokens.json`、`design/parity/control-policy.json`、`behavior-vectors.json`、`interaction-rules.json`，再运行对应 Dart 生成器或测试，不手改生成文件。测试样例不得通过删减数量、跳过或用弱断言绕过；行为向量文件保持完整共享契约，修改须经明确评审并同步更新校验摘要。
- 凭据、`.env`、数据库、签名材料、安装包不得入库；`scripts/check_privacy.sh` 依赖缺失或扫描失败会直接失败，修复工具链而不是忽略错误。
- 功能批次完成时加载 [qinghui-review-gate](.agents/skills/qinghui-review-gate/SKILL.md)。大改动至少做一轮独立只读审查，先关闭 P0/P1 再提交。仅要求提交不等于批准派遣外部评审。若缺授权或审查者，先完成实现和自查，标为待审。已有同一任务的独审结果时核实修复并复验，不循环派审。
- 完成状态写 [docs/MIGRATION_STATUS.md](docs/MIGRATION_STATUS.md)，明确区分源码、自动测试、构建和设备证据。

## 5. AI 开发工具

- 在仓库根运行 `python3 tools/ai_change_plan.py --base main` 预查累积差异与主干交叉点。工具只列建议。授权验证后可按[执行与接续](docs/AI_DEVELOPMENT.md#run)运行适用检查并记录进度。检查通过仍需按用户行为验收。主干已前移时按[合并流程](docs/AI_DEVELOPMENT.md#integration)核对实际组合树。

- Codex 项目配置位于 `.codex/config.toml`，启用内置 Dart/Flutter MCP（分析、测试、诊断、运行状态和 Widget 检查）。客户端通用配置位于 `.mcp.json`。
- 项目技能位于 `.agents/skills/`。先读任务对应技能，不把所有规则重复加载。
- 调研、旧原生历史资料与助手运行包说明见 [docs/AI_DEVELOPMENT.md](docs/AI_DEVELOPMENT.md)，助手架构见 [docs/ASSISTANT_ARCHITECTURE.md](docs/ASSISTANT_ARCHITECTURE.md)。使用 AI 生成测试和实现时，期望值来自固定契约或本仓现有行为，不让模型同时决定功能与验收标准。

## 6. 服务端、CLI 与管理后台

- 本仓库同时维护 Go 服务端、Web 管理后台与独立 CLI。旧原生代码保留在 `archive/legacy-native-1.11.0` 历史中。
- 服务端改动运行 `./scripts/check-all.sh server`（含 Go test/vet、真实 HTTP 同步契约与日历夹具），CLI/外部 Skill 运行 `./scripts/check-all.sh cli`。
- 管理后台使用 Node 26 和锁定的 pnpm，执行 `./scripts/check-all.sh admin`。嵌入文件只用于构建，不提交。修改跨模块接口后运行 `./scripts/check-all.sh`，部署相关改动另验 Docker 镜像。
- 发布步骤见 [发布规范](docs/RELEASING.md)。不得在生产数据或常用账号上执行测试。
