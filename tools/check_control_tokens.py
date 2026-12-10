#!/usr/bin/env python3
"""Check the hand-written QhMotion/QhControl/QhOpacity mirrors against design/tokens.json."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOKENS = ROOT / "design/tokens.json"
ANDROID = ROOT / "app/src/main/java/com/qinghui/tasks/design/QinghuiTokens.kt"
HARMONY = ROOT / "harmony/entry/src/main/ets/theme/QinghuiTheme.ets"

# scrimMs is owned by the generated QhControlPolicy, not by the visual motion mirror.
MOTION_KEYS = ("pressMs", "quickMs", "standardMs", "emphasizedMs", "sheetMs")


def block(source, marker):
    start = source.find(marker)
    if start < 0:
        raise ValueError(f"missing block: {marker}")
    depth = 0
    for index in range(start, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise ValueError(f"unclosed block: {marker}")


def number(text):
    return float(text)


def android_values(source, marker, pattern):
    values = {}
    for key, value in re.findall(pattern, block(source, marker)):
        values[key] = number(value)
    return values


def harmony_values(source, marker):
    values = {}
    for key, value in re.findall(r"static readonly (\w+): number = ([0-9.]+);", block(source, marker)):
        values[key] = number(value)
    return values


def compare(label, actual, expected):
    errors = []
    for key, value in expected.items():
        if key not in actual:
            errors.append(f"{label}: missing {key}")
        elif abs(actual[key] - float(value)) > 0.0001:
            errors.append(f"{label}: {key}={actual[key]} expected {value}")
    return errors


def main():
    tokens = json.loads(TOKENS.read_text(encoding="utf-8"))
    policy = json.loads((ROOT / "design/parity/control-policy.json").read_text(encoding="utf-8"))
    android = ANDROID.read_text(encoding="utf-8")
    harmony = HARMONY.read_text(encoding="utf-8")
    expected_control = {
        key: value for key, value in tokens["control"].items()
        if key != "settingsShortcutColumns"
    }
    expected_motion = {key: tokens["motion"][key] for key in MOTION_KEYS}
    expected_opacity = {
        "disabled": tokens["opacity"]["disabled"],
        "pressed": tokens["opacity"]["pressed"],
        "overlay": tokens["opacity"]["overlay"],
    }

    errors = []
    errors += compare(
        "Android QhControl",
        android_values(android, "internal object QhControl {", r"val (\w+) = ([0-9.]+)\.dp"),
        expected_control,
    )
    motion_names = {
        "pressMs": "Press", "quickMs": "Quick", "standardMs": "Standard",
        "emphasizedMs": "Emphasized", "sheetMs": "Sheet",
    }
    android_motion = android_values(android, "internal object QhMotion {", r"const val (\w+) = ([0-9.]+)")
    errors += compare(
        "Android QhMotion",
        {key: android_motion.get(name, -1) for key, name in motion_names.items()},
        expected_motion,
    )
    opacity_names = {"disabled": "Disabled", "pressed": "Pressed", "overlay": "Overlay"}
    android_opacity = android_values(android, "internal object QhOpacity {", r"const val (\w+) = ([0-9.]+)f")
    errors += compare(
        "Android QhOpacity",
        {key: android_opacity.get(name, -1) for key, name in opacity_names.items()},
        expected_opacity,
    )
    errors += compare("Harmony QhControl", harmony_values(harmony, "export class QhControl {"), expected_control)
    errors += compare(
        "Harmony QhMotion",
        {key: value for key, value in harmony_values(harmony, "export class QhMotion {").items()
         if key in expected_motion},
        expected_motion,
    )
    errors += compare(
        "Harmony QhOpacity",
        {key: value for key, value in harmony_values(harmony, "export class QhOpacity {").items()
         if key in expected_opacity},
        expected_opacity,
    )
    if policy["presentation"]["formEnterMillis"] != tokens["motion"]["sheetMs"]:
        errors.append(
            "control-policy.presentation.formEnterMillis must match tokens.motion.sheetMs"
        )
    if errors:
        print("\n".join(errors))
        return 1
    print("Qh control token mirrors match design/tokens.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
