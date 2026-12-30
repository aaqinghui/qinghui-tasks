"""Suggest focused verification from a Git change, without running it.

Use only relative path names. A path can raise several risks; no absence of a
path proves that an entry point, migration or integration is unaffected.
"""
import argparse
import json
import os
import subprocess

HINTS = {
    "docs": "检查相对链接、示例可执行性、旧指引冲突和隐私。",
    "ui": "从真实入口测保存、取消、返回、错误恢复和大字窄屏。核对设计令牌。",
    "data": "判断持久化与授权。验旧库升级、重启、回滚、三通道双端和备份兼容。",
    "assistant": "查工具目录、确认与撤销、运行包源码和产物，分开报告离线与在线。",
    "platform": "核对 SDK 和平台桥接。主机测试、构建和设备结果分开记录。",
    "server": "核对客户端声明、服务端路由、权限、旧客户端和数据库迁移。",
    "admin": "使用锁定工具链验证管理端并检查嵌入界面。",
    "cli": "使用隔离配置验证命令、输出契约和对应技能。",
    "tls": "构建临时 WebDAV 测试服务，运行 HTTPS 双端回环，不使用真实账号。",
    "image": "部署文件涉及镜像。单独核对 Docker 构建，不推送镜像或启动服务。",
    "workflow": "在临时 Git 仓库验证影响分析、权限停点、失败恢复和版本失效。",
    "engineering": "核对脚本退出码、缺依赖和干净检出，避免依赖本机状态。",
    "app": "固定用户动作与结果。检查共享调用方和对应回归。",
}


def git(*args):
    return subprocess.check_output(["git", "--no-optional-locks", *args])


def names(*args):
    return {os.fsdecode(p) for p in git(*args).split(b"\0") if p}


def changed(*args):
    # A move out of a sensitive area must still flag the old path.
    return names("diff", "--no-ext-diff", "--no-renames", "--name-only", "-z", *args, "--")


TLS = "python3 -B tools/ai_delivery.py --tls-only"
IMAGE = "docker build -t qinghui-tasks:verify ."


def areas_for(path):
    p = path.lower()
    if p.startswith("docs/") or p in ("agents.md", "readme.md"):
        return {"docs"}
    areas = set()
    if p.startswith(("lib/features/", "lib/design/", "lib/app/", "design/")):
        areas.add("ui")
    if p.startswith(("lib/data/", "lib/application/", "lib/domain/", "server/")) or any(
        word in p for word in ("sync", "backup", "migration", "preferences", "database")
    ):
        areas.add("data")
    if p in ("tools/ai_decision.py", "tools/test_ai_decision.py",
             "tools/ai_change_plan.py", "tools/test_ai_change_plan.py",
             "tools/ai_delivery.py", "tools/test_ai_delivery.py"):
        areas.add("workflow")
    if p.startswith(("tools/webdav-test-server/", "tool/webdav_tls_smoke_test.dart",
                     "lib/data/sync/webdav_")):
        areas.add("tls")
    if p in ("dockerfile", ".dockerignore", "server/docker-compose.yml"):
        areas.add("image")
    if p.startswith(("tools/agent-runtime/", "assets/agent/")) or any(
        word in p for word in ("assistant", "agent_", "/agent/")
    ):
        areas.add("assistant")
    if p.startswith(("android/", "ios/", "ohos/", "lib/platform/", "pubspec.")):
        areas.add("platform")
    # Keep fixture-only changes aligned with scripts/check-all.sh server.
    if p.startswith(("server/", "tools/sync-contract-runner/", "tools/testdata/sync-contract/",
                     "tools/caldav-e2e-server/", "tools/external-calendar-e2e-server/")):
        areas.add("server")
    if p.startswith("web/admin/"):
        areas.add("admin")
    if p.startswith(("tools/qinghui-cli/", ".agents/skills/qinghui-tasks/")):
        areas.add("cli")
    if p.startswith(("scripts/", ".agents/", ".github/", "tools/", "tool/")):
        areas.add("engineering")
    if p.startswith(("lib/", "test/", "assets/", "design/", "tool/", "tools/agent-runtime/",
                     "pubspec.", "android/", "ios/", "ohos/", "scripts/check.sh")):
        areas.add("app")
    return areas or {"engineering"}


def changes(base):
    target = git("rev-parse", "--verify", "--end-of-options", base + "^{commit}").strip().decode()
    fork = git("merge-base", target, "HEAD").strip().decode()
    # Preserve staged changes even when a working copy undoes them.
    ours = (changed(fork, "HEAD") | changed("--cached", "HEAD") | changed()
            | names("ls-files", "--full-name", "--others", "--exclude-standard", "-z", "--", ":/"))
    return target, fork, ours


def plan(base, cross_module=False):
    target, fork, ours = changes(base)
    overlap = sorted(ours & changed(fork, target))
    areas = sorted({area for path in ours for area in areas_for(path)})
    checks = []
    if ours:
        checks.extend(["git diff --check", "git diff --cached --check",
                       f"git diff --check {fork} HEAD", "./scripts/check_privacy.sh"])
    if "workflow" in areas:
        checks.extend(["python3 -B tools/test_ai_change_plan.py",
                       "python3 -B tools/test_ai_delivery.py",
                       "python3 -B tools/test_ai_decision.py"])
    modules = set(areas) & {"app", "server", "admin", "cli"}
    if cross_module or len(modules) > 1 or "scripts/check-all.sh" in ours:
        checks.append("./scripts/check-all.sh")
    elif modules:
        module = next(iter(modules))
        checks.append("./scripts/check.sh" if module == "app"
                      else "./scripts/check-all.sh " + module)
    elif set(areas) - {"docs", "engineering", "workflow", "tls", "image"} or (
            "engineering" in areas and not set(areas) & {"workflow", "tls", "image"}):
        checks.append("./scripts/check.sh")
    if "tls" in areas:
        checks.append(TLS)
    if "image" in areas:
        checks.append(IMAGE)
    return {"fork": fork, "target": target, "count": len(ours), "overlap": overlap,
            "areas": areas, "hints": [HINTS[k] for k in areas], "checks": checks}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="main", help="Local target ref or a fixed commit")
    parser.add_argument("--cross-module", action="store_true", help="Include shared interface checks")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    try:
        result = plan(args.base, args.cross_module)
    except (OSError, subprocess.CalledProcessError) as error:
        parser.error(f"无法计算差异，请检查仓库和基线。{error}")
    if args.json:
        print(json.dumps(result, ensure_ascii=True, indent=2))
        return
    print(f"分叉点 {result['fork'][:10]}，目标 {result['target'][:10]}，涉及 {result['count']} 个路径。")
    for p in result["overlap"]:
        print("两边均改动", json.dumps(p, ensure_ascii=False))
    for hint in result["hints"]:
        print("-", hint)
    for check in result["checks"]:
        print("  ", check)
    print("仅根据路径提示，未执行检查。还须核对需求、未跟踪文件、语义冲突和未验项。")


if __name__ == "__main__":
    main()
