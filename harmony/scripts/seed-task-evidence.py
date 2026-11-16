#!/usr/bin/env python3
import importlib.util
import json
import time
from datetime import date, timedelta
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location(
    "verify_task_flow",
    SCRIPT_DIR / "verify-task-flow.py",
)
verify = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(verify)
FIXTURES = verify.REPO_DIR / "design/parity/fixtures.json"


def create_task(title, note, target_date=None, priority="none", complete=False):
    verify.click_new_task()
    verify.wait_for_label("快速录入")

    title_input = verify.find_text_input(hint="准备做什么？")
    x, y = verify.bounds_center(title_input["attributes"]["bounds"])
    verify.input_at(x, y, title)

    note_input = verify.find_text_input(hint="把本周要交付的页面和接口列清楚。")
    note_x, note_y = verify.bounds_center(note_input["attributes"]["bounds"])
    verify.input_at(note_x, note_y, note)
    verify.hide_keyboard()

    if target_date is not None:
        for _ in range(5):
            date_button = (
                verify.find_label("选择日期")
                or verify.find_label(date.today().isoformat())
            )
            if date_button is not None:
                break
            verify.scroll_up(times=1)
        if date_button is None:
            raise AssertionError("date button not found")
        verify.click_node(date_button)
        verify.wait_for_label("选择日期")
        verify.click_label(str(target_date.day))
        verify.click_label("完成")

    if priority != "none":
        label = {"low": "低", "medium": "中", "high": "高"}[priority]
        for _ in range(5):
            if verify.find_label("优先级") is not None:
                break
            verify.scroll_up(times=1)
        verify.click_label("优先级")
        verify.click_label(label)

    verify.click_label("保存任务")
    verify.wait_for_label(title)

    if complete:
        node = verify.find_label(title)
        bounds = node["attributes"]["bounds"]
        values = bounds.replace("[", "").replace("]", ",").split(",")
        check_x = int(values[0]) - 90
        check_y = (int(values[1]) + int(values[3])) // 2
        verify.hdc("shell", "uitest", "uiInput", "click", str(check_x), str(check_y))
        time.sleep(1)
        verify.wait_for_label("任务已完成")


def main():
    fixture = json.loads(FIXTURES.read_text(encoding="utf-8"))
    tasks = {task["id"]: task for task in fixture["tasks"]}
    today = date.today()
    yesterday = today - timedelta(days=1)
    overdue = tasks["golden_overdue"]
    current = tasks["golden_today"]
    completed = tasks["golden_completed"]
    create_task(
        overdue["title"],
        overdue["note"],
        yesterday,
        priority=overdue["priority"],
    )
    create_task(
        current["title"],
        current["note"],
        priority=current["priority"],
    )
    create_task(
        completed["title"],
        completed["note"],
        priority=completed["priority"],
        complete=True,
    )

    verify.restart()
    verify.wait_for_label(current["title"])
    verify.capture("today-three-sections")
    verify.click_label("展开")
    verify.capture("today-three-sections-expanded")
    print("PASS: three-section task evidence captured")


if __name__ == "__main__":
    main()
