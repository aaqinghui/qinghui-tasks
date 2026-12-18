# 清辉清单 Flutter

本地优先的个人待办、日历与提醒应用。Android、iOS 与鸿蒙共享 Dart 业务和界面，SQLite 是设备上的事实源，现有自托管 Go 服务负责可选的多设备同步。

这个仓库从 Android 端现行行为出发重写客户端。旧客户端继续可运行，Flutter 版使用独立应用身份、独立数据库和安装标识，不接管旧应用的数据库或系统登记。

## 当前阶段

实施顺序与验收门禁见 [MIGRATION_PLAN.md](MIGRATION_PLAN.md)，实时进度见 [docs/MIGRATION_STATUS.md](docs/MIGRATION_STATUS.md)。

当前可运行的客户端纵切包括：

- 本地 SQLite 任务、子步骤、标签、提醒、回收站和事务 outbox；
- 中文快速录入、任务编辑、完成撤销、搜索排序、矩阵；
- 自定义清单、日/周/月/年/农历重复、截止日与单次实例完成；
- 月、周、三日、日、年和日程列表，农历、节气与节假日，只读外部日历；
- 每日安排、清单模板、看板、每周回顾、个人 JSON 备份；
- HTTPS 登录、任务与组织器增量同步、冲突选择和单工作区隔离；
- Android/iOS/鸿蒙的本地提醒、文件选择器与完成/稍后命令；鸿蒙提醒点击打开对应任务；
- Android/iOS 今日、五日周历与快速添加入口；鸿蒙 Form Kit 今日、五日周历与快速添加入口；
- Material 3 主题、四种清辉配色、浅深色、字号和已完成显示偏好。

Android/iOS 的桌面卡片可把完成动作持久化后交给 Dart；iOS 17+ 使用 App Intent，Android 直接写命令收件箱。鸿蒙桌面卡片和提醒采用“打开应用处理”的显式降级，不承诺冷进程内直接改任务。同步服务器是可选增强，默认无需登录；S3、后台同步、助手 M7 和真机系统验收仍按阶段推进。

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
