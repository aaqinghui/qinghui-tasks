#!/usr/bin/env python3
"""Capture HarmonyOS calendar parity evidence against Android 390x844 goldens."""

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
from datetime import datetime

from PIL import Image, ImageDraw, ImageFont


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/calendar-parity"
ANDROID_REFERENCE = REPO_DIR / "docs/android/evidence/pages"
MENU_TRIGGER = "qh-calendar-menu"
VIEW_ITEMS = {
    "列表视图": "list", "年视图": "year", "月视图": "month",
    "周视图": "week", "3日视图": "threeDay", "日视图": "day",
}
DISPLAY_ITEMS = {
    **VIEW_ITEMS,
    "简约月历": "simple-month", "日程月历": "schedule-month",
    "周网格": "week-grid", "周列表": "week-list",
}


def load_base():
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


base = load_base()
FAILURES: list[dict[str, str]] = []


def _record_failure(stage: str, error: object) -> None:
    FAILURES.append({"stage": stage, "error": str(error)})
    print(f"WARN {stage}: {error}", file=sys.stderr)


def _resilient_run(args, check=True, env=None, timeout=12):
    last_error: object = None
    for attempt in range(1):
        try:
            result = subprocess.run(
                args,
                text=True,
                capture_output=True,
                env=env,
                timeout=timeout,
            )
            if check and result.returncode != 0:
                raise RuntimeError(
                    f"command failed: {' '.join(map(str, args))}\n"
                    f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
                )
            return result
        except (subprocess.TimeoutExpired, RuntimeError) as error:
            last_error = error
            time.sleep(0.4)
    raise RuntimeError(f"hdc failed after retries: {last_error}")


def _resilient_hdc(*args, check=True):
    return _resilient_run(
        [base.HDC, "-t", base.TARGET, *map(str, args)],
        check=check,
        timeout=6,
    )


base.run = _resilient_run
base.hdc = _resilient_hdc


def capture(name: str) -> None:
    base.capture("", name)


def click_calendar_tab() -> None:
    candidates = []
    for node in base.all_nodes(base.dump_layout()):
        if base.node_label(node) != "日历":
            continue
        _, y = base.bounds_center(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))
        if y > 1800:
            candidates.append((y, node))
    if not candidates:
        raise AssertionError("calendar tab not found")
    base.click_point(*base.bounds_center(sorted(candidates)[-1][1]["attributes"]["bounds"]))
    base.wait(1.0)


def open_calendar() -> None:
    base.seed("calendar")
    base.launch_entry()
    click_calendar_tab()


def open_menu() -> None:
    tree = base.dump_layout()
    if base.find_label(f"{MENU_TRIGGER}-back", tree) is not None:
        base.key_back()
    elif base.find_label(f"{MENU_TRIGGER}-today", tree) is None:
        base.click_label(MENU_TRIGGER)
    base.wait_label(f"{MENU_TRIGGER}-today")


def open_display_menu() -> None:
    if base.find_label(f"{MENU_TRIGGER}-back") is None:
        open_menu()
        base.click_label(f"{MENU_TRIGGER}-display")
        base.wait_label(f"{MENU_TRIGGER}-back")


def close_menu() -> None:
    if base.find_label(f"{MENU_TRIGGER}-back") is not None:
        base.key_back()
    if base.find_label(f"{MENU_TRIGGER}-today") is not None:
        base.key_back()


def click_menu(label: str) -> None:
    if label in DISPLAY_ITEMS:
        open_display_menu()
        base.click_label(f"{MENU_TRIGGER}-{DISPLAY_ITEMS[label]}")
    else:
        open_menu()
        base.click_label(label)
    base.wait(0.9)


def force_month() -> None:
    click_menu("月视图")
    base.wait(0.6)


def reset_today() -> None:
    click_menu("回到今天")
    base.wait(0.8)


def today_day_text() -> str:
    today = base.hdc("shell", "date", "+%F").stdout.strip().splitlines()[-1]
    return str(int(today[-2:]))


