# 清辉清单统一仓库迁移与文件夹跨端同步 PRD

- 状态：待评审
- 日期：2026-12-27
- 产品仓库：`aaqinghui/qinghui-tasks`（唯一产品仓库）
- Flutter 代码基线：`qinghui-task` 的 `main`，提交 `5fa87fe5`，版本 `1.11.0+59`
- 旧仓库基线：本地 `qinghui-tasks` 的 `main`，提交 `b8104e03`；GitHub `origin/main` 为 `10f2e952`
- 实施文档：[统一仓库迁移与文件夹同步实施文档](UNIFIED_REPO_MIGRATION_IMPLEMENTATION.md)
- 约束：本阶段只产出方案文档；未经主人当轮明确授权，不推送、不合并、不切 `main`、不改 GitHub 设置

本文定义迁移后的产品边界、已确认决策、文件夹跨端同步行为与验收口径。目录结构、接口字段、逐文件改动和实施顺序见实施文档。

## 1. 背景与现状

清辉清单已经全面切到 Flutter。当前存在两个仓库：

| 仓库 | 位置与基线 | 内容 |
| --- | --- | --- |
| Flutter 客户端仓库（本地检出名 `qinghui-task`） | `main` `5fa87fe5`，182 个提交，暂无远端 | Android/iOS/鸿蒙共享的 Dart 客户端、Flutter 平台工程、`tools/agent-runtime/`、设计契约、测试与迁移文档 |
| 旧产品仓库（本地检出名 `qinghui-tasks`） | 本地 `main` `b8104e03`，1,379 个提交 | Go 服务端、React 管理后台、独立 `qinghui` CLI、对外 AI Skill、同步契约测试、部署/发布文档，以及待归档的旧原生客户端 |

旧仓库的关键现状：

- 本地 `main`（`b8104e03`，2026-12-18）领先 GitHub `origin/main`（`10f2e952`，2026-12-15）**19 个提交**，落后 0 个；GitHub 上只有 `main` 一个分支。
- GitHub 仓库有 6 个 Release（Android `v1.9.1`/`v1.10.0`/`v1.11.0`，CLI `qinghui-cli-v0.3.1`/`v0.3.2`/`v0.3.3`）和 1 个 open issue（#3，S3 兼容存储寻址问题）。
- `main` 已开启分支保护，且 `enforce_admins=true`、禁止 force push、禁止删除分支；切换必须通过正常提交/PR 完成，不能强推。
- 旧仓库本地还有未合入分支，其中与产品能力相关的是：
  - `aaqinghui/server-contracts`：基于 `d6172cd2`，领先 9 个提交，包含约 2,500 行服务端“导入导出 + Markdown 同步契约 + 能力协商 + 文件夹同步”改动和 2 份 PRD，落后 `main` 6 个提交。
  - `fix/import-export-recovery`：基于 `b8104e03`，领先 56 个提交；相对 `main` 共改动 279 个文件（+90,262 / −1,361 行），其中约 6.3 万行在旧 Android/鸿蒙客户端，服务端约 +3 千行，`tools/import-export-contract` 约 +1.7 万行。
  - 这两个分支都不在 `main`、不在旧 Release、不在 CI 中。

旧仓库可复用模块的当前测试均通过：Go 服务端、CLI、`sync-contract-runner`、Agent Runtime `npm test`（无真实模型 Key，按要求跳过真实模型调用）、`web/admin` vitest；用临时 SQLite 启动旧服务端后，当前 Flutter 客户端 `tool/sync_smoke.dart` 真实 HTTP 往返通过。

## 2. 已确认决策

| 编号 | 决策 | 状态 |
| --- | --- | --- |
| D1 | 继续使用 `aaqinghui/qinghui-tasks` 作为唯一产品仓库；Flutter 成为仓库根客户端实现，服务端、管理后台、CLI、对外 Skill、部署与测试一起进入同一仓库 | 主人已确认：按推荐 |
| D2 | 未合入的导入导出 / Markdown 契约分支如何处置 | 主人待定；本文给出建议，见 2.1 |
| D3 | Flutter 补齐文件夹跨端同步，不接受长期仅本地 | 主人已确认 |
| D4 | 旧仓库与 Flutter 仓库以保留两侧提交历史的合并提交进入统一 `main` | 主人已确认 |

