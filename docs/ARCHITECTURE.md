# Flutter 客户端架构

## 个人展示与同步目标

「我的」由本机昵称与任务同步目标独立组成。昵称使用现有数据集的 SQLite 事务和 `sync_local_state` 命名空间，只有已授权的当前目标可以收发。HTTP 采用独立版本，文件通道使用独立不可变对象与版本向量。服务登录信息、授权和传输状态均不进入个人备份。只有选择包含昵称才导出 v5，旧布局仍为 v1–v4。在线订阅另有安全存储会话与缓存归属，登录不改变任务工作区。见[同步设置实施方案](SYNC_SETTINGS_IMPLEMENTATION.md)。

## 方向

```text
features / widgets
        ↓
application commands and queries
        ↓
domain rules and pure projections
        ↑ implemented by
repositories, SQLite, HTTP sync, native capability ports
```

页面和 Riverpod 只保存交互状态与依赖组合。领域层不依赖 Flutter、Drift、平台插件或 HTTP 类型。SQLite 行、API DTO 和页面模型分别定义。

## 模块

```text
lib/
  app/          启动、主题、路由、主导航
  core/         时钟、标识、错误和通用工具
  domain/       任务、提醒、重复、日期、命令与查询
  data/         SQLite schema、Repository、备份和同步
  features/     任务、日历、矩阵、设置和助手页面
  platform/     纯 Dart 能力接口与版本化 DTO
```

只有真实复用的契约才拆包。一个 Flutter 应用只有一个依赖图；若两套 SDK 必须解析不同插件，使用共享业务包和各自薄宿主，不用平台条件覆盖全局依赖。

### 源文件边界

- `data/repositories/task_repository.dart` 保留应用层调用入口；同目录的 `task_repository_*` 按任务、元数据、同步、备份、回收和账本划分实现。它们使用同一 SQLite 连接和事务，不是各自独立的写入者。
- 任务页、详情和日历的入口 State 保留生命周期与公共接线；视图、筛选、投影和动作按同目录文件查找。需要共享私有状态的实现留在同一个 Dart library，独立模型不用依赖页面。
- `application/agent_controller.dart` 保留宿主生命周期、工作区和 Riverpod 状态；`agent_host_*` 按凭据、配置、会话、事件和提示词划分。`agent_tool_executor.dart` 负责校验入口与账本调度，具体工具分文件实现；`domain/models/agent.dart` 继续导出原有数据类型。

## 助手边界

- 运行包源码在 `tools/agent-runtime/`（Pi 1.8.0），构建为 `assets/agent/index.html`
  由隐藏 WebView 加载；`scripts/fetch-agent-runtime.sh` 负责构建与同步，`scripts/check.sh`
  与 `scripts/package-flutter.sh` 都会先调用它。不要手改压缩产物。
- Dart 宿主负责工具参数校验、账本、任务读写、会话快照与卡片缓存；模型只看工具 schema 与受控结果。
- 回复卡片由 `lib/domain/services/agent_card_builder.dart` 从真实工具结果生成版本化
  `AgentCardView`，由 `lib/features/assistant/assistant_cards.dart` 注册表渲染；模型只通过
  `[[qh-card:<cardRef>]]` 占位符决定位置，卡片不挂在工具调用行下。
- 详细契约、占位符协议、持久化与生命周期见 [ASSISTANT_ARCHITECTURE.md](ASSISTANT_ARCHITECTURE.md)。

## 提交边界

- 写命令校验数据集身份和当前版本，在同一 SQLite 事务写实体、待同步记录、命令回执或操作账本，再提交页面投影。
- 系统提醒登记和卡片刷新不参与数据库事务，由可重建的期望状态收敛。
- 本地命令从提交起拥有稳定 `mutationId`；前台 HTTP、S3、WebDAV 共享一个活动目标和写入许可，后台租约与 fencing token 留给后续后台实现，不能把未实现能力写成已验收。
- 原生入口只写意图。目标是明确结果和观察到的版本，不写“切换完成”。
- 卡片快照、命令和提醒计划带结构版本、数据空间和写入者代次；退出或切换后迟到动作被拒绝。
- 助手由宿主生成提议和操作 ID。业务写入和账本同一事务，模型给出的 ID 不承担幂等。

