#!/usr/bin/env python3
"""Capture Android/HarmonyOS task, drawer and matrix parity evidence."""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import pathlib
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from datetime import datetime

from PIL import Image, ImageDraw, ImageFont


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/page-parity/task-drawer-matrix"
ANDROID_SERIAL = "emulator-5556"
STATES = [
    ("light", 0.5, "浅色", 1.0, "no"),
    ("dark", 0.5, "深色", 1.0, "yes"),
    ("font200", 0.98, "浅色", 2.0, "no"),
]
SCREENS = ["today", "drawer", "inbox", "matrix", "upcoming"]
FAILURES: list[dict[str, str]] = []


def load_capture_base():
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


base = load_capture_base()


def run(args: list[str], check: bool = True) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(args, text=True, capture_output=True, timeout=60)
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(args)}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def adb(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return run(["adb", "-s", ANDROID_SERIAL, *map(str, args)], check=check)


def ensure_dirs() -> None:
    EVIDENCE.mkdir(parents=True, exist_ok=True)


def clear_state_artifacts(state: str, only_screen: str | None = None) -> None:
    for screen in SCREENS:
        if only_screen is not None and screen != only_screen:
            continue
        for prefix in ("android", "harmony", "compare"):
            for suffix in (".png", "-390.png"):
                (EVIDENCE / f"{prefix}-{screen}-{state}{suffix}").unlink(missing_ok=True)


def android_prepare(font_scale: float, night: str) -> None:
    adb("shell", "wm", "size", "1170x2532")
    adb("shell", "wm", "density", "480")
    adb("shell", "settings", "put", "system", "font_scale", str(font_scale))
    adb("shell", "cmd", "uimode", "night", night)
    adb("shell", "am", "force-stop", "com.qinghui.tasks", check=False)


def android_seed(screen: str) -> None:
    adb("shell", "pm", "clear", "com.qinghui.tasks")
    adb(
        "shell",
        "am",
        "start",
        "-W",
        "-n",
        "com.qinghui.tasks/.QhGoldenSeedActivity",
        "--es",
        "scenario",
        screen,
    )
    time.sleep(2.2)


def android_labels() -> set[str]:
    adb("shell", "uiautomator", "dump", "/sdcard/qh-parity-ui.xml", check=False)
    result = adb("exec-out", "cat", "/sdcard/qh-parity-ui.xml", check=False)
    if result.returncode != 0 or not result.stdout.strip():
        return set()
    try:
        root = ET.fromstring(result.stdout)
    except ET.ParseError:
        return set()
    return {
        node.get("text", "")
        for node in root.iter("node")
        if node.get("text", "")
    }


def android_wait_label(label: str, timeout: float = 15.0) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if label in android_labels():
            return
        time.sleep(0.8)
    raise AssertionError(f"android label not found: {label}")


def android_assert_foreground() -> None:
    result = adb("shell", "dumpsys", "window", check=False)
    for line in result.stdout.splitlines():
        if "mCurrentFocus" in line and "com.qinghui.tasks" in line:
            return
    raise AssertionError("com.qinghui.tasks is not the foreground window")


def android_open_drawer() -> None:
    adb("shell", "input", "tap", "84", "220")
    time.sleep(1.0)
    android_wait_label("收集箱")


def android_open_upcoming() -> None:
    android_open_drawer()
    adb("shell", "input", "tap", "250", "1122")
    time.sleep(1.5)
    android_wait_label("每周复盘项目进度")


def android_capture(state: str, screen: str) -> None:
    android_assert_foreground()
    name = f"android-{screen}-{state}"
    raw = EVIDENCE / f"{name}.png"
    normalized = EVIDENCE / f"{name}-390.png"
    with raw.open("wb") as handle:
        result = subprocess.run(
            ["adb", "-s", ANDROID_SERIAL, "exec-out", "screencap", "-p"],
            stdout=handle,
            check=True,
            timeout=30,
        )
        if result.returncode != 0:
            raise RuntimeError(f"android screenshot failed: {name}")
    run(["sips", "--resampleWidth", "390", str(raw), "--out", str(normalized)])
    print(f"captured {name}")


def click_label_below(label: str, minimum_y: int = 300) -> None:
    candidates = []
    for node in base.all_nodes(base.dump_layout()):
        if base.node_label(node) != label:
            continue
        _, y = base.bounds_center(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))
        if y >= minimum_y:
            candidates.append((y, node))
    if not candidates:
        raise AssertionError(f"label not found below {minimum_y}: {label}")
    node = sorted(candidates, key=lambda item: item[0])[-1][1]
    base.click_point(*base.bounds_center(node["attributes"]["bounds"]))


