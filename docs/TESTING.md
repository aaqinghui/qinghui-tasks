# 验证

## 默认门禁

`./scripts/check.sh` 会校验固定工具链，从 `tools/agent-runtime/` 本地源码构建并测试助手运行包，检查设计令牌、
控制策略、交互规则与农历生成物、校验分平台验收表与注册表的精确覆盖、检查测试完整性
（数量/断言/向量不得缩水、不得跳过）、检查格式和静态分析、运行全部主机测试，最后检查
隐私路径、文件大小预算和注释约束。

两份锁文件中的 hosted URL 统一为 `https://pub.dev`。使用镜像环境运行包命令后若看到
`pub.flutter-io.cn` 差异，不要提交该噪声；`check.sh` 和 `check-ohos.sh` 会恢复锁文件。

## 文件同步回归

- `flutter test test/activity_sync_integration_test.dart` 检查两种 v16 库及 v17–v19 的升级，核对 WebDAV 动态、原文授权与清除、确认冲突和旧槽保护，以及恢复文字前后的统计身份与完成时间。文件同步往返使用相互独立的 SQLite 数据库和模拟 HTTP 存储。

- 运行 `flutter test test/webdav_transport_test.dart test/webdav_roundtrip_test.dart test/webdav_settings_test.dart test/file_sync_upgrade_test.dart test/sync_destination_test.dart test/sync_identity_test.dart test/sync_target_migration_test.dart`。覆盖只读探测、凭据与路径隔离、两个 SQLite 文件、服务响应异常、旧版输入和用户操作。
- 单独运行 `flutter test tool/webdav_scale_test.dart` 测一万条合成任务。进程峰值包括 Flutter 引擎、两台逻辑设备、HTTP 模拟存储与测试框架，不能解释为手机应用的常驻内存。
- 进入 `tools/webdav-test-server`，用 `go build -o <临时二进制> .` 编译独立 Go WebDAV 服务。回仓库根后把临时二进制的路径作为环境变量 `QH_DAV_TEST_SERVER` 运行 `flutter test tool/webdav_tls_smoke_test.dart`。服务只监听本机，使用临时 TLS 证书和内存目录。关闭进程后数据清空。
- 在 `server` 运行 `go test -tags=filesync ./internal/httpapi -run TestFileSyncSwitch -count=1`。默认使用隔离的真实清辉服务器和模拟文件存储。若同时设置 `QH_TEST_MINIO`（仅 127.0.0.1）、`QH_TEST_ACCESS`、`QH_TEST_SECRET`、`QH_DAV_TEST_SERVER`，改用临时 MinIO 的空私有桶 `qh-fixture` 与本机 HTTPS WebDAV。凭据仅在本轮临时生成。禁止连接日常账号与生产目录。
- 实际设备与各厂商证据分开登记，详见 [WebDAV 实施记录](WEBDAV_SYNC_PROGRESS.md)。

## 本地功能回归

从用户实际入口创建一次，记录 taskId。重复实例再记录原始 occurrenceDate，改期后的显示日期可以不同。先打开日历再返回任务页修改，验证已经加载的列表也能刷新。用不同于完整标题的关键词搜索，避免把输入框本身误当成命中结果。

| 入口 | 关键断言 | 测试 |
| --- | --- | --- |
| 首页编辑器 → 日历、矩阵、搜索 | 标题修改后旧内容消失。完成、撤销、回收、恢复后重开文件数据库，任务 ID 不变且没有副本 | [跨页导航](../test/search_navigation_test.dart) |
| 今天、未来 7 天、保存筛选 | 实例按本次字段匹配。「未来 7 天」以今天为第 1 天，按开始日命中今天及随后 6 天。侧栏计数、任务分组、保存筛选及关联日程均排除第 8 天。进行中的跨日任务未过期 | [本地投影](../test/local_task_projection_test.dart)、[页面入口](../test/occurrence_ui_test.dart) |
| 每日安排 | 周会改期后按新日期选择，重开仍指向原始实例。同一天多次可区分，完成和跳过后不再作为待办 | [安排选择](../test/occurrence_ui_test.dart)、[计划解析](../test/day_plan_test.dart) |
| 矩阵规则、助手和跨端恢复 | 默认、截止优先、配置标签及窗口，试算取消零写入；保存并重开、撤销、仅保存、卡片与审批冲突。三种通道各核对两库去向及失去授权，备份同名不误绑 | [入口](../test/matrix_rules_page_test.dart)、[协议](../test/matrix_sync_test.dart)、[文件往返](../test/matrix_transport_test.dart)、[助手](../test/agent_matrix_test.dart)、[HTTP 往返](../tool/matrix_http_test.dart) |
| 矩阵、卡片、提醒、看板和周回顾 | 重开的单次任务出现在矩阵和卡片，已完成实例不再显示为待办。核对计划、列归属及周内完成记录 | [矩阵](../test/matrix_projection_test.dart)、[投影与状态](../test/local_task_projection_test.dart)、[看板](../test/project_board_test.dart) |

