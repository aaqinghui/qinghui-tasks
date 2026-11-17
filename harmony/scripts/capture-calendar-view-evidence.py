#!/usr/bin/env python3
"""Capture HarmonyOS M5 calendar-view evidence at 390x844."""

from __future__ import annotations

import importlib.util
import os
import pathlib
import subprocess
import sys
import time


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
REPO_DIR = SCRIPT_DIR.parent.parent
OUTPUT_DIR = REPO_DIR / "docs/harmony/evidence/calendar-views"


def load_base():
    spec = importlib.util.spec_from_file_location(
        "capture_m4b",
        SCRIPT_DIR / "capture-m4b-evidence.py",
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load capture-m4b-evidence.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.EVIDENCE = OUTPUT_DIR
    return module


base = load_base()


def capture(name: str) -> None:
    base.capture("", name)


def click_calendar_tab() -> None:
    nodes = base.all_nodes(base.dump_layout())
    candidates = []
    for node in nodes:
        if base.node_label(node) == "日历":
            _, y = base.bounds_center(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))
            if y > 1800:
                candidates.append((y, node))
    if not candidates:
        raise AssertionError("calendar tab not found")
    base.click_point(*base.bounds_center(sorted(candidates)[-1][1]["attributes"]["bounds"]))
    base.wait(1.0)


def open_calendar(seed_name: str = "calendar") -> None:
    base.seed(seed_name)
    base.launch_entry()
    click_calendar_tab()


def view_node(label: str) -> dict | None:
    for node in base.all_nodes(base.dump_layout()):
        if base.node_label(node) != label:
            continue
        bounds = node.get("attributes", {}).get("bounds", "[0,0][0,0]")
        _, y = base.bounds_center(bounds)
        if 260 <= y <= 520:
            return node
    return None


def click_view(label: str) -> None:
    for _ in range(4):
        node = view_node(label)
        if node is None:
            base.wait(0.3)
            continue
        x, y = base.bounds_center(node["attributes"]["bounds"])
        if 30 <= x <= 1140:
            base.click_point(x, y)
            base.wait(0.9)
            return
        base.hdc(
            "shell",
            "uitest",
            "uiInput",
            "fling",
            "1040",
            str(y),
            "160",
            str(y),
            "1000",
            "300",
        )
        base.wait(0.7)
    raise AssertionError(f"view mode not reachable: {label}")


def subtitle_text() -> str:
    for node in base.all_nodes(base.dump_layout()):
        label = base.node_label(node)
        if " · " not in label:
            continue
        _, y = base.bounds_center(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))
        if y < 360:
            return label
    return ""


def wait_subtitle(prefix: str) -> str:
    deadline = time.time() + 8
    while time.time() < deadline:
        value = subtitle_text()
        if value.startswith(prefix):
            return value
        base.wait(0.3)
    raise AssertionError(f"subtitle does not start with {prefix!r}: {subtitle_text()!r}")


def reset_today() -> None:
    node = base.find_label("今天")
    if node is not None:
        base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
        base.wait(0.7)


def ensure_month_style(style_label: str) -> None:
    node = base.find_label(style_label)
    if node is not None:
        base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
        base.wait(0.7)


def scroll_calendar_down(times: int = 1) -> None:
    for _ in range(times):
        base.hdc(
            "shell",
            "uitest",
            "uiInput",
            "fling",
            "600",
            "1900",
            "600",
            "900",
            "1100",
            "500",
        )
        base.wait(0.7)


def capture_normal_light() -> None:
    base.set_system_font_slider(0.5)
    base.set_product_theme("浅色")
    open_calendar()
    click_view("月")
    wait_subtitle("月 ·")
    ensure_month_style("日程")
    reset_today()
    capture("month-light")
    ensure_month_style("简约")
    capture("month-simple-light")
    ensure_month_style("日程")

    for label, prefix, name in [
        ("列表", "列表 ·", "list-light"),
        ("日", "日 ·", "day-light"),
        ("三日", "三日 ·", "three-day-light"),
        ("周", "周 ·", "week-light"),
        ("年", "年 ·", "year-light"),
    ]:
        click_view(label)
        wait_subtitle(prefix)
        reset_today()
        capture(name)

    click_view("年")
    wait_subtitle("年 ·")
    node = base.find_label("11月")
    if node is not None:
        base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
        base.wait(1.0)
        wait_subtitle("月 ·")
        capture("year-to-month-light")