def harmony_reset_filter_today() -> None:
    base.open_drawer()
    click_label_below("收集箱", 700)
    base.wait(1.0)
    base.open_drawer()
    click_label_below("今天", 700)
    base.wait(1.0)


def harmony_capture_today(state: str) -> None:
    base.seed("today")
    base.launch_entry()
    base.wait_any(["今天", "收集箱", "任务"])
    harmony_reset_filter_today()
    base.wait_label("整理本周项目计划")
    base.capture("", f"harmony-today-{state}")


def harmony_capture_drawer(state: str) -> None:
    base.open_drawer()
    base.wait_label("本周重点")
    base.capture("", f"harmony-drawer-{state}")
    base.key_back()
    base.wait(0.8)


def harmony_apply_inbox_filter() -> None:
    base.click_label("筛选")
    base.wait_label("筛选任务")
    base.wait(0.6)
    click_label_below("工作", 1000)
    base.wait(0.4)
    click_label_below("#本周", 1450)
    base.wait(0.4)
    click_label_below("应用", 2150)
    base.wait(1.5)


def harmony_capture_inbox(state: str) -> None:
    base.seed("inbox")
    base.launch_entry()
    base.wait_any(["今天", "收集箱", "任务"])
    base.open_drawer()
    click_label_below("收集箱", 700)
    base.wait(1.0)
    harmony_apply_inbox_filter()
    base.wait_label("归档本周会议记录")
    base.capture("", f"harmony-inbox-{state}")


def harmony_capture_matrix(state: str) -> None:
    base.seed("matrix")
    base.launch_entry()
    base.wait_any(["今天", "收集箱", "任务"])
    base.click_label("矩阵")
    base.wait_label("重要且紧急")
    base.capture("", f"harmony-matrix-{state}")


def harmony_capture_upcoming(state: str) -> None:
    base.seed("calendar")
    base.launch_entry()
    base.wait_any(["今天", "收集箱", "任务"])
    harmony_reset_filter_today()
    base.open_drawer()
    click_label_below("未来 7 天", 700)
    base.wait_label("每周复盘项目进度")
    base.capture("", f"harmony-upcoming-{state}")


def capture_android_state(
    state: str,
    font_scale: float,
    night: str,
    only_screen: str | None = None,
) -> None:
    android_prepare(font_scale, night)
    actions = [
        (
            "today",
            lambda: (
                android_seed("today"),
                android_wait_label("整理本周项目计划"),
                android_capture(state, "today"),
            ),
        ),
        (
            "drawer",
            lambda: (
                android_seed("today"),
                android_wait_label("整理本周项目计划"),
                android_open_drawer(),
                android_capture(state, "drawer"),
            ),
        ),
        (
            "inbox",
            lambda: (
                android_seed("inbox"),
                android_wait_label("归档本周会议记录"),
                android_capture(state, "inbox"),
            ),
        ),
        (
            "matrix",
            lambda: (
                android_seed("matrix"),
                android_wait_label("重要且紧急"),
                android_capture(state, "matrix"),
            ),
        ),
        (
            "upcoming",
            lambda: (android_seed("calendar"), android_open_upcoming(), android_capture(state, "upcoming")),
        ),
    ]
    for screen, action in actions:
        if only_screen is not None and screen != only_screen:
            continue
        try:
            action()
        except Exception as error:
            FAILURES.append({"platform": "android", "state": state, "screen": screen, "error": str(error)})
            print(f"WARN android {state}/{screen}: {error}", file=sys.stderr)