```sh
flutter test test/local_task_projection_test.dart test/occurrence_ui_test.dart test/search_navigation_test.dart test/matrix_projection_test.dart test/project_board_test.dart test/weekly_review_test.dart
dart analyze lib
./scripts/check.sh
# 先配置 FLUTTER_OHOS 指向项目指定的 CPF Flutter 可执行文件
./scripts/check-ohos.sh
```

官方 SDK 和 CPF 在同一工作树中顺序执行，分别使用对应锁文件。检查脚本退出码、最终测试数与跳过项。实际通知和卡片还须在设备上检查权限、重启和动作回传。

<a id="ui-checks"></a>

## 用户界面验收

用[设计原则](UI_DESIGN_PRINCIPLES.md)选择影响最大的使用路径。在任务记录中保留入口、操作、观察结果和自动或设备证据。小修改只选相关行，公共组件要核对不同业务调用处。

| 什么时候检查 | 如何构造 | 验收重点 |
| --- | --- | --- |
| 新页面或新增主操作 | 从正常导航进入，操作后返回并重新进入 | 首屏主内容可辨认、常用操作可达，返回层级、滚动、选择和业务结果一致 |
| 列表、分组和多选 | 0、1、10、50、100+ 条，长名称、重名、最后一条及跨组变化 | 无数据与无匹配能区分。名称不挤掉操作，下一组可找到，计数和明细匹配 |
| [组件本体](../.agents/skills/qinghui-ui-parity/references/component-design.md) | 点中心、边缘与相邻区域，按住后滚动取消。分别模拟连续操作、延迟成功、失败和撤销 | 图形反馈不改变热区。记录命中的动作、写入次数、状态语义和恢复对象。连续加量与重复保存分别验证 |
| 新增与落位反馈 | 同秒连记三次、失败重试、撤销最后一次。观察新行进入、旧行中间位置和最终顺序，复查任务完成与恢复 | 一次有效加量对应一笔，成功才有触感。落位后 150 毫秒开始淡出，600 毫秒清除临时颜色，撤销仍可用。减少动态仍可定位结果 |
| 选择器、菜单、动画 | 记录前后坐标，推进到中间帧，改选或连续点击，再开启减少动画 | 相邻项不跳位、只有一个选择结果、业务不重复写、撤销目标正确 |
| 输入与面板 | 键盘未开、升起、收起，长文末尾，打开子选择器再返回 | 保存可达、草稿不丢、取消不提交。模拟 inset 不能证明真实输入法流畅 |
| 对用户可见的通用控件 | 浅深色、320 或 360 窄屏、390 常规屏、200% 字号、键盘焦点与读屏 | 文字、点击和语义都可用。普通触控目标至少 48 × 48，危险操作与其他动作隔离 |
| 网络或延迟写入 | 加载中再点、取消、断网、重试、返回后迟到响应 | 进度不抖动，错误能恢复，本地与远端反馈区分，旧结果不覆盖新上下文 |

```sh
flutter test test/ui_documentation_test.dart test/ui_gallery_test.dart test/task_interactions_test.dart
```

