#!/usr/bin/env python3
"""Generate the human-readable page catalog from the parity registries."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PRESENTATIONS = ROOT / "design/parity/presentations.json"
ACTIONS = ROOT / "design/parity/actions.json"
JOURNEYS = ROOT / "design/parity/interaction-journeys.json"
OUTPUT = ROOT / "docs/ui/PAGE_CATALOG.md"
STATE_MATRIX = "空 / 加载 / 错误 / 取消 / 返回 / 浅色 / 深色 / 100% / 200% / 键盘 / 长文本 / 多条"


def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def anchor(rows: list) -> str:
    parts = []
    for row in rows or []:
        if isinstance(row, list):
            parts.append(" -> ".join(str(item) for item in row))
        else:
            parts.append(str(row))
    return "<br>".join(parts) if parts else "—"


def render() -> str:
    presentations = load(PRESENTATIONS)
    actions = load(ACTIONS)
    journeys = load(JOURNEYS)
    scenes = {**presentations.get("scenes", {}), **presentations.get("additional", {})}
    declared_only = set(actions.get("sceneOnly", []))
    checkpoints = journeys.get("checkpoints", {})
    by_scene: dict[str, list[tuple[str, dict]]] = {}
    for key, action in sorted(actions.get("actions", {}).items()):
        by_scene.setdefault(str(action.get("scene", "")), []).append((key, action))

    lines = [
        "# 页面目录",
        "",
        "> 由 `python3 tools/generate_page_catalog.py` 从 `design/parity/presentations.json`、",
        "> `actions.json` 和 `interaction-journeys.json` 生成。不要手改；新增页面或动作先改注册表。",
        "> 场景没有登记动作时，页面卡会明确写出“尚未登记”，这本身就是待补的契约。",
        "",
        f"当前覆盖 **{len(scenes)} 个页面与场景**、**{sum(len(value) for value in by_scene.values())} 个动作**。",
        "",
    ]
    missing = sorted(scene for scene in scenes if scene not in by_scene and scene not in declared_only)
    if missing:
        lines += [
            f"其中 **{len(missing)} 个场景尚未登记动作**：{'、'.join(f'`{scene}`' for scene in missing)}。",
            "这些页面卡只说明宿主和返回，不能当作完整按钮清单；新增或改版前先补 `design/parity/actions.json`。",
            "",
        ]
    if declared_only:
        lines += [
            f"另有 **{len(declared_only)} 个场景已声明无可操作入口**：{'、'.join(f'`{scene}`' for scene in sorted(declared_only))}。",
            "",
        ]
    lines += [
        "## 状态矩阵",
        "",
        f"每个页面在收口时按同一组数据核对：{STATE_MATRIX}。",
        "",
    ]
    for scene in sorted(scenes):
        info = scenes[scene]
        presentation = info.get("presentation", "")
        checkpoint = checkpoints.get(presentation, {})
        lines += [
            f"## {scene}",
            "",
            f"- 呈现：`{presentation}`",
            f"- Android：{'、'.join(info.get('android', [])) or '—'}",
            f"- Harmony：{'、'.join(info.get('harmony', [])) or '—'}",
        ]
        if checkpoint:
            lines.append("- 入口/返回检查：" + "；".join(f"{key}={value}" for key, value in checkpoint.items()))
        else:
            lines.append("- 入口/返回检查：尚未登记")
        lines += ["", "| 动作 | 点击后 | 呈现 | Android 入口 | Harmony 入口 |", "| --- | --- | --- | --- | --- |"]
        entries = by_scene.get(scene, [])
        if not entries:
            if scene in declared_only:
                lines.append("| — | 已声明无可操作入口 | — | — | — |")
            else:
                lines.append("| — | 尚未登记动作；先补 `design/parity/actions.json` | — | — | — |")
        for key, action in entries:
            lines.append(
                f"| `{key}` | {action.get('label', '')} | `{action.get('presentation', '')}` | "
                f"{anchor(action.get('android'))} | {anchor(action.get('harmony'))} |"
            )
        lines += ["", f"- 状态检查：{STATE_MATRIX}", ""]
    return "\n".join(lines).rstrip() + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if the generated file is stale")
    args = parser.parse_args(argv)
    text = render()
    if args.check:
        current = OUTPUT.read_text(encoding="utf-8") if OUTPUT.exists() else ""
        if current != text:
            print(f"{OUTPUT.relative_to(ROOT)} is stale; run python3 tools/generate_page_catalog.py", file=sys.stderr)
            return 1
        print(f"{OUTPUT.relative_to(ROOT)} is up to date")
        return 0
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(text, encoding="utf-8")
    print(f"Wrote {OUTPUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
