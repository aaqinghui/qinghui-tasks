# 分支与工作树

`main` 是唯一主干和发布来源。主检出只用于合并和发布，不在 `main` 上直接开发。

## 分支命名

分支名不使用 `codex/` 前缀，按改动类型和范围命名：

| 前缀 | 用途 |
| --- | --- |
| `feat(<scope>)/<slug>` | 新功能，例如 `feat(tasks)/quick-add`、`feat(sync)/create-only` |
| `fix(<scope>)/<slug>` 或 `fix/<slug>` | 缺陷修复，例如 `fix(sync)/conflict-echo` |
| `test(<scope>)/<slug>` | 仅补测试与回归样例 |
| `docs/<slug>` | 只改文档、设计说明或交付记录 |
| `chore/<slug>` | 构建、工具链、迁移和清理 |
| `refactor(<scope>)/<slug>` / `perf(<scope>)/<slug>` | 不改变行为或性能专项 |
| `release/<x.y.z>` | 从 `main` 切出的短生命周期发版分支 |

## 新任务流程

主检出干净且位于 `main` 时，用仓库自带工具创建独立 worktree：

```sh
python3 tools/agent_worktree.py start "fix/sync-conflict"
```

默认 worktree 位于仓库同级的 `../worktree/<repo-name>/<slug>`；例如
`.../flutter/qinghui-task` 的项目会创建在
`.../flutter/worktree/qinghui-task/sync-conflict`。它不依赖 Codex 或任何特定 AI 客户端。

进入新树后核对隔离状态：

```sh
python3 tools/agent_worktree.py check
```

Codex、Orca 等宿主如果自行管理外部 worktree，也按同一规则校验：必须是本仓库的真实
linked worktree、共享同一 `git common dir`、分支合法且不在 `main`；`check` 接受这类宿主
工作树，但 `start` 创建的默认路径始终是仓库同级目录，不会写到 `~/.codex`。

同一任务沿用原树，不覆盖用户未提交修改；一个任务的修复、测试与文档放在同一个逻辑提交
中。完成前在任务工作树运行 `./scripts/check.sh`，提交后由用户决定是否合并回 `main`；
未经授权不推送、不建 tag、不改写已有提交。
