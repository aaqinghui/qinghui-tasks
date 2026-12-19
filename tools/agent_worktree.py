#!/usr/bin/env python3
"""Create and validate isolated task worktrees for repository development.

Standard worktrees live at ``../worktree/<repo>/<slug>`` next to the main
checkout. Host-managed worktrees (Orca, Codex, etc.) are also accepted by
``check`` when they are real linked worktrees that share the same git common
dir and stay off ``main``; this tool itself never references Codex paths.
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path


BRANCH_PATTERN = re.compile(
    r"^(?:(?:feat|fix|docs|test|chore|refactor|perf)"
    r"(?:\([a-z][a-z0-9-]*\))?/[a-z0-9][a-z0-9._-]*"
    r"|release/[0-9]+\.[0-9]+\.[0-9]+)$"
)


class WorktreeError(RuntimeError):
    """Raised when the current checkout cannot be used for task development."""


def git(repo: Path, *args: str) -> str:
    result = subprocess.run(
        ["git", "-C", str(repo), *args],
        check=False,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        message = result.stderr.strip() or result.stdout.strip() or "git command failed"
        raise WorktreeError(message)
    return result.stdout.strip()


def repo_root(start: Path | None = None) -> Path:
    start = start or Path.cwd()
    return Path(git(start, "rev-parse", "--show-toplevel")).resolve()


def current_branch(repo: Path) -> str:
    branch = git(repo, "symbolic-ref", "--short", "-q", "HEAD")
    if not branch:
        raise WorktreeError("detached HEAD is not allowed for task development")
    return branch


def git_path(repo: Path, option: str) -> Path:
    value = Path(git(repo, "rev-parse", option))
    return value.resolve() if value.is_absolute() else (repo / value).resolve()


def is_main_worktree(repo: Path) -> bool:
    return git_path(repo, "--git-dir") == git_path(repo, "--git-common-dir")


def main_checkout(repo: Path) -> Path:
    return git_path(repo, "--git-common-dir").parent


def validate_branch(branch: str) -> None:
    if branch in {"main", "master"}:
        raise WorktreeError("task branches cannot be main or master")
    if branch.startswith("codex/"):
        raise WorktreeError("do not use the codex/ branch prefix")
    if not BRANCH_PATTERN.fullmatch(branch):
        raise WorktreeError(
            "branch must look like feat(scope)/slug, fix(scope)/slug, test/slug, "
            "docs/slug, chore/slug or release/x.y.z"
        )


def branch_slug(branch: str) -> str:
    validate_branch(branch)
    return branch.split("/", 1)[1]


def worktree_root(repo: Path) -> Path:
    return repo.parent / "worktree" / repo.name


def task_worktree(repo: Path, branch: str) -> Path:
    return worktree_root(repo) / branch_slug(branch)


def relative_to_repo(repo: Path, path: Path) -> str:
    return os.path.relpath(path, repo)


def create_worktree(repo: Path, branch: str) -> Path:
    if not is_main_worktree(repo):
        raise WorktreeError("start a new task from the main checkout")
    if current_branch(repo) != "main":
        raise WorktreeError("the main checkout must be on main")
    if git(repo, "status", "--porcelain"):
        raise WorktreeError("the main checkout must be clean before starting a task")

    validate_branch(branch)
    target = task_worktree(repo, branch)
    if target.exists():
        raise WorktreeError(f"worktree already exists: {relative_to_repo(repo, target)}")

    branch_check = subprocess.run(
        ["git", "-C", str(repo), "show-ref", "--verify", "--quiet", f"refs/heads/{branch}"],
        check=False,
    )
    if branch_check.returncode == 0:
        raise WorktreeError(f"branch already exists: {branch}")

    target.parent.mkdir(parents=True, exist_ok=True)
    git(repo, "worktree", "add", "-b", branch, str(target), "main")
    return target


def check_worktree(repo: Path, allow_dirty: bool = False) -> None:
    repo = repo.resolve()
    if is_main_worktree(repo):
        raise WorktreeError("refusing to edit from the main checkout")

    branch = current_branch(repo)
    if branch in {"main", "master"}:
        raise WorktreeError("task branches cannot be main or master")
    if branch.startswith("codex/"):
        raise WorktreeError("do not use the codex/ branch prefix")

    main = main_checkout(repo)
    expected_root = worktree_root(main).resolve()
    external = os.path.commonpath([repo.resolve(), expected_root]) != str(expected_root)
    # External host-managed worktrees are acceptable when they are a real
    # linked worktree of this repository and remain isolated from main.
    if not external:
        validate_branch(branch)
    elif git_path(repo, "--git-common-dir") != git_path(main, "--git-common-dir"):
        raise WorktreeError("external worktree does not share this repository")

    status = git(repo, "status", "--porcelain")
    if status and not allow_dirty:
        raise WorktreeError("worktree is dirty; commit or stash before starting a new step")

    state = "dirty" if status else "clean"
    scope = "external" if external else "standard"
    print(
        f"OK: worktree={relative_to_repo(main, repo)} "
        f"branch={branch} scope={scope} status={state}"
    )


def parser() -> argparse.ArgumentParser:
    root = argparse.ArgumentParser(description=__doc__)
    commands = root.add_subparsers(dest="command", required=True)

    start = commands.add_parser("start", help="create an isolated task worktree from main")
    start.add_argument("branch", help="branch name, for example fix/sync-conflict")

    check = commands.add_parser(
        "check",
        help="verify the current worktree is isolated (standard or host-managed)",
    )
    check.add_argument(
        "--allow-dirty",
        action="store_true",
        help="allow uncommitted changes when checking an active task worktree",
    )
    return root


def main(argv: list[str] | None = None) -> int:
    args = parser().parse_args(argv)
    try:
        repo = repo_root()
        if args.command == "start":
            target = create_worktree(repo, args.branch)
            relative = relative_to_repo(repo, target)
            print(f"Worktree: {relative}")
            print(f"Branch: {args.branch}")
            print("Next:")
            print(f"  cd {relative}")
            print("  python3 tools/agent_worktree.py check")
        else:
            check_worktree(repo, allow_dirty=args.allow_dirty)
    except (OSError, WorktreeError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
