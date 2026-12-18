# 清辉清单 Flutter Agent 入口

本文件是常驻规则。实现或审查前先判断任务是否涉及 UI、数据、原生能力或工具链，只读对应文档。

## 1. 工作方式

- 连续实现默认直接推进，范围不清或涉及不可逆删除时再询问。调研、评审只读；实现才改文件。
- 每个独立变更形成一个逻辑提交。提交信息使用英文 Conventional Commits，例如 `feat(tasks): 支持左滑删除`、`fix(android): 修复提醒恢复`、`docs: 更新迁移记录`、`test(data): 覆盖事务重放`。类型和 scope 用英文，冒号后的描述可用中文；不要用“修复：”“文档：”作为类型。
- 不提交凭据、个人任务、截图、签名材料、构建产物或 `.dart_tool`。不推送、不改写已有提交。
- 修改生产行为前，先读对应 Android 实现、[设计契约](design/README.md)和受影响测试。Android 是默认视觉与操作参照；差异必须落在已记录的平台能力内。
- 用户未明确要求时不启动真机、模拟器、截图或安装应用。可以读取上游源码、视觉基线和现有截图。

## 2. 产品与 UI

- 本地优先：不需要账号和网络也能新增、修改、完成、删除、提醒和恢复。同步失败不能把已提交的本地写入显示成失败。
- 页面布局、信息层级、文案和用户动作以 Android 当前行为为准。先复现来源、内容、主要动作、取消/返回和状态恢复，再组合组件。
- 优先使用 Flutter Material 3 和合适的成熟组件库；只在视觉、手势、动效或平台语义无法满足契约时自建。不要为了“统一”重新实现按钮、弹层、菜单、输入框和基础图标。
- 所有品牌颜色、圆角、间距、字号和动效常量来自 `design/tokens.json` 或其生成物。不得在页面散落裸色值和魔法尺寸。
- 新页面或交互要同步覆盖：浅/深色、200% 字号、安全区、键盘、返回、空态、加载、错误和读屏语义。滑动手势必须有非手势入口。
- 开始 UI 工作前加载 [qinghui-ui-parity](.agents/skills/qinghui-ui-parity/SKILL.md)。新实现不得用旧原生组件库的默认外观覆盖 Android 参照。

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
- 功能批次完成时加载 [qinghui-review-gate](.agents/skills/qinghui-review-gate/SKILL.md)。大改动至少做一轮独立只读审查，先关闭 P0/P1 再提交。
- 完成状态写 [docs/MIGRATION_STATUS.md](docs/MIGRATION_STATUS.md)，明确区分源码、自动测试、构建和设备证据。

## 5. AI 开发工具

- Codex 项目配置位于 `.codex/config.toml`，启用内置 Dart/Flutter MCP（分析、测试、诊断、运行状态和 Widget 检查）。客户端通用配置位于 `.mcp.json`。
- 项目技能位于 `.agents/skills/`。先读任务对应技能，不把所有规则重复加载。
- 调研与上游仓库说明见 [docs/AI_DEVELOPMENT.md](docs/AI_DEVELOPMENT.md)。使用 AI 生成测试和实现时，期望值来自固定契约或 Android 生产行为，不让模型同时决定功能与验收标准。