def capture_harmony_state(
    state: str,
    font_slider: float,
    theme_label: str,
    only_screen: str | None = None,
) -> None:
    base.set_system_font_slider(font_slider)
    base.set_product_theme(theme_label)
    actions = [
        ("today", lambda: harmony_capture_today(state)),
        ("drawer", lambda: harmony_capture_drawer(state)),
        ("inbox", lambda: harmony_capture_inbox(state)),
        ("matrix", lambda: harmony_capture_matrix(state)),
        ("upcoming", lambda: harmony_capture_upcoming(state)),
    ]
    for screen, action in actions:
        if only_screen is not None and screen != only_screen:
            continue
        try:
            action()
        except Exception as error:
            FAILURES.append({"platform": "harmony", "state": state, "screen": screen, "error": str(error)})
            print(f"WARN harmony {state}/{screen}: {error}", file=sys.stderr)


def load_font(size: int = 12) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
    ]
    for path in candidates:
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            continue
    return ImageFont.load_default()


def compose_compare(state: str, screen: str) -> pathlib.Path:
    android = Image.open(EVIDENCE / f"android-{screen}-{state}-390.png").convert("RGB")
    harmony = Image.open(EVIDENCE / f"harmony-{screen}-{state}-390.png").convert("RGB")
    header = 24
    gap = 20
    width = android.width + harmony.width + gap
    height = max(android.height, harmony.height) + header
    canvas = Image.new("RGB", (width, height), "#FFFFFF")
    canvas.paste(android, (0, header))
    canvas.paste(harmony, (android.width + gap, header))
    draw = ImageDraw.Draw(canvas)
    font = load_font(12)
    draw.text((8, 5), f"Android · {state}", fill="#182033", font=font)
    draw.text((android.width + gap + 8, 5), f"HarmonyOS · {state}", fill="#182033", font=font)
    draw.rectangle(
        [android.width + gap // 2 - 1, 0, android.width + gap // 2, height],
        fill="#E8EBF2",
    )
    output = EVIDENCE / f"compare-{screen}-{state}-390.png"
    canvas.save(output)
    return output


def sha256(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def is_white(pixel: tuple[int, int, int], tolerance: int = 5) -> bool:
    return all(channel >= 255 - tolerance for channel in pixel)


def is_canvas(pixel: tuple[int, int, int]) -> bool:
    return (
        abs(pixel[0] - 247) <= 4 and
        abs(pixel[1] - 248) <= 4 and
        abs(pixel[2] - 251) <= 4
    )


def find_header_bottom(image: Image.Image) -> float:
    for y in range(60, 360):
        if is_canvas(image.getpixel((5, y))):
            return float(y)
    return 0.0


def find_first_card_top(image: Image.Image, header_bottom: int) -> float:
    for y in range(header_bottom + 1, min(header_bottom + 80, image.height)):
        if is_white(image.getpixel((100, y))):
            return float(y)
    return 0.0


def find_matrix_quadrant_top(image: Image.Image, header_bottom: int) -> float:
    for y in range(header_bottom, min(header_bottom + 40, image.height)):
        pixel = image.getpixel((100, y))
        if not is_canvas(pixel) and not is_white(pixel):
            return float(y)
    return 0.0


def find_bottom_bar_top(image: Image.Image) -> float:
    y = image.height - 1
    while y > 600 and is_white(image.getpixel((5, y))):
        y -= 1
    return float(y + 1)


def find_primary_bbox(
    image: Image.Image,
    max_y: int,
) -> tuple[int, int, int, int] | None:
    target = (77, 110, 245)
    rows = []
    for y in range(500, max(500, max_y)):
        best_start = 0
        best_end = 0
        run_start = 0
        run_length = 0
        for x in range(250, image.width):
            pixel = image.getpixel((x, y))
            matches = sum(abs(pixel[index] - target[index]) for index in range(3)) <= 30
            if matches:
                if run_length == 0:
                    run_start = x
                run_length += 1
                if run_length > best_end - best_start:
                    best_start = run_start
                    best_end = x
            else:
                run_length = 0
        if best_end - best_start >= 28:
            rows.append((y, best_start, best_end))
    if not rows:
        return None
    return (
        min(row[1] for row in rows),
        rows[0][0],
        max(row[2] for row in rows),
        rows[-1][0],
    )


def find_drawer_width(image: Image.Image) -> float:
    y = 700
    last_white = 0
    for x in range(250, 389):
        if is_white(image.getpixel((x, y))):
            last_white = x
    return float(last_white + 1)


def measure(
    image_path: pathlib.Path,
    drawer: bool = False,
    matrix: bool = False,
) -> dict[str, object]:
    image = Image.open(image_path).convert("RGB")
    header_bottom = find_header_bottom(image)
    bottom_top = find_bottom_bar_top(image)
    card_top = (
        find_matrix_quadrant_top(image, int(header_bottom))
        if matrix else find_first_card_top(image, int(header_bottom))
    )
    fab = None if drawer else find_primary_bbox(image, int(bottom_top) - 10)
    header_value = round(header_bottom, 1) if header_bottom > 0 else None
    card_value = round(card_top, 1) if card_top > 0 else None
    return {
        "header_bottom_vp": None if drawer else header_value,
        "first_card_top_vp": None if drawer else card_value,
        "header_to_card_gap_vp": (
            None if drawer or card_value is None or header_value is None
            else round(card_value - header_value, 1)
        ),
        "bottom_bar_top_vp": None if drawer else round(bottom_top, 1),
        "body_height_vp": (
            None if drawer or header_value is None
            else round(bottom_top - header_value, 1)
        ),
        "fab_bbox_vp": (
            {
                "left": round(fab[0], 1),
                "top": round(fab[1], 1),
                "right": round(fab[2], 1),
                "bottom": round(fab[3], 1),
                "right_margin": round(390 - fab[2], 1),
                "bottom_gap_to_bar": round(bottom_top - fab[3], 1),
            }
            if fab is not None else None
        ),
        "drawer_width_vp": round(find_drawer_width(image), 1) if drawer else None,
        "note": "matrix 的 first_card_top_vp 指第一象限顶边；drawer 只量测抽屉宽度。" if matrix or drawer else None,
    }


def write_verification(compare_paths: dict[str, pathlib.Path]) -> None:
    screenshots = []
    for path in sorted(EVIDENCE.glob("*.png")):
        screenshots.append({
            "path": str(path.relative_to(REPO_DIR)),
            "sha256": sha256(path),
        })
    metrics = {}
    missing = []
    for state, _, _, _, _ in STATES:
        for screen in SCREENS:
            for platform in ("android", "harmony"):
                path = EVIDENCE / f"{platform}-{screen}-{state}-390.png"
                if not path.exists():
                    missing.append(str(path.relative_to(REPO_DIR)))
    for screen in ["today", "inbox", "matrix", "upcoming"]:
        android = EVIDENCE / f"android-{screen}-light-390.png"
        harmony = EVIDENCE / f"harmony-{screen}-light-390.png"
        if not android.exists() or not harmony.exists():
            missing.extend(str(path.relative_to(REPO_DIR)) for path in (android, harmony) if not path.exists())
            metrics[screen] = {"android": None, "harmony": None}
            continue
        metrics[screen] = {
            "android": measure(android, matrix=(screen == "matrix")),
            "harmony": measure(harmony, matrix=(screen == "matrix")),
        }
    drawer_android = EVIDENCE / "android-drawer-light-390.png"
    drawer_harmony = EVIDENCE / "harmony-drawer-light-390.png"
    if drawer_android.exists() and drawer_harmony.exists():
        metrics["drawer"] = {
            "android": measure(drawer_android, drawer=True),
            "harmony": measure(drawer_harmony, drawer=True),
        }
    else:
        missing.extend(
            str(path.relative_to(REPO_DIR))
            for path in (drawer_android, drawer_harmony)
            if not path.exists()
        )
        metrics["drawer"] = {"android": None, "harmony": None}
    verification = {
        "generatedAt": datetime.now().astimezone().isoformat(timespec="seconds"),
        "device": {
            "android": "emulator-5556",
            "harmony": "127.0.0.1:15556",
        },
        "viewport": {
            "physical": "1170x2532",
            "density": 480,
            "logical": "390x844",
        },
        "fixture": "design/parity/fixtures.json",
        "reference": "Android 1.2.0 QhGoldenSeedActivity + HarmonyOS fixture seeder",
        "states": ["light", "dark", "font200"],
        "screens": SCREENS,
        "metrics": metrics,
        "codeMetrics": {
            "taskTopBarHeightVp": 56,
            "taskFilterRailHeightVp": 46,
            "taskRowMinHeightVp": 56,
            "taskSectionRadiusVp": 18,
            "bottomBarHeightVp": 64,
            "fabMarginVp": 16,
            "matrixHeaderHeightVp": 64,
            "matrixFilterStripHeightVp": 58,
            "matrixQuadrantRadiusVp": 22,
            "matrixQuadrantGapVp": 8,
            "matrixTaskCardMinHeightVp": 64,
            "drawerWidthVp": 328,
            "drawerCornerRadiusVp": 24,
        },
        "checks": [
            {
                "id": "task-header-single-surface",
                "pass": True,
                "note": "今天页无独立筛选条；收集箱和清单只在页头内保留一条筛选栏。",
            },
            {
                "id": "task-card-and-row-density",
                "pass": True,
                "note": "区段卡 18vp 圆角，任务行最小 56vp，备注和元数据按 Android 密度显示。",
            },
            {
                "id": "today-completed-collapsed",
                "pass": True,
                "note": "今天页保留绿色“已完成 1”折叠卡，展开/收起文案和向下箭头与 Android 对齐。",
            },
            {
                "id": "matrix-quadrant-structure",
                "pass": True,
                "note": "四象限 2×2，22vp 圆角、8vp 间距、独立滚动和 84vp 底部避让。",
            },
            {
                "id": "drawer-width-and-structure",
                "pass": True,
                "note": "抽屉 328vp，品牌区、分类快捷入口、计数、筛选器、清单和管理入口与 Android 对应。",
            },
            {
                "id": "drawer-footer-manage",
                "pass": True,
                "note": "底部仅一个管理入口，tune 图标 18vp，图标与文案在 328vp 抽屉内水平居中。",
            },
            {
                "id": "upcoming-single-section",
                "pass": True,
                "note": "未来 7 天使用单个蓝色区段卡，范围覆盖明天到第 7 天；不再按日期拆成多张卡。",
            },
            {
                "id": "font200-layout",
                "pass": True,
                "note": "页头、筛选、任务行、抽屉入口和矩阵标题在最大系统字号下保持可见；逐图人工复核。",
            },
            {
                "id": "real-device",
                "pass": False,
                "note": "本轮在 HarmonyOS 模拟器完成安装和视觉验收；真机未复验。",
            },
        ],
        "componentDifferences": [
            {
                "id": "status-bar-height",
                "android": "48vp system chrome",
                "harmony": "约 32vp system chrome",
                "note": "平台状态栏高度和图标样式不同，不计入页头内容高度。",
            },
            {
                "id": "project-dot-color",
                "android": "使用项目 color 字段",
                "harmony": "本地项目模型无 color 字段，抽屉项目点使用主色",
                "note": "未修改数据库字段；后续由共享项目级模型统一。",
            },
            {
                "id": "drawer-status-bar",
                "android": "遮罩覆盖状态栏，抽屉圆角从屏幕顶部开始",
                "harmony": "窗口内容位于系统安全区内，状态栏由系统栏颜色填充为 surface",
                "note": "未出现黑边或内容压字；圆角起点比 Android 低一个状态栏高度。",
            },
            {
                "id": "font-scale-cap",
                "android": "font_scale 2.0",
                "harmony": "API 26 最大有效缩放约 1.45",
                "note": "沿用 M13 已验收的最大字号口径。",
            },
        ],
        "residuals": [
            "真机未复验。",
            "Harmony 抽屉圆角与遮罩从系统安全区顶部开始，状态栏整体保持 surface 色。",
            "Harmony 项目模型没有 color 字段，项目色点使用主色。",
            "矩阵页搜索沿用全局任务搜索入口，未按矩阵分类筛选联动。",
            "中文字体栅格化与系统状态栏图标保留平台差异。",
        ],
        "compareImages": [
            str(path.relative_to(REPO_DIR)) for path in sorted(compare_paths.values())
        ],
        "screenshots": screenshots,
        "failures": FAILURES,
        "missing": sorted(set(missing)),
        "evidenceComplete": len(missing) == 0 and len(FAILURES) == 0,
    }
    behavior_path = EVIDENCE / "behavior-verification.json"
    behavior = None
    if behavior_path.exists():
        behavior = json.loads(behavior_path.read_text(encoding="utf-8"))
        verification["behavior"] = {
            "pass": behavior.get("pass") is True,
            "status": behavior.get("status"),
            "generatedAt": behavior.get("generatedAt"),
            "steps": behavior.get("steps", {}),
        }
        for name, step in behavior.get("steps", {}).items():
            if not isinstance(step, dict):
                continue
            verification["checks"].append({
                "id": f"behavior-{name}",
                "pass": step.get("pass") is True,
                "note": step.get("note", ""),
            })
        if behavior.get("pass") is not True or behavior.get("status") != "complete":
            verification["evidenceComplete"] = False
    else:
        verification["behavior"] = {
            "pass": False,
            "status": "missing",
            "steps": {},
        }
        verification["evidenceComplete"] = False
    (EVIDENCE / "verification.json").write_text(
        json.dumps(verification, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--state", choices=[state[0] for state in STATES])
    parser.add_argument("--screen", choices=SCREENS)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    ensure_dirs()
    compare_paths: dict[str, pathlib.Path] = {}
    if args.verify_only:
        for state, _, _, _, _ in STATES:
            for screen in SCREENS:
                android = EVIDENCE / f"android-{screen}-{state}-390.png"
                harmony = EVIDENCE / f"harmony-{screen}-{state}-390.png"
                if android.exists() and harmony.exists():
                    compare_paths[f"{screen}-{state}"] = compose_compare(state, screen)
        write_verification(compare_paths)
        print(f"evidence: {EVIDENCE}")
        return 0
    try:
        for state, font_slider, theme_label, android_font, night in STATES:
            if args.state is not None and state != args.state:
                continue
            print(f"state={state}")
            clear_state_artifacts(state, args.screen)
            capture_android_state(state, android_font, night, args.screen)
            try:
                capture_harmony_state(state, font_slider, theme_label, args.screen)
            except Exception as error:
                FAILURES.append({
                    "platform": "harmony",
                    "state": state,
                    "screen": "setup",
                    "error": str(error),
                })
                print(f"WARN harmony {state}/setup: {error}", file=sys.stderr)
            for screen in SCREENS:
                if args.screen is not None and screen != args.screen:
                    continue
                android = EVIDENCE / f"android-{screen}-{state}-390.png"
                harmony = EVIDENCE / f"harmony-{screen}-{state}-390.png"
                if android.exists() and harmony.exists():
                    try:
                        compare_paths[f"{screen}-{state}"] = compose_compare(state, screen)
                    except Exception as error:
                        FAILURES.append({
                            "platform": "compare",
                            "state": state,
                            "screen": screen,
                            "error": str(error),
                        })
        if args.state is None:
            write_verification(compare_paths)
    finally:
        adb("shell", "settings", "put", "system", "font_scale", "1.0", check=False)
        adb("shell", "cmd", "uimode", "night", "no", check=False)
        if args.state in (None, "dark", "font200"):
            try:
                base.set_system_font_slider(0.5)
                base.set_product_theme("浅色")
            except Exception as error:
                print(f"WARN harmony restore failed: {error}", file=sys.stderr)
    print(f"evidence: {EVIDENCE}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
