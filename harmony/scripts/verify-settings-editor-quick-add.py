#!/usr/bin/env python3
"""Verify M15 settings, task editor and quick-add behavior on HarmonyOS."""

from __future__ import annotations

import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import time
from datetime import date, timedelta


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/page-parity/settings-editor-quick-add"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"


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


def labels() -> list[tuple[str, tuple[int, int, int, int]]]:
    result: list[tuple[str, tuple[int, int, int, int]]] = []
    for node in base.all_nodes(base.dump_layout()):
        label = base.node_label(node)
        if not label:
            continue
        raw = node.get("attributes", {}).get("bounds", "[0,0][0,0]")
        values = [int(value) for value in raw.replace("[", ",").replace("]", ",").split(",") if value]
        if len(values) >= 4:
            result.append((label, (values[0], values[1], values[2], values[3])))
    return result


def find(label: str, minimum_y: int = 0) -> tuple[int, int, int, int] | None:
    candidates = []
    for text, bounds in labels():
        if text != label:
            continue
        if (bounds[1] + bounds[3]) // 2 >= minimum_y:
            candidates.append(bounds)
    return sorted(candidates, key=lambda box: box[1])[-1] if candidates else None


def click_label(label: str, minimum_y: int = 0) -> None:
    box = find(label, minimum_y)
    if box is None:
        raise AssertionError(f"label not found: {label}")
    base.click_point((box[0] + box[2]) // 2, (box[1] + box[3]) // 2)


def scroll_until(label: str, times: int = 4) -> None:
    for _ in range(times):
        if find(label) is not None:
            return
        base.scroll_page()
    if find(label) is None:
        raise AssertionError(f"label not reachable after scrolling: {label}")


def open_settings() -> None:
    base.open_drawer()
    base.click_point(858, 255)
    base.wait_label("外观")
    base.wait(0.6)


def seed(screen: str) -> None:
    env = os.environ.copy()
    env["QH_HDC_TARGET"] = base.TARGET
    base.run(
        [sys.executable, str(SCRIPT_DIR / "seed-parity-fixture.py"), screen],
        env=env,
    )


def launch_editor(task_id: str) -> None:
    base.hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    base.wait(0.8)
    base.hdc(
        "shell",
        f"aa start -a EntryAbility -b com.qinghui.tasks --ps qh_task_id {task_id}",
    )
    base.wait(2.0)
    base.wait_label("每周复盘项目进度")


def query_task(task_id: str) -> str:
    sql = (
        "SELECT quote(title) || '|' || quote(schedule_date) || '|' || "
        "quote(schedule_time) || '|' || quote(priority) || '|' || "
        "quote(tag_ids_json) || '|' || quote(reminders_json) "
        f"FROM tasks WHERE id = '{task_id}' LIMIT 1;"
    )
    result = base.hdc("shell", f"sqlite3 {DB_PATH} \"{sql}\"")
    return next((line.strip() for line in reversed(result.stdout.splitlines()) if "|" in line), "")


def latest_task(title: str) -> str:
    sql = (
        "SELECT quote(id) || '|' || quote(title) || '|' || quote(schedule_date) || '|' || "
        "quote(schedule_time) || '|' || quote(priority) || '|' || quote(tag_ids_json) || '|' || "
        "quote(reminders_json) || '|' || quote(project_id) "
        f"FROM tasks WHERE deleted = 0 AND title = '{title}' ORDER BY updated_at DESC LIMIT 1;"
    )
    result = base.hdc("shell", f"sqlite3 {DB_PATH} \"{sql}\"")
    return next((line.strip() for line in reversed(result.stdout.splitlines()) if "|" in line), "")


def test_settings_routes() -> dict[str, object]:
    seed("settings")
    base.launch_entry()
    open_settings()
    base.wait_label("主题模式")
    visible_before = {label for label, _ in labels()}
    assert "外观" in visible_before
    assert "日历显示" in visible_before
    bottom_bar_hidden = not any(
        text in visible_before and bounds[1] > 2200
        for text, bounds in labels()
        if text in ("任务", "矩阵", "日历")
    )
    scroll_until("同步与备份", 5)
    click_label("同步与备份")
    base.wait_label("服务器与同步")
    scroll_until("S3 兼容存储", 5)
    click_label("S3 兼容存储")
    base.wait_label("对象存储")
    base.key_back()
    base.wait_label("S3 兼容存储")
    base.key_back()
    base.wait_label("数据与服务")
    scroll_until("外部日历订阅", 5)
    click_label("外部日历订阅")
    base.wait_label("外部日历订阅")
    base.key_back()
    base.wait_label("数据与服务")
    return {
        "pass": True,
        "bottomBarHidden": bottom_bar_hidden,
        "routes": [
            "设置 → 同步与备份",
            "同步与备份 → S3 兼容存储 → 返回",
            "设置 → 外部日历订阅 → 返回设置",
        ],
    }


def test_app_text_size() -> dict[str, object]:
    seed("settings")
    base.launch_entry()
    open_settings()
    scroll_until("字体大小", 2)
    before = base.wait_label("字体大小").get("attributes", {}).get("bounds", "")
    click_label("大号")
    base.wait(1.2)
    large = base.wait_label("字体大小").get("attributes", {}).get("bounds", "")
    click_label("标准")
    base.wait(1.2)
    standard = base.wait_label("字体大小").get("attributes", {}).get("bounds", "")
    return {
        "pass": True,
        "before": before,
        "large": large,
        "standard": standard,
    }


def test_editor() -> dict[str, object]:
    seed("editor")
    launch_editor("golden_repeat")
    base.wait_label("每周 周二")
    base.wait_label("标签 1")
    base.wait_label("待办 3")
    value = date.today() + timedelta(days=1)
    weekdays = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
    date_label = f"{value.month}月{value.day}日 {weekdays[value.weekday()]}"
    date_pill = base.wait_label(date_label).get("attributes", {}).get("bounds", "")
    base.click_point(1086, 378)
    base.wait_label("更多设置")
    for label in ("分类", "上级任务", "结束日期", "提醒", "看板"):
        scroll_until(label, 3)
    if base.find_text_input("网页链接") is None:
        raise AssertionError("advanced URL input missing")
    base.click_point(70, 378)
    base.wait_label("每周复盘项目进度")

    title_input = base.find_text_input("准备做什么？")
    if title_input is None:
        raise AssertionError("editor title input missing")
    title_x, title_y = base.bounds_center(title_input["attributes"]["bounds"])
    base.input_text(title_x, title_y, "-未保存")
    base.key_back()
    base.click_point(70, 378)
    base.wait_label("放弃未保存的修改？")
    click_label("继续编辑")
    assert base.find_label("放弃未保存的修改？") is None

    base.click_point(70, 378)
    base.wait_label("放弃未保存的修改？")
    click_label("放弃修改")
    base.wait(1.0)
    due_date = (date.today() + timedelta(days=1)).isoformat()
    assert f"'每周复盘项目进度'|'{due_date}'" in query_task("golden_repeat")

    launch_editor("golden_repeat")
    title_input = base.find_text_input("准备做什么？")
    if title_input is None:
        raise AssertionError("editor title input missing after relaunch")
    title_x, title_y = base.bounds_center(title_input["attributes"]["bounds"])
    base.input_text(title_x, title_y, "（验收）")
    base.key_back()
    base.click_point(945, 378)
    base.wait(1.2)
    saved = query_task("golden_repeat")
    assert "每周复盘项目进度（验收）" in saved, saved
    return {
        "pass": True,
        "datePillBounds": date_pill,
        "advancedEntries": ["分类", "上级任务", "结束日期", "提醒", "看板", "网页链接"],
        "dirtyConfirm": "继续编辑 / 放弃修改",
        "savedRow": saved,
    }


def tomorrow_label() -> tuple[str, str]:
    value = date.today() + timedelta(days=1)
    weekdays = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
    return value.isoformat(), f"{value.month}月{value.day}日 {weekdays[value.weekday()]}"


def test_quick_add() -> dict[str, object]:
    seed("quickAdd")
    base.launch_entry()
    base.wait_any(["新建任务", "今天"])
    base.click_point(1029, 2115)
    base.wait_label("添加任务")
    title_input = base.find_text_input("准备做什么？")
    if title_input is None:
        raise AssertionError("quick-add title input missing")
    title_x, title_y = base.bounds_center(title_input["attributes"]["bounds"])
    base.input_text(title_x, title_y, "明天18:00快速录入验收任务 #本周 !高")
    due_date, due_label = tomorrow_label()
    recognition = base.wait_label(
        f"识别为 {due_label} · 18:00 提醒 · 高优先级 · #本周"
    )
    for label in (due_label, "高优先级", "标签 1", "18:00"):
        base.wait_label(label)
    action = base.find_label("添加任务")
    keyboard_nodes = [
        node for node in base.all_nodes(base.dump_layout())
        if node.get("attributes", {}).get("type") == "Keyboard"
    ]
    action_bounds = action.get("attributes", {}).get("bounds", "[0,0][0,0]") if action else ""
    values = [int(value) for value in action_bounds.replace("[", ",").replace("]", ",").split(",") if value]
    action_bottom = values[3] if len(values) >= 4 else 0
    keyboard_visible = (
        len(keyboard_nodes) > 0 or
        base.find_label("换行") is not None or
        (0 < action_bottom < 1800)
    )
    base.key_back()
    base.wait(0.8)
    base.wait_label("添加任务")
    click_label("添加任务")
    base.wait(1.2)
    if base.find_label("允许") is not None:
        click_label("允许")
        base.wait(1.0)
    latest = latest_task("快速录入验收任务")
    assert f"|'{due_date}'|'18:00'|'high'|" in latest, latest
    assert "tag_week" in latest, latest
    assert "inbox" in latest, latest
    return {
        "pass": True,
        "recognitionBounds": recognition.get("attributes", {}).get("bounds", ""),
        "actionBottom": action_bottom,
        "keyboardVisibleBeforeHide": keyboard_visible,
        "savedRow": latest,
    }


def main() -> int:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    report: dict[str, object] = {
        "device": base.TARGET,
        "viewport": "390x844",
        "checks": {},
        "failures": [],
    }
    for name, action in (
        ("settingsRoutes", test_settings_routes),
        ("appTextSize", test_app_text_size),
        ("taskEditor", test_editor),
        ("quickAdd", test_quick_add),
    ):
        try:
            report["checks"][name] = action()
            print(f"PASS {name}")
        except Exception as error:
            report["checks"][name] = {"pass": False, "error": str(error)}
            report["failures"].append(f"{name}: {error}")
            print(f"FAIL {name}: {error}", file=sys.stderr)
    (EVIDENCE / "behavior-verification.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    if report["failures"]:
        return 1
    print("PASS settings, editor and quick-add behavior")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
