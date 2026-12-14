# Goal：清辉清单 Agent 页面生产化

助手的键盘、工具状态与长按规则以[助手体验](AGENT_PAGE_UX.md)为准。真机反馈修正与未验证项见[交付记录](DELIVERY.md)。

- 旧候选冻结状态已被[版本交付记录](DELIVERY.md)取代。工具目录与审批以[工具审计](AGENT_TOOL_AUDIT.md)和共享控制策略为准。
- 开始：2026-12-07
- 分支：`feat(both)/agent-production`
- 上游契约：`docs/adr/0003-agent-page-architecture.md`、`docs/AGENT_TOOL_AUDIT.md`。历史八工具示意见 `docs/agent-tools.schema.json`
- 原则：同一个用户动作在 Android 与 HarmonyOS 产生同一组可见结果；生产实现只从 `main` 的 worktree 进行。

## 总目标

从底栏第 5 项「助手」进入一个完整 Agent 页面：能对话、流式回复、看到工具调用与逐次审批、任务创建/修改/完成后看到清辉原生业务卡；Android 与 HarmonyOS 使用同一套契约和同一组组件语义。

## 里程碑

### M1 契约与 Spike（已完成）

- [x] ADR-0003 架构与 Gate A/B
- [x] CLI/Skill/Server 能力审计
- [x] `agent-tools.schema.json` 第一版 8 个工具
- [x] Android/Harmony native 工具执行器核心
- [x] Pi 工具桥与 spike 持久化 Store
- [x] Android/Harmony 设备端到端验证

### M2 生产存储与审批（进行中）

- [x] Android `agent_operations` 表与 v19 迁移
- [x] Harmony `agent_operations` 表与 RelationalStore 迁移
- [x] 意图先落库，任务写入独立事务；崩溃后按确定性 ID 和操作记录对账
- [x] Android 生产 `AgentToolStore` 适配现有 `TaskRepository` / 元数据 Store
- [x] Harmony 生产 `AgentToolStore` 适配现有 `TaskRepository`
- [x] 本地并发令牌：Android 使用 `Task.updatedAt`，Harmony 使用原生 `Task.version`
- [x] 逐次审批：工具卡 → 原生审批面板 → 执行
- [x] Android 生产工具执行器接入 Host，不再使用 spike 内存/JSON Store
- [x] Harmony 生产工具执行器接入 ArkWeb Host，替换 spike Preferences Store

### M3 Agent 页面共同体验

- [x] `docs/AGENT_PAGE_UX.md`：入口、布局、状态、审批、失败/取消/返回
- [x] 第 5 项底栏「助手」、图标、偏好迁移、冷启动恢复
- [x] Android/Harmony 助手页面空态与未配置模型状态
- [x] Android 会话消息流、输入区、流式回复、工具卡和逐次审批
- [x] Harmony 会话消息流、输入区、流式回复和审批
- [x] 会话列表、历史会话切换
- [x] 会话重命名与删除
- [x] 工具调用卡、审批卡、业务结果卡
- [x] 空态、错误、取消、重试、401/离线错误映射
- [x] 主动离线检测与加载骨架
- [x] IME、状态栏/导航栏已检查
- [x] Android 200% 字体已在 `emulator-5556` 实测
- [ ] HarmonyOS 系统最大字号未实测
- [ ] TalkBack 未做

### M4 模型与会话

- [x] Pi Provider 配置与 `deepseek-v4.1-flash` 真实模型验证
- [x] Android 模型设置、API Key Android Keystore 加密
- [x] Harmony 模型设置与 Asset Store 加密
- [x] Android 原生 HTTP/SSE bridge
- [x] Harmony 原生 HTTP/SSE bridge
- [x] Pi Durable 会话恢复与实时部分消息（`pi.live`）
- [x] 移动端工具执行本地优先 + 同步

### M5 验收与发布

- [x] Android/Harmony 单元测试与构建
- [x] 设备端到端：对话 → 工具审批 → 业务卡 → 返回/恢复
- [ ] 视觉金标与两端并排比对（未做）
- [x] 交付记录、版本号、1.10.0 Release

## 当前下一步

1. 补 HarmonyOS 系统最大字号、TalkBack 和 Harmony `requestInStream` HTTP 错误状态的设备检查；Android 200% 已完成。
2. 视觉金标与双端并排比对；交付记录、版本号和 1.10.0 Release 已完成。

## M6 页面改版（2026-12-09）

- [x] 共同体验文档 `docs/AGENT_PAGE_OVERHAUL.md`
- [x] 顶栏模型菜单、更多菜单、新建会话
- [x] 会话历史整屏页、相对时间、改名/删除
- [x] 助手设置：五家提供商 + 自定义、协议、地址、Key、模型搜索/刷新/添加
- [x] 自定义提示词库、空态标签、点击填入/追加
- [x] 自定义系统提示词独立页
- [x] 工具管理独立页
- [x] 思考程度调节与思考过程折叠显示
- [x] 工具调用过程、输入/结果摘要、友好审批、删除二次确认
- [x] 发送后跟随流式、上滑打断、回到最新
- [x] Android/Harmony 构建与单测
- [ ] 双端设备并排视觉复核（未在需求方指定设备上执行）
- [ ] HarmonyOS 系统最大字号、TalkBack 深查（用户已要求补完整走查，尚未完成）


## 设备验收记录（2026-12-08）

- Android：`emulator-5556`，debug APK；覆盖助手入口、模型配置、发送、审批、任务创建、业务卡、任务详情返回、历史列表、重命名、删除当前会话后切换新会话、冷启动恢复。
- HarmonyOS：`127.0.0.1:5555`，unsigned HAP；覆盖助手入口、模型配置与 Asset Store 持久化、发送、审批、任务创建、业务卡、历史列表、重命名、删除当前会话后切换新会话、HAP 覆盖安装后冷启动恢复。
- 未做：HarmonyOS 系统最大字号、TalkBack、视觉金标、Harmony `requestInStream` 的 HTTP 错误状态、通知实际触发。Android 200% 字体已实测。

## 已知边界

- 删除会话是历史移除加 Durable 上下文 `reset`，底层原始条目未物理擦除。
- Markdown 渲染在共享 Runtime 中解析、两端用 Qh 原生组件显示；单条消息源码超过 64 KiB 时只截断展示，原始文本仍保留。
- 历史索引与 Durable 会话库分离，清除站点本地存储会丢失历史列表元数据。

## 验证门禁

- 每个里程碑必须同时具备源码、相关单测/构建和可复现记录。
- 设备验收只在用户明确要求时执行；未做时写“未做设备验收”。
- 不用两端各自构建通过替代体验一致结论。
