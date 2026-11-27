#!/usr/bin/env python3
"""Verify HarmonyOS calendar view switching, gestures, filters and persistence."""

from __future__ import annotations

import argparse
import importlib.util
import os
import pathlib
import re
import sys
import time


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent


def load_capture():
    spec = importlib.util.spec_from_file_location(
        "capture_calendar",
        SCRIPT_DIR / "capture-calendar-view-evidence.py",
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load calendar capture script")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


capture = load_capture()
base = capture.base


def visible_labels() -> list[str]:
    return [base.node_label(node) for node in base.all_nodes(base.dump_layout())]


def meta_label() -> str:
    for node in base.all_nodes(base.dump_layout()):
        label = base.node_label(node)
        if label.endswith("项日程"):
            return label
    return ""


def open_calendar() -> None:
    base.set_system_font_slider(0.5)
    base.set_product_theme("浅色")
    capture.open_calendar()


def verify_six_views() -> None:
    expected = [
        ("列表", "列表 ·"),
        ("日", "日 ·"),
        ("三日", "三日 ·"),
        ("周", "周 ·"),
        ("月", "月 ·"),
        ("年", "年 ·"),
    ]
    for label, prefix in expected:
        capture.click_view(label)
        value = capture.wait_subtitle(prefix)
        print(f"view {label}: {value}")


def verify_gestures() -> None:
    capture.click_view("日")
    capture.reset_today()
    before = capture.wait_subtitle("日 ·")
    base.hdc(
        "shell", "uitest", "uiInput", "fling",
        "1000", "1200", "150", "1200", "1000", "300",
    )
    base.wait(1.2)
    after = capture.wait_subtitle("日 ·")
    if before == after:
        raise AssertionError("day page did not advance")

    capture.click_view("周")
    base.wait(0.6)
    week_before = capture.wait_subtitle("周 ·")
    base.hdc(
        "shell", "uitest", "uiInput", "fling",
        "1000", "1200", "150", "1200", "1000", "300",
    )
    base.wait(1.2)
    week_after = capture.wait_subtitle("周 ·")
    if week_before == week_after:
        raise AssertionError("week page did not advance")

    capture.click_view("月")
    base.wait(0.6)
    month_before = capture.wait_subtitle("月 ·")
    base.hdc(
        "shell", "uitest", "uiInput", "fling",
        "1000", "1450", "150", "1450", "1000", "300",
    )
    base.wait(1.2)
    month_after = capture.wait_subtitle("月 ·")
    if month_before == month_after:
        raise AssertionError("month page did not advance")
    print(f"gestures: {before} -> {after}; {week_before} -> {week_after}; "
          f"{month_before} -> {month_after}")


def verify_year_jump() -> None:
    capture.click_view("日")
    before_day = capture.wait_subtitle("日 ·")
    day_match = re.search(r"(\d+)日", before_day)
    if day_match is None:
        raise AssertionError(f"cannot read selected day: {before_day}")
    selected_day_text = f"{day_match.group(1)}日"
    capture.click_view("年")
    capture.wait_subtitle("年 ·")
    node = base.find_label("11月")
    if node is None:
        raise AssertionError("year month 11月 not found")
    base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
    base.wait(1.0)
    value = capture.wait_subtitle("月 ·")
    capture.click_view("日")
    day_value = capture.wait_subtitle("日 ·")
    if selected_day_text not in day_value:
        raise AssertionError(f"year jump did not keep selected day: {day_value}")
    print(f"year jump: {value}")


def verify_filter_and_persistence() -> None:
    capture.click_view("日")
    capture.reset_today()
    all_meta = meta_label()
    study = base.find_label("📖 学习")
    if study is None:
        raise AssertionError("study category filter not found")
    base.click_point(*base.bounds_center(study["attributes"]["bounds"]))
    base.wait(0.8)
    filtered_meta = meta_label()
    if filtered_meta == all_meta:
        raise AssertionError(f"category filter did not change count: {all_meta}")

    capture.click_view("月")
    capture.wait_subtitle("月 ·")
    capture.click_view("日")
    capture.wait_subtitle("日 ·")
    if meta_label() != filtered_meta:
        raise AssertionError("filter was lost after view switching")

    base.hdc("shell", "uitest", "uiInput", "click", "160", "2380")
    base.wait(0.8)
    capture.click_calendar_tab()
    if meta_label() != filtered_meta:
        raise AssertionError("filter was lost after tab switching")

    base.force_stop()
    base.wait(0.8)
    base.launch_entry()
    capture.click_calendar_tab()
    value = capture.wait_subtitle("日 ·")
    if meta_label() != filtered_meta:
        raise AssertionError("filter was lost after restart")
    print(f"filter/persistence: {all_meta} -> {filtered_meta}; restored {value}")

    all_chip = base.find_label("全部")
    if all_chip is not None:
        base.click_point(*base.bounds_center(all_chip["attributes"]["bounds"]))
        base.wait(0.6)


def verify_list_scroll_retention() -> None:
    capture.click_view("列表")
    capture.wait_subtitle("列表 ·")
    base.hdc(
        "shell", "uitest", "uiInput", "fling",
        "600", "1900", "600", "900", "900", "500",
    )
    base.wait(0.8)
    before = [label for label in visible_labels() if re.match(r"11月\d+日", label)]
    capture.click_view("月")
    capture.wait_subtitle("月 ·")
    capture.click_view("列表")
    capture.wait_subtitle("列表 ·")
    after = [label for label in visible_labels() if re.match(r"11月\d+日", label)]
    if before and after and before[0] != after[0]:
        raise AssertionError(f"list scroll position changed: {before[0]} -> {after[0]}")
    print(f"list scroll retained: {(before[0] if before else 'empty')}")


def verify_empty_states() -> None:
    base.seed("settings")
    base.launch_entry()
    capture.click_calendar_tab()
    checks = [
        ("列表", "这个月没有安排"),
        ("月", "这个月没有安排"),
        ("年", "这一年没有安排"),
    ]
    for mode, empty_label in checks:
        capture.click_view(mode)
        base.wait(0.7)
        if base.find_label(empty_label) is None:
            raise AssertionError(f"missing empty state {empty_label} in {mode}")
    print("empty states: list/month/year OK")


def verify_blank_slot() -> None:
    capture.check_blank_slot_editor()
    print("blank slot: full editor, 13:00 prefill and preserved scroll")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=("all", "blank-slot"), default="all")
    args = parser.parse_args()
    if args.case == "blank-slot":
        if not re.fullmatch(r"127\.0\.0\.1:[0-9]+", os.environ.get("QH_HDC_TARGET", "")):
            parser.error("set QH_HDC_TARGET to the dedicated localhost emulator")
        base.launch_entry()
        capture.click_calendar_tab()
        verify_blank_slot()
    else:
        open_calendar()
        verify_six_views()
        verify_gestures()
        verify_year_jump()
        verify_filter_and_persistence()
        verify_list_scroll_retention()
        verify_blank_slot()
        verify_empty_states()
        print("PASS: HarmonyOS calendar six views, gestures, filters and empty states")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise
