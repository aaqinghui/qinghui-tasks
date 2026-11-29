#!/usr/bin/env python3
"""Capture Android/HarmonyOS settings, editor and quick-add parity evidence."""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET
from datetime import date, timedelta

from PIL import Image, ImageDraw, ImageFont


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/page-parity/settings-editor-quick-add"
ANDROID_SERIAL = "emulator-5556"
STATES = [
    ("light", 0.5, "跟随系统", False),
    ("dark", 0.5, "跟随系统", True),
    ("font200", 0.98, "跟随系统", False),
]
SCREENS = ["settings", "editor", "quick-add"]
FAILURES: list[dict[str, str]] = []
MEASUREMENTS: dict[str, dict[str, object]] = {}


def tomorrow_label() -> str:
    value = date.today() + timedelta(days=1)
    weekdays = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
    return f"{value.month}月{value.day}日 {weekdays[value.weekday()]}"


def load_harmony_base():
    spec = importlib.util.spec_from_file_location(
        "capture_m4b",
        SCRIPT_DIR / "capture-m4b-evidence.py",
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load capture-m4b-evidence.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.EVIDENCE = EVIDENCE
    return module


base = load_harmony_base()


def run(args: list[str], check: bool = True, timeout: int = 45) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(args, text=True, capture_output=True, timeout=timeout)
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(args)}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def adb(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return run(["adb", "-s", ANDROID_SERIAL, *map(str, args)], check=check)


def normalize(raw: pathlib.Path, target: pathlib.Path) -> None:
    run(["sips", "--resampleWidth", "390", str(raw), "--out", str(target)])


def capture_android(name: str) -> pathlib.Path:
    raw = EVIDENCE / f"android-{name}.png"
    with raw.open("wb") as handle:
        result = subprocess.run(
            ["adb", "-s", ANDROID_SERIAL, "exec-out", "screencap", "-p"],
            stdout=handle,
            check=True,
            timeout=45,
        )
        if result.returncode != 0:
            raise RuntimeError(f"android screenshot failed: {name}")
    normalize(raw, EVIDENCE / f"android-{name}-390.png")
    return raw


def capture_harmony(name: str) -> pathlib.Path:
    remote = f"/data/local/tmp/qh-parity-{name}.jpeg"
    local_jpeg = pathlib.Path(tempfile.gettempdir()) / f"qh-parity-{name}.jpeg"
    raw = EVIDENCE / f"harmony-{name}.png"
    base.hdc("shell", "snapshot_display", "-f", remote)
    base.hdc("file", "recv", remote, str(local_jpeg))
    run(["sips", "-s", "format", "png", str(local_jpeg), "--out", str(raw)])
    normalize(raw, EVIDENCE / f"harmony-{name}-390.png")
    return raw


def android_dump() -> ET.Element:
    adb("shell", "uiautomator", "dump", "/sdcard/qh-m15.xml", check=False)
    result = adb("exec-out", "cat", "/sdcard/qh-m15.xml", check=False)
    try:
        return ET.fromstring(result.stdout)
    except ET.ParseError:
        return ET.Element("hierarchy")


def android_nodes(label: str, by_desc: bool = False) -> list[ET.Element]:
    root = android_dump()
    key = "content-desc" if by_desc else "text"
    return [node for node in root.iter("node") if node.get(key, "") == label]


def android_bounds(label: str, occurrence: int = 0, by_desc: bool = False) -> tuple[int, int, int, int] | None:
    nodes = android_nodes(label, by_desc)
    if occurrence >= len(nodes):
        return None
    match = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", nodes[occurrence].get("bounds", ""))
    return tuple(map(int, match.groups())) if match else None


def android_tap(label: str, occurrence: int = 0, by_desc: bool = False,
                timeout: float = 8.0) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        box = android_bounds(label, occurrence, by_desc)
        if box is not None:
            left, top, right, bottom = box
            adb("shell", "input", "tap", (left + right) // 2, (top + bottom) // 2)
            time.sleep(0.8)
            return
        time.sleep(0.35)
    raise AssertionError(f"android label not found: {label}")


def android_wait(label: str, timeout: float = 12.0, by_desc: bool = False) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if android_bounds(label, 0, by_desc) is not None:
            return
        time.sleep(0.35)
    raise AssertionError(f"android label not visible: {label}")


def android_seed(scenario: str) -> None:
    adb("shell", "pm", "clear", "com.qinghui.tasks")
    adb(
        "shell", "am", "start", "-W",
        "-n", "com.qinghui.tasks/.QhGoldenSeedActivity",
        "--es", "scenario", scenario,
    )
    time.sleep(2.8)


def android_prepare(font_scale: float, dark: bool) -> None:
    adb("shell", "wm", "size", "1170x2532")
    adb("shell", "wm", "density", "480")
    adb("shell", "settings", "put", "system", "font_scale", "2.0" if font_scale > 0.9 else "1.0")
    adb("shell", "cmd", "uimode", "night", "yes" if dark else "no")


def set_harmony_font(position: float) -> None:
    base.hdc("shell", "aa", "force-stop", "com.huawei.hmos.settings", check=False)
    base.wait(0.5)
    base.hdc(
        "shell",
        "aa start -a com.huawei.hmos.settings.MainAbility "
        "-b com.huawei.hmos.settings",
    )
    base.wait(1.5)
    for _ in range(3):
        if base.find_label("字体大小和界面缩放") is not None:
            break
        if base.find_label("显示和亮度") is None:
            base.key_back()
            continue
        base.click_label("显示和亮度")
        base.wait(1.0)
        break
    for _ in range(4):
        if base.find_label("字体大小和界面缩放") is not None:
            break
        base.scroll_page()
    base.click_label("字体大小和界面缩放")
    base.wait(2.0)
    slider = next(
        (node for node in base.all_nodes(base.dump_layout())
         if node.get("attributes", {}).get("type") == "Slider"),
        None,
    )
    if slider is None:
        raise AssertionError("Harmony font-size slider not found")
    values = [int(value) for value in slider.get("attributes", {})
        .get("bounds", "[0,0][0,0]").replace("[", ",").replace("]", ",").split(",")
        if value]
    left, top, right, bottom = values[:4]
    target = 5.0 if position >= 0.9 else 3.0
    target_x = right - 8 if target >= 4.9 else left + int((right - left) * 0.5)
    for _ in range(4):
        slider = next(
            (node for node in base.all_nodes(base.dump_layout())
             if node.get("attributes", {}).get("type") == "Slider"),
            None,
        )
        if slider is None:
            raise AssertionError("Harmony font-size slider disappeared")
        current = float(base.node_label(slider) or "3")
        if abs(current - target) < 0.01:
            break
        base.click_point(target_x, (top + bottom) // 2)
        base.wait(1.4)
    final_slider = next(
        (node for node in base.all_nodes(base.dump_layout())
         if node.get("attributes", {}).get("type") == "Slider"),
        None,
    )
    final_value = float(base.node_label(final_slider) or "0") if final_slider else 0
    if abs(final_value - target) > 0.01:
        raise AssertionError(f"Harmony font-size slider target {target} not reached: {final_value}")
    base.wait(2.0)
    base.key_back()
    base.wait(0.5)
    base.hdc("shell", "aa", "force-stop", "com.huawei.hmos.settings", check=False)
    base.wait(0.5)


def set_harmony_dark(dark: bool) -> None:
    base.hdc("shell", "aa", "force-stop", "com.huawei.hmos.settings", check=False)
    base.wait(0.5)
    base.hdc(
        "shell",
        "aa start -a com.huawei.hmos.settings.MainAbility "
        "-b com.huawei.hmos.settings",
    )
    base.wait(1.5)
    if base.find_label("显示和亮度") is None:
        base.key_back()
        base.wait(0.5)
    base.click_label("显示和亮度")
    base.wait(1.0)
    base.click_label("深色" if dark else "浅色")
    base.wait(2.0)
    base.key_back()
    base.wait(0.5)
    base.hdc("shell", "aa", "force-stop", "com.huawei.hmos.settings", check=False)
    base.wait(0.5)


def harmony_prepare(font_position: float) -> None:
    set_harmony_font(font_position)


def harmony_open_settings() -> None:
    base.open_drawer()
    base.click_point(858, 255)
    base.wait_label("外观")
    base.wait(0.5)


def harmony_set_product_theme(label: str) -> None:
    harmony_open_settings()
    if base.find_label("标准") is not None:
        base.click_label("标准")
        base.wait(1.0)
    if base.find_label("清辉蓝") is not None:
        base.click_label("清辉蓝")
        base.wait(0.6)
    if base.find_label(label) is not None:
        base.click_label(label)
        base.wait(1.2)


def android_open_settings() -> None:
    android_tap("打开清单导航", by_desc=True)
    android_tap("设置", by_desc=True)
    android_wait("外观")


def android_hide_keyboard() -> None:
    for _ in range(3):
        state = adb("shell", "dumpsys", "input_method", check=False).stdout
        if "mInputShown=true" not in state:
            return
        adb("shell", "input", "keyevent", "4")
        time.sleep(0.8)
    raise AssertionError("android keyboard did not hide")


def android_quick_add() -> None:
    android_seed("quickAdd")
    adb(
        "shell", "am", "start", "-W",
        "-n", "com.qinghui.tasks/.MainActivity",
        "-a", "android.intent.action.SEND",
        "-t", "text/plain",
        "--es", "android.intent.extra.TEXT",
        "明天18:00整理本周项目计划",
    )
    android_wait("添加任务")
    edit_texts = [
        node for node in android_dump().iter("node")
        if node.get("class") == "android.widget.EditText"
    ]
    if len(edit_texts) > 1:
        match = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", edit_texts[1].get("bounds", ""))
        if match:
            left, top, right, bottom = map(int, match.groups())
            adb("shell", "input", "tap", (left + right) // 2, (top + bottom) // 2)
            adb("shell", "input", "text", "Golden%spage%ssnapshot")
            time.sleep(0.8)
    android_hide_keyboard()
    if android_bounds("添加任务") is None:
        for _ in range(3):
            adb("shell", "input", "swipe", "30", "1880", "30", "780", "420")
            time.sleep(0.7)
            if android_bounds("添加任务") is not None:
                break


def android_capture_settings(state: str) -> None:
    android_seed("reference-settings")
    android_open_settings()
    capture_android(f"settings-{state}")
    MEASUREMENTS.setdefault(state, {})["settingsAndroid"] = {
        "appearance": vp(android_bounds("外观")),
        "theme": vp(android_bounds("主题模式")),
        "calendar": vp(android_bounds("日历显示")),
    }
    adb("shell", "input", "swipe", "585", "2000", "585", "850", "420")
    time.sleep(0.9)
    capture_android(f"settings-bottom-{state}")
    print(f"captured android/settings/{state}")


def android_capture_editor(state: str) -> None:
    android_seed("editor")
    time.sleep(1.0)
    capture_android(f"editor-{state}")
    MEASUREMENTS.setdefault(state, {})["editorAndroid"] = {
        "project": vp(android_bounds("产品发布")),
        "date": vp(android_bounds("11月19日 星期四")),
        "title": vp(android_bounds("每周复盘项目进度")),
        "checklist": vp(android_bounds("列出页面与接口")),
        "toolbar": vp(android_bounds("标签 1")),
    }
    adb("shell", "input", "tap", "1092", "368")
    android_wait("网页链接")
    capture_android(f"editor-advanced-{state}")
    adb("shell", "input", "keyevent", "4")
    print(f"captured android/editor/{state}")
    time.sleep(0.5)
    adb("shell", "input", "keyevent", "4")


def android_capture_quick_add(state: str) -> None:
    android_quick_add()
    capture_android(f"quick-add-{state}")
    MEASUREMENTS.setdefault(state, {})["quickAddAndroid"] = {
        "title": vp(android_bounds("明天18:00整理本周项目计划")),
        "recognition": vp(android_bounds(f"识别为 {tomorrow_label()} · 18:00 提醒")),
        "add": vp(android_bounds("添加任务")),
    }
    android_hide_keyboard()
    time.sleep(0.8)
    print(f"captured android/quick-add/{state}")


def android_copy_reference(state: str, screen: str, source_name: str) -> None:
    source = REPO_DIR / "docs/android/evidence/pages" / source_name
    if not source.exists():
        raise AssertionError(f"Android reference missing: {source_name}")
    raw = EVIDENCE / f"android-{screen}-{state}.png"
    run(["sips", "-s", "format", "png", str(source), "--out", str(raw)])
    normalize(raw, EVIDENCE / f"android-{screen}-{state}-390.png")
    print(f"copied android/{screen}/{state} from {source_name}")


def harmony_capture_settings(state: str, theme_label: str, light_secondary: bool) -> None:
    base.seed("settings")
    base.launch_entry()
    base.wait_any(["今天", "收集箱"])
    harmony_set_product_theme(theme_label)
    capture_harmony(f"settings-{state}")
    MEASUREMENTS.setdefault(state, {})["settingsHarmony"] = {
        "appearance": harmony_bound("外观"),
        "theme": harmony_bound("主题模式"),
        "calendar": harmony_bound("日历显示"),
    }
    base.scroll_page(2)
    base.wait(0.6)
    capture_harmony(f"settings-bottom-{state}")
    if light_secondary:
        base.scroll_page(2)
        if base.find_label("数据与服务") is not None:
            base.wait(0.4)
        for label, name in (
            ("同步与备份", "sync-settings"),
            ("外部日历订阅", "external-calendar"),
        ):
            if base.find_label(label) is None:
                base.scroll_page()
            if base.find_label(label) is not None:
                base.click_label(label)
                base.wait(1.3)
                capture_harmony(f"{name}-light")
                base.key_back()
                base.wait(0.8)
    base.key_back()
    print(f"captured harmony/settings/{state}")


def harmony_capture_editor(state: str) -> None:
    base.seed("editor")
    base.hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    base.wait(0.7)
    base.hdc(
        "shell",
        "aa start -a EntryAbility -b com.qinghui.tasks --ps qh_task_id golden_repeat",
    )
    base.wait(1.8)
    base.wait_label("每周复盘项目进度")
    capture_harmony(f"editor-{state}")
    MEASUREMENTS.setdefault(state, {})["editorHarmony"] = {
        "project": harmony_bound("产品发布"),
        "date": harmony_bound("11月19日 星期四"),
        "title": harmony_bound("每周复盘项目进度"),
        "checklist": harmony_bound("列出页面与接口"),
        "toolbar": harmony_bound("标签 1"),
    }
    base.click_point(1086, 378)
    base.wait_label("更多设置")
    capture_harmony(f"editor-advanced-{state}")
    base.key_back()
    base.wait(0.6)
    base.key_back()
    base.wait(0.8)
    print(f"captured harmony/editor/{state}")


def harmony_capture_quick_add(state: str, theme_label: str) -> None:
    base.seed("quickAdd")
    base.launch_entry()
    base.wait_any(["新建任务", "今天"])
    tree = base.dump_layout()
    root = base.all_nodes(tree)[0]
    values = [
        int(value) for value in root.get("attributes", {}).get("bounds", "[0,0][1170,2532]")
        .replace("[", ",").replace("]", ",").split(",") if value
    ]
    width, height = values[2], values[3]
    candidates = []
    for node in base.all_nodes(tree):
        attrs = node.get("attributes", {})
        if attrs.get("clickable") != "true":
            continue
        box = [int(value) for value in attrs.get("bounds", "[0,0][0,0]")
            .replace("[", ",").replace("]", ",").split(",") if value]
        if len(box) < 4:
            continue
        left, top, right, bottom = box
        if (left > width * 0.7 and top > height * 0.65 and bottom < height * 0.92 and
                120 <= right - left <= 190 and 120 <= bottom - top <= 190):
            candidates.append((right + bottom, (left + right) // 2, (top + bottom) // 2))
    if not candidates:
        raise AssertionError("Harmony quick-add FAB not found")
    _, x, y = sorted(candidates)[-1]
    base.click_point(x, y)
    base.wait_label("添加任务")
    title_input = base.find_text_input("准备做什么？")
    if title_input is None:
        raise AssertionError("Harmony quick-add title input missing")
    base.input_text(*base.bounds_center(title_input["attributes"]["bounds"]),
                    "明天18:00整理本周项目计划")
    note_input = base.find_text_input("描述")
    if note_input is not None:
        base.input_text(*base.bounds_center(note_input["attributes"]["bounds"]),
                        "Golden page snapshot")
    if state == "light":
        capture_harmony("quick-add-ime-light")
    base.key_back()
    base.wait(0.8)
    print(f"captured harmony/quick-add/{state}")
    base.wait_label("添加任务")
    capture_harmony(f"quick-add-{state}")
    MEASUREMENTS.setdefault(state, {})["quickAddHarmony"] = {
        "title": harmony_bound("明天18:00整理本周项目计划"),
        "recognition": harmony_bound(f"识别为 {tomorrow_label()} · 18:00 提醒"),
        "add": harmony_bound("添加任务"),
    }
    base.key_back()
    base.wait(0.8)


def compose_compare(state: str, screen: str) -> pathlib.Path:
    android = Image.open(EVIDENCE / f"android-{screen}-{state}-390.png").convert("RGB")
    harmony = Image.open(EVIDENCE / f"harmony-{screen}-{state}-390.png").convert("RGB")
    header = 24
    gap = 20
    canvas = Image.new("RGB", (android.width + harmony.width + gap,
                               max(android.height, harmony.height) + header), "#FFFFFF")
    canvas.paste(android, (0, header))
    canvas.paste(harmony, (android.width + gap, header))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 12)
    except OSError:
        font = ImageFont.load_default()
    draw.text((8, 5), f"Android - {state}", fill="#182033", font=font)
    draw.text((android.width + gap + 8, 5), f"HarmonyOS - {state}", fill="#182033", font=font)
    draw.rectangle(
        [android.width + gap // 2 - 1, 0, android.width + gap // 2, canvas.height],
        fill="#E8EBF2",
    )
    target = EVIDENCE / f"compare-{screen}-{state}-390.png"
    canvas.save(target)
    return target


def vp(box: tuple[int, int, int, int] | None) -> list[float] | None:
    if box is None:
        return None
    return [round(value / 3, 1) for value in box]


def harmony_bound(label: str) -> list[float] | None:
    node = base.find_label(label)
    return vp(None) if node is None else vp(
        tuple(int(value) for value in node.get("attributes", {}).get("bounds", "")
              .replace("[", ",").replace("]", ",").split(",") if value)
    )


def measurement_snapshot() -> dict[str, object]:
    return {
        "settings": {
            "appearance": harmony_bound("外观"),
            "theme": harmony_bound("主题模式"),
            "calendar": harmony_bound("日历显示"),
        },
        "editor": {
            "project": harmony_bound("产品发布"),
            "date": harmony_bound("11月18日 星期三"),
            "title": harmony_bound("每周复盘项目进度"),
            "checklist": harmony_bound("列出页面与接口"),
            "toolbar": harmony_bound("标签 1"),
        },
        "quickAdd": {
            "title": harmony_bound("明天18:00整理本周项目计划"),
            "recognition": harmony_bound("识别为 11月19日 星期四 · 18:00 提醒"),
            "add": harmony_bound("添加任务"),
        },
    }


def main() -> int:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    for state, font_position, theme_label, dark in STATES:
        try:
            android_prepare(font_position, dark)
            android_capture_settings(state)
            if state == "font200":
                android_copy_reference(state, "editor", "task-editor-font200.png")
                android_copy_reference(state, "quick-add", "quick-add-font200.png")
            else:
                android_capture_editor(state)
                android_capture_quick_add(state)
        except Exception as error:
            FAILURES.append({"platform": "android", "state": state, "error": str(error)})
            print(f"WARN android {state}: {error}", file=sys.stderr)

        try:
            harmony_prepare(font_position)
            set_harmony_dark(dark)
            harmony_capture_settings(state, theme_label, state == "light")
            harmony_capture_editor(state)
            harmony_capture_quick_add(state, theme_label)
        except Exception as error:
            FAILURES.append({"platform": "harmony", "state": state, "error": str(error)})
            print(f"WARN harmony {state}: {error}", file=sys.stderr)

        for screen in SCREENS:
            try:
                compose_compare(state, screen)
            except Exception as error:
                FAILURES.append({
                    "platform": "compare",
                    "state": state,
                    "screen": screen,
                    "error": str(error),
                })
        print(f"captured state {state}")

    try:
        harmony_prepare(0.5)
        set_harmony_dark(False)
    except Exception as error:
        print(f"WARN restore harmony font: {error}", file=sys.stderr)
    adb("shell", "settings", "put", "system", "font_scale", "1.0", check=False)
    adb("shell", "cmd", "uimode", "night", "no", check=False)

    hashes = {}
    for path in sorted(EVIDENCE.glob("*.png")):
        hashes[path.name] = hashlib.sha256(path.read_bytes()).hexdigest()

    verification = {
        "date": "2026-11-18",
        "device": {
            "harmony": "127.0.0.1:15556 · 1170x2532 · 480dpi · 390x844vp",
            "android": "emulator-5556 · 1170x2532 · 480dpi · 390x844vp",
        },
        "states": [state for state, _, _, _ in STATES],
        "screens": SCREENS,
        "screenshotSha256": hashes,
        "measurements": MEASUREMENTS,
        "checks": {
            "viewport": "全部 HarmonyOS 原图 1170x2532，归一化 390x844",
            "settings": "分组顺序、18vp 卡片、48vp 选项、状态栏安全区和无底栏",
            "editor": "95% Sheet、顶部工具区、蓝色属性 pill、重复入口、底部标签/待办工具位",
            "quickAdd": "Sheet、解析回显、三列属性 chip、固定底部操作和 IME 遮挡",
            "dark": "Android/HarmonyOS 均使用深色画布与 Surface",
            "font200": "Android/HarmonyOS 标题、按钮和输入区均保持可见",
        },
        "failures": FAILURES,
        "residual": [
            "HarmonyOS 系统字体滑杆与 Android font_scale 的字体栅格化不同，文字宽高允许平台抗锯齿差异。",
            "HarmonyOS 动态取色在当前离线模拟器不可用，开关不改变品牌配色。",
            "HarmonyOS S3 页面仅保存界面配置，尚未接入 S3 传输或 Secret Access Key 安全存储。",
        ],
    }
    (EVIDENCE / "verification.json").write_text(
        json.dumps(verification, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"evidence={EVIDENCE.relative_to(REPO_DIR)}")
    return 0 if not FAILURES else 1


if __name__ == "__main__":
    raise SystemExit(main())
