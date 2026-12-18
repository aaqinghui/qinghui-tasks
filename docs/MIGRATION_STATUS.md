# 迁移状态

更新时间：2026-12-19。

| 阶段 | 状态 | 已执行证据 | 主要未完成项 |
| --- | --- | --- | --- |
| M0 基线与规格 | 核心完成 | 设计 token/布局/向量/图标迁入；生成器和隐私路径检查；Dart MCP、项目技能和英文提交规范入库；官方 Flutter 3.50.3（commit、Dart 3.14.3、Xcode 27）与 CPF 3.44.9（完整 commit、Dart 3.12.2）校验和双锁文件入库；MIT 许可与第三方声明入库 | 本人真实备份只做人工核对，不入库；实际旧安装导出入口尚未运行 |
| M1 产品化基础纵切 | 通过，签名与真机待验 | 真实 SQLite 2.9.4 + 原生库与 v4→v8 实库升级测试；Android debug APK、iOS simulator `.app`（含 WidgetKit 与 QinghuiShare 扩展）构建成功；两套 SDK 的 analyze 与 92 个主机测试通过；CPF `--no-codesign` 生成含 ShareReceiverAbility 的未签名 HAP；Android release 未配置受控签名时明确失败 | 本机未配置 CPF 调试签名，尚未产出可安装的签名 HAP；没有真机运行证据 |
| M2 本地闭环 | 核心通过 | 快速录入、任务增删改、父任务选择与提醒管理、检查项、完成撤销、回收站、主题/配色/字号、SQLite 重开与事务回滚测试；跨夏令时本地日期测试通过；重复实例的修改本次/跳过/恢复本次、手动上移/下移和普通入口可达性测试通过 | 图片/OCR、导入实际旧备份、完整 Android 视觉逐页对齐、200% 字号与读屏真机验收 |
| M3 同步与恢复 | HTTP 路径通过，S3/后台按 ADR 0005 暂缓 | 两设备 Dart 客户端对真实 Go 服务端完成注册、项目创建、组织器与重复任务 push/pull 往返；单库工作区绑定隔离；多冲突清理与“采用服务端/保留本地”测试；个人 JSON 备份导入统一事务、父子关系进入 outbox、失败全量回滚；同步回显保持提醒稳定 ID 和实例守卫 | S3 客户端、后台无头同步（ADR 0005 暂缓）；完整旧 Android/HarmonyOS 交错编辑矩阵和设备实网验收 |
| M4 任务组织与时间规则 | 部分完成，常用路径可用 | 自定义清单创建及项目改名/配色/归档/恢复同步、归档任务继续可编辑、标签/检查项、优先级、搜索/排序、矩阵、看板、清单模板、每日安排、每周回顾、截止日、农历重复、重复次数限制/排除日期、实例覆盖投影与跳过恢复、实例编辑中的全天/沿用系列、用户时区墙上时间 | 独立文件夹、保存的筛选器模型与同步/页面、分类与标签元数据管理、艾宾浩斯/自定义重复投影界面、拖拽排序；项目删除未做，按服务端契约以归档代替 |
| M5 日历与外部日程 | 核心通过，设备待验 | 月、周网格/周列表、三日、日、年、日程列表；日/三日/周时间轴、重叠分栏、全天行、当前时间线、空白半小时槽快速添加、跨日投影；农历、节气、节假日；经服务端代理的只读外部日历新增/列出/启停/删除、独立 SQLite 缓存和离线展示 | 日历筛选完整交互、直接日历源细节与设备手势/键盘/性能验收 |
| M6 系统表面 | 核心完成，设备待验 | Android/iOS：本地通知、完成/稍后命令、今日/五日周历/快捷添加卡片、持久入口队列、文件选择器；Android `ACTION_SEND`/`PROCESS_TEXT`、`ACTION_VIEW` 深链（today/quick-add/calendar/task，禁用 Flutter 自动深链），主队列失败时写入无备份备用目录、保存实例状态并以 `volatile` 显式提示；iOS URL/快捷动作校验、禁用自动深链、Share Extension 经 App Group 写入快速录入队列（容器不可用显式报错，队列排除系统备份）；鸿蒙：原生提醒点击回任务、Form Kit 卡片、文件选择器、Want 入口、`qinghui://` scheme 技能与解析、ShareReceiverAbility 文本/链接接收；快照 v2 原子发布、时区/失效、重复实例定义指纹、数据空间代次和回执 | 所有真机系统触发、Share Extension/App Group、鸿蒙深链路由、跨午夜/时区、后台唤醒和桌面宿主验收；CPF 签名构建 |
| M7 清辉助手 | 未开始 | 仅占位页 | Pi 宿主、模型设置、工具审批与会话 |
| M8 个人使用验收与切换 | 未开始 | 无 | 个人数据核对、真实设备体验和切换 |

## 已执行命令

- `./scripts/check.sh`：工具链校验、生成物、格式、analyze、92 个主机测试、隐私路径检查通过。
- `TZ=America/New_York flutter test test/recurrence_test.dart test/quick_add_parser_test.dart`：跨夏令时投影、跨度与日期文案用例通过。
- `flutter build apk --debug`：通过。
- `flutter build ios --simulator --no-codesign --no-pub`：通过，产物含 WidgetKit 今日/周历扩展、App Intent 与 QinghuiShare Share Extension；当前用 CocoaPods，见 ADR 0004。
- `flutter build apk --release`：未配置 `android/key.properties` 时按预期失败，避免默认 debug 签名发布。
- CPF Flutter `3.44.9+ohos-1.0.0`：按 `pubspec.lock.ohos` 强制锁解析，`flutter analyze` 与 92 个主机测试通过；`flutter build hap --debug --no-codesign` 生成 `build/ohos/hap/entry-default-unsigned.hap`，ArkTS 编译与 ShareReceiverAbility 注册通过；带签名 debug 构建仍停在未配置调试签名。
- `dart run tool/sync_smoke.dart http://127.0.0.1:8080`：真实 Go 服务端双设备往返通过（测试使用临时数据库和合成账号）。

没有启动模拟器或真机。本页“通过”不等于系统通知、桌面宿主、输入法或视觉已经设备验收。
