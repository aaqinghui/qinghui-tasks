#!/usr/bin/env python3
"""Look up the Android reference, actual callers and required observations for a UI scene."""
import argparse
import json
import math
import struct
from pathlib import Path


def load(design):
    parity = design / "parity"
    read = lambda file: json.loads((parity / file).read_text(encoding="utf-8"))
    presentations = read("presentations.json")
    flows = read("interaction-journeys.json")
    actions = read("actions.json")["actions"]
    scenes = {**presentations["scenes"], **presentations["additional"]}
    if flows["version"] != 1 or set(flows["checkpoints"]) != set(presentations["presentations"]):
        raise ValueError("交互验收阶段与呈现类型不一致")
    if not all(checks and "source" in checks for checks in flows["checkpoints"].values()):
        raise ValueError("各类验收须包含真实来源")
    for name, example in flows["examples"].items():
        if example["scene"] not in scenes or set(example["actions"]) - actions.keys():
            raise ValueError(f"{name} 指向未知场景或操作")
    return scenes, actions, flows


def scene_brief(scene, scenes, actions, flows):
    entry = scenes[scene]
    return {
        "scene": scene,
        "androidReference": flows["androidReference"],
        "presentation": entry["presentation"],
        "callers": {platform: entry[platform] for platform in ("android", "harmony")},
        "actions": {key: action for key, action in actions.items() if action["scene"] == scene},
        "checkpoints": flows["checkpoints"][entry["presentation"]],
        "examples": {key: value for key, value in flows["examples"].items() if value["scene"] == scene},
    }


def visual_appearance(report):
    platform = report["platform"]
    appearance = report.get("appearance")
    if not isinstance(appearance, dict) or appearance.get("theme") not in ("light", "dark"):
        raise ValueError(f"{platform} 缺少实际浅色或深色主题")
    scale = appearance.get("fontScale")
    if type(scale) not in (int, float) or not math.isfinite(scale) or scale <= 0:
        raise ValueError(f"{platform} 缺少实际字号倍率")
    sizes = []
    for field in ("viewportDp", "framePx"):
        size = appearance.get(field)
        if not isinstance(size, list) or len(size) != 2 or any(type(value) is not int or value <= 0 for value in size):
            raise ValueError(f"{platform} 的 {field} 须为实测宽高")
        sizes.append(tuple(size))
    return appearance["theme"], scale, *sizes


def png_size(path):
    with path.open("rb") as image:
        header = image.read(24)
    if len(header) != 24 or header[:16] != b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR":
        raise ValueError(f"{path} 缺少有效 PNG 首部")
    return struct.unpack(">II", header[16:])


def compare(brief, android_path, harmony_path, *, visual=False):
    reports = {}
    appearances = {}
    for platform, path in (("android", android_path), ("harmony", harmony_path)):
        report = json.loads(path.read_text(encoding="utf-8"))
        for field in ("commit", "build", "device", "fixture"):
            if not isinstance(report.get(field), str) or not report[field].strip():
                raise ValueError(f"{platform} 缺少 {field}")
        if report["scene"] != brief["scene"] or report["platform"] != platform:
            raise ValueError(f"{platform} 的设备记录与请求场景不一致")
        if visual:
            appearances[platform] = visual_appearance(report)
        for phase in brief["checkpoints"]:
            observation = report["observations"].get(phase, {})
            if "value" not in observation or not observation.get("artifact"):
                raise ValueError(f"{platform} 缺少 {phase} 的实际结果或证据")
            artifact = path.parent / observation["artifact"]
            if not artifact.is_file() or artifact.stat().st_size == 0:
                raise ValueError(f"{platform} 的 {phase} 证据不可读")
            if visual:
                capture = observation.get("image")
                if not isinstance(capture, str) or not capture.strip():
                    raise ValueError(f"{platform} 缺少 {phase} 的实际截图")
                if png_size(path.parent / capture) != appearances[platform][-1]:
                    raise ValueError(f"{platform} 的 {phase} 截图尺寸与视口记录不同")
        reports[platform] = report
    android, harmony = reports["android"], reports["harmony"]
    if android["fixture"] != harmony["fixture"]:
        raise ValueError("两端设备记录须使用同一套测试数据和初始状态")
    if visual and appearances["android"] != appearances["harmony"]:
        raise ValueError("两端实测主题、字号、逻辑视口和截图尺寸须一致")
    return [
        phase for phase in brief["checkpoints"]
        if android["observations"][phase]["value"] != harmony["observations"][phase]["value"]
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scene", nargs="?")
    parser.add_argument("--design-root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--compare", type=Path, nargs=2, metavar=("ANDROID", "HARMONY"))
    parser.add_argument("--visual", action="store_true", help="核对实测外观、尺寸及每个观察点的 PNG")
    args = parser.parse_args()
    if args.visual and not args.compare:
        parser.error("--visual 需要 --compare")
    try:
        scenes, actions, flows = load(args.design_root / "design")
        if args.scene is None:
            if args.compare:
                parser.error("--compare 需要场景名")
            print(json.dumps({scene: entry["presentation"] for scene, entry in scenes.items()}, ensure_ascii=False, indent=2))
        else:
            brief = scene_brief(args.scene, scenes, actions, flows)
            if args.compare:
                differences = compare(brief, *args.compare, visual=args.visual)
                print(json.dumps({"scene": args.scene, "differentCheckpoints": differences}, ensure_ascii=False))
                return int(bool(differences))
            print(json.dumps(brief, ensure_ascii=False, indent=2))
    except (ValueError, KeyError, OSError) as error:
        parser.exit(1, f"{error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
