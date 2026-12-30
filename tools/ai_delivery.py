"""Execute selected local checks and resume an interrupted verification.

Only trusted project commands from ai_change_plan can run. These receipts are
local convenience data, never evidence of a review, authorization or release.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shlex
import stat
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
from ai_change_plan import IMAGE, TLS, git, names, plan


def fingerprint(target, commands):
    """Invalidate receipts when HEAD, index, base or uncommitted inputs change."""
    digest = hashlib.sha256()
    for data in (git("rev-parse", "HEAD"), git("rev-parse", "--abbrev-ref", "HEAD"),
                 git("ls-files", "--stage", "-z"), target.encode(),
                 json.dumps(commands).encode()):
        digest.update(hashlib.sha256(data).digest())
    paths = (names("diff", "--no-ext-diff", "--name-only", "--no-renames", "-z")
             | names("ls-files", "--others", "--exclude-standard", "-z"))
    for path in sorted(paths):
        digest.update(os.fsencode(path) + b"\0")
        p = Path(path)
        try:
            mode = p.lstat().st_mode
        except FileNotFoundError:
            digest.update(b"deleted")
            continue
        digest.update(str(mode).encode())
        if stat.S_ISLNK(mode):
            digest.update(os.fsencode(os.readlink(p)) + b"\0")
        elif stat.S_ISREG(mode):
            content = hashlib.sha256()
            with p.open("rb") as f:
                for chunk in iter(lambda: f.read(1024 * 1024), b""):
                    content.update(chunk)
            digest.update(content.digest())
        else:
            raise ValueError("特殊文件或子模块需单独检查，不能复用检查结果")
    return digest.hexdigest()


def receipt(path, key, commands):
    try:
        entry = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {"passed": [], "status": "not-run"}
    except ValueError:
        entry = None
    if not isinstance(entry, dict) or entry.get("key") != key:
        return {"passed": [], "status": "stale"}
    done = entry.get("passed")
    if not isinstance(done, list) or done != commands[:len(done)]:
        return {"passed": [], "status": "stale"}
    return entry


def checkpoint(result):
    commands = result["checks"]
    path = Path(os.fsdecode(git("rev-parse", "--absolute-git-dir").strip())) / "ai-delivery.json"
    key = fingerprint(result["target"], commands)
    return path, key, receipt(path, key, commands)


def summary(result):
    # Only emit current evidence. In particular, never replay an old "merge"
    # intent or assume a human or independent reviewer accepted the changes.
    _, key, entry = checkpoint(result)
    done = entry["passed"]
    return {"candidate": key, "target": result["target"], "areas": result["areas"],
            "status": entry["status"] if result["count"] else "empty",
            "exit_code": entry.get("exit_code"), "passed": done,
            "remaining": result["checks"][len(done):], "overlap": result["overlap"]}


def record(path, key, passed, status, exit_code=None):
    # Replace only after the new entry is complete. Never store user text,
    # process output, credentials, review attestations or permissions here.
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as f:
        json.dump(dict(key=key, passed=passed, status=status, exit_code=exit_code), f)
    os.replace(f.name, path)


def tls():
    """Use an isolated local fixture, with no persistent account or server."""
    with tempfile.TemporaryDirectory(prefix="qinghui-dav-") as directory:
        binary = str(Path(directory) / "dav-test-server")
        rc = subprocess.call(["go", "build", "-o", binary, "."], cwd="tools/webdav-test-server")
        if rc:
            return rc
        return subprocess.call(["flutter", "test", "tool/webdav_tls_smoke_test.dart"],
                               env=dict(os.environ, QH_DAV_TEST_SERVER=binary))


def execute(command):
    if command == TLS:
        return tls()
    argv = shlex.split(command)
    if argv[0] == "python3":
        argv[0] = sys.executable
    return subprocess.call(argv)


def next_step(args, result):
    """Suggest a handoff. Never infer permission to create a worker or modify Git."""
    if args.through == "verify":
        return "verified", "本轮命令已通过。核对业务反例和未验项，停在验证。"
    if args.review:
        return "review-ready", "按已明确的单次授权交独立只读评审。收到反馈后核实和复验。"
    if args.intent != "fix" or args.cross_module or "./scripts/check-all.sh" in result["checks"]:
        return "review-permission", "核对独审要求和已有授权。未获授权时只做自查，不自动送审或提交。"
    if args.through == "merge":
        return "integrate", "核对自查与提交范围，在最新目标上验证组合结果后再按授权合并。"
    return "commit-ready", "小修检查已通过。自查实际差异和用户结果后仅按授权本地提交。"


def verify(args, result):
    commands = result["checks"]
    if not result["count"]:
        print("NEXT empty 未发现差异，请核实工作树和基线，不据此宣称已交付。")
        return 0
    if git("ls-files", "-u"):
        raise ValueError("发现未解决的合并冲突，请先处理")
    path, key, entry = checkpoint(result)
    start = len(entry["passed"]) if args.resume else 0
    print(f"已复用 {start} 项，共 {len(commands)} 项。")
    for i in range(start, len(commands)):
        command = commands[i]
        if command == IMAGE and not args.allow_image:
            record(path, key, commands[:i], "image-pending")
            print("NEXT image-pending 镜像构建需明确许可和可用环境，未执行。")
            return 4
        record(path, key, commands[:i], "running")
        print("RUN", command, flush=True)
        try:
            rc = execute(command)
        except OSError as error:
            print(error, file=sys.stderr)
            rc = 127
        if rc:
            record(path, key, commands[:i], "failed", rc)
            print(f"NEXT failed {command} 退出码 {rc}，修正后重新核对差异。")
            return rc if rc > 0 else 128 - rc
        current = git("rev-parse", "--verify", "--end-of-options", args.base + "^{commit}").strip().decode()
        if fingerprint(current, commands) != key:
            record(path, key, [], "changed")
            print("NEXT changed 检查期间候选版本或目标已变，请核对后重跑。")
            return 3
        record(path, key, commands[:i + 1], "passed" if i + 1 == len(commands) else "partial")
    print("NEXT", *next_step(args, result))
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="main")
    parser.add_argument("--intent", choices=("auto", "explain", "design", "fix", "feature", "strategy"),
                        default="auto")
    parser.add_argument("--through", choices=("verify", "commit", "merge"), default="verify")
    parser.add_argument("--decision", help="Check a decision JSON file or - before proceeding")
    parser.add_argument("--previous", help="Previous decision JSON for a change of assumptions")
    parser.add_argument("--cross-module", action="store_true")
    parser.add_argument("--review", action="store_true", help="Reflect explicit review permission")
    parser.add_argument("--allow-image", action="store_true")
    modes = parser.add_mutually_exclusive_group()
    for mode in ("run", "resume", "json", "summary", "tls-only"):
        modes.add_argument("--" + mode, action="store_true")
    args = parser.parse_args()
    active = args.run or args.resume or args.tls_only
    if args.intent in ("explain", "design") and active:
        parser.error("只读或方案阶段不启动检查")
    machine = args.json or args.summary
    # A previous green check must never stand in for this decision record.
    if args.intent == "strategy" and not args.decision:
        if machine:
            print(json.dumps({"decision_structure": "missing", "status": "blocked",
                              "next": "compare"}))
        if machine or active or args.previous is not None:
            parser.error("重要选型先用 --decision 核对目标、约束、现有路径和备选依据")
        print("NEXT compare 先查现有能力与不改的结果，再用相同标准比较路线。")
        return 0
    if args.previous is not None and args.decision is None:
        parser.error("--previous 需要 --decision")
    try:
        decision = None
        if args.decision is not None:
            from ai_decision import check
            decision = check(args.decision, args.previous)
            if not machine:
                print("DECISION", decision, "仅核对结构，未确认事实、授权或实现")
        if args.intent == "strategy" and not active:
            if not machine:
                print("NEXT assess 核实证据和反例，说明会改变结论的条件。授权范围不变。")
                return 0
            # A pre-project assessment needs neither Git nor a checkout. Inside
            # one, preserve the full schema and surface real errors (bad refs,
            # inaccessible repositories) instead of masking them as success.
            cwd = Path.cwd()
            if not os.environ.get("GIT_DIR") and not any(
                    (p / ".git").exists() for p in (cwd, *cwd.parents)):
                print(json.dumps({"scope": "decision-only", "decision_structure": decision,
                                  "next": "assess", "status": "not-run"}))
                return 0
        if args.intent in ("explain", "design") and not machine:
            print("NEXT", args.intent, "只读核对现状，交付解释或方案，不执行变更。")
            return 0
        os.chdir(os.fsdecode(git("rev-parse", "--show-toplevel").strip()))
        if args.tls_only:
            return tls()
        result = plan(args.base, args.cross_module)
        if machine:
            data = summary(result) if args.summary else result
            if decision:
                data["decision_structure"] = decision
            print(json.dumps(data, ensure_ascii=True, indent=2))
            return 0
        print(f"改动 {result['count']} 个路径，交叉 {len(result['overlap'])} 个。")
        for name in result["overlap"]:
            print("两边均改动", json.dumps(name, ensure_ascii=False))
        for hint in result["hints"]:
            print("-", hint)
        if not active:
            print("仅预览，未执行检查。")
            for check in result["checks"]:
                print("  ", check)
            return 0
        return verify(args, result)
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    sys.exit(main())