### 2.1 关于未合入导入导出分支的建议

**建议：本次仓库迁移不整包迁入 `fix/import-export-recovery`（含 `aaqinghui/server-contracts`），只移植“文件夹跨端同步”所需的协议切片。**

理由：

1. 该分支相对 `main` 的 279 个文件、9 万行改动中，约 6.3 万行是已经决定退役的旧 Android/鸿蒙原生实现，不属于 Flutter-only 仓库。
2. 它包含完整的导入/导出（通用 CSV、滴答清单 CSV、完整备份）、Markdown 契约、外部日程 `descriptionFormat`、长文本能力门禁等 2 份 PRD 和大量共享 JS 契约库，但没有合入 `main`、没有发布、没有进入 CI；Flutter 侧也还没有对应界面与入口。
3. 其中 Markdown PRD 的多项交互（格式工具栏、预览、`{{checklist}}`、GFM 待办转换）与主人 12 月 26 日确认的 Flutter 交互相反（已移除格式工具栏和预览）；Flutter 当前 Markdown 描述是在 `note` 文本上本地解析。直接搬入会引入已经撤回的设计和第二套契约。
4. 仅迁服务端导入导出代码会形成“服务端已存在、客户端永远用不到、无人验收”的死代码面。

保留方式：把两个未合入分支作为归档分支备份（或在本地保留 git bundle），不删除、不改写；待将来真要做导入导出时，以 Flutter 当前 Markdown 与数据模型为基线另立 PRD，并从归档分支取用可复用的服务端实现与测试样例。

### 2.2 需要从该分支借用的文件夹同步切片

主人已确认 Flutter 必须补齐文件夹跨端同步。旧 `main` 的服务端只有文件夹表与 `/v1/metadata` 只读返回，没有文件夹写入与增量下发协议；未合入分支中已有经过测试的文件夹同步协议（`projectFolder` 组织器文档 + 项目 `folderId`/`sort` + 能力协商）。本方案只移植这一部分，并明确排除导入导出、Markdown、长文本门禁、外部日程格式等其余改动。

## 3. 产品目标与非目标

### 3.1 目标

1. **单一仓库、单一主干**：`aaqinghui/qinghui-tasks` 的 `main` 同时包含 Flutter 三端客户端、Go 服务端、React 管理后台、独立 CLI、对外 AI Skill、同步契约测试、部署与发布文档。
2. **历史与发布不丢**：保留旧仓库完整提交历史、6 个已有 Release 及其资产、Issue #3；旧 `main` 的归档分支/tag 永久可达；不 force push。
3. **模块可独立构建与测试**：迁移后服务端、CLI、管理后台、Agent Runtime、Flutter 客户端都能在统一仓库内按原路径构建与测试。
4. **文件夹跨端同步**：Flutter 端的文件夹创建、改名、图标、父子层级、排序、折叠和删除，以及清单归属文件夹与排序，可在多台设备间离线后同步；冲突可见、可选择，不静默丢数据。
5. **旧端兼容**：未升级的旧原生客户端和旧版服务端不因本次迁移出现数据损坏或同步中断。
6. **统一门禁**：CI 覆盖所有迁入模块；本地仍保留 Flutter 快速门禁，并提供整套校验入口。

### 3.2 非目标

- 不把旧 Kotlin/ArkTS/Swift 原生客户端源码迁入统一 `main`。
- 不整包迁入导入导出 / 滴答清单 / CSV / Markdown 契约 / 外部日程 `descriptionFormat` / 长文本 20,000 字符能力门禁。
- 不实现 S3 模型、后台无头同步或新的定时同步通道（S3 另见 ADR 0005 与独立 PRD）。
- 不升级 Flutter/CPF 工具链、Dart、Go 依赖主版本；Node 统一使用 Dockerfile 已采用的 26（CI 从旧仓库的 22 对齐到 26）。
- 不改变现有任务、项目、组织器、筛选器、外部日历的同步语义；文件夹同步是纯增量能力。
- 不改旧 Release、Issue、标签、历史提交；不删除旧仓库分支与 worktree，除非主人另行要求。
- 本方案文档阶段不执行任何推送、合并、分支保护变更或 GitHub 设置变更。

