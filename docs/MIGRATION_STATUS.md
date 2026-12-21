# 迁移状态

更新时间：2026-12-19。

| 阶段 | 状态 | 已执行证据 | 主要未完成项 |
| --- | --- | --- | --- |
| M0 基线与规格 | 核心完成 | 设计 token/布局/向量/图标迁入；生成器与隐私路径检查；Dart MCP、项目技能和英文提交规范入库；官方 Flutter 3.50.3（commit、Dart 3.14.3、Xcode 27）与 CPF 3.44.9（完整 commit、Dart 3.12.2）校验和双锁文件入库；MIT 许可与第三方声明入库，Pi 运行时来源已登记 | 本人真实备份只做人工核对，不入库；真实旧安装导出入口尚未在本机操作验证 |
| M1 产品化基础纵切 | 通过，签名与真机待验 | SQLite v4→v11 实库升级测试；Android debug APK、iOS simulator `.app`（含 WidgetKit 与 QinghuiShare 扩展）构建成功；两套 SDK 的 analyze 通过；官方 SDK 156 项主机测试通过（CPF 152 项为新增文档测试前的最近结果）；CPF `--no-codesign` 生成未签名 HAP | 本机未配置 CPF 调试签名；没有真机运行证据 |
| M2 本地闭环 | 核心通过 | 快速录入、任务增删改、父任务与提醒、检查项、完成撤销、回收站、主题/配色/字号、SQLite 重开与事务回滚；跨夏令时日期；重复实例修改/跳过/恢复、手动上移下移和入口可达性测试 | 图片/OCR、真实旧备份人工导入、完整 Android 视觉逐页对齐、200% 字号与读屏真机验收 |
| M3 同步与恢复 | HTTP 路径通过，S3/后台按 ADR 0005 暂缓 | 两设备 Dart 客户端对真实 Go 服务端完成注册、项目创建、组织器与重复任务 push/pull 往返；工作区绑定隔离；冲突解决；个人 JSON 备份统一事务、失败回滚；同步回显稳定提醒 ID 与实例守卫 | S3 客户端、后台无头同步（ADR 0005 暂缓）；完整旧 Android/HarmonyOS 交错编辑矩阵和设备实网验收 |
| M4 任务组织与时间规则 | 源码与主机自动测试完成，设备待验 | 独立文件夹（含父子保护、折叠和侧栏展示）；保存的筛选器条件模型、CRUD、任务页应用和偏好；分类与标签元数据增删改、删除保护、tombstone、项目标签与任务关联；文件夹/筛选器/分类/标签进入 HTTP 同步与个人备份往返；艾宾浩斯与自定义重复投影/界面、结束条件、排除日期与实例覆盖；任务列表拖拽排序及 Repository 分组/置顶校验；`/projects` 以标签页集中管理 | 真机 200% 字号、读屏、长列表拖拽与复杂重复交互的逐项视觉验收；项目删除按服务端契约继续以归档代替 |
| M5 日历与外部日程 | 源码与主机自动测试完成，设备待验 | 月、周网格/周列表、三日、日、年、日程列表；日/三日/周时间轴、重叠分栏、全天行、当前时间线、空白时段快速添加、跨日投影；农历、节气、节假日；服务端代理的只读外部日历新增/列出/启停/删除、独立缓存与离线展示；日历入口筛选 sheet 支持分类/清单/标签/优先级组合、清除/应用、空态和本机持久化 | 真机手势、键盘、滚动性能和跨时区验收；真实外部日历源与设备同步稳定性 |
| M6 系统表面 | 核心完成，设备待验 | Android/iOS 本地通知、完成/稍后命令、今日/五日周历/快捷添加卡片、持久入口队列、文件选择器；Android `ACTION_SEND`/`PROCESS_TEXT`/`ACTION_VIEW` 深链（禁用自动深链）和主队列失败备用目录；iOS URL/快捷动作校验、Share Extension 经 App Group 写入快速录入队列；鸿蒙提醒点击回任务、Form Kit 卡片、文件选择器、Want 入口、`qinghui://` scheme 与 ShareReceiverAbility；快照 v2、时区/重复实例守卫、数据空间代次和回执 | 所有真机系统触发、Share Extension/App Group、鸿蒙深链路由、跨午夜/时区、后台唤醒和桌面宿主验收；CPF 签名构建 |
| M7 清辉助手 | 源码与主机自动测试完成，真机 WebView/安全存储待验 | 固定提交与 SHA-256 的 Pi bundle 已入仓；隐藏 WebView 宿主与配置/审批/消息桥；宿主持有 API Key 的流式 HTTP/SSE 桥（认证头替换、Gemini 托管查询参数、分块顺序、取消/错误边界与非法 Key 脱敏）；24 个工具与 `agent_operations` 操作账本、幂等重放、版本冲突和批量部分成功；逐次审批与删除二次确认，审批按会话归属过滤并拒绝迟到结果；Markdown AST 块级渲染、思考/工具行、业务结果卡和任务详情入口；按工作区隔离的会话表（v11 复合主键）、历史/重命名/删除、删除墓碑重开保护、打开/手动新会话切换门禁、WebView 存储丢失时本机快照回退；多提供商档案新增/命名/启停/切换、档案级模型与独立 Key 及端点绑定（先持久化端点标记再写新 Key，失败撤销可信 Key；端点标记缺失 fail-closed）、分组模型菜单、全新安装空档案与旧单配置迁移；本地提示词库 CRUD/迁移与空态应用、自定义系统提示词变量校验/插入与即时生效；无本地模型时可确认刷新远端模型并逐项手动加入；旧 Key 迁移持久重试与错误条重试入口；宿主端点连通性探测、离线自动重探与发送门禁；Android Keystore、iOS Keychain、鸿蒙 Asset Store 凭据渠道 | 真机 WebView 首次加载、JS prompt 桥、IndexedDB/localStorage 持久化、流式滚动/输入法和首包体验；三端系统安全存储真实读写与锁屏场景；真实 Pi 运行时多提供商推理与工具链验收；未启动设备验收 |
| M8 个人使用验收与切换 | 离线准备完成，真实交接与设备验收未做 | `tool/handoff_check.dart` 可离线输出备份摘要、完整性计数和交接前后差异；`test/handoff_check_test.dart` 覆盖零差异、新增差异、损坏备份和退出码；[docs/HANDOFF.md](HANDOFF.md) 固化停写、同步/离线交接、比较、回退和故障矩阵 | 本人真实备份导出/导入与比较、真实个人数据演练、Android/iOS/鸿蒙真机系统验收、设备性能和最终停用旧应用；签名包 |
| Android 逐页验收（首轮） | 已执行，未通过 | 独立 API 36 AVD 对照旧 Android `b8104e03` 与 Flutter `3a6810c`；覆盖 47 个场景、165 个注册动作、137 个补充交互和 83 项手势；本地合成备份经 `/backup` 正常导入 10 个任务；证据索引与逐项状态见 [acceptance/ANDROID.md](acceptance/ANDROID.md) | 219 项已观察差异、87 项未实现、173 项阻塞、1 项通过、1 项 ADR 暂缓；桌面卡片、通知、WebView、安全存储、真实同步冲突、TalkBack 与部分弹窗分支仍待补验 |
| Android 逐页验收（第二轮） | 已执行，重点页面通过，仍非全量通过 | 最终 debug APK `8979fffe…`；同一独立 API 36 AVD 对照旧 Android `b8104e03`；集中修复高影响页面布局与交互差异后 229 项测试通过；`/backup` 导入 10 个任务、跳过 0；复验壳层与侧栏（含 48 dp 边缘拖动与系统返回先收起）、今天/收集箱/未来 7 天、矩阵、月历/展开日/周网格/周列表（日期条与滑动切周）/3 日/日/列表（含外部事件合并）/年视图（200% 下两列）、时间轴空槽与全天切换、快速录入上下文、单次实例详情、我的/外观/底栏页面/月视图显示/已完成/最近删除/同步入口/关于/助手空态 | 首轮未复验项保持差异/阻塞：外部事件模型与只读详情、时间轴未安排队列与冲突流程、外观 V2 规则、200% 全页扫描、TalkBack、通知/卡片/分享系统表面、真实 HTTPS 同步与冲突、S3（ADR 0005 暂缓）；iOS 与鸿蒙未启动设备 |

