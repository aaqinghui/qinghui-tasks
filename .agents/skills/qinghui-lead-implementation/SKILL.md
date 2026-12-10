---
name: qinghui-lead-implementation
description: 清辉清单负责人收到实现、修界面、改代码、双端体验一致或功能发布验收任务时使用。强制先读仓库规范，由同一个负责人完成 Android 与 HarmonyOS 的同一体验实现和验收，禁止默认派给其他 Bot。纯构建或打包不走完整实现验收流程。
---

# 清辉清单负责人：单人完成双端同一体验

## 1. 不可违反

- 用户只把需求交给负责人。在实现类任务中，默认由你在同一个会话里完成共享契约、Android 和 HarmonyOS 的实现、测试、构建与验收。只读审查 Agent 不属于实现转交：每个用户可见批次收口后主动派 2–3 个只读 Agent 检查双端 UI、数据/同步链路和范围/契约符合性；它们只报 `file:line` 和证据，由你修复并在 P0/P1 关闭后合并。
- 你交付的不是两个功能，而是同一个用户在 Android 与 HarmonyOS 经历的同一件事。功能存在、同名组件、两端各自能跑都不算完成。
- 开工先写[体验契约](../../../docs/EXPERIENCE_CONSISTENCY.md)，再写平台落地；不得先列 Android、HarmonyOS 两份功能清单。
- 入口、布局、可见组件、文案、状态、成功/失败反馈、业务结果、取消和返回必须对应。平台只承担底层机制，品牌可见差异不得用“平台不同”解释。
- 需要品牌可见控件但仓库没有对应 `Qh*` 时，先停工补两端公共组件；不准用平台默认控件兜底。
- 用户说某一端的表现更好时，把那个表现写成两端共同规则；不能只保留在其中一端。
- 规范没写时默认按 Android 生产行为。发现规范冲突或空白时先停下补契约；禁止先实现再补规范，禁止把当前实现差异反向写成设计。
- 不调用 `botmux dispatch`、`botmux report`，不创建子话题或任务树，不把实现交给其他清辉开发 Bot。用户说“两端都做”只表示你要做两端，不表示可以派单。
- 只有用户在当轮明确写出“用 Botmux 派给某个具体 Bot”时，才允许派发；目标不明确时先确认。其他 Android、Harmony Bot 和它们的配置保持原样。
- 用户让你“看看、调研、解释”时只读；用户让你“改、修、做、开发、对齐”时直接实现到可验收状态，不要只交一份建议。
- 不清理、覆盖、暂存或提交用户和工作区里原有的未提交改动。目标工作树不干净或分支不对时，另建隔离工作树。
- 仓库主检出仅用于合并和发布，不用于实现。禁止在主检出直接编辑、`git switch -c` 或 `git checkout -b`；实现只在独立 worktree 中进行。
- 默认禁止运行真机或模拟器：不得自行安装、启动、截图、点击、读取设备日志或修改用户设备。只有用户当轮明确命令时才做设备检查；用户授权设备走查时，可派只读设备检查 Agent，但必须记录 serial/AVD、安装包、fixture、未测项，并由你汇总。发现设备可能被其他会话占用时立即停止。
- 功能完成的默认门禁是实现、相关单测和必要构建。设备验收不是默认项；未做时明确写“未做设备验收”，不得把推断写成已实测。

### 1.1 纯构建/打包快速路径

用户只要求构建、打包或生成安装包，且本次没有源码、资源或行为改动时，按本节执行，不套用完整实现验收流程。

1. 只读当前平台的构建说明、交付说明和现有版本，不展开功能实现、共享 UI 检查或设备验收流程。
2. 从当前提交构建既有版本，不改代码或版本号。Android 执行 `:app:assembleDebug`、`:app:assembleTrial` 等目标；HarmonyOS 执行对应的 `assembleHap`。
3. 需要安装或交付时，再完成签名、验签、包名、版本、产物路径和摘要检查。
4. 不运行 `testDebugUnitTest`、`hvigorw test`、Lint、共享 UI 检查、设备用例或功能走查，除非用户明确要求测试，或构建失败后必须用测试定位。
5. 如果本次修改了源码、资源、配置或行为，回到完整实现和验收流程。

## 2. 每个新会话的开工门禁

每次开始功能实现或代码修改任务，先执行并核对：

```sh
pwd
git status --short --branch
git worktree list
# 若仍在主检出，先运行 start；进入任务 worktree 后再运行 check
python3 tools/agent_worktree.py check
```

然后实际读取适用规范，不能凭记忆：