## 4. 模块归属

| 处理 | 内容 |
| --- | --- |
| **迁入统一 `main`** | `server/`、`web/admin/`、`tools/qinghui-cli/`、`.agents/skills/qinghui-tasks/`、`tools/sync-contract-runner/`、`tools/testdata/sync-contract/`、`tools/external-calendar-e2e-server/`、`tools/caldav-e2e-server/`、`Dockerfile`、`.dockerignore`、`server/.env.example`、`server/docker-compose.yml`、`SECURITY.md`、`docs/ADMIN_CONSOLE.md`、`docs/USER_SYSTEM.md`、`docs/AGENT_RELEASE_RUNBOOK.md`、`docs/RELEASING.md`、`docs/releases/*`、旧 `docs/API.md`、`docs/SYNC_INTEGRATION.md`、`docs/agent-tools.schema.json`、`harmony/scripts/install-device-hap.sh`（作为仓内 HAP 安装脚本） |
| **保留 Flutter 现有版本** | Flutter 客户端全部源码与平台工程、`tools/agent-runtime/`（12-26 比旧仓 12-14 新）、`design/`（Flutter 已更新）、`docs/reference/legacy/`、Flutter 自己的 `AGENTS.md`/技能/`tool/`/`scripts/`/测试 |
| **仅归档，不进统一 `main`** | 旧 `app/`、`harmony/`、旧 `ios/`、Gradle 根文件、`prototype/`、`test-baselines/`、`docs/android/`、`docs/harmony/`、`docs/archive/`、绑定旧原生的 `tools/*.py`/`.sh`、`agent_context.py`、`.codex/hooks`、`skills-lock.json`、`aaqinghui/server-contracts` 与 `fix/import-export-recovery` 等未合入分支 |

`tools/testdata/sync-contract/v1.json` 是 `tools/sync-contract-runner` 的默认契约文件，必须随迁移进入统一仓库；`tools/testdata/behavior-vectors/` 只服务旧原生校验脚本，不迁入。

统一后的顶层视图（保持旧模块原相对路径，便于 Dockerfile、Go replace、文档和发布脚本原样工作）：

```text
qinghui-tasks/
├── lib/  android/  ios/  ohos/  assets/  test/  tool/  scripts/   # Flutter 客户端（根）
├── pubspec.yaml  pubspec.lock  analysis_options.yaml
├── server/            # Go 服务端
├── web/admin/         # React 管理后台
├── tools/
│   ├── agent-runtime/           # Flutter 助手运行时（保留 Flutter 版）
│   ├── qinghui-cli/             # 独立 CLI
│   ├── sync-contract-runner/    # Go 同步契约测试
│   ├── external-calendar-e2e-server/
│   └── caldav-e2e-server/
├── .agents/skills/              # Flutter 内部技能 + 对外 qinghui-tasks Skill
├── design/  docs/               # Flutter 设计契约 + 迁移后的产品/服务端/发布文档
├── Dockerfile  .dockerignore  SECURITY.md  README.md  AGENTS.md
└── .github/workflows/ci.yml     # 统一 CI（+ CLI/Skill 发布任务）
```

## 5. 文件夹跨端同步产品需求

### 5.1 用户故事

| 编号 | 场景 | 期望 |
| --- | --- | --- |
| U1 | 在手机新建文件夹“工作”，把清单“项目 A”移入；在平板同步 | 平板出现同一文件夹（同一 ID、名称、图标、层级），清单仍在文件夹中 |
| U2 | 在平板改名、换图标、调整父子层级或折叠状态；手机同步 | 手机看到一致的名称、图标、层级与折叠状态；非法层级（自己作父级、环）被拒绝且不丢本地编辑 |
| U3 | 在手机删除一个含子文件夹和清单的文件夹；平板同步 | 该文件夹显示为已删除并从侧栏消失；子文件夹回到根级，原清单回到根级；平板不会把它重新复活 |
| U4 | 两台设备离线修改同一文件夹；先后联网 | 不静默覆盖；后到者产生冲突，在同步设置中显示“文件夹”冲突，可选择使用服务端或保留本地重新上传 |
| U4b | 两台设备把同一清单归入不同文件夹（或一方移回根）；先后联网 | 不静默覆盖远端归属；后到者在同步设置看到清单的文件夹归属冲突，可选择使用服务端归属或保留本地归属（合并服务端其他字段后重新上传） |
| U5 | 升级前本机已有本地文件夹和已归入文件夹的清单 | 首次连接支持文件夹同步的服务端后自动补传；若本机与远端有同名不同 ID 的文件夹，两者都保留，不静默合并丢失 |
| U6 | 用户尚未升级自托管服务端（旧 `main`） | Flutter 仍可正常本地使用文件夹；其他任务/清单同步不受影响；界面明确提示“服务器版本不支持文件夹同步”，本机文件夹保留并等待服务端升级后补传 |
| U7 | 旧原生 Android/鸿蒙客户端仍连接同一服务端 | 旧客户端不感知 `projectFolder` 增量，不收到未知的组织器实体；旧客户端现有任务/清单同步不回归 |
| U8 | 当前 Flutter 版本已有本地文件夹但从未上传 | 升级后第一次同步自动把本机文件夹及清单归属补入队列；不要求用户手动重新创建 |

