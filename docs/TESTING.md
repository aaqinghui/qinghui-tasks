# 验证

## 默认门禁

`./scripts/check.sh` 运行格式检查、静态分析和全部主机测试。设计令牌生成物用 `dart run tool/generate_design.dart` 更新。

两份锁文件中的 hosted URL 统一为 `https://pub.dev`。使用镜像环境运行包命令后若看到
`pub.flutter-io.cn` 差异，不要提交该噪声；`check.sh` 和 `check-ohos.sh` 会恢复锁文件。

## 测试层级

1. 纯 Dart 领域测试：时间、重复、提醒投影、筛选、解析、同步合并与撤销。
2. 数据库测试：真实 SQLite 事务、约束、迁移、WAL、重开、备份、离线重放和崩溃边界。
3. Widget 测试：Android 参照布局、输入、点击、拖拽、返回、弹层、菜单、语义树、深色和 200% 字号。当前覆盖快速录入、日历时间轴重叠/全天/空白时段/滚动、周网格与周列表、三日窗口锚点、重复实例动作与恢复、外部日历时间轴只读展示、手动上移下移、清单管理与归档任务编辑和深链入口。
4. 协议测试：使用 `docs/reference/legacy/testdata/` 的同步契约；服务端可用时测试新旧客户端交错编辑。
5. 原生集成：提醒、通知动作、后台、卡片、深链和凭据。没有实际执行时写“编译/未做设备验收”。

Widget 测试通过不能证明输入法动画、系统权限、锁屏通知、桌面卡片或后台唤醒。

## 数据与故障覆盖

- 创建、编辑、完成/撤销、删除/恢复、重复实例修改/跳过/恢复、提醒回显稳定 ID 和跨时区；
- 同一 `mutationId` 重放、不同参数冲突、提交前后退出、迟到回执；
- 切号后迟到原生动作、启动队列的数据空间守卫、Android 落盘失败的内存兜底和输入边界；
- 导入个人备份的统一事务回滚、父子关系与 outbox、重复导入和版本碰撞；
- 断网仍可本地操作，恢复后最终同步且不重复创建。

真机与模拟器操作只在任务当轮明确授权后进行。

## 已执行门禁

- `./scripts/check.sh`：生成物、格式、analyze、92 个主机测试与隐私路径检查。
- `TZ=America/New_York flutter test test/recurrence_test.dart test/quick_add_parser_test.dart`：跨夏令时用例通过。
- `FLUTTER_OHOS=<path> OHOS_COMMAND_LINE_TOOLS=<path> ./scripts/check-ohos.sh`：CPF `3.44.9+ohos-1.0.0` 的 analyze/test 通过，共 92 个主机测试。
- `FLUTTER_OHOS=<path> OHOS_COMMAND_LINE_TOOLS=<path> ./scripts/build-ohos.sh`：先跑 CPF 门禁，再用 `--no-codesign` 生成未签名 HAP；已确认产物注册 ShareReceiverAbility 并通过 ArkTS 编译。签名调试包仍需本机 DevEco 签名配置。
- `flutter build apk --debug`：通过。
- `cd ios && pod install && cd .. && flutter build ios --simulator --no-codesign --no-pub`：通过；iOS 产物包含 WidgetKit 今日/周历扩展与 QinghuiShare Share Extension。
- `flutter build apk --release`：没有 `android/key.properties` 时在 Gradle 阶段明确失败。

上述命令未启动模拟器或真机；真机分享扩展、App Group 容器、通知、卡片、深链、跨午夜和输入法仍需设备验收。
