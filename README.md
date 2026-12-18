# 清辉清单 Flutter

本地优先的个人待办、日历与提醒应用。Android、iOS 与鸿蒙共享 Dart 业务和界面，SQLite 是设备上的事实源，现有自托管 Go 服务负责可选的多设备同步。

这个仓库从 Android 端现行行为出发重写客户端。旧客户端继续可运行，Flutter 版使用独立应用身份、独立数据库和安装标识，不接管旧应用的数据库或系统登记。

## 当前阶段

实施顺序与验收门禁见 [MIGRATION_PLAN.md](MIGRATION_PLAN.md)，实时进度见 [docs/MIGRATION_STATUS.md](docs/MIGRATION_STATUS.md)。

当前可运行的客户端纵切包括：

- 本地 SQLite 任务、子步骤、标签、提醒、回收站和事务 outbox；
- 中文快速录入、任务编辑、完成撤销、搜索排序、矩阵；
- 自定义清单、日/周/月/年重复及单次实例完成；
- 月、周、三日、日、年和日程列表；
- 个人 JSON 备份、HTTPS 登录、增量同步与冲突选择；
- Android 本地提醒与今日卡片；Android/iOS 本地通知、完成/稍后收件箱和系统文件选择器；
- Material 3 主题、四种清辉配色、浅深色、字号和已完成显示偏好。

同步服务器是可选增强，默认无需登录。iOS WidgetKit、鸿蒙原生扩展、外部日历、完整组织器和助手仍按阶段推进。

## 开发

```sh
./scripts/bootstrap.sh
./scripts/check.sh
```

固定工具链、设计来源与 AI 开发约定见 [AGENTS.md](AGENTS.md)。架构见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)，Android 行为参照见 [docs/UI_PARITY.md](docs/UI_PARITY.md)。

## 参考

- [`design/`](design)：从上游项目迁入的 token、布局、控件、行为向量、图标和固定数据。
- [`docs/reference/legacy/`](docs/reference/legacy)：数据模型、HTTP API、同步、产品范围、页面目录和 Agent 工具契约。
- [`MIGRATION_PLAN.md`](MIGRATION_PLAN.md)：个人自用版的范围、阶段和验证方式。