### 5.2 行为规则

1. **同步字段**：文件夹的 `name`（1–80 字本地校验；服务端接受 1–120 字）、`icon`（默认 `📂`，≤16 字符）、`parentId`（根为空/null）、`sort`（非负整数）、`collapsed`、`deleted` 与 `version` 全部参与同步。
2. **本地优先**：文件夹或清单归属的写入先提交本机 SQLite 事务并进入待同步队列；断网、服务端失败或超时不回滚已提交的本地数据。
3. **版本递增**：文件夹的新建、改名、改图标、改父级、改排序、折叠状态切换和删除都递增文件夹版本并生成唯一 `mutationId`；同一文件夹重复提交内容相同不递增。
4. **删除语义**：删除是软删除（墓碑），保留版本与 `deleted=true` 文档。本机删除只先标记该文件夹删除，并在侧栏/列表把指向它的子文件夹与清单按根级虚拟展示（不改子项/清单的本地存储与版本、不生成子项同步变更）；服务端保存墓碑的同一事务内级联：子文件夹回根、清单清空归属，并为受影响子文件夹与清单逐项 `version+1`、生成 `SyncChange`。删除被服务端接受或收到远端墓碑后，本机在同一事务内解绑子项/清单（清本地 `parent_id`/`folder_id`），且**只改写 `attempt_count=0` 的未发送子文件夹 `organizer_outbox` 的 `parentId=null`；不改写任何 `project_outbox` payload，也不改已尝试/冲突行**（项目/已尝试行重试走 409 双向冲突或 400 去文件夹字段/`collapseOrganizerValidationFailure`；冲突选择保留本地删除不提前解绑，待墓碑推送成功时同事务执行）。若冲突选择使用服务端，服务端未级联、本地子项/清单归属保持原样无需回滚。远端墓碑（服务端已级联）到达时同样软删并调用该 helper，不恢复已删除父文件夹。
5. **清单归属**：清单文档新增 `folderId`（空为根）与 `sort`；在支持文件夹同步的服务端上随清单写接口同步。清单归属变化（名称/颜色/归档未变）在本机记为待补传（`folder_dirty`），服务端支持时以一次项目更新发送并清除待补传；旧服务端下不发送、不递增项目版本，保持与旧服务端版本一致，待服务端升级后补传。若同步合并时发现远端项目版本更高且归属与本机待补传归属不同，生成清单的文件夹归属冲突供用户选择（使用服务端 / 保留本地并基于服务端最新版本重传），不静默覆盖。本批不新增项目拖动排序入口，`sort` 只随清单创建/更新与远端元数据同步。
6. **接收规则**：拉取到 `projectFolder` 变更时，若本机该文件夹有未完成任务（待推送或冲突），不覆盖本地，留待推送时产生冲突；否则按版本应用。仅从 `/v1/metadata` 的文件夹列表缺失某项不能推断为删除，删除必须由 `projectFolder` 墓碑驱动。
7. **冲突**：服务端 409 时保留本地文件夹与本地清单归属，生成 `projectFolder` 冲突；同步页显示“文件夹”分类，支持“使用服务端 / 保留本地”两种处理，处理逻辑与现有组织器冲突一致。清单文件夹归属的并发冲突（远端版本更高但 `folderId` 不同）生成项目冲突：可选使用服务端（采用其归属与其他字段，清本地待补传），或保留本地归属（合并服务端最新内容/版本后以最新 `baseVersion` 重新上传）。其他项目字段冲突同样提供“使用服务端 / 保留本地”两种处理（保留本地基于服务端最新版本重新上传），不再只有采用服务端一种路径，确保离线编辑不会因冲突被强制丢弃。
8. **同级重名**：本机仍按现有规则拒绝同级同名文件夹；服务端不强制同级唯一，因此远端可能带来同名但不同 ID 的文件夹，本机按 ID 同时保留，不自动合并。
9. **排序与折叠**：沿用未合入服务端协议，`collapsed` 随文件夹文档跨设备同步；若未来需要“每台设备记住自己的折叠状态”，另立本地偏好需求，不在本批实现。
10. **补传**：同步前（先应用 metadata 并合并远端项目/文件夹，随后、下一次拉取/推送之前）为已有 `dirty=1` 的文件夹和 `folder_dirty=1` 的清单补建待同步记录；从备份导入的文件夹与归属同样标为待补传；成功后清除 dirty 标记；失败保持 dirty 以便下次重试。合并远端项目时若本地只有归属变更（`folder_dirty=1`、无项目内容待推送）：远端归属与本地一致则采用远端版本与内容并清除待补传；归属不同则按规则 7 生成清单文件夹归属冲突；旧服务端（无能力协商）时忽略其 `folderId/sort` 的文件夹语义，采用远端版本与内容、保留本地归属，服务端升级后以最新 `baseVersion` 补传，不产生 409。
11. **删除级联与失败隔离**：文件夹删除由服务端在同一事务内级联（子文件夹回根、文件夹内清单清空归属且版本递增、逐项生成同步变更），即使删除方设备从未见过并发设备创建的子项也不会留孤儿。客户端删除时只把文件夹本地软删并让子文件夹/清单按根级虚拟展示，不改子项/清单的本地存储与待推送 payload；只有删除被服务端接受或收到远端墓碑后，才在同一事务内解绑本地引用（清本地 `parent_id`/`folder_id`）并**只对 `attempt_count=0` 且 pending 的未发送子文件夹 `organizer_outbox` 改写 `parentId=null`**；**不改写任何 `project_outbox` payload，也不改 `attempt_count>0` 或 conflict 行**（项目/已尝试行由 409 双向冲突或 400 去文件夹字段/`collapseOrganizerValidationFailure` 用最新本地数据重试）；冲突选择保留本地删除也不提前解绑，待墓碑确认后再做，避免二次 409 改选服务端时丢失归属。待确认期间保持原引用的编辑与备份按虚拟根语义放行/导出，不自行重复入队子项/清单修复。单个文件夹或清单的 4xx 校验错误、409 冲突不能中止整轮同步；任务、其他元数据与外部日历继续同步，失败项保留待同步状态并在同步页可见。
12. **版本对齐**：清单的项目版本只对会真正写入服务端的字段变更递增；服务端返回的项目快照必须用于对齐本地版本与清除待补传标记，避免旧服务端降级、反复离线编辑或多设备交错后出现永久 409。