## 整改分支主机核验（2026-12-20）

- **源码：** `4e074dd` 对齐任务完成反馈与撤销，`83538ab` 拆分超出预算的职责并降低上限，`50d6fa2` 修复回收站失效选区，`6231d48` 拆出单次实例编辑器，`1263d22` 对齐看板属性的显示条件。剩余大文件职责拆分、详情几何和其他未复核项仍按 [审查台账](REVIEW_FINDINGS.md) 跟踪。
- **自动测试：** 截至 `1263d22`，`./scripts/check.sh` 通过。57 个测试文件、313 项主机测试、87 个共享行为向量及 142 个共享交互样例，生成物、文档、预算、注释、格式、分析和隐私检查均通过。完成反馈、回收站和看板属性使用实际 Flutter 入口和内存 SQLite 验证。
- **构建：** `1263d22` 上运行 `flutter build apk --debug --no-pub` 成功。`build/app/outputs/flutter-apk/app-debug.apk` 的 SHA-256 为 `7c289a81bf987dbe60f658b509c913ba1b30033fd563a99e49e624c4cfdd0a39`。该产物未安装，不是正式签名包。
- **设备：** 本轮未启动设备或模拟器，未复验通知、卡片、分享、系统读屏或真实 HTTPS。下方第一、二轮证据只适用于各自的历史版本；本轮设备试用由用户自行完成。