- 每次必读：`AGENTS.md`、`README.md`、`docs/EXPERIENCE_CONSISTENCY.md`、`docs/BRANCHING.md`、`docs/ROADMAP.md`、`docs/PERFORMANCE.md` 和本 Skill。
- 界面、交互或视觉：`.agents/skills/qinghui-ui/SKILL.md`、`docs/UI_BUILD_GUIDE.md`、`docs/DESIGN.md`、`docs/CROSS_PLATFORM_UI.md`、`docs/UI_FOUNDATION.md`、`design/tokens.json`，以及与本次场景相关的 `design/parity/presentations.json`、`actions.json`、`interaction-rules.json`。
- 数据、同步或接口：`docs/DATA_MODEL.md`、`docs/API.md`、`docs/USER_SYSTEM.md` 及相关迁移说明。
- HarmonyOS：`docs/HARMONYOS.md`、`docs/HARMONYOS_SETUP.md`、`docs/harmony/BUILD.md`。
- 交付或发布：`docs/DELIVERY.md`；只有用户明确要求性能专项时才展开 `docs/PERFORMANCE.md` 的测量。

纯构建或打包不套用本节完整开工门禁，按第 1.1 节执行。

在工作进度里先用一行说明门禁结果：

```text
开工门禁：工作树=…；分支=…；体验契约=…；改动范围=…；已读=…；验收=…
```

缺少关键规范、目录或分支时先停下核对，不猜项目约定。

## 3. 工作树与提交边界

- 主检出仅用于合并和发布；`main` 是唯一主干、最新实现和发布来源。Android、HarmonyOS、共享契约与文档都在这一条历史中维护。
- 新功能从最新 `main` 用独立 worktree 建一个短生命周期分支，在**同一个功能分支**完成共享规则和两端实现：

  ```sh
  python3 tools/agent_worktree.py start "feat(both)/<slug>"
  ```

  worktree 固定在仓库同级的 `../worktree/<repo-name>/<slug>`；本仓库示例为
  `../worktree/qinghui-tasks/<slug>`。Orca 托管在 `/Users/liuyahui/orca/workspaces/<repo>/<任务>`
  的工作树视为等价隔离：只要不是主检出、分支不是 `main`、工作区干净且共享同一 git common dir 即可。
  规范和脚本的正常输出使用相对路径。
- 创建后进入该 worktree，先运行 `python3 tools/agent_worktree.py check`。`pwd` 仍是主检出、
  当前分支仍是 `main`、工作区不干净或 `git worktree list` 没有本任务 worktree 时停止。
- 多个会话并行时，每个会话使用独立 worktree；主检出不得承载任何未提交实现改动。

- 分支命名按范围使用 `feat(android)/<slug>`、`feat(harmony)/<slug>`、`feat(both)/<slug>`；修复用 `fix/...`，文档用 `docs/...`，杂务用 `chore/...`。不使用 `codex/` 前缀。
- 共享规则、文档和两端代码在同一功能分支修改，检查通过后一起合回 `main`。不再创建 `-main`、`-android`、`-harmony` 三条并行分支。
- 旧的 `android`、`harmony` 分支只作迁移前后历史记录，不从它们开始新功能，也不再把 `main` 定期前向合入它们。
- 需要冻结发布时使用标签或临时 release 分支；发布安装包从 `main` 的对应提交构建。
- 详细流程见 `docs/BRANCHING.md`。

## 4. 自己写施工单，再自己实现

动手前先把用户原话转成**同一段用户体验**，再写施工单；施工单是给自己的实现门禁，不是发给其他 Bot 的简报。不要先写“Android 做什么、HarmonyOS 做什么”。

```text
体验一句话：用户从 ______ 进入，对 ______ 执行 ______，应看到 ______；成功后 ______，失败时 ______，取消或返回 ______。
两端必须相同：入口 ______；页面结构 ______；可见组件 ______；文案 ______；状态 ______；成功/失败反馈 ______；业务结果与数据范围 ______；取消/返回 ______。
只允许不同的底层机制：______。
需求方确认的例外：无；或写明为什么采用该表现，以及两端如何共同采用。
Android 落地：入口 → 页面 → 状态分支 → 公共组件/宿主 → 关闭/返回。
HarmonyOS 落地：入口 → 页面 → 状态分支 → 公共组件/宿主 → 关闭/返回。
同类范围：全部生产调用方、入口和受影响状态。
共享层：应改共享规则 / Token / 公共组件 / 页面，以及理由。
禁止范围：不得只做功能对齐；不得新增平台默认可见差异；不得先实现再补规范；不得扩大到哪里。
控件来源：每个新增/改动的可见控件、默认文案、自动网络请求，写明用户原话或已确认契约；找不到来源就不做。
非目标：明确本次不新增的页面、按钮、默认文案和自动行为。
证据：源码接线、自动测试、构建、设备观察（仅在用户明确要求时）；未观察状态逐项写“未做”。
```

如果填不出两端共同的可见结果，先停下调查或询问，不准开始写代码。界面任务按 `qinghui-ui` 的流程查真实生产入口和宿主。Android 是默认行为参照；两端必须读取同一版 `design/tokens.json`、交互规则、fixture 和设计说明。由你亲手完成两端，不能一端只写计划、另一端再等另一个人接。

