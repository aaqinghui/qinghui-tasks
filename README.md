# 清辉清单 Flutter

本地优先的个人待办、日历与提醒应用。Android、iOS 与鸿蒙共享 Dart 业务和界面，SQLite 是设备上的事实源，[自托管 Go 服务](server/README.md)负责可选的多设备同步。

**1.12.0 客户端发布准备中** · [更新日志](docs/releases/v1.12.0.md) · [升级与备份](docs/HANDOFF.md) · [发布前审查](docs/releases/v1.12.0-review.md)

[历史发布包](https://github.com/aaqinghui/qinghui-tasks/releases)中的 Android 1.11.0 与当前 Flutter 客户端包名相同，数据库不同。1.12.0 增加旧库识别、应用内安全副本和首次迁移核对。真实签名覆盖安装尚未验证，请先保留原安装与应用外备份，不要卸载或清除数据。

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

- “未来 7 天”按开始日计算，从今天到 6 天后，包含首尾。原有同名筛选器也使用此范围。
- 跨日任务在结束日之后仍未完成才算过期。
- 单次改期或修改优先级，只影响该次。进入“安排今天”时按实际显示日期选取，若同一天有多次，可按原日期区分。

### 功能一览

- **任务与整理**　中文快速录入、Markdown 描述、子步骤、提醒与撤销、回收站、任务动态和历史文字恢复。支持文件夹、清单模板、归档与恢复、看板、分类、标签、搜索筛选和拖拽排序。
- **日历与重复**　列表、月历、周、三日、日和年视图。支持时间轴重叠分栏、空白时段创建、跨日排期、农历与节假日、艾宾浩斯和自定义重复、单次例外与整系列编辑。
- **关联与导入导出**　只读关联本机日历、在线订阅与离线缓存、ICS 日历文件与 CSV 任务文件导入导出。恢复清辉数据结构请用个人 JSON 备份。
- **习惯与回顾**　打卡、补记、撤销、日志、热力图与周期达标统计。可查看任务统计、每周回顾及每日安排。
- **矩阵**　自定义重要和紧急的判断条件，切换方案、指定例外、预览变化、查看归类原因和撤销修改。
- **清辉助手**　30 个本地工具，支持矩阵试算、写入审批、结果卡片、历史会话和本机记录回退。可独立配置模型、快捷词与系统指令。
- **同步与备份**　清辉服务器、WebDAV、S3 三选一，支持冲突处理。两个文件通道可在新位置启用增量同步。昵称、主导航等按目标单独授权。
- **导航与外观**　侧滑打开抽屉、底栏横滑或四个常用页面加“更多”，支持页面排序、四种配色、浅深色、字号和已完成显示偏好。
- **系统入口**　Android、iOS 和鸿蒙支持本地提醒、分享接收与深链。Android 和鸿蒙有八种桌面小组件，iOS 提供今日与周历组件。

桌面卡片的完成操作由 Dart 处理。iOS 17+ 使用 App Intent，Android 写入命令收件箱，鸿蒙通过卡片消息转交，必要时打开应用处理。实际后台执行受系统限制。三端的分享入口可接收文本或链接，在应用内打开快速录入。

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

离线核对时，请将示例路径换成仓库外的个人备份副本。比较范围见[升级手册](docs/HANDOFF.md)。

```sh
dart run tool/handoff_check.dart backup "../before.json"
dart run tool/handoff_check.dart compare "../before.json" "../after.json"
```

## 参考

- [`design/`](design)：从上游项目迁入的 token、布局、控件、行为向量、图标和固定数据。
- [`docs/reference/legacy/`](docs/reference/legacy/) 保存迁移时的历史快照。现行入口见 [Flutter 架构](docs/ARCHITECTURE.md)、[HTTP API](docs/API.md) 与[助手契约](docs/ASSISTANT_ARCHITECTURE.md)。
- [`MIGRATION_PLAN.md`](MIGRATION_PLAN.md)：个人自用版的范围、阶段和验证方式。
- [`docs/adr/`](docs/adr)：工具链、SQLite、原生边界和本轮同步范围决策。
