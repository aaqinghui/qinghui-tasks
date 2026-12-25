# 验证

## 默认门禁

`./scripts/check.sh` 会校验固定工具链、拉取并校验固定版本的 Pi 运行时包、检查设计令牌、
控制策略、交互规则与农历生成物、校验分平台验收表与注册表的精确覆盖、检查测试完整性
（数量/断言/向量不得缩水、不得跳过）、检查格式和静态分析、运行全部主机测试，最后检查
隐私路径、文件大小预算和注释约束。

两份锁文件中的 hosted URL 统一为 `https://pub.dev`。使用镜像环境运行包命令后若看到
`pub.flutter-io.cn` 差异，不要提交该噪声；`check.sh` 和 `check-ohos.sh` 会恢复锁文件。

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

整改分支新增实际入口回归：任务勾选原位反馈、重复日期独立撤销、回收站分页/批量撤销/失效选区、详情看板属性显示条件。2026-12-22 已完成验收文档、证据编号、台账主机整理及日历投影缓存/异步搜索修复（当前分支含 `97d4d78`，`A-HOST-01`：Flutter 实际 457 项通过），未重新构建 APK 或做设备复验；最近一轮命令和数量见 [迁移状态](MIGRATION_STATUS.md#整改分支主机核验2026-12-20) 与 [Android 验收表](acceptance/ANDROID.md)。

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

## 已执行门禁

- `./scripts/check.sh`：固定工具链、Pi bundle SHA-256、生成物、验收文档覆盖、测试完整性、格式、analyze、主机测试、隐私路径、文件预算与注释检查通过。
- `FLUTTER_OHOS=<cpf>/bin/flutter OHOS_COMMAND_LINE_TOOLS=<tools> ./scripts/check-ohos.sh`：CPF `3.44.9+ohos-1.0.0` 的 analyze 与 152 个主机测试通过。
- `flutter build apk --debug`：通过，生成 `build/app/outputs/flutter-apk/app-debug.apk`。
- `cd ios && pod install && cd .. && flutter build ios --simulator --no-codesign --no-pub`：通过，生成 `build/ios/iphonesimulator/Runner.app`，包含 WidgetKit 与 QinghuiShare 扩展；当前固定使用 CocoaPods，见 [ADR 0004](adr/0004-ios-cocoapods.md)。
- `FLUTTER_OHOS=<cpf>/bin/flutter OHOS_COMMAND_LINE_TOOLS=<tools> ./scripts/build-ohos.sh`：通过，生成 `build/ohos/hap/entry-default-unsigned.hap`；签名 HAP 仍需本机 DevEco 证书。
- `flutter build apk --release`：未配置 `android/key.properties` 时在 Gradle 阶段明确失败，避免默认调试签名发布。

上述门禁命令本身未启动模拟器或真机。Android 首轮逐页验收另在独立临时 API 36 AVD 上执行；
iOS、鸿蒙、系统通知、卡片、Share Extension/App Group、鸿蒙深链、输入法、WebView 真机加载、
安全存储和真实个人数据交接仍需设备验收。
