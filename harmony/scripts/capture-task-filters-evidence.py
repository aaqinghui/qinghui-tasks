#!/usr/bin/env python3
"""Capture HarmonyOS M8 filter/search evidence at 390x844."""

from __future__ import annotations

import importlib.util
import os
import pathlib
import sys


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
REPO_DIR = SCRIPT_DIR.parent.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/task-filters"


def load_module(name: str, path: pathlib.Path):
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


verify = load_module("task_filter_capture_verify", SCRIPT_DIR / "verify-task-filters.py")
base = verify.base
meta = verify.meta
base.EVIDENCE = EVIDENCE


def capture(name: str) -> None:
    base.capture("", name)


def focus_name_and_type(name: str) -> None:
    verify.scroll_sheet_top()
    field = base.find_text_input("例如：本周工作重点")
    if field is None:
        raise AssertionError("filter name input not found")
    x, y = base.bounds_center(field["attributes"]["bounds"])
    base.click_point(x, y)
    base.input_text(x, y, name)


def seed_light() -> None:
    base.set_system_font_slider(0.5)
    env = os.environ.copy()
    env["QH_HDC_TARGET"] = base.TARGET
    base.run(
        [
            sys.executable,
            str(SCRIPT_DIR / "seed-task-filter-fixture.py"),
        ],
        env=env,
    )
    base.wait_label("今天", 12)
    verify.accept_notification_permission_if_present()
    verify.wait_meta_count(9)


def capture_default_and_sheet() -> None:
    capture("today-light")
    verify.open_filter_sheet()
    capture("filter-sheet-light")
    focus_name_and_type("本周重点")
    capture("filter-sheet-ime-light")
    base.key_back()
    verify.click_last("取消")
    meta.wait_absent_label("筛选任务")


def capture_management() -> None:
    meta.open_management()
    base.click_label("筛选器")
    base.wait_label("本周重点")
    capture("management-filters-light")
    base.key_back()
    base.wait_label("清辉清单")
    base.key_back()
    verify.wait_meta_count(1)


def capture_dark() -> None:
    base.set_product_theme("深色")
    base.force_stop()
    base.wait(0.6)
    base.launch_entry()
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天", 12)
    verify.wait_meta_count(1)
    capture("filter-applied-dark")
    verify.open_filter_sheet()
    capture("filter-sheet-dark")
    verify.click_last("取消")
    meta.wait_absent_label("筛选任务")
    base.set_product_theme("浅色")
    base.force_stop()
    base.wait(0.6)
    base.launch_entry()
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天", 12)


def capture_future_range() -> None:
    verify.reset_filter()
    meta.open_future()
    verify.open_filter_sheet()
    verify.scroll_sheet_down()
    verify.click_last("未来 7 天")
    verify.click_last("应用")
    meta.wait_absent_label("筛选任务")
    verify.wait_meta_count(9)
    capture("future-next7-light")
    meta.open_drawer_safe()
    meta.click_drawer_item_safe("今天")
    meta.wait_absent_label("清辉清单")
    verify.reset_filter()
    verify.apply_saved_chip("本周重点")
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天")
    verify.wait_meta_count(1)


def capture_font200() -> None:
    base.set_system_font_slider(1.0)
    base.force_stop()
    base.wait(0.6)
    base.launch_entry()
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天", 12)
    verify.wait_meta_count(1)
    capture("filter-applied-font200")
    verify.open_filter_sheet()
    capture("filter-sheet-font200")
    focus_name_and_type("-大字")
    capture("filter-sheet-ime-font200")
    base.key_back()
    verify.click_last("取消")
    meta.wait_absent_label("筛选任务")
    meta.open_management()
    base.click_label("筛选器")
    base.wait_label("本周重点")
    capture("management-filters-font200")
    base.key_back()
    base.wait_label("清辉清单")
    base.key_back()
    base.set_system_font_slider(0.5)


def main() -> int:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    seed_light()
    capture_default_and_sheet()
    verify.create_today_combined_filter()
    capture("filter-applied-light")
    verify.open_search()
    base.click_label("当前范围")
    capture("search-scope-light")
    field = base.find_text_input("搜索标题或描述")
    if field is None:
        raise AssertionError("search input not found")
    x, y = base.bounds_center(field["attributes"]["bounds"])
    base.click_point(x, y)
    base.input_text(x, y, "发布")
    base.key_back()
    base.wait_label("1 个结果")
    capture("search-result-light")
    base.key_back()
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天")
    capture_management()
    capture_dark()
    capture_future_range()
    capture_font200()
    print("M8 filter/search evidence captured")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
