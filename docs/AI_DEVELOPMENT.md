# AI 开发工具与流程

## 仓库内工具

- `.codex/config.toml` 启动 Dart 内置 MCP：`dart mcp-server`。它提供分析器、测试、项目、运行状态和 Widget 检查工具。
- `.mcp.json` 为支持通用 MCP 配置的客户端提供同一入口。
- `.agents/skills/` 保存项目工作流：
  - `qinghui-flutter-implementation`：读契约、落代码、跑门禁。
  - `qinghui-ui-parity`：从 Android 入口追到状态和返回。
  - `qinghui-review-gate`：功能收口前做只读反查。
- `scripts/bootstrap.sh` 获取锁定依赖，可选运行 `dart run tool/generate_design.dart`；`scripts/check.sh` 运行生成物检查、格式、分析和测试。
- `design/parity/*.json` 与 `docs/reference/legacy/` 是上游项目迁入的独立验收预言。

MCP 的设备列表、启动应用和截屏工具默认不用。读取上游截图或源码不等于真机验收。

## 一次功能怎样交给 AI

1. 用页面或业务场景命名目标，附 Android 文件位置、设计登记项和现有 fixture。
2. 固定输入、用户动作、预期结果、失败/取消/返回和非目标。
3. 先让测试或行为向量失败，再实现最小生产路径。
4. AI 运行格式化、分析、单测和相关 Widget 测试；数据变化另跑真实驱动与迁移测试。
5. 负责人检查差异和测试是否真的覆盖入口。设备权限、输入法、系统提醒、后台和卡片留作单独证据。

## 上游仓库参照

只读参照来自公开仓库 <https://github.com/aaqinghui/qinghui-tasks>，本地开发时可用环境变量 `LEGACY_REPO` 指向自己的检出目录；任何脚本和文档都不得写入机器绝对路径。

- 视觉与交互：`design/`、`docs/ui/PAGE_CATALOG.md`、`app/src/main/java/com/qinghui/tasks/`
- 数据与同步：`docs/DATA_MODEL.md`、`docs/API.md`、`docs/SYNC_INTEGRATION.md`
- 助手：`docs/adr/0003-agent-page-architecture.md`、`docs/AGENT_PAGE_UX.md`、`docs/agent-tools.schema.json`
- 原生边界：`docs/harmony/REMINDERS.md`、`docs/harmony/WORK_SCHEDULER.md`、`docs/DESKTOP_WIDGETS.md`

关键契约已复制到 `docs/reference/legacy/`。实现不直接依赖旧仓库路径，若复制内容更新，在提交中同时更新本地副本。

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