### 5.3 能力协商与降级

- 支持文件夹同步的新服务端在 `GET /v1/metadata` 响应中追加 `capabilities: ["project-folder-sync"]`（纯增量字段，旧客户端忽略未知字段）。
- Flutter 同步客户端在所有请求上发送 `X-Qinghui-Capabilities: project-folder-sync`；服务端仅在 `PUT /v1/organizer/projectFolder/{id}` 与 `GET /v1/organizer/changes` 上据此启用文件夹写入/下发，旧客户端不带该头时看不到 `projectFolder` 实体。
- 当 `/v1/metadata` 没有该能力（旧服务端）时：Flutter 不推送 `projectFolder`，不在清单写请求中带 `folderId`/`sort`（旧服务端会以未知字段拒绝），保留本地文件夹与 `folder_dirty`，只在同步页面提示，不阻塞任务及其他元数据同步。
- 服务端升级后，下一次同步检测到能力即自动补传本地文件夹与归属。
- 文件夹推送 400/409 或项目推送 400 均按单条/单类隔离处理，不影响任务、其他组织器或外部日历；旧服务端切换后每轮同步重新读取能力声明，不沿用上一会话的能力状态。

## 6. 仓库迁移验收标准

### 6.1 结构与历史

- 统一 `main` 的合并提交同时包含旧 `main`（`b8104e03` 或之后快进推送的提交）与 Flutter `main`（`5fa87fe5` 或评审时的最新基线）两个父提交。
- PR 必须使用 **Create a merge commit** 合并（不得 squash 或 rebase），合并后验证两侧提交都在 `main` 祖先中。
- 存在永久的旧原生归档 tag 与分支（例如 `legacy-native-1.11.0`、`archive/legacy-native-1.11.0`），指向 `b8104e03`；旧 Release、标签、Issue #3 保持不变且可访问。
- 统一 `main` 根下不再有旧 `app/`、`harmony/`、旧 `ios/`、Gradle 根文件；`android/`、`ios/`、`ohos/` 是 Flutter 工程。
- 旧仓库的 19 个本地领先提交已随统一合并保留，不依赖任何一台电脑的本地副本。
- 未合入的 `server-contracts` / `fix/import-export-recovery` 分支已归档（远端分支或 git bundle），没有并入统一 `main`。

