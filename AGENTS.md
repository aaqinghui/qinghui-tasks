# 清辉清单 Agent 开发入口

本文件是常驻规则。已注入上下文就直接使用。下面的路径是索引，按任务选择对应章节，禁止把索引递归展开为全文阅读清单。跨域任务取相关规则和检查的并集。

## 1. 先判断本轮动作

- 问答、调查、评审只读。只打已有提交的包用 `qinghui-package`，构建签名、验签和归档，不跑功能门禁。操作个人日程才用 `qinghui-tasks`。
- 实现、修复、改开发流程按 `qinghui-lead-implementation`。同一任务只在对应阶段加载技能。默认单一负责人，不派 Bot、不建子话题。实现委派须当轮明确授权。只读复核按第 4 节。
- 修改前核对 `pwd`、`git status --short --branch`、`git worktree list`。主检出仅用于合并发布，禁止直接编辑或开分支。从最新 main 执行 `python3 tools/agent_worktree.py start "fix/<slug>"`，进入新树执行 `python3 tools/agent_worktree.py check`。已在合规独立树（含 Orca）直接核对基线、分支、共享 common dir 和干净状态。同一任务沿用原树，不覆盖任何用户改动。详见 [BRANCHING](docs/BRANCHING.md)。
- 默认禁止连接、安装、启动、截图、点击或读取真机和模拟器日志。仅用户当轮明确命令后按[设备约束](docs/AGENT_REFERENCE.md#3-开发环境)使用指定独立设备，禁用 emulator-5554。不得自行委派设备检查。性能采样、压力测试只做明确专项。
- 禁止真实凭据、个人数据、截图、安装包、SDK 配置入库。每个独立修复单独提交。只暂存本任务文件，不用 git add -A，不 reset 或 amend 用户提交。未经当轮明确授权不推送、不打 tag、不发布、不写发布日期。

## 2. 先定位，再补证据

1. 从用户给的入口、截图、任务编号或失败断言出发。先找生产符号、直接调用方和最近的测试。每次扩大范围说明缺哪条证据。共享组件必须列全调用入口与受影响状态，可先只列文件名。
2. 优先用 `python3 tools/agent_context.py find 符号 [目录]`、`... section docs/AGENT_REFERENCE.md 视觉与交互`、`... read 路径 起始行`、`... task F03`。也可用 rg -l、rg -n -M 200、sed 局部读。默认 find 只搜源码，--files 只列路径，--skip 翻页。大文件按函数读，JSON 按键提取，SDK 按精确 API 查。不要整包输出 SDK、依赖、内置网页、生成文件、长 diff 或构建日志。
3. 默认每次看几十行。输出被截断要缩小查询或翻页，不能把截断当作没有其他调用者。长命令完整日志留在仓库外，检查退出码、失败摘要和报告计数。禁止为省 token 跳过检查。
4. 复用已核实事实。压缩或换人前只交接目标、树与提交、已证实的 file:符号、排除项、改动、检查结果和下一步。恢复时先对比 HEAD、状态和差异，只补读变化或缺失处。无需为普通任务新增交接文档。示例见[交接模板](docs/AGENT_REFERENCE.md#任务交接示例)。

## 3. 任务路由

| 触发条件 | 先查哪一处，何时扩展 |
|---|---|
| 指定队列、背景、性能 | 分别查 ROADMAP 对应行、README 对应模块、PERFORMANCE 对应指标。没有相关问题不用读。 |
| 界面、交互、文案 | 用 `qinghui-ui`。先写同一段用户经历，按场景查入口、共享规则、平台宿主和返回。默认以 Android 生产行为为准，用户确认的偏好写成两端共同规则。缺品牌控件先补两端 Qh 公共层，禁止放宽原生基线。 |
| 客户端、平台 | [开发细则](docs/AGENT_REFERENCE.md)按 §4 对应语言、注释、视觉或数据小节执行。安卓入口 app/src/main/java/com/qinghui/tasks，鸿蒙 harmony/entry/src/main/ets。鸿蒙构建查 docs/harmony/BUILD.md，环境异常再查 HARMONYOS_SETUP、平台机制查 HARMONYOS。iOS 暂非交付端。 |
| 数据、账号、同步、接口 | 查 docs/ 下 DATA_MODEL、API、USER_SYSTEM 的受影响字段与事务，跨端再查 SYNC_INTEGRATION 和 ARCHITECTURE §4。保护本地优先、会话工作区隔离、版本冲突、幂等、墓碑、待同步修改。外部日程只读独立缓存，不入任务表、统计或 oplog。 |
| 共享规则、助手 | 数值与算法先改 design/parity/control-policy.json 和 behavior-vectors.json，交互改 interaction-rules.json 和 interaction-cases.json，视觉用 design/tokens.json。生成双端实现，不手改镜像。助手按 docs/AGENT_TOOL_AUDIT.md 第 9–10 节核对运行时、双端目录、审批与重放。 |
| 服务端、CLI、Skill、发布 | 先查 docs/AGENT_RELEASE_RUNBOOK.md 第 1 节，再按实际影响查具体章节。发布另查开发细则 §7 和 RELEASING。项目开发技能与对外日程技能分开。 |

## 4. 收口硬门禁

- 改前写清触发、对象、预期、失败/取消/返回、非目标与证明方法。新增页面、控件、默认文案、自动请求和层级须有用户或已确认契约依据。规范冲突先补契约，不能照抄现有差异。
- 相关测试和必要构建必做，完整命令按负责人技能选择。客户端行为改动两端单测和构建，UI 再做共享接线、视觉归属、Lint 和相关交互回归。同步含失败、冲突、重试幂等，迁移含全新安装、升级、重复与回滚验证。
- 用户可见批次、大功能、协议、数据库、助手工具和发布候选，经 `qinghui-review-gate` 冻结范围，派 2–3 名只读审查者。P0/P1 未关闭不得合并，未关闭项须用户明确豁免。记录审查范围、发现、处置和剩余风险。
- 中文独立提交，提交前 git diff --check 和 git status --short。默认按分支流程合回 main。交付分列源码、自动测试、构建、设备观察，未做写“未做设备验收”。未同条件并排比对不得宣称双端已实测一致。合并回执含分支、merge commit、ahead/behind、tag 和剩余工作。
- 功能合并、审计或发布状态变化时核对 README、ROADMAP、AGENT_TOOL_AUDIT、DELIVERY、对应 releases 和 Goal/Overhaul。只更新受影响事实，旧结论标明取代关系，避免多份状态副本。候选不等于发布。

## 5.1 重跑判定

开发中先跑最小相关检查，收口按最终构建输入集中验证。仅提交说明或非构建文档变化不重跑。合入新输入、换环境须补验证，不能拿本地替代 CI。详见[完整判定](docs/AGENT_REFERENCE.md#51-重跑判定)。