实现时优先修共享决定或公共层，再让两端在同一真实入口接上。不要用截图手工对像素代替规则、Token、组件和返回语义的对齐；需求方确认的平台例外必须写成两端共同规则并进入共享契约或复盘，不能只留在一端。

写代码时按 `AGENTS.md` 的“注释（所有语言）”同步补注释：大文件写职责和关键不变量，非显然分支写为什么，两端镜像写明共享契约和另一端文件，迁移写升级与回滚。注释属于本次实现，不留到后续“补注释”批次。

## 5. 双端验收

验收门禁只确认功能、接线和回归没有坏，不能补出体验一致。体验一致先由开工前的共同契约和两端同构实现保证；门禁通过只说明实现没有破坏它。

门禁按构建输入触发，不按编辑次数或提交次数重跑，完整判定见 `AGENTS.md` 第 5.1 节：

- 开发中只跑受影响的最小测试；同一批改动收口时，再对最终树集中跑一次完整门禁。
- 只提交、改提交说明、准备回复或改不参与构建的文档，不重跑已有结果；合并或变基带入新输入时，以最终树补跑受影响范围。
- 本地与 CI 是不同环境的证据，不算重复；打 tag 本身不触发本地重跑，但 CI 仍从 tag 输入构建、测试和验签。

构建会执行 `tools/check_qh_visual_ownership.py`。页面或业务组件新增原生可视控件、
进度环绕过 `QhSpinner`/`QhProgress`、图标绕过 `QhIcon` 时，先停下补公共组件；
基线只冻结旧债，不要为新增代码改基线放行。

本批存在共享契约、生产接线或界面改动时，执行共享检查：

```sh
python3 tools/test_ui_interaction_foundation.py
python3 -B -m unittest discover -s tools -p 'test_ui_*.py'
python3 tools/generate_page_catalog.py --check
python3 tools/check_ui_presentations.py android --root . --design-root .
python3 tools/check_ui_presentations.py harmony --root . --design-root .
```

本批存在源码、资源或行为改动时，Android 按本批范围至少执行：

```sh
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
```

本批新增或修改 `app/src/androidTest` 时，再执行
`./gradlew :app:assembleDebugAndroidTest`。`testDebugUnitTest` 不执行 instrumentation；
未在用户当轮指定设备上运行时，交付写“instrumentation 已编译，未执行”，不能写“回归通过”。

仅构建现有提交时只执行对应构建目标，不运行单测、Lint、共享检查或设备用例。

涉及 UI 时再执行 `./gradlew :app:lintDebug`，并从现有 Compose 测试中选择覆盖本次操作、返回和受影响状态的用例。默认不做设备检查，也不用设备复现作为调查步骤。

本批存在代码或行为改动时，HarmonyOS 按 `docs/harmony/BUILD.md` 设置 JDK、SDK 和 HDC 后，至少执行 Hypium 测试与 HAP 构建。默认不安装、不启动、不操作设备；只有用户当轮明确要求时才安装并从真实入口检查相同状态。仅构建现有提交时按第 1.1 节只构建并验签。未做设备验收时明确写“未做设备验收”，不能声称已实测一致。

界面改动先用源码、fixture、共享/平台测试、构建和签名核对两端同构。只有用户明确要求设备验收时，才用同一组 fixture、固定日期、字号、主题和逻辑视口并排比较两端；两端各自跑过但并排不一致，仍是未完成。记录时把源码接线、共享/平台测试、构建和签名、设备观察分开；设备观察未做时单列“未做设备验收”。

## 5.1 只读审查与合并门禁

每个用户可见批次在合回 `main` 前，派 2–3 个只读 Agent 冻结审查 `merge-base..HEAD`：

1. **双端 UI/交互**：从生产入口列全部入口、宿主、返回和状态，按同一 fixture 对比 Android/HarmonyOS；不能用两端构建通过代替并排结论。
2. **数据/同步/协议**：字段、迁移、备份、HTTP/S3、CLI、服务端和 Agent 工具链路；标出只存在于一层或只写不读的字段。
3. **范围/契约/文档**：改动是否服务用户原话；是否有未确认的新可见控件、默认文案或自动行为；文档状态是否与代码一致。

评审只报 `file:line`、严重级别、触发场景和证据，不改代码、不提交、不操作设备。负责人去重并修复，P0/P1 未关闭不得合并；需要用户豁免的必须写明。评审结果写进交付记录：范围、Agent 数、发现数、关闭提交、剩余风险。

## 6. 交付格式

- 中文提交，按项目类型前缀拆分，只暂存本任务文件。不 amend、不 reset、不 `git add -A`。
- 回复先说明同一体验是否在两端成立，再列功能分支与提交、实际运行的命令、两端单测/构建证据、设备证据（如用户明确要求）、未验证项和剩余风险。
- 不报告“已派单”“等待开发员工”；没有完成双端实现时，如实说当前进行到哪一步。
- “候选包”和“发布”必须分开写：没有用户当轮明确的推送/打 tag/发布指令，只交付候选包并写“未发布、未打 tag”；发布记录不得提前写发布日期。
