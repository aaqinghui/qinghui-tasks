#!/usr/bin/env python3
"""Capture HarmonyOS M7 task and metadata evidence at 390x844."""

from __future__ import annotations

import importlib.util
import os
import pathlib
import subprocess
import sys
import time
from datetime import date, timedelta


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
REPO_DIR = SCRIPT_DIR.parent.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/tasks-meta"
TODAY = date.today()


def load_base():
    spec = importlib.util.spec_from_file_location(
        "tasks_meta_capture_base",
        SCRIPT_DIR / "capture-m4b-evidence.py",
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load capture-m4b-evidence.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.EVIDENCE = EVIDENCE
    return module


base = load_base()


def capture(name: str) -> None:
    base.capture("", name)


def drawer_item(label: str) -> None:
    base.open_drawer()
    nodes = [
        node
        for node in base.all_nodes(base.dump_layout())
        if base.node_label(node) == label and
        base.bounds_center(node["attributes"]["bounds"])[1] > 320
    ]
    if not nodes:
        raise AssertionError(f"drawer item not found: {label}")
    base.click_point(*base.bounds_center(nodes[0]["attributes"]["bounds"]))
    base.wait(0.8)


def seed() -> None:
    env = os.environ.copy()
    env["QH_HDC_TARGET"] = base.TARGET
    base.run(
        [
            sys.executable,
            str(SCRIPT_DIR / "seed-tasks-meta-fixture.py"),
            "all",
            "--base-date",
            TODAY.isoformat(),
        ],
        env=env,
    )
    base.launch_entry()
    base.wait_label("今天", 12)


def set_mode_collapse() -> None:
    drawer_item("设置")
    base.wait_label("已完成任务显示")
    base.click_label("折叠")
    base.key_back()
    base.wait_label("今天")


def open_future() -> None:
    drawer_item("未来 7 天")
    base.wait_label("明天起 · 共 6 天")


def group_label(delta: int) -> str:
    target = TODAY + timedelta(days=delta)
    weekdays = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
    return f"{target.month}月{target.day}日 {weekdays[target.weekday()]}"


def scroll_until(label: str, attempts: int = 7) -> None:
    if base.find_label(label) is not None:
        return
    for _ in range(attempts):
        base.hdc(
            "shell", "uitest", "uiInput", "fling",
            "600", "1900", "600", "900", "1100", "450",
        )
        base.wait(0.5)
        if base.find_label(label) is not None:
            return
    raise AssertionError(f"label not reachable: {label}")


def main() -> int:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    base.set_system_font_slider(0.5)
    base.set_product_theme("浅色")
    seed()
    set_mode_collapse()
    open_future()
    capture("future-light")
    scroll_until(group_label(2))
    capture("completed-collapse-light")
    if base.find_label("展开") is not None:
        base.click_label("展开")
        base.wait(0.6)
        capture("completed-expanded-light")

    base.set_system_font_slider(1.0)
    base.set_product_theme("浅色")
    open_future()
    capture("future-font200")
    base.set_system_font_slider(0.5)

    base.set_product_theme("深色")
    open_future()
    capture("future-dark")

    base.set_product_theme("浅色")
    drawer_item("设置")
    base.wait_label("已完成任务显示")
    capture("settings-completed-light")
    base.click_label("查看已完成任务")
    base.wait_label("2 项已归档")
    capture("archive-light")
    base.key_back()
    base.wait_label("设置")
    base.key_back()
    base.wait_label("今天")

    drawer_item("管理")
    base.wait_label("清单、筛选器、分类和标签")
    capture("management-lists-light")
    base.click_label("分类")
    base.wait(0.6)
    capture("management-categories-light")
    base.click_label("标签")
    base.wait(0.6)
    capture("management-tags-light")
    print("M7 task/metadata evidence captured")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