**详情遮罩增量：** 预览上推或点按展开时，遮罩随面板移动变淡；取消拖动恢复原遮罩，完全展开后仍保留模态屏障。`./scripts/check.sh` 通过（317 项主机测试，含拖过半程后取消、窗口变化、返回及深色大字号下的减少动态效果用例）。`flutter build apk --debug --no-pub` 通过，更新后的 `build/app/outputs/flutter-apk/app-debug.apk` SHA-256 为 `d7fedaa72e64f92cc6f68ce0a68db7c8ed2f3dfce1025d6f418873c010edcf4b`。未安装，未做设备验收。

**上级任务与跨清单标签增量：** 上级候选排除子任务、重复任务、自身与已删除任务；不可用的旧关联不会被自动清除。页头、高级属性和单次实例编辑切换清单时只保留目标清单的有效标签 ID；目标同名标签需显式选择，单次实例的变更不影响系列。`./scripts/check.sh` 通过（321 项主机测试），`flutter build apk --debug --no-pub` 通过，当前 Debug APK 的 SHA-256 为 `9a94defc43881655d4e2447ed225c442d79061180db0c8bf9181ce6722e89733`。未安装，未做设备验收。

**大文件拆分增量（R-P1-28）：** 14 个超过 800 行的非生成 Dart 文件全部降到默认上限内，当前最大为 `backup_service.dart`（794 行）。任务仓库和助手宿主保留原公开签名、单一事务和状态所有权；拆分前后核对了移动的方法与 UI 声明。`./scripts/check.sh` 全量通过（321 项主机测试、87 个行为向量、142 个交互样例），独立只读审查未发现回归。`flutter build apk --debug --no-pub` 通过，当前 Debug APK 的 SHA-256 为 `85f8b2398de2878d07bd0d989a6feb6495e0e8bdca567284cafccd8197881804`。未安装，未启动真机或模拟器。

**单次实例改期增量（R-P2-01）：** 显式清空的结束日期在改期后不再继承母系列；撤销恢复原覆盖，保留 JSON `null` 和缺失字段的区别。`./scripts/check.sh` 通过（Flutter 实际执行 325 项通过）；`TZ=America/New_York flutter test --no-pub test/data_organization_parity_test.dart test/calendar_schedule_repository_test.dart test/recurrence_test.dart` 通过（29 项）。本增量未重新构建 APK，未启动设备。

**批量移清单增量（R-P2-02）：** 只按有效目标标签 ID 保留标签，保留目标支持的看板列，清除无效列或保持显式清空。移动单次实例不改系列状态；移动系列不改另设清单的实例。定向回归 68 项通过；`./scripts/check.sh` 通过（Flutter 实际通过 329 项）。本轮未重新构建 APK 或启动设备；批量撤销未改。

