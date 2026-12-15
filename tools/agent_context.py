"""Bounded, read-only context lookup for Qinghui contributors."""
import argparse
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAX_LINES = 40
MAX_CHARS = 4000
MAX_WIDTH = 240
SOURCES = {".kt", ".ets", ".ts", ".tsx", ".go", ".swift", ".py", ".mjs", ".js", ".kts", ".sh"}


def local(name):
    path = (ROOT / name).resolve()
    if not path.is_relative_to(ROOT):
        raise ValueError("限仓库内路径")
    return path


def files(scope):
    # Include new untracked source in the current worktree, never ignored build output.
    base = local(scope)
    if not base.exists():
        raise ValueError("路径不存在")
    args = ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"]
    for name in subprocess.check_output(args, cwd=ROOT).decode().split("\0"):
        path = ROOT / name
        if not name or not path.is_relative_to(base) or not path.is_file():
            continue
        if path.is_symlink() or not path.resolve().is_relative_to(ROOT):
            continue
        if base.is_dir() and (path.suffix not in SOURCES or "generated" in path.parts):
            continue
        yield path


def lines(path):
    with path.open(encoding="utf8") as stream:
        for number, line in enumerate(stream, 1):
            yield number, line.rstrip()


def matches(args):
    if args.mode == "find":
        for path in files(args.scope):
            for n, line in lines(path):
                pos = line.find(args.symbol)
                if pos < 0:
                    continue
                if args.files:
                    yield str(path.relative_to(ROOT))
                    break
                start = max(0, pos - 48)
                yield f"{path.relative_to(ROOT)}:{n}: " + ("…" if start else "") + line[start:]
        return
    if args.mode == "task":
        key = args.id.upper()
        if not re.fullmatch("F[0-9]+", key):
            raise ValueError("任务编号示例 F03")
        for n, line in lines(ROOT / "docs/ROADMAP.md"):
            if line.startswith("| " + key + " "):
                yield f"docs/ROADMAP.md:{n}"
                yield from (cell.strip() for cell in line.strip("|").split("|"))
        return
    path = local(args.path)
    if not path.is_file():
        raise ValueError("需要文件路径")
    depth = 0
    for n, line in lines(path):
        if args.mode == "read":
            if n >= args.start:
                yield f"{n} {line}"
            continue
        heading = re.match(r"^(#{1,6})\s+(.+)", line)
        if heading:
            level = len(heading[1])
            if depth and level <= depth:
                return
            if not depth and args.heading in heading[2]:
                depth = level
        if depth:
            yield f"{n} {line}"


def emit(rows, skip, limit):
    used = shown = 0
    for i, row in enumerate(rows):
        if i < skip:
            continue
        if len(row) > MAX_WIDTH:
            row = row[:MAX_WIDTH - 1] + "…"
        if shown >= limit or used + len(row) + 1 > MAX_CHARS - 64:
            print(f"… 输出未完，原命令追加 --skip {i} 查看下一页")
            break
        print(row)
        used += len(row) + 1
        shown += 1
    if not shown:
        print("本页无匹配。find 默认仅搜源码，指定文件可查文档或生成物。", file=sys.stderr)
        return 1
    return 0


def main():
    parser = argparse.ArgumentParser(description="只读定位。每页最多 40 行、4000 字符，长行截断。")
    sub = parser.add_subparsers(dest="mode", required=True)
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--skip", type=int, default=0)
    common.add_argument("--limit", type=int, default=MAX_LINES)
    find = sub.add_parser("find", parents=[common], help="按字面搜源码，可加 --files 只列调用文件")
    find.add_argument("symbol")
    find.add_argument("scope", nargs="?", default=".")
    find.add_argument("--files", action="store_true")
    read = sub.add_parser("read", parents=[common], help="从指定行读取文件")
    read.add_argument("path")
    read.add_argument("start", type=int, nargs="?", default=1)
    section = sub.add_parser("section", parents=[common], help="读取首个标题含关键词的 Markdown 小节")
    section.add_argument("path")
    section.add_argument("heading")
    task = sub.add_parser("task", parents=[common], help="读取一条队列任务，如 F03")
    task.add_argument("id")
    args = parser.parse_args()
    if not 1 <= args.limit <= MAX_LINES or args.skip < 0 or getattr(args, "start", 1) < 1:
        parser.error("limit 为 1–40，skip 非负，起始行从 1 开始")
    try:
        return emit(matches(args), args.skip, args.limit)
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        parser.error(str(exc)[:MAX_WIDTH])


if __name__ == "__main__":
    sys.exit(main())