## 时间和数据

- 全天任务使用本地日期；墙上时间保存 IANA 时区；创建、完成和同步使用 UTC 时刻。
- 外部日历保存独立只读 DTO 和缓存，不进入任务表、统计或同步日志。
- 删除使用现有软删除与清除语义，同步保留版本和 tombstone。重复规则与单次实例覆盖分开。
- HTTP 会话、S3 密钥和 WebDAV 密码只进系统安全存储。SQLite v16 用 `sync_authority` 记录当前目标指纹、数据集、授权代次与业务修订，`sync_attempt` 隔离未确认的 HTTP 请求，`sync_local_state` 保存来源专属的缓存、回执与恢复材料。这些协议状态不进入个人备份。登录成功、令牌失效或退出均不能自动把原数据转发给另一位置。
- [文件同步](WEBDAV_SYNC_IMPLEMENTATION.md)共用 `FileSyncService`。S3 签名、旧版单对象和迁移清单由 S3 适配器处理，WebDAV 限定 HTTPS、已授权目录与独立写入者。清辉服务器保持 HTTP 增量同步。手动下拉和看板跟随当前目标；文件目标可开启前台自动同步。不调度后台无头任务。
- [切换及回退](WEBDAV_SYNC_PROGRESS.md)使用同一数据库内的短事务，不跨网络持锁。清除配置保留业务数据，网络响应不明先核对，旧位置恢复之前需重新选择。清辉服务器接入新客户端前须先升级身份校验接口。
- 新 Flutter 应用使用自己的 `deviceId`，不复制旧应用待发送队列。个人数据交接优先由服务端同步完成。

### 主导航偏好

导航顺序和底栏模式由 [NavigationRepository](../lib/data/repositories/navigation_repository.dart) 在现有 SQLite 键值表按数据集存储，原 SharedPreferences 用于迁移和兼容镜像。授权、待发、冲突和写入者信息按同步目标隔离。当前页与任务位置只留本机。同步和个人备份仅允许[两项导航值](MAIN_NAVIGATION_IMPLEMENTATION.md)，禁止导出存储表或整个偏好文件。

## 工具链

- Flutter 官方 SDK 负责 Android/iOS。鸿蒙发行物固定 CPF 正式标签及其 commit；候选分支只做独立试验。
- 助手运行包由本仓 `tools/agent-runtime/` 本地构建（`scripts/fetch-agent-runtime.sh`），不再从旧原生仓库拉取产物。
- M1 先直接使用 `sqlite3` 2.9.x 与 `sqlite3_flutter_libs` 0.5.42，保留真实 SQLite 的事务和查询语义。当前官方 Flutter 3.50 的 analyzer 14 与 Drift 2.31 的生成器约束冲突，而 Drift 2.36 又切到鸿蒙尚不适配的 sqlite3 3.x；因此不用 ORM 代码生成，自行维护范围很小的 SQL 和迁移。见 [ADR 0001](adr/0001-direct-sqlite.md)。不得因 pub 默认更新而无意切到 native-assets 3.x。
- 关键原生能力放在内部接口后，适配器可替换。Material 3 和成熟组件库是默认 UI 基础。

## 统一仓库与网络边界

Flutter、[独立 CLI](../tools/qinghui-cli/README.md) 通过同一套 [HTTP API](API.md) 访问 Go 服务。CLI 不读取手机 SQLite。React 控制台由服务端嵌入，`/device` 用于 CLI 授权，管理会话与用户会话隔离。服务端和管理后台可独立于客户端部署。文件夹协议设计与验收条件见[实施文档](UNIFIED_REPO_MIGRATION_IMPLEMENTATION.md)，实际启用范围以[迁移状态](MIGRATION_STATUS.md)为准。