### 6.2 自动化与构建

- Go 服务端：`go test -count=1 ./...`、`go vet ./...` 通过。
- 独立 CLI：`go test -count=1 ./...`、`go vet ./...` 通过。
- 同步契约：`tools/sync-contract-runner` 的 `go test -count=1 ./...` 通过，且测试不再改写仓库内被跟踪的证据文件。
- 管理后台：`pnpm typecheck`、`pnpm test`、`pnpm build:embed` 通过。
- Agent Runtime：`npm test` 通过（无 `QH_AGENT_API_KEY` 时允许跳过真实模型测试）。
- Flutter：`./scripts/check.sh` 通过，原有行为向量、交互样例与测试完整性门禁不缩水。
- 端到端：用迁移后的 `server/` 启动临时 SQLite 服务，Flutter `tool/sync_smoke.dart` 真实 HTTP 往返通过；冒烟场景包含文件夹创建、清单归入、第二设备拉取、更新与删除。
- 容器：`docker build` 成功；容器 `/health` 返回 ok，`/admin/` 能加载内嵌管理后台。

### 6.3 文件夹同步验收

- 服务端单测与同步契约覆盖：文件夹创建/更新/删除/恢复、父子环与缺失父级拒绝、能力头开关、旧客户端不可见 `projectFolder`、清单 `folderId`/`sort` 快照与幂等回执、旧版 SQLite 库升级。
- Flutter 单测覆盖：本地文件夹与清单归属入队、折叠与删除版本递增、墓碑与级联解绑、远端变更应用、待推送不覆盖、冲突双分支处理、升级补传、旧服务端降级与不阻塞任务同步。
- 真实双设备冒烟见 6.2；不做真机、读屏或设备手感验收承诺，设备验收由主人在真机执行。

### 6.4 文档与发布

- 根 `README.md` 改为统一产品 README（Flutter 三端 + 服务端 + CLI + 管理后台 + 部署入口）；`AGENTS.md` 增加服务端/CLI/Web 模块路由与校验命令，保留 Flutter-only 规则。
- `docs/API.md`、`docs/SYNC_INTEGRATION.md`、`docs/ADMIN_CONSOLE.md`、`docs/USER_SYSTEM.md`、`docs/AGENT_RELEASE_RUNBOOK.md`、`docs/RELEASING.md`、`docs/releases/*` 在统一仓内可达且链接有效；失效的旧原生路径被移除或标注归档。
- `.github/workflows/ci.yml` 覆盖 Flutter、服务端、CLI、同步契约、管理后台、Agent Runtime；CLI+Skill 发布任务可从旧 `build.yml` 移植；旧 Android/Harmony 发布任务与旧 `device-tests.yml` 不迁入。
- 旧 Release 下载链接仍可用；从统一仓构建 CLI 与 Skill 的打包演练成功（无新 tag 发布）。

## 7. 风险与回滚

