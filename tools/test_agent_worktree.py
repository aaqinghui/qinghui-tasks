import subprocess
import tempfile
import unittest
from pathlib import Path

from agent_worktree import (
    WorktreeError,
    check_worktree,
    create_worktree,
    relative_to_repo,
    task_worktree,
    validate_branch,
)


def run_git(repo: Path, *args: str) -> None:
    subprocess.run(
        ["git", "-C", str(repo), *args],
        check=True,
        capture_output=True,
        text=True,
    )


class AgentWorktreeTest(unittest.TestCase):
    def test_branch_names(self):
        for branch in (
            "feat(tasks)/calendar-parity",
            "feat(both)/task-complete-motion",
            "fix/sync-conflict",
            "fix(sync)/create-only",
            "docs/agent-worktree-gate",
            "test(data)/replay",
            "chore/tooling",
            "refactor(tasks)/editor-merge",
            "release/1.10.0",
        ):
            validate_branch(branch)

        for branch in (
            "main",
            "codex/task",
            "feature/task",
            "fix/",
            "fix/Upper",
            "release/1.10",
            "release/x.y.z",
        ):
            with self.assertRaises(WorktreeError):
                validate_branch(branch)

    def test_worktree_is_a_sibling_directory(self):
        repo = Path("/tmp/example/flutter/qinghui-task")
        target = task_worktree(repo, "fix/sync-conflict")
        self.assertEqual(
            target,
            Path("/tmp/example/flutter/worktree/qinghui-task/sync-conflict"),
        )
        self.assertEqual(
            relative_to_repo(repo, target),
            "../worktree/qinghui-task/sync-conflict",
        )
        self.assertNotIn(".codex", str(target))

    def test_create_and_check_worktree(self):
        with tempfile.TemporaryDirectory() as directory:
            repo = Path(directory) / "qinghui-task"
            repo.mkdir()
            run_git(repo, "init", "-b", "main")
            run_git(repo, "config", "user.email", "agent@example.invalid")
            run_git(repo, "config", "user.name", "Agent Test")
            (repo / "README.md").write_text("fixture\n", encoding="utf-8")
            run_git(repo, "add", "README.md")
            run_git(repo, "commit", "-m", "fixture")

            target = create_worktree(repo, "docs/agent-worktree-gate")
            self.assertTrue(target.is_dir())
            check_worktree(target)

            (target / "dirty.txt").write_text("dirty\n", encoding="utf-8")
            with self.assertRaises(WorktreeError):
                check_worktree(target)
            check_worktree(target, allow_dirty=True)

    def test_main_checkout_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            repo = Path(directory) / "qinghui-task"
            repo.mkdir()
            run_git(repo, "init", "-b", "main")
            run_git(repo, "config", "user.email", "agent@example.invalid")
            run_git(repo, "config", "user.name", "Agent Test")
            (repo / "README.md").write_text("fixture\n", encoding="utf-8")
            run_git(repo, "add", "README.md")
            run_git(repo, "commit", "-m", "fixture")

            with self.assertRaises(WorktreeError):
                check_worktree(repo)


if __name__ == "__main__":
    unittest.main()
