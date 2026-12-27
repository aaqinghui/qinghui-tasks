# 清辉清单 Flutter

本地优先的个人待办、日历与提醒应用。Android、iOS 与鸿蒙共享 Dart 业务和界面，SQLite 是设备上的事实源，[自托管 Go 服务](server/README.md)负责可选的多设备同步。

客户端统一使用 Flutter。旧原生版本和 [历史发布包](https://github.com/aaqinghui/qinghui-tasks/releases) 仍可查阅。切换源码不会升级已安装的应用。旧 Android 与 Flutter 使用相同包名，数据库不同，覆盖安装前请先备份并核验[数据交接](docs/HANDOFF.md)。

## 产品与工具

| 模块 | 入口 |
| --- | --- |
| 三端客户端 | [Flutter 架构](docs/ARCHITECTURE.md) · [交付状态](docs/MIGRATION_STATUS.md) |
| 自托管与管理 | [Go 服务端](server/README.md) · [Docker Compose](server/docker-compose.yml) · [管理后台](docs/ADMIN_CONSOLE.md) |
| 命令行与自动化 | [CLI 安装与设备登录](tools/qinghui-cli/README.md) · [外部 AI Skill](.agents/skills/qinghui-tasks/SKILL.md) |
| 协议与验证 | [HTTP API](docs/API.md) · [同步契约](tools/testdata/sync-contract/v1.json) · [发布流程](docs/RELEASING.md) |

运行 `flutter pub get --enforce-lockfile` 后，`./scripts/check.sh` 检查 Flutter 与助手运行包。安装 Go、Node 26 和 Python 3 后，`./scripts/check-all.sh` 增加后台构建、服务端和 CLI 测试，并通过临时 SQLite 与本地 HTTP 服务验证双向同步。可单独传入 `server`、`cli`、`admin` 或 `integration`。

## 当前功能

[交付记录](docs/MIGRATION_STATUS.md)按提交区分自动化测试、客户端构建和设备验证。[测试指南](docs/TESTING.md)列出了复现和验收入口。[迁移计划](MIGRATION_PLAN.md)与[逐页对照](docs/acceptance/README.md)用于查阅历史。

在“今天”添加任务会预填当天。清单内可以创建无日期任务，有排程的任务才进入对应日期的日历。以下规则适用于任务页和保存的日期筛选器。

- “未来 7 天”按开始日计算，从明天到第 7 天，包含首尾。原有同名筛选器也使用此范围。
- 跨日任务在结束日之后仍未完成才算过期。
- 单次改期或修改优先级，只影响该次。进入“安排今天”时按实际显示日期选取，若同一天有多次，可按原日期区分。

### 功能一览

- 本地 SQLite 任务、子步骤、标签、提醒、回收站和事务 outbox；
- 中文快速录入、任务编辑、父任务与提醒管理、完成撤销、搜索排序、手动上移下移、矩阵；
- 自定义清单创建、改名、配色、归档/恢复与同步，日/周/月/年/农历重复、截止日、单次实例修改/跳过/恢复与整系列编辑；
- 独立文件夹、保存的筛选器、分类与标签元数据管理、艾宾浩斯/自定义重复和任务拖拽排序；
- 月、周网格/周列表、三日、日、年和日程列表，时间轴重叠分栏、跨日投影、空白时段创建，农历、节气与节假日；
- 经服务端代理的只读外部日历订阅管理、独立离线缓存，以及日历分类/清单/标签/优先级筛选；
- 每日安排、清单模板、看板、每周回顾、个人 JSON 备份；
- HTTPS 登录、任务与组织器增量同步、冲突选择和单工作区隔离；
- 清辉助手：固定版本 Pi 运行时、流式 HTTP/SSE 桥、24 个本地工具、逐次审批、Markdown 与任务结果卡、会话历史与本地快照回退、多提供商档案、提示词库、自定义系统提示词和系统安全凭据；
- Android/iOS/鸿蒙的本地提醒、文件选择器与完成/稍后命令，分享文本接收与深链入口；鸿蒙提醒点击打开对应任务；
- Android/iOS 今日、五日周历与快速添加入口；鸿蒙 Form Kit 今日、五日周历与快速添加入口；
- Material 3 主题、四种清辉配色、浅深色、字号和已完成显示偏好。

Android/iOS 的桌面卡片可把完成动作持久化后交给 Dart；iOS 17+ 使用 App Intent，Android 直接写命令收件箱。iOS 通过 Share Extension、Android 与鸿蒙通过系统分享入口把文本/链接放入启动队列，再在应用内打开快速录入。鸿蒙桌面卡片和提醒采用“打开应用处理”的显式降级，不承诺冷进程内直接改任务。

默认无需登录。最初的个人迁移范围记录在 [ADR 0005](docs/adr/0005-personal-sync-scope.md)，后续能力与验证差异见[交付记录](docs/MIGRATION_STATUS.md)。覆盖安装前请按[交接手册](docs/HANDOFF.md)做好可恢复备份，核对应用身份、签名及实际版本。

[Android 首轮结果](docs/acceptance/ANDROID.md)保留当时的页面差异。当前交互以 [Flutter 界面规范](docs/UI_PARITY.md)为准，主机测试和调试构建均不能代替真机验收。

## 开发

```sh
./scripts/bootstrap.sh
./scripts/check.sh
```

iOS 模拟器构建使用 `cd ios && pod install && cd .. && flutter build ios --simulator --no-codesign --no-pub`。鸿蒙未签名 HAP 使用 `FLUTTER_OHOS=<cpf>/bin/flutter OHOS_COMMAND_LINE_TOOLS=<tools> ./scripts/build-ohos.sh`，签名包需要在本机配置 DevEco 调试证书。

涉及界面的新功能从[用户体验设计原则](docs/UI_DESIGN_PRINCIPLES.md)开始，按操作查[组件目录与开发展示页](docs/UI_COMPONENTS.md)、[动效规范](docs/UI_MOTION.md)和[界面验收](docs/TESTING.md#ui-checks)。

固定工具链、设计来源与 AI 开发约定见 [AGENTS.md](AGENTS.md)。架构见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)，界面规范见 [docs/UI_PARITY.md](docs/UI_PARITY.md)，通用交互规则见 [docs/UI_INTERACTION_RULES.md](docs/UI_INTERACTION_RULES.md)，助手契约见 [docs/ASSISTANT_ARCHITECTURE.md](docs/ASSISTANT_ARCHITECTURE.md)。

离线核对个人备份可使用：

```sh
dart run tool/handoff_check.dart backup <backup.json>
dart run tool/handoff_check.dart compare <before.json> <after.json>
```

## 参考

- [`design/`](design)：从上游项目迁入的 token、布局、控件、行为向量、图标和固定数据。
- [`docs/reference/legacy/`](docs/reference/legacy/) 保存迁移时的历史快照。现行入口见 [Flutter 架构](docs/ARCHITECTURE.md)、[HTTP API](docs/API.md) 与[助手契约](docs/ASSISTANT_ARCHITECTURE.md)。
- [`MIGRATION_PLAN.md`](MIGRATION_PLAN.md)：个人自用版的范围、阶段和验证方式。
- [`docs/adr/`](docs/adr)：工具链、SQLite、原生边界和本轮同步范围决策。
