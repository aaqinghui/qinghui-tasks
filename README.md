# 清辉清单 Flutter

本地优先的个人待办、日历与提醒应用。Android、iOS 与鸿蒙共享 Dart 业务和界面，SQLite 是设备上的事实源，现有自托管 Go 服务负责可选的多设备同步。

这个仓库从 Android 端现行行为出发重写客户端。旧客户端继续可运行，Flutter 版使用独立应用身份、独立数据库和安装标识，不接管旧应用的数据库或系统登记。

## 当前阶段

实施顺序与验收门禁见 [MIGRATION_PLAN.md](MIGRATION_PLAN.md)，实时进度见 [docs/MIGRATION_STATUS.md](docs/MIGRATION_STATUS.md)。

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