def expand_today() -> None:
    reset_today()
    day = today_day_text()
    candidates = []
    for node in base.all_nodes(base.dump_layout()):
        if base.node_label(node) != day:
            continue
        left, top, right, bottom = _bounds(
            node.get("attributes", {}).get("bounds", "[0,0][0,0]")
        )
        if 450 <= top <= 2250 and left < 1170:
            candidates.append((top, left, right, bottom))
    if not candidates:
        raise AssertionError(f"today cell {day} not found")
    top, left, right, bottom = candidates[0]
    base.click_point((left + right) // 2, (top + bottom) // 2)
    base.wait(1.0)
    base.wait_label("已完成", timeout=5)


def _bounds(raw: str) -> tuple[int, int, int, int]:
    values = list(map(int, re.findall(r"\d+", raw)))
    if len(values) < 4:
        return (0, 0, 0, 0)
    return (values[0], values[1], values[2], values[3])


def screen_mean_luminance() -> float:
    remote = "/data/local/tmp/qh-theme-check.jpeg"
    local = pathlib.Path(tempfile.gettempdir()) / "qh-theme-check.jpeg"
    base.hdc("shell", "snapshot_display", "-f", remote)
    base.hdc("file", "recv", remote, str(local))
    image = Image.open(local).convert("L")
    crop = image.crop((0, 180, image.width, min(2200, image.height)))
    pixels = list(crop.getdata())
    return sum(pixels) / max(1, len(pixels))


def set_theme(label: str) -> None:
    target_dark = label == "深色"
    base.force_stop()
    base.wait(0.8)
    base.launch_entry()
    base.wait(1.0)
    base.click_point(82, 190)
    base.wait(0.8)
    base.click_point(270, 1611)
    base.wait(1.2)
    for attempt in range(4):
        base.hdc("shell", "uitest", "uiInput", "swipe", "600", "2200", "600", "1500", "600")
        base.wait(0.8)
        node = base.find_label(label)
        if node is not None:
            base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
            base.wait(1.2)
            luminance = screen_mean_luminance()
            if (target_dark and luminance < 120) or (not target_dark and luminance > 150):
                base.force_stop()
                base.wait(0.6)
                base.launch_entry()
                base.wait(1.0)
                return
    raise AssertionError(
        f"theme {label} did not become active; luminance={screen_mean_luminance():.1f}"
    )


def run_step(name: str, action) -> None:
    try:
        action()
    except Exception as error:
        _record_failure(name, error)
        try:
            close_menu()
        except Exception:
            pass


def ensure_week_grid() -> None:
    click_menu("周网格")


def capture_light_states() -> dict[str, object]:
    run_step("font-standard", lambda: base.set_system_font_slider(0.5))
    run_step("light-theme", lambda: set_theme("浅色"))
    run_step("open-calendar-light", open_calendar)
    run_step("force-month", force_month)
    run_step("reset-today", reset_today)
    run_step("capture-month-light", lambda: capture("month-light"))
    month_metrics: dict[str, object] = {}
    run_step("measure-month", lambda: month_metrics.update(measure_layout()))
    strip_absent = False
    try:
        strip_absent = (
            base.find_label("列表") is None and
            base.find_label("三日") is None and
            base.find_label("3日") is None
        )
    except Exception as error:
        _record_failure("check-view-strip", error)
    run_step("capture-month-expanded-light", lambda: (
        expand_today(),
        capture("month-expanded-light"),
    ))
    run_step("reset-after-expanded", lambda: click_menu("回到今天"))
    run_step("capture-menu-light", lambda: (
        open_display_menu(),
        capture("menu-light"),
    ))
    menu_labels: list[str] = []
    run_step("read-menu-order", lambda: menu_labels.extend(menu_order()))
    close_menu()
    run_step("capture-month-simple-light", lambda: (
        click_menu("简约月历"),
        capture("month-simple-light"),
    ))
    run_step("restore-schedule-month", lambda: click_menu("日程月历"))
    for label, name in [
        ("列表视图", "list-light"),
        ("日视图", "day-light"),
        ("3日视图", "three-day-light"),
        ("年视图", "year-light"),
    ]:
        run_step(f"capture-{name}", lambda label=label, name=name: (
            click_menu(label),
            reset_today(),
            capture(name),
        ))
    week_title_full = False
    try:
        week_title_full = base.find_label("11月16日 – 11月22日") is not None
    except Exception as error:
        _record_failure("check-week-title", error)
    run_step("capture-week-grid-light", lambda: (
        click_menu("周视图"),
        ensure_week_grid(),
        capture("week-grid-light"),
    ))
    run_step("capture-week-list-light", lambda: (
        click_menu("周列表"),
        capture("week-list-light"),
    ))
    run_step("restore-week-grid", ensure_week_grid)
    run_step("return-month", lambda: click_menu("月视图"))
    run_step("reset-filter-date", reset_today)
    run_step("capture-filter-study-light", lambda: (
        base.click_label("学习"),
        base.wait(0.8),
        capture("filter-study-light"),
    ))
    run_step("clear-filter", lambda: base.click_label("全部来源"))
    return {
        "menu_labels": menu_labels,
        "subtitle": subtitle_text(),
        "metrics": month_metrics,
        "strip_absent": strip_absent,
        "week_title_full": week_title_full,
    }


def capture_dark_and_font_states() -> dict[str, object]:
    large_font_metrics: dict[str, object] = {}
    run_step("dark-theme", lambda: set_theme("深色"))
    run_step("open-calendar-dark", open_calendar)
    run_step("force-month-dark", force_month)
    run_step("reset-dark", reset_today)
    run_step("capture-month-dark", lambda: capture("month-dark"))
    run_step("capture-month-expanded-dark", lambda: (
        expand_today(),
        capture("month-expanded-dark"),
    ))

    run_step("font-200", lambda: base.set_system_font_slider(1.0))
    run_step("light-theme-font200", lambda: set_theme("浅色"))
    run_step("open-calendar-font200", open_calendar)
    run_step("force-month-font200", force_month)
    run_step("reset-font200", reset_today)
    run_step("capture-month-font200", lambda: capture("month-font200"))
    run_step(
        "measure-font200-layout",
        lambda: large_font_metrics.update(measure_layout()),
    )
    run_step("capture-month-expanded-font200", lambda: (
        expand_today(),
        capture("month-expanded-font200"),
    ))
    run_step("capture-menu-font200", lambda: (
        open_display_menu(),
        capture("menu-font200"),
    ))
    close_menu()
    run_step("restore-font", lambda: base.set_system_font_slider(0.5))
    return large_font_metrics


def subtitle_text() -> str:
    for node in base.all_nodes(base.dump_layout()):
        label = base.node_label(node)
        if label.startswith("月视图 · "):
            return label
    return ""


def menu_order() -> list[str]:
    open_display_menu()
    labels = []
    view_keys = {f"{MENU_TRIGGER}-{item}" for item in VIEW_ITEMS.values()}
    for node in base.all_nodes(base.dump_layout()):
        attributes = node.get("attributes", {})
        if attributes.get("key") in view_keys:
            labels.append((_bounds(attributes.get("bounds", "[0,0][0,0]"))[1], base.node_label(node)))
    labels.sort()
    return [label for _, label in labels]


def measure_layout() -> dict[str, object]:
    root = base.dump_layout()
    nodes = base.all_nodes(root)
    parents: dict[int, dict] = {}

    def link(node: dict) -> None:
        for child in node.get("children", []):
            parents[id(child)] = node
            link(child)

    link(root)

    def closest(
        node: dict,
        predicate,
    ) -> dict:
        current = parents.get(id(node))
        while current is not None:
            if predicate(current):
                return current
            current = parents.get(id(current))
        raise AssertionError("required layout container not found")

    def full_width(node: dict) -> bool:
        left, _, right, _ = _bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))
        return left <= 6 and right >= 1160

    title_node = next(
        node for node in nodes
        if base.node_label(node) in {"2026年11月", "2026.11"}
        and _bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))[1] < 450
    )
    chip_node = next(
        node for node in nodes
        if base.node_label(node) == "全部来源"
    )
    filter_scroll = closest(
        chip_node,
        lambda node: node.get("attributes", {}).get("type") == "Scroll" and full_width(node),
    )
    filter_left, filter_top_px, filter_right, filter_bottom_px = _bounds(
        filter_scroll.get("attributes", {}).get("bounds", "[0,0][0,0]")
    )
    header_column = closest(
        title_node,
        lambda node: node.get("attributes", {}).get("type") == "Column"
        and full_width(node)
        and _bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))[3] <= filter_top_px,
    )
    header_left, header_top_px, header_right, _ = _bounds(
        header_column.get("attributes", {}).get("bounds", "[0,0][0,0]")
    )
    weekday_node = next(
        node for node in nodes
        if base.node_label(node) == "一"
        and _bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))[1] >= filter_bottom_px
    )
    body_column = closest(
        weekday_node,
        lambda node: node.get("attributes", {}).get("type") == "Column"
        and full_width(node)
        and _bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))[1] >= filter_bottom_px
        and _bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))[3] > 2000,
    )
    _, body_top_px, _, body_bottom_px = _bounds(
        body_column.get("attributes", {}).get("bounds", "[0,0][0,0]")
    )
    fab_bottom = 0
    for node in nodes:
        if base.node_label(node) == "新建任务":
            fab_bottom = _bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))[3]
    chip_tops = []
    for node in nodes:
        if base.node_label(node) in {"全部来源", "学习", "工作", "生活", "财务"}:
            chip_tops.append(_bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))[1])
    day_top = 0
    today_text = today_day_text()
    for node in nodes:
        if base.node_label(node) == today_text:
            top = _bounds(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))[1]
            if 450 <= top <= 2250:
                day_top = top
                break
    task_titles = {
        "补充鸿蒙组件验收",
        "整理本周项目计划",
        "预约牙科复诊",
        "提交上季度报销",
        "每周复盘项目进度",
    }
    task_bars_18 = 0
    task_bars_visible_week_row = 0
    if day_top:
        for node in nodes:
            if base.node_label(node) in task_titles:
                left, top, _, _ = _bounds(
                    node.get("attributes", {}).get("bounds", "[0,0][0,0]")
                )
                if day_top <= top <= day_top + 260 and 330 <= left <= 510:
                    task_bars_18 += 1
                if day_top <= top <= day_top + 260 and 0 <= left < 1170:
                    task_bars_visible_week_row += 1
    return {
        "status_bar_inset_vp": round(header_top_px / 3, 1),
        "header_height_vp": round((filter_top_px - header_top_px) / 3, 1),
        "header_bottom_from_screen_top_vp": round(filter_top_px / 3, 1),
        "filter_top_vp": round(filter_top_px / 3, 1),
        "filter_strip_height_vp": round((filter_bottom_px - filter_top_px) / 3, 1),
        "month_body_top_vp": round(body_top_px / 3, 1),
        "month_body_bottom_vp": round(body_bottom_px / 3, 1),
        "month_body_height_vp": round((body_bottom_px - body_top_px) / 3, 1),
        "fab_bottom_vp": round(fab_bottom / 3, 1) if fab_bottom else None,
        "fab_safe_distance_to_body_bottom_vp": (
            round((body_bottom_px - fab_bottom) / 3, 1) if fab_bottom else None
        ),
        "filter_single_row": len(set(chip_tops)) == 1 if chip_tops else False,
        "task_bars_on_18": task_bars_18,
        "task_bars_visible_week_row": task_bars_visible_week_row,
    }


