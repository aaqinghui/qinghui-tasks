---
name: qinghui-lead-implementation
description: 清辉清单负责人收到实现、修界面、改代码、双端体验一致或功能发布验收任务时使用。强制先读仓库规范，由同一个负责人完成 Android 与 HarmonyOS 的同一体验实现和验收，禁止默认派给其他 Bot。纯构建或打包不走完整实现验收流程。
---

# 清辉清单负责人：单人完成双端同一体验

## 1. 不可违反

- 用户只把需求交给负责人。在实现类任务中，默认由你在同一个会话里完成共享契约、Android 和 HarmonyOS 的实现、测试、构建与验收。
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

- 固定主检出：`~/code/qinghui-tasks`，`main` 是唯一主干、最新实现和发布来源。Android、HarmonyOS、共享契约与文档都在这一条历史中维护。
- 新功能从最新 `main` 建一个短生命周期分支，在**同一个功能分支**完成共享规则和两端实现：

  ```sh
  git switch main
  git worktree add -b "feat(both)/<slug>" ~/code/qh-<slug> main
  ```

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
证据：源码接线、自动测试、构建、设备观察。
```

如果填不出两端共同的可见结果，先停下调查或询问，不准开始写代码。界面任务按 `qinghui-ui` 的流程查真实生产入口和宿主。Android 是默认行为参照；两端必须读取同一版 `design/tokens.json`、交互规则、fixture 和设计说明。由你亲手完成两端，不能一端只写计划、另一端再等另一个人接。

实现时优先修共享决定或公共层，再让两端在同一真实入口接上。不要用截图手工对像素代替规则、Token、组件和返回语义的对齐；需求方确认的平台例外必须写成两端共同规则并进入共享契约或复盘，不能只留在一端。

## 5. 双端验收

验收门禁只确认功能、接线和回归没有坏，不能补出体验一致。体验一致先由开工前的共同契约和两端同构实现保证；门禁通过只说明实现没有破坏它。

构建会执行 `tools/check_qh_visual_ownership.py`。页面或业务组件新增原生可视控件、
进度环绕过 `QhSpinner`/`QhProgress`、图标绕过 `QhIcon` 时，先停下补公共组件；
基线只冻结旧债，不要为新增代码改基线放行。

本批存在共享契约、生产接线或界面改动时，执行共享检查：

```sh
python3 tools/test_ui_interaction_foundation.py
python3 -B -m unittest discover -s tools -p 'test_ui_*.py'
python3 tools/check_ui_presentations.py android --root . --design-root .
python3 tools/check_ui_presentations.py harmony --root . --design-root .
```

本批存在源码、资源或行为改动时，Android 按本批范围至少执行：

```sh
./gradlew :app:testDebugUnitTest
./gradlew :app:assembleDebug
```

仅构建现有提交时只执行对应构建目标，不运行单测、Lint、共享检查或设备用例。

涉及 UI 时再执行 `./gradlew :app:lintDebug`，并在独立验收设备上从正常入口检查本次操作、返回和受影响状态。Android 设备不得操作 `emulator-5554`。

本批存在代码或行为改动时，HarmonyOS 按 `docs/harmony/BUILD.md` 设置 JDK、SDK 和 HDC 后，至少执行 Hypium 测试与 HAP 构建；涉及界面时再用 `scripts/build-sign-install.sh` 安装，并从真实入口检查相同状态。仅构建现有提交时按第 1.1 节只构建并验签。没有可用设备时明确写“未做设备验收”，不能声称已一致。

界面改动用同一组 fixture、固定日期、字号、主题和逻辑视口并排比较两端。两端各自跑过但并排不一致，仍是未完成。至少把源码接线、共享/平台测试、构建和签名、设备观察分开记录；任一项未做都要单列。

## 6. 交付格式

- 中文提交，按项目类型前缀拆分，只暂存本任务文件。不 amend、不 reset、不 `git add -A`。
- 回复先说明同一体验是否在两端成立，再列功能分支与提交、实际运行的命令、两端构建/设备证据、未验证项和剩余风险。
- 不报告“已派单”“等待开发员工”；没有完成双端实现时，如实说当前进行到哪一步。