- [资料检查](../test/ui_documentation_test.dart)检查现行入口中的本地文件以及[组件目录](UI_COMPONENTS.md)链接的 Dart 类名。不会请求外部网络，也不解析 Markdown 锚点或验证示例设计质量。
- [展示页与无障碍用例](../test/ui_gallery_test.dart)在深浅主题中对开关行、设置操作行执行 Flutter 的 Android 和 iOS 最小触控目标、可点击标签和文字对比度检查。扩展时为受影响的真实控件添加样例，显式申请的语义句柄在 `finally` 释放。对照 [Flutter 无障碍测试](https://docs.flutter.dev/ui/accessibility/accessibility-testing)。这些检查不等于整站或鸿蒙读屏验收。
- [真实交互用例](../test/task_interactions_test.dart)通过生产导航验证关键中间帧、数据变化和撤销。布局断言优先比较相邻目标位置和可达性。只有视觉细节不能用行为表达时才增加控制字体、主题和视口的金图。
- 以上用例随 `./scripts/check.sh` 和 `./scripts/check-ohos.sh` 的全量 Flutter 测试运行。对比设备或检查系统行为前先遵守 [AGENTS.md](../AGENTS.md) 中的设备授权边界。

## 测试层级

1. 纯 Dart 领域测试：时间、重复、提醒投影、筛选、解析、同步合并与撤销。
2. 数据库测试：真实 SQLite 事务、约束、v4→v11 迁移、WAL、重开、备份、离线重放和崩溃边界。
3. Widget 测试：按本仓界面规范与交互规则覆盖布局、输入、点击、拖拽、返回、弹层、菜单、语义树、深色和 200% 字号。当前覆盖快速录入、日历时间轴重叠/全天/空白时段/滚动、周网格与周列表、三日窗口锚点、重复实例动作与恢复、外部日历时间轴只读展示、手动上移下移、清单管理与归档任务编辑、日历筛选、子页面导航和深链入口。
4. 助手测试：HTTP/SSE 桥（认证头替换、Gemini 托管查询参数、分块顺序、超时/错误脱敏）、24 工具执行与幂等账本、任务字段与重复/全天语义、标签归属、批量部分成功、审批一次性 token 与会话归属过滤、多提供商档案及独立 Key/端点绑定（端点标记先于新 Key 写入、写入失败撤销可信状态、缺失端点标记 fail-closed）、全新安装空档案、无本地模型刷新远端目录、旧单配置与提示词迁移及持久重试、工作区会话隔离、删除会话墓碑重开保护、打开与手动新会话切换门禁、WebView 存储丢失后的 SQLite 快照回退、宿主端点连通性探测与离线自动重探、提示词库 CRUD、自定义系统提示词变量校验、模型目录错误隔离、Markdown AST 渲染、业务结果卡、审批二次确认及 200% 字号设置页。
5. 交接测试：`tool/handoff_check.dart` 的 `backup` 摘要、完整性计数、`compare` 零差异与新增差异、用法错误及损坏备份退出码。
6. 协议测试：`test/behavior_vectors_test.dart` 消费 87 项共享行为向量（含 9 条应拒绝同步响应），
   `test/interaction_contract_test.dart` 消费 142 项交互样例并核对生产偏好常量；
   `test/sync_controller_test.dart` 覆盖拒绝隔离与退出取消；服务端可用时测试新旧客户端交错编辑。
7. 原生集成：提醒、通知动作、后台、卡片、深链和凭据渠道。只编译或静态审阅时写“编译/未做设备验收”，不能写成设备通过。
8. 逐页验收：按 [acceptance/README.md](acceptance/README.md) 与三份平台表逐项打勾；
   状态必须区分实现状态与执行结果，任何通过项绑定证据编号。Android 首轮结果见
   [acceptance/ANDROID.md](acceptance/ANDROID.md)，当前未通过。

2026-12-22 的整改记录（`97d4d78`，`A-HOST-01`）中，主机通过 457 项，未重新构建或复验设备。后续结果按提交查[迁移状态](MIGRATION_STATUS.md)。

Widget 测试通过不能证明输入法动画、系统权限、锁屏通知、桌面卡片、WebView 持久化、Result Card 点击后的真实编辑器或系统安全存储已经验收。

## 助手与运行包的三层验证

1. **运行包层**：`cd tools/agent-runtime && npm test`。覆盖工具 schema 与参数约束、
   instructions/提示词、current_time、配置、模型目录、远端模型、快照、审批、模型事件、
   配置页、Markdown AST 与运行时协议。
2. **Flutter 层**：`test/agent_tool_contract_test.dart`、`test/agent_tool_executor_test.dart`、
   `test/assistant_page_test.dart`、`test/agent_controller_test.dart`、
   `test/agent_card_builder_test.dart` 等。覆盖工具契约、完成时间筛选、卡片与占位符协议、
   展开状态、菜单、模型胶囊命中区、200% 字号与状态恢复。
3. **完整门禁**：`./scripts/check.sh`。它先运行 `scripts/fetch-agent-runtime.sh` 重新构建
   `assets/agent/index.html`，再跑 `npm test` 与 Flutter 全量检查。打包用
   `./scripts/package-flutter.sh`，它同样在构建 APK/HAP 前重建运行包。

- 改动 `tools/agent-runtime/` 源码后必须重新运行 `scripts/fetch-agent-runtime.sh`，并把更新后的
  `assets/agent/index.html` 一并提交；不要手改压缩产物。
- 设备验收单列：真实模型是否符合查询意图、卡片落位与展开手感、WebView 存储丢失后的恢复、
  键盘/读屏/减少动态效果/深色与 200% 字号。源码或 Widget 测试通过不能写成设备验收通过。

## 数据与故障覆盖

- 创建、编辑、完成/撤销、删除/恢复、重复实例修改/跳过/恢复、提醒回显稳定 ID 和跨时区；
- 同一 `mutationId` / `operationId` 重放、不同参数冲突、提交前后退出、迟到回执；
- 切号后迟到原生动作、工作区切换后助手运行时数据库名隔离、同名 Pi 会话在不同工作区互不覆盖；
- 删除当前会话后进程重启收到迟到快照不复活、切换会话后旧审批不显示也不转发、打开会话未完成时发送被明确拦截；
- 导入个人备份的统一事务回滚、父子关系与 outbox、重复导入和版本碰撞；
- 断网仍可本地操作，恢复后最终同步且不重复创建；
- 安全凭据读写失败显示可操作错误且不落日志；模型 Key 不进入 WebView 配置、会话、备份或 HTTP 错误；
- 审批拒绝不执行、删除/彻底删除二次确认、批准后版本冲突不覆盖、批量工具逐项失败不整体回滚；
- 助手 WebView 存储丢失时本机快照仍可展示且不覆盖旧会话行，发送新消息明确开启新上下文。

真机与模拟器操作只在任务当轮明确授权后进行。

## 历史门禁记录

以下是早期工具链的执行快照，保留当时的命令和数量。当前验证入口见本文开头。

- `./scripts/check.sh`：固定工具链、Pi bundle SHA-256、生成物、验收文档覆盖、测试完整性、格式、analyze、主机测试、隐私路径、文件预算与注释检查通过。
- `FLUTTER_OHOS=<cpf>/bin/flutter OHOS_COMMAND_LINE_TOOLS=<tools> ./scripts/check-ohos.sh`：CPF `3.44.9+ohos-1.0.0` 的 analyze 与 152 个主机测试通过。
- `flutter build apk --debug`：通过，生成 `build/app/outputs/flutter-apk/app-debug.apk`。
- `cd ios && pod install && cd .. && flutter build ios --simulator --no-codesign --no-pub`：通过，生成 `build/ios/iphonesimulator/Runner.app`，包含 WidgetKit 与 QinghuiShare 扩展；当前固定使用 CocoaPods，见 [ADR 0004](adr/0004-ios-cocoapods.md)。
- `FLUTTER_OHOS=<cpf>/bin/flutter OHOS_COMMAND_LINE_TOOLS=<tools> ./scripts/build-ohos.sh`：通过，生成 `build/ohos/hap/entry-default-unsigned.hap`；签名 HAP 仍需本机 DevEco 证书。
- `flutter build apk --release`：未配置 `android/key.properties` 时在 Gradle 阶段明确失败，避免默认调试签名发布。

上述门禁命令本身未启动模拟器或真机。Android 首轮逐页验收另在独立临时 API 36 AVD 上执行；
iOS、鸿蒙、系统通知、卡片、Share Extension/App Group、鸿蒙深链、输入法、WebView 真机加载、
安全存储和真实个人数据交接仍需设备验收。
