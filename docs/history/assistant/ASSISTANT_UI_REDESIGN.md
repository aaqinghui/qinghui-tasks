# 助手页面体验改版

> **已归档的历史阶段文档。** 本文记录第一轮改版范围与当时的调研结论，不代表当前实现；
> 当前架构与契约以 [docs/ASSISTANT_ARCHITECTURE.md](../../ASSISTANT_ARCHITECTURE.md) 为准。
> 主人随后反馈的菜单收敛、删除数据同步、紧凑模型入口、动态等待指示、模型连接页重做和
> 工具结果卡片见同目录 `ASSISTANT_ROUND2_PLAN.md`。

## 主人需求

目标是修正 Flutter 助手页面中割裂、过时或过度装饰的界面：

- 思考过程和工具调用展开后不再出现白色圆角卡片，点击时不要出现水波纹；展开内容直接融入回复。
- 输入区移除左侧“思考”下拉，思考强度统一迁到助手设置；发送按钮视觉收小，同时保留 48 触控。
- 历史记录改用日期分组和卡片，不再添加按标题猜测的会话图标，也不增加无功能的顶栏按钮。
- 工具管理按用途分组；每一行只保留标题、“读/写”标记和开关，并在顶部明确写操作每次执行前确认。
- “助手设置”增加总览页，展示当前模型、连接状态、思考强度、工具、提示词和同步状态；保留模型连接子页。
- 自定义提示词名称上限从 20 调整为 200。
- 自定义系统提示词当前仍保存本机，文案准确说明云端同步后续支持，本批不实现同步。

本项目已全面迁移到 Flutter。Android、iOS 和鸿蒙当前都共享本 Flutter 仓的 Dart 代码；
本批只读取和修改此仓库，不读取或同步旧原生项目。

## 现状证据

- `lib/features/assistant/assistant_process.dart`：`ExpansionTile` 展开内容额外包在
  `palette.surface` 圆角容器中，全局主题使用 `InkSparkle`。
- `lib/features/assistant/assistant_page.dart`：输入区用 `QhMenuButton` 呈现 7 档思考强度。
- `lib/features/assistant/assistant_viewport.dart`：发送键最小触控 48，视觉圆面 40，
  禁用态接近背景色且没有描边。
- `lib/features/assistant/assistant_history_tools.dart`：历史和工具都是通栏分隔线列表；
  工具平铺并显示完整说明。
- `lib/features/assistant/assistant_settings_pages.dart`：`AgentSettingsPage` 直接是提供商表单，
  其中保存和刷新远端模型时还会写入思考强度。
- `lib/domain/models/agent_prompt_models.dart` 与
  `design/parity/control-policy.json`：名称上限仍是 20。

## 实施边界

- 思考与工具行保留固定功能/状态图标；不按每条内容临时生成图标。历史记录不显示会话图标。
- 使用官方 `ExpansionTile`、`Card`、`ListTile`、`SwitchListTile` 和现有 `Qh*` 组件，
  不引入第三方组件库。
- 卡片圆角取实际主题值（普通 18、紧凑 10）；颜色、字号、间距和触控全部取现有 token。
- 模型与连接页删除思考强度状态、下拉和所有 `saveThinking` 调用，思考强度只由总览页管理。
- 提示词上限先改 Flutter 仓的 `promptLabelMax` 并生成 Dart 策略；业务校验和输入框统一按
  Unicode 字素簇计数。
- 不改数据库、模型协议、同步、工具权限、审批规则和历史搜索；云端同步需求留待后续。

## 实现与验证

1. 先补失败测试：展开项无 ripple/白卡、输入区无思考入口、发送键尺寸、总览导航与状态、
   思考强度唯一写入、历史分组、24 项工具分组、提示词 200 字和系统提示词说明。
2. 再实现总览与导航，随后处理对话、历史、工具和提示词展示。
3. 定向运行相关 Widget/单元测试，最后运行 `dart analyze lib` 和 `./scripts/check.sh`。
4. 未启动真机或模拟器时，只报告源码与自动测试证据，不写设备验收。

## 实现结果

- 思考与工具展开项改用局部 `NoSplash` 主题和透明 splash，展开详情直接内联展示，
  不再套白色圆角容器；收起行只保留标题和状态，输入/结果摘要进入展开详情。
- 输入区删除思考强度入口。发送按钮使用 36 视觉圆面和 48 触控热区，可发送用品牌色，
  不可发送显示描边，生成中继续显示“停止”文字。
- 助手更多菜单的“助手设置”进入新增总览页；模型菜单入口改为“模型与连接”并直达表单。
  模型与连接页删除思考状态、下拉和全部保存写入，思考强度只由总览页底部面板修改。
- 总览页显示真实模型、提供商和未配置/正在连接/已连接/离线/连接异常状态，并提供工具、
  提示词、系统提示词入口。对话记录和提示词同步均准确写明当前本机保存、后续支持。
- 历史记录按本地日期分组，使用独立卡片、当前标记和稳定排序；移除猜测式会话图标。
  分组和时间文案由可注入 `now` 的纯函数生成。
- 工具管理按四组展示全部 24 个工具，顶部写清读取直接调用、写操作每次确认；
  行内只显示工具名、“读/写”和开关，保存/取消仍为整批提交。
- `promptLabelMax` 和生成策略改为 200；输入框与业务校验统一按 Unicode 字素簇计数。
  系统提示词说明改为当前本机保存、跨设备同步后续提供，本批未接入云端同步。
- 更新 `design/parity/components.json` 的助手组件说明，并同步当前 Flutter 设计契约。

## 自动验证

- `flutter test --no-pub test/agent_history_sections_test.dart test/agent_prompt_rules_test.dart test/assistant_page_test.dart test/assistant_settings_test.dart test/agent_controller_test.dart`
  通过。
- `dart analyze lib` 无问题。
- `./scripts/check.sh` 通过：77 个测试文件、500 项测试声明、2795 个断言、
  87 个行为向量、142 个交互样例；Flutter 实际运行 510 项通过，格式、生成物、注释、
  文件预算、验收文档和隐私检查通过。
- 未构建 APK/HAP/iOS 产物，未启动真机或模拟器；真机视觉、系统字号缩放与触控手感待主人验收。