| 风险 | 影响 | 缓解 |
| --- | --- | --- |
| 不相关历史合并冲突多，可能漏文件或带错旧原生文件 | 统一树不完整或混入退役代码 | 在独立分支按清单逐项核对文件树；合并前后各跑一次全套模块门禁；先归档旧 `main`；禁止 force push |
| 旧服务端不认识 `folderId`/`sort`（`DisallowUnknownFields`） | 新 App 首次连接未升级服务端时清单保存报 400 | 能力协商降级：无能力时不带这两个字段、不推文件夹；本地数据保留，不阻塞任务同步；界面提示升级服务端 |
| 文件夹先于清单推送的顺序错误 | 清单引用尚未创建的文件夹被拒 | 同步顺序改为先推 `projectFolder` 再推清单；未确认的文件夹归属只保留 `folder_dirty`，不丢失，不阻塞无关清单 |
| 本地删除/折叠未递增版本或未入队 | 远端不同步或误判无变更 | 所有文件夹写命令统一走版本递增与入队助手；补回归测试 |
| 旧原生客户端收到未知组织器实体或项目新字段 | 旧端解析失败或同步中断 | `projectFolder` 增量仅对带能力头的客户端下发；项目新字段的旧端兼容性在合并前用旧端解析测试确认，若不安全则同样按能力头裁剪 |
| 服务端数据库新增回执列 | 升级/回退风险 | 仅新增 nullable/带默认值列，GORM AutoMigrate 幂等；用旧 v7 SQLite 库升级测试；旧二进制可忽略新列；升级前按现有部署流程备份 |
| 合并后找不到旧 `docs/android`、HAP 安装脚本等引用 | 脚本/文档失效 | 迁移前扫描跨仓路径引用（如 `scripts/package-flutter.sh`），改为仓内路径；其余标注归档 |
| 迁移期无人维护旧仓线上服务端 | 线上仍跑旧二进制 | 仓库迁移不改部署；服务端升级作为独立部署步骤，按旧 Runbook 备份、切换、验证、可回滚旧二进制 |

回滚：

- 合并前：删除迁移分支即可，两个原仓库与全部 Release 不受影响。
- 合并后：对合并提交做 `git revert -m 1 <merge>` 可回到旧 `main` 树，旧原生归档 tag/分支仍可取回；不重写 `main` 历史。
- 服务端：新列兼容旧二进制；如需回退，切回旧镜像即可，旧库无需降级列。
- Flutter：若文件夹同步出现严重问题，可在后续版本关闭能力协商（不发送 `X-Qinghui-Capabilities` 或不使用 `projectFolder`），本地文件夹继续可用。

## 8. 后续事项（不在本批）

1. 导入导出 / 滴答清单 CSV / 完整备份恢复 / Markdown 契约：待主人决定后另立 PRD，以 Flutter 当前交互与数据模型为基线重新评估。
2. 长文本备注（>20,000 UTF-16）对旧原生客户端的兼容门禁：来自未合入分支的 `task-note-65536`，本批不移植；在旧客户端完全退役前单独评估。
3. CLI 与 Skill 覆盖新元数据：文件夹、看板列、日计划、模板、重复实例编辑、导入导出；当前 CLI 0.3.3 继续作为基线迁入，不阻塞本次迁移。
4. 服务端文档从 `docs/reference/legacy/` 提升为现行文档、CLI 新版本发布、Flutter 发布自动化。

## 9. 证据索引

- 旧仓库：`server/`、`web/admin/`、`tools/qinghui-cli/`、`tools/sync-contract-runner/`、`.agents/skills/qinghui-tasks/`、`Dockerfile`、`.github/workflows/build.yml`。
- Flutter 仓库：`docs/MIGRATION_STATUS.md`、`docs/REVIEW_FINDINGS.md`（R-P1-21 文件夹能力边界）、`docs/BRANCHING.md`、`scripts/package-flutter.sh`、`tool/sync_smoke.dart`、`lib/data/sync/qinghui_sync_client.dart`、`lib/application/sync_controller.dart`、`lib/data/repositories/`。
- 未合入分支：`aaqinghui/server-contracts`、`fix/import-export-recovery`（`docs/prd/0001-import-export-backup.md`、`docs/prd/0002-markdown-notes.md`、`server/internal/httpapi/capabilities.go`、`organizer_data.go`、`projects.go`、`metadata_import_sync_test.go`）。