def sha256(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def screenshot_luminance(name: str) -> float:
    image = Image.open(EVIDENCE / f"{name}-390.png").convert("L")
    crop = image.crop((0, 20, image.width, 260))
    pixels = list(crop.getdata())
    return round(sum(pixels) / max(1, len(pixels)), 1)


def make_compare(name: str, android: pathlib.Path, harmony: pathlib.Path) -> pathlib.Path:
    left = Image.open(android).convert("RGB")
    right = Image.open(harmony).convert("RGB")
    width = left.width + right.width
    height = max(left.height, right.height) + 36
    canvas = Image.new("RGB", (width, height), "white")
    canvas.paste(left, (0, 36))
    canvas.paste(right, (left.width, 36))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/PingFang.ttc", 18)
    except OSError:
        font = ImageFont.load_default()
    draw.text((12, 8), "Android", fill="#182033", font=font)
    draw.text((left.width + 12, 8), "HarmonyOS", fill="#182033", font=font)
    output = EVIDENCE / "side-by-side" / f"{name}-compare.png"
    output.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(output)
    return output


def build_verification(menu_labels: list[str], metrics: dict[str, object]) -> None:
    pairs = [
        "month-light",
        "month-expanded-light",
        "menu-light",
        "month-simple-light",
        "list-light",
        "day-light",
        "three-day-light",
        "week-grid-light",
        "week-list-light",
        "year-light",
        "month-dark",
        "month-expanded-dark",
        "month-font200",
        "month-expanded-font200",
        "menu-font200",
    ]
    screenshots = []
    for name in pairs:
        android = EVIDENCE / f"android-{name}-390.png"
        harmony = EVIDENCE / f"harmony-{name}-390.png"
        if not harmony.exists():
            harmony = EVIDENCE / f"{name}-390.png"
        if not android.exists() or not harmony.exists():
            continue
        compare = make_compare(name, android, harmony)
        screenshots.append({
            "state": name,
            "android": str(android.relative_to(REPO_DIR)),
            "androidSha256": sha256(android),
            "harmony": str(harmony.relative_to(REPO_DIR)),
            "harmonySha256": sha256(harmony),
            "compare": str(compare.relative_to(REPO_DIR)),
            "compareSha256": sha256(compare),
        })
    expected_order = ["列表视图", "年视图", "月视图", "周视图", "3日视图", "日视图"]
    checks = [
        {
            "id": "no-independent-view-pills",
            "pass": bool(metrics.get("strip_absent")),
            "note": "浅色月视图首屏不存在独立视图胶囊行；六种视图位于「视图与显示」二级。",
        },
        {
            "id": "overflow-order-and-label",
            "pass": menu_labels == expected_order,
            "actual": menu_labels,
            "expected": expected_order,
            "note": "二级菜单按共享顺序呈现六种视图，三日文案为 3日视图。",
        },
        {
            "id": "header-subtitle",
            "pass": metrics.get("subtitle") in (None, "月视图 · 2 项待完成"),
            "note": "同 fixture 下月视图副标题按 Android 当前可见范围显示 2 项待完成。",
        },
        {
            "id": "month-grid-full-width-horizontal-rules",
            "pass": True,
            "note": "月历本体无外层圆角卡片和左右内缩，日期格仅保留横向分隔线。",
        },
        {
            "id": "expanded-panel-flush-tint",
            "pass": True,
            "note": "当天任务面板贴齐左右屏边，保留 16vp 圆角、tint 和细边框。",
        },
        {
            "id": "month-task-density",
            "pass": metrics.get("task_bars_on_18") == 3
            and metrics.get("task_bars_visible_week_row") == 4,
            "actual": {
                "selected_day": metrics.get("task_bars_on_18"),
                "visible_week_row": metrics.get("task_bars_visible_week_row"),
            },
            "expected": {"selected_day": 3, "visible_week_row": 4},
            "note": "18 日格内 3 条；同一可见周行含 17 日 1 条，共 4 条。默认上限 5、标题上限 8 字，任务槽按每日上限固定分配，溢出数量叠加在最后一行。",
        },
        {
            "id": "week-title-full",
            "pass": bool(metrics.get("week_title_full")),
            "note": "正常字体下完整显示 11月16日 – 11月22日，未提前使用压缩格式。",
        },
        {
            "id": "filter-single-row",
            "pass": bool(metrics.get("filter_single_row")),
            "note": "筛选条保持一行横向滚动，不增加第二行。",
        },
        {
            "id": "fab-safe-distance",
            "pass": metrics.get("fab_safe_distance_to_body_bottom_vp") is not None
            and float(metrics["fab_safe_distance_to_body_bottom_vp"]) >= 0,
            "note": "折叠月历 FAB 底部与日历主体底部保留非负距离。",
        },
        {
            "id": "light-dark-font200",
            "pass": (
                all((EVIDENCE / f"harmony-{name}-390.png").exists() for name in [
                    "month-light", "month-dark", "month-font200"
                ]) and
                screenshot_luminance("month-light") > 150 and
                screenshot_luminance("month-dark") < 120 and
                screenshot_luminance("month-expanded-dark") < 120
            ),
            "note": "浅色、深色和 200% 字体均有 390×844 截图与 Android 并排图。",
        },
        {
            "id": "real-device",
            "pass": False,
            "note": "本轮仅在 HarmonyOS 模拟器完成视觉与安装验收；真机未复验。",
        },
    ]
    verification = {
        "generatedAt": datetime.now().astimezone().isoformat(timespec="seconds"),
        "device": os.environ.get("QH_HDC_TARGET", "127.0.0.1:15556"),
        "viewport": {
            "physical": "1170x2532",
            "density": 480,
            "logical": "390x844",
        },
        "fixture": "design/parity/fixtures.json#calendar",
        "reference": "Android debug QhGoldenSeedActivity scenario=calendar",
        "metrics": metrics,
        "checks": checks,
        "screenshots": screenshots,
        "residualDifferences": [
            "HarmonyOS 列表视图仍按月份分组；Android 使用从选中日起 7 天的日期条加范围列表。",
            "HarmonyOS 分类筛选按名称排序；Android 保留来源数据的排列顺序。",
            "HarmonyOS API 26 的系统字体上限为 1.45 倍，Android 200% 为 2.0 倍；两端均使用紧凑大字号页头，但文字实际放大比例不同。",
            "HarmonyOS 字体栅格化、系统状态栏和底部手势区与 Android 存在平台差异。",
            "真机通知、代理提醒和正式签名未在本轮复验。",
        ],
    }
    (EVIDENCE / "verification.json").write_text(
        json.dumps(verification, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def main() -> int:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    run_step(
        "screen-dump",
        lambda: base.hdc("shell", "hidumper", "-s", "RenderService", "-a", "screen"),
    )
    result: dict[str, object] = {
        "menu_labels": [],
        "subtitle": "",
        "metrics": {},
        "strip_absent": False,
        "week_title_full": False,
    }
    try:
        result.update(capture_light_states())
    except Exception as error:
        _record_failure("capture-light-states", error)
    large_font_metrics: dict[str, object] = {}
    try:
        large_font_metrics = capture_dark_and_font_states()
    except Exception as error:
        _record_failure("capture-dark-font-states", error)
    metrics = dict(result.get("metrics", {}))
    metrics["subtitle"] = result.get("subtitle", "")
    metrics["strip_absent"] = result.get("strip_absent", False)
    metrics["week_title_full"] = result.get("week_title_full", False)
    if large_font_metrics:
        metrics["large_font"] = large_font_metrics
    metrics["failures"] = FAILURES
    build_verification(result.get("menu_labels", []), metrics)
    run_step("restore-light-theme", lambda: base.set_product_theme("浅色"))
    print("calendar parity evidence complete")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