def capture_cross_day() -> None:
    original_target = os.environ.get("QH_HDC_TARGET", "")
    env = os.environ.copy()
    env["QH_HDC_TARGET"] = base.TARGET
    base.run(
        [sys.executable, str(SCRIPT_DIR / "seed-calendar-cross-day.py")],
        env=env,
    )
    base.launch_entry()
    click_calendar_tab()
    click_view("周")
    wait_subtitle("周 ·")
    reset_today()
    capture("week-cross-day-light")
    click_view("列表")
    wait_subtitle("列表 ·")
    capture("list-cross-day-light")
    if original_target:
        os.environ["QH_HDC_TARGET"] = original_target


def capture_blank_slot() -> None:
    open_calendar()
    click_view("日")
    wait_subtitle("日 ·")
    reset_today()
    base.wait(1.5)
    opened = False
    for y in [2050, 2100, 2000]:
        base.click_point(600, y)
        if base.find_label("快速录入") is not None:
            opened = True
            break
        base.wait(0.4)
    if not opened:
        raise AssertionError("blank time slot did not open quick add")
    labels = [base.node_label(node) for node in base.all_nodes(base.dump_layout())]
    if "13:00" not in labels:
        print(f"warning: expected 13:00 chip, visible labels include {labels[-12:]}")
    capture("blank-slot-create-light")
    base.key_back()


def capture_dark() -> None:
    base.set_product_theme("深色")
    open_calendar()
    click_view("周")
    wait_subtitle("周 ·")
    reset_today()
    capture("week-dark")
    click_view("日")
    wait_subtitle("日 ·")
    reset_today()
    capture("day-dark")


def capture_empty() -> None:
    base.set_product_theme("浅色")
    open_calendar("settings")
    for label, prefix, name in [
        ("列表", "列表 ·", "list-empty-light"),
        ("月", "月 ·", "month-empty-light"),
        ("年", "年 ·", "year-empty-light"),
    ]:
        click_view(label)
        wait_subtitle(prefix)
        capture(name)


def capture_font_200() -> None:
    base.set_system_font_slider(1.0)
    base.set_product_theme("浅色")
    open_calendar()
    for label, prefix, name in [
        ("列表", "列表 ·", "list-font200"),
        ("日", "日 ·", "day-font200"),
        ("三日", "三日 ·", "three-day-font200"),
        ("周", "周 ·", "week-font200"),
        ("月", "月 ·", "month-font200"),
    ]:
        click_view(label)
        wait_subtitle(prefix)
        reset_today()
        capture(name)
    click_view("月")
    wait_subtitle("月 ·")
    ensure_month_style("简约")
    capture("month-simple-font200")
    click_view("年")
    wait_subtitle("年 ·")
    capture("year-font200-top")
    scroll_calendar_down()
    capture("year-font200-bottom")
    base.set_system_font_slider(0.5)


def verify_day_gesture() -> None:
    click_view("日")
    before = wait_subtitle("日 ·")
    base.hdc(
        "shell",
        "uitest",
        "uiInput",
        "fling",
        "1000",
        "1200",
        "150",
        "1200",
        "1000",
        "300",
    )
    base.wait(1.2)
    after = wait_subtitle("日 ·")
    if before == after:
        raise AssertionError(f"day swipe did not change page: {before}")
    print(f"day gesture OK: {before} -> {after}")


def main() -> int:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    base.hdc("shell", "hidumper", "-s", "RenderService", "-a", "screen")
    capture_normal_light()
    capture_cross_day()
    capture_blank_slot()
    capture_dark()
    capture_empty()
    capture_font_200()
    base.set_product_theme("浅色")
    open_calendar()
    verify_day_gesture()
    print("M5 calendar evidence complete")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