**手动排序增量（R-P2-04）：** 过滤视图先按完整清单投影再筛选，隐藏父任务仍锚定子任务，重复任务多实例保持连续并按日期排序；已完成分区同样可拖动和读屏移动；仓库按 manualGroup 校验并在单一事务内计算/写入相对插入，空隙不足时才重排同组且只写变化行；读屏上移/下移和拖拽只引用同组可见邻居，单任务分组不再显示拖动把手。`./scripts/check.sh` 通过（Flutter 实际执行 340 项通过，59 个文件、339 项声明、1914 个断言、87 个行为向量、142 个交互样例；隐私扫描在临时 PATH shim 下通过）。本增量未重新构建 APK，未启动设备；排序撤销已在 R-P2-11 增量补齐。

**任务页筛选与撤销增量（R-P2-11）：** 所有任务/分类排除归档清单，未来 7 天按窗口内开始的展开实例计数，隐藏筛选器与“全部任务/显示已完成”文案沿用并补回归；排序方式切换、手动排序（拖拽/读屏）、批量改期和批量移动补撤销。组织编辑按任务合并快照，在单事务内校验并整批恢复；守卫覆盖组织字段、重复实例完成状态与修订，拒绝系列/实例混选和并发变更，异常时回滚并在界面提示失败。`./scripts/check.sh` 通过（Flutter 实际执行 354 项通过，59 个文件、353 项声明、2013 个断言、87 个行为向量、142 个交互样例；隐私扫描在临时 PATH shim 下通过）。本增量未重新构建 APK，未启动设备。

## 已执行命令（第二轮基线）

- `./scripts/check.sh`：固定工具链、Pi bundle SHA-256、生成物、验收文档覆盖、格式、analyze、229 个主机测试、隐私路径检查通过。
- `TZ=America/New_York flutter test test/recurrence_test.dart test/quick_add_parser_test.dart`：跨夏令时投影、跨度与日期文案用例通过。
- `flutter build apk --debug`：通过，产物为 `build/app/outputs/flutter-apk/app-debug.apk`。
- `cd ios && pod install && cd .. && flutter build ios --simulator --no-codesign --no-pub`：通过，产物为 `build/ios/iphonesimulator/Runner.app`，包含 WidgetKit 与 QinghuiShare Share Extension；当前固定使用 CocoaPods，见 ADR 0004。
- CPF Flutter `3.44.9+ohos-1.0.0`：`./scripts/check-ohos.sh` analyze 与 229 个主机测试通过；`./scripts/build-ohos.sh` 生成 `build/ohos/hap/entry-default-unsigned.hap`。
- `flutter build apk --release`：未配置 `android/key.properties` 时按预期在 Gradle 阶段失败，避免默认调试签名发布。
- `dart run tool/sync_smoke.dart http://127.0.0.1:8080`：此前对真实 Go 服务端完成临时数据库与合成账号双设备往返。
- `dart run tool/build_acceptance_seed.dart`：生成同源合成验收备份（10 任务、2 清单、4 分类、1 筛选器、3 组织器文档），Flutter 在独立 AVD 通过 `/backup` 与系统文件选择器导入成功。
- `dart run tool/check_acceptance_docs.dart --check`：47 场景、165 注册动作、137 补充交互、26 条跨场景观察和 83 项手势的精确集合校验通过。
- 第二轮 Android 设备复验：最终 debug APK SHA-256 `8979fffefc011f6f3c47dca54f47315ae0ec6f39192890227cece3ac11a28943`，独立 AVD `emulator-5558` 清空数据后经 `/backup` 导入同源合成备份（10 imported / 0 skipped）；复验结果、证据索引与第一轮基线见 [acceptance/ANDROID.md](acceptance/ANDROID.md)。

Android 逐页验收已在同一独立临时 API 36 AVD（`emulator-5558`）执行两轮，未操作 `emulator-5554`；iOS 与鸿蒙未启动设备。首轮结论为“未通过”；第二轮集中修复后重点页面与交互通过，但仍有专项未实现/阻塞、首轮未复验项和系统表面未执行，不能把构建、主机测试或备份导入成功等同于全量逐页通过。
