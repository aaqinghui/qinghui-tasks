# 清辉清单分支模型

`main` 是唯一主干和发布来源。Android、HarmonyOS、共享设计、服务端和文档都在同一条
`main` 历史中维护，不再为两个客户端保留长期并行主线。

## 分支命名

分支名不用 `codex/` 前缀，按改动类型和范围命名：

| 前缀 | 用途 |
| --- | --- |
| `feat(android)/<slug>` | 只改 Android 的功能 |
| `feat(harmony)/<slug>` | 只改 HarmonyOS 的功能 |
| `feat(both)/<slug>` | 同时改两端或包含共享契约的功能 |
| `fix/<slug>` | 公共修复；只影响一端时可用 `fix(android)/<slug>` 或 `fix(harmony)/<slug>` |
| `release/<version>` | 从 `main` 切出的短生命周期发版分支，只放版本、更新日志和发版阻塞修复 |
| `docs/<slug>` | 只改文档、设计说明或交付记录 |
| `chore/<slug>` | 构建、工具、迁移、清理等杂务 |

括号在 shell 中有特殊含义，创建或切换这类分支时必须加引号。

## 新功能流程

1. 主检出仅用于合并和发布，不用于实现。从最新 `main` 用独立 worktree 建一个短生命周期功能分支：

   ```sh
   python3 tools/agent_worktree.py start "feat(both)/<slug>"
   ```

   worktree 放在仓库同级的 `../worktree/<repo-name>/<slug>`；本仓库示例为
   `../worktree/qinghui-tasks/<slug>`。Orca 托管的 `/Users/liuyahui/orca/workspaces/<repo>/<任务>`
   工作树视为等价隔离，只要不是主检出、分支不是 `main`、工作区干净且共享同一 git common dir。
   进入后先运行 `python3 tools/agent_worktree.py check`。不要在仓库主检出直接编辑或开分支。

   只影响一端时使用对应的 `feat(android)/<slug>` 或 `feat(harmony)/<slug>`。一个跨端功能仍在
   同一个 `feat(both)/<slug>` 分支里完成，不拆成两条平台分支。

2. 在同一个功能分支先完成[共同体验契约](EXPERIENCE_CONSISTENCY.md)，再完成共享规则、文档、
   Android 和 HarmonyOS 改动。两端必须读取同一版 `design/tokens.json`、交互规则、fixture
   和设计说明；功能分支里不能出现“Android 一个需求、鸿蒙另一个需求”的两套目标。
3. 两端差异必须在一个 diff 中可同时审查。分别提交、分别通过但没有共同体验对照，不算完成。
4. 从仓库根目录运行两端检查和各自构建。共享检查直接使用当前检出：

   ```sh
   python3 tools/check_ui_presentations.py android --root .
   python3 tools/check_ui_presentations.py harmony --root .
   ```

   检查按批次收口执行：开发中跑受影响测试，审阅和合并前对最终树集中跑一次完整门禁；
   同一构建输入已有结果时不重复。判定见 [`AGENTS.md` 第 5.1 节](../AGENTS.md#51-重跑判定)。

5. 功能提交到短分支，审阅和集中验收后合回 `main`：

   ```sh
   git switch main
   git merge --no-ff "feat(both)/<slug>"
   ```

   合并是主检出唯一允许的写操作；合并前主检出必须干净，不能把开发改动留在主检出。

6. 对外安装包和发布记录从 `main` 上对应提交构建。

## 发版流程

功能仍然先合入 `main`，release 分支只负责发版冻结，不承担日常功能集成。

1. 所有计划进入本版的功能合入 `main`，并确认 `main` 的自动检查通过。
2. 从最新 `main` 创建 `release/<version>`，例如 `release/1.9.2`。
3. release 分支只允许版本号、`docs/releases/<tag>.md`、`docs/DELIVERY.md` 和发版阻塞
   修复；不再合入新功能。
4. 在 release 分支运行双端测试、构建和 CLI 检查。
5. 取得用户当轮明确的发布指令后，在 release 分支打 `vX.Y.Z` tag 并推送；GitHub Actions
   构建 Android 正式包，同时附带最新 CLI tag 的 CLI/Skill，发布同一个 Release。用户说
   “先别发”时只保留候选包，不推送、不打 tag。
6. 发版后把 release 分支合回 `main`，推送 `main`，删除 release 分支。
7. 如果不需要冻结或集中验收，可以直接在 `main` 上打 tag，但仍需完成同样的测试和
   更新日志。

完整的版本、更新日志和 AI 操作步骤见[发版规范](RELEASING.md)。

## 边界

- 不再从旧的 `android` 或 `harmony` 分支开始新功能。这两个分支只作为迁移前的历史记录。
- 不要求每个功能创建三个并行分支。除非一次改动需要临时隔离实验，否则一个功能分支同时
  承载共享规则和两端实现。
- 共享文档不再“先改 main、再复制到平台分支”。文档和代码在同一功能分支修改，一起合回
  `main`。
- `main` 始终保持同时包含可构建的 `app/` 与 `harmony/` 两端工程。提交前执行受影响平台的
  单测、构建和静态检查；设备验收只在需求方当轮明确要求时执行。
- 默认不运行真机或模拟器，不安装、启动、截图、点击或读取设备日志。不得自行派 Agent 去检查设备。
- 历史交付记录中的 `android`、`harmony` 分支名只表示当时的构建来源，不是当前开发入口。

当前验收基线：Android `1.11.0 (59)`，HarmonyOS `1.11.0 (27)`；最新已发布版本为 `1.10.0 (58)` / `1.10.0 (26)`。
