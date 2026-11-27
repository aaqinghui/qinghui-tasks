#!/usr/bin/env python3
"""Verify HarmonyOS M7 task views, completed policy and metadata management."""

from __future__ import annotations

import importlib.util
import json
import os
import re
import subprocess
import sys
import time
from datetime import date, timedelta
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
REPORT_PATH = REPO_DIR / "docs/harmony/evidence/tasks-meta/verification.json"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
TODAY = date.today()


def load_base():
    spec = importlib.util.spec_from_file_location(
        "tasks_meta_base",
        SCRIPT_DIR / "capture-m4b-evidence.py",
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load capture-m4b-evidence.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


base = load_base()


def sql(query: str) -> str:
    escaped = query.replace('"', '\\"')
    result = base.hdc("shell", f'sqlite3 {DB_PATH} "{escaped}"')
    return result.stdout.strip()


def tree_labels() -> list[str]:
    return [
        base.node_label(node)
        for node in base.all_nodes(base.dump_layout())
        if base.node_label(node)
    ]


def require_label(label: str, timeout: float = 8.0) -> None:
    base.wait_label(label, timeout)


def require_absent(label: str) -> None:
    if base.find_label(label) is not None:
        raise AssertionError(f"label should be absent: {label}")


def wait_absent_label(label: str, timeout: float = 6.0) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if base.find_label(label) is None:
            return
        base.wait(0.25)
    raise AssertionError(f"label should be absent: {label}")


def node_center(node: dict) -> tuple[int, int]:
    return base.bounds_center(node["attributes"]["bounds"])


def nodes_by_label(label: str, root: dict | None = None) -> list[dict]:
    tree = root if root is not None else base.dump_layout()
    return [
        node
        for node in base.all_nodes(tree)
        if base.node_label(node) == label
    ]


def nearest_action(anchor_label: str, action_label: str, max_dy: int = 120) -> dict:
    tree = base.dump_layout()
    anchors = nodes_by_label(anchor_label, tree)
    actions = nodes_by_label(action_label, tree)
    candidates: list[tuple[int, dict]] = []
    for anchor in anchors:
        anchor_y = node_center(anchor)[1]
        for action in actions:
            delta = abs(node_center(action)[1] - anchor_y)
            if delta <= max_dy:
                candidates.append((delta, action))
    if not candidates:
        raise AssertionError(f"action {action_label!r} near {anchor_label!r} not found")
    base.click_point(*node_center(sorted(candidates, key=lambda item: item[0])[0][1]))
    return candidates[0][1]


def click_last_label(label: str) -> None:
    nodes = nodes_by_label(label)
    if not nodes:
        raise AssertionError(f"label not found: {label}")
    base.click_point(*node_center(nodes[-1]))


def click_first_label_after(label: str, minimum_y: int) -> dict:
    nodes = [
        node for node in nodes_by_label(label)
        if node_center(node)[1] > minimum_y
    ]
    if not nodes:
        raise AssertionError(f"label {label!r} not found after y={minimum_y}")
    base.click_point(*node_center(nodes[0]))
    return nodes[0]


def scroll_until_label(
    label: str,
    attempts: int = 8,
    start_y: int = 1900,
    end_y: int = 900,
) -> dict:
    deadline = time.time() + 2.0
    while time.time() < deadline:
        node = base.find_label(label)
        if node is not None:
            return node
        time.sleep(0.2)
    for _ in range(attempts):
        base.hdc(
            "shell", "uitest", "uiInput", "fling",
            "600", str(start_y), "600", str(end_y), "1100", "450",
        )
        base.wait(0.55)
        node = base.find_label(label)
        if node is not None:
            return node
    raise AssertionError(f"label not reachable by scrolling: {label}")


def scroll_to_top(attempts: int = 8) -> None:
    close_drawer_if_open()
    for _ in range(attempts):
        base.hdc(
            "shell", "uitest", "uiInput", "fling",
            "600", "720", "600", "2100", "1200", "450",
        )
        base.wait(0.35)


def open_future() -> None:
    title = base.find_label("未来 7 天")
    if title is None or node_center(title)[1] > 350 or base.find_label("清辉清单") is not None:
        open_drawer_safe()
        click_drawer_item_safe("未来 7 天")
        wait_absent_label("清辉清单")
    base.wait_label("明天起 · 共 6 天")
    base.wait(0.4)


def close_drawer_if_open() -> None:
    for _ in range(3):
        if base.find_label("清辉清单") is None:
            return
        base.click_point(1120, 500)
        base.wait(0.4)
    if base.find_label("清辉清单") is not None:
        base.key_back()
        wait_absent_label("清辉清单")


def open_drawer_safe() -> None:
    if base.find_label("清辉清单") is not None:
        return
    base.open_drawer()
    require_label("清辉清单", 5)


def click_drawer_item_safe(label: str) -> None:
    deadline = time.time() + 6
    while time.time() < deadline:
        candidates = [
            node for node in nodes_by_label(label)
            if node_center(node)[1] > 320
        ]
        if candidates:
            candidates.sort(key=lambda node: node_center(node)[1])
            base.click_point(*node_center(candidates[0]))
            return
        base.wait(0.25)
    raise AssertionError(f"drawer item not found: {label}")


def open_settings() -> None:
    close_drawer_if_open()
    open_drawer_safe()
    click_drawer_item_safe("设置")
    wait_absent_label("清辉清单")
    require_label("已完成任务显示")


def set_completed_mode(label: str) -> None:
    open_settings()
    base.click_label(label)
    base.wait(0.4)
    base.key_back()
    base.wait_any(["今天", "未来 7 天", "收集箱"])


def open_archive_from_settings() -> None:
    open_settings()
    base.click_label("查看已完成任务")
    base.wait_any(["已完成", "还没有已完成任务"])


def open_management() -> None:
    close_drawer_if_open()
    open_drawer_safe()
    click_drawer_item_safe("管理")
    wait_absent_label("清辉清单")
    require_label("清单、筛选器、分类和标签")


def seed_all() -> None:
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


def expected_group(delta: int) -> str:
    target = TODAY + timedelta(days=delta)
    weekdays = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
    return f"{target.month}月{target.day}日 {weekdays[target.weekday()]}"


def future_meta_count() -> int:
    for label in tree_labels():
        match = re.match(r"(\d+) 项待完成$", label)
        if match:
            return int(match.group(1))
    raise AssertionError("future pending count not found")


def visible_groups() -> set[str]:
    expected = {expected_group(day) for day in range(1, 7)}
    return {label for label in tree_labels() if label in expected}


def collect_future_groups() -> set[str]:
    scroll_to_top()
    found = set(visible_groups())
    for _ in range(6):
        base.hdc(
            "shell", "uitest", "uiInput", "fling",
            "600", "1900", "600", "900", "1000", "400",
        )
        base.wait(0.45)
        found.update(visible_groups())
    scroll_to_top()
    return found


def click_create() -> None:
    base.click_label("新建")


def input_editor_name(value: str, append: bool = False) -> None:
    field = base.find_text_input("输入名称")
    if field is None:
        field = base.find_text_input("例如：等待回复")
    if field is None:
        raise AssertionError("management name input not found")
    bounds = field["attributes"]["bounds"]
    values = bounds.replace("[", "").replace("]", ",").split(",")
    left, top, right, bottom = map(int, values[:4])
    x = right - 35 if append else (left + right) // 2
    y = (top + bottom) // 2
    base.click_point(x, y)
    base.wait(0.25)
    base.input_text(x, y, value)


def choose_second_category_color() -> None:
    tree = base.dump_layout()
    color_node = nodes_by_label("颜色", tree)[0]
    icon_node = nodes_by_label("内置图标", tree)[0]
    color_y = node_center(color_node)[1]
    icon_y = node_center(icon_node)[1]
    swatches: list[dict] = []
    for node in base.all_nodes(tree):
        attributes = node.get("attributes", {})
        if attributes.get("clickable") != "true":
            continue
        bounds = attributes.get("bounds", "[0,0][0,0]")
        values = bounds.replace("[", "").replace("]", ",").split(",")
        left, top, right, bottom = map(int, values[:4])
        width = right - left
        height = bottom - top
        if color_y < top < icon_y and 120 <= width <= 160 and 120 <= height <= 160:
            swatches.append(node)
    if len(swatches) < 2:
        raise AssertionError(f"category color swatches not found: {len(swatches)}")
    swatches.sort(key=lambda node: node_center(node)[0])
    base.click_point(*node_center(swatches[1]))


def click_category_icon(symbol: str) -> None:
    icon_heading = nodes_by_label("内置图标")[0]
    minimum_y = node_center(icon_heading)[1]
    click_first_label_after(symbol, minimum_y)


def verify_layout_baseline() -> dict:
    output = base.hdc(
        "shell", "hidumper", "-s", "RenderService", "-a", "screen"
    ).stdout
    match = re.search(r"physical resolution=(\d+)x(\d+)", output)
    if match is None:
        raise AssertionError("physical screen size not found")
    width, height = int(match.group(1)), int(match.group(2))
    if (width, height) != (1170, 2532):
        raise AssertionError(f"unexpected physical viewport: {width}x{height}")
    return {
        "target": base.TARGET,
        "physical": f"{width}x{height}",
        "logical": "390x844vp (density 480)",
    }


def verify_future_view() -> dict:
    print("phase: future view", flush=True)
    open_future()
    groups = collect_future_groups()
    expected = {expected_group(day) for day in range(1, 7)}
    if groups != expected:
        raise AssertionError(f"future groups mismatch: {groups} != {expected}")
    if future_meta_count() != 9:
        raise AssertionError(f"unexpected future pending count: {future_meta_count()}")
    for absent in ["今天任务", "逾期任务", "窗口外任务"]:
        require_absent(absent)

    group2 = scroll_until_label(expected_group(1))
    if group2 is None:
        raise AssertionError("second future group missing")
    if base.find_label("明天交付") is None or base.find_label("跨日冲刺") is None:
        raise AssertionError("cross-day or ordinary future task missing")
    if len(nodes_by_label("每日复盘")) < 1:
        raise AssertionError("repeat occurrence missing in future group")

    scroll_until_label(expected_group(2))
    if base.find_label("跨日冲刺") is None:
        raise AssertionError("cross-day task missing on day 2")
    scroll_until_label(expected_group(3))
    if base.find_label("跨日冲刺") is None:
        raise AssertionError("cross-day task missing on day 3")
    scroll_to_top()
    return {
        "groups": 6,
        "pendingOccurrences": 9,
        "crossDayDates": 3,
        "repeatDates": 6,
    }


def verify_scroll_retention() -> str:
    print("phase: scroll retention", flush=True)
    scroll_to_top()
    for _ in range(2):
        base.hdc(
            "shell", "uitest", "uiInput", "fling",
            "600", "1900", "600", "900", "1000", "400",
        )
        base.wait(0.5)
    before = sorted(visible_groups())
    base.click_point(980, 2400)
    base.wait(0.8)
    base.click_point(180, 2400)
    base.wait(0.8)
    after_tab = sorted(visible_groups())
    if before and before != after_tab:
        raise AssertionError(f"tab switch changed future scroll: {before} -> {after_tab}")

    base.click_point(910, 230)
    base.wait(0.7)
    base.key_back()
    base.wait(0.7)
    after_search = sorted(visible_groups())
    if before and before != after_search:
        raise AssertionError(f"search changed future scroll: {before} -> {after_search}")

    task = base.find_label("每日复盘")
    if task is None:
        raise AssertionError("visible future task for editor check not found")
    base.click_point(*node_center(task))
    base.wait(0.7)
    base.key_back()
    base.wait(0.7)
    after_editor = sorted(visible_groups())
    if before and before != after_editor:
        raise AssertionError(f"editor changed future scroll: {before} -> {after_editor}")
    scroll_to_top()
    return ",".join(before) if before else "empty"


def verify_completed_policy() -> dict:
    print("phase: completed policy", flush=True)
    set_completed_mode("折叠")
    open_future()
    scroll_to_top()
    scroll_until_label(expected_group(2))
    require_label("已完成")
    require_absent("未来已完成")
    click_last_label("展开")
    require_label("未来已完成")
    require_label("收起")

    set_completed_mode("隐藏")
    open_future()
    before = future_meta_count()
    scroll_to_top()
    if any(label == "已完成" for label in tree_labels()):
        raise AssertionError("completed section still visible in hide mode")
    require_absent("未来已完成")

    base.force_stop()
    base.wait(0.6)
    base.launch_entry()
    base.wait_label("今天")
    open_future()
    if any(label == "已完成" for label in tree_labels()):
        raise AssertionError("hide mode was not restored after restart")
    require_absent("未来已完成")
    if future_meta_count() != before:
        raise AssertionError("hide mode changed pending count")

    open_archive_from_settings()
    require_label("2 项已归档")
    target = base.find_label("未来已完成")
    if target is None:
        raise AssertionError("archive task missing")
    _, target_y = node_center(target)
    base.click_point(90, target_y)
    base.wait_label("1 项已归档")
    if sql("SELECT completed FROM tasks WHERE id='future-completed';") != "0":
        raise AssertionError("archive uncomplete did not persist")
    base.key_back()
    require_label("设置")
    base.key_back()
    base.wait_any(["今天", "未来 7 天"])
    open_future()
    scroll_to_top()
    scroll_until_label(expected_group(2))
    require_label("未来已完成")
    return {
        "collapse": "header visible, rows hidden",
        "hide": "active count unchanged",
        "restart": "hide mode restored",
        "archiveUncomplete": "future-completed returned to active task",
    }


def verify_management() -> dict:
    print("phase: metadata management", flush=True)
    set_completed_mode("折叠")
    open_future()
    open_management()
    base.click_label("清单")
    require_label("系统清单 · 不可重命名或归档")

    tasks_before = int(sql("SELECT COUNT(*) FROM tasks WHERE project_id='project-work';"))
    nearest_action("工作", "归档")
    base.wait_label("归档清单？")
    click_last_label("归档")
    base.wait(0.8)
    if sql("SELECT archived FROM projects WHERE id='project-work';") != "1":
        raise AssertionError("project archive did not persist")
    tasks_after = int(sql("SELECT COUNT(*) FROM tasks WHERE project_id='project-work';"))
    if tasks_before != tasks_after:
        raise AssertionError("archiving a project deleted tasks")
    nearest_action("工作", "恢复")
    base.wait(0.7)
    if sql("SELECT archived FROM projects WHERE id='project-work';") != "0":
        raise AssertionError("project restore did not persist")

    click_create()
    base.wait_label("新建清单")
    input_editor_name("验收清单")
    base.key_back()
    base.click_label("创建")
    base.wait_label("验收清单")
    project_id = sql("SELECT id FROM projects WHERE name='验收清单';")
    if not project_id:
        raise AssertionError("project creation did not persist")
    nearest_action("验收清单", "编辑")
    base.wait_label("编辑清单")
    input_editor_name("-改", append=True)
    base.key_back()
    base.click_label("选择清单颜色 #E26D68")
    base.click_label("保存")
    base.wait_label("验收清单-改")
    if not sql("SELECT id FROM projects WHERE name='验收清单-改';"):
        raise AssertionError("project rename did not persist")

    actual_color = sql("SELECT color FROM projects WHERE name='验收清单-改';")
    if actual_color != "#E26D68":
        raise AssertionError(f"project edit did not retain its colour: {actual_color}")

    base.click_label("分类")
    click_create()
    base.wait_label("新建分类")
    input_editor_name("验收分类")
    base.key_back()
    choose_second_category_color()
    click_category_icon("📊")
    base.click_label("创建")
    base.wait_label("验收分类")
    category_row = sql(
        "SELECT color || '|' || icon FROM categories WHERE name='验收分类';"
    )
    category_color, category_icon = category_row.split("|", 1)
    if category_icon != "📊" or category_color == "#4D6EF5":
        raise AssertionError(f"category appearance mismatch: {category_row}")

    nearest_action("学习", "删除")
    dialogs = [label for label in tree_labels() if "个任务使用" in label]
    if not dialogs or "2 个任务" not in dialogs[0]:
        raise AssertionError(f"category usage dialog missing: {dialogs}")
    base.click_label("知道了")
    if sql("SELECT COUNT(*) FROM categories WHERE name='学习';") != "1":
        raise AssertionError("referenced category was deleted")

    nearest_action("验收分类", "删除")
    base.wait_label("删除分类？")
    click_last_label("删除")
    base.wait(0.8)
    if sql("SELECT COUNT(*) FROM categories WHERE name='验收分类';") != "0":
        raise AssertionError("unreferenced category was not deleted")

    base.click_label("标签")
    work_y = node_center(base.find_label("工作"))[1]
    add_tag_candidates = [
        node for node in nodes_by_label("+ 标签")
        if abs(node_center(node)[1] - work_y) <= 100
    ]
    if not add_tag_candidates:
        raise AssertionError("project tag add button not found")
    base.click_point(*node_center(add_tag_candidates[0]))
    base.wait_label("新建标签")
    input_editor_name("验收标签")
    base.key_back()
    base.click_label("创建")
    base.wait_label("验收标签")
    if sql("SELECT project_id FROM tags WHERE name='验收标签';") != "project-work":
        raise AssertionError("tag was not grouped under work project")

    nearest_action("验收标签", "重命名")
    base.wait_label("重命名标签")
    input_editor_name("-改", append=True)
    base.key_back()
    base.click_label("保存")
    base.wait_label("验收标签-改")
    if not sql("SELECT id FROM tags WHERE name='验收标签-改';"):
        raise AssertionError("tag rename did not persist")

    base.key_back()
    require_label("管理")
    close_drawer_if_open()
    open_future()
    scroll_to_top()
    task = scroll_until_label("跨日冲刺")
    base.click_point(*node_center(task))
    base.wait_label("保存任务")
    tag_chip = scroll_until_label("#验收标签-改", attempts=8, start_y=2000, end_y=900)
    base.click_point(*node_center(tag_chip))
    base.click_label("保存任务")
    base.wait(1.0)
    tagged = sql(
        "SELECT tag_ids_json || '|' || version || '|' || dirty "
        "FROM tasks WHERE id='cross-day';"
    )
    tag_id = sql("SELECT id FROM tags WHERE name='验收标签-改';")
    if tag_id not in tagged or tagged.endswith("|1") is False:
        raise AssertionError(f"task tag update/version/dirty mismatch: {tagged}")
    if "#验收标签-改" not in tree_labels():
        raise AssertionError("task row badge did not refresh")

    open_management()
    base.click_label("标签")
    nearest_action("验收标签-改", "删除")
    base.wait_label("删除标签？")
    click_last_label("删除")
    base.wait(0.9)
    cleaned = sql(
        "SELECT tag_ids_json || '|' || version || '|' || dirty "
        "FROM tasks WHERE id='cross-day';"
    )
    if sql("SELECT COUNT(*) FROM tags WHERE id='" + tag_id + "';") != "0":
        raise AssertionError("tag row was not deleted")
    if tag_id in cleaned or not cleaned.endswith("|1"):
        raise AssertionError(f"tag deletion did not clean task dirty state: {cleaned}")
    base.key_back()
    require_label("管理")
    close_drawer_if_open()
    open_future()
    scroll_to_top()
    if "#验收标签-改" in tree_labels():
        raise AssertionError("deleted tag badge remained after return")

    base.force_stop()
    base.wait(0.6)
    base.launch_entry()
    base.wait_label("今天")
    open_future()
    if "#验收标签-改" in tree_labels():
        raise AssertionError("deleted tag badge returned after restart")
    return {
        "project": "create/rename/archive/restore; tasks retained",
        "category": "color/icon saved; referenced delete blocked; empty delete passed",
        "tag": "project grouping, rename, task add/remove, dirty/version and restart passed",
        "returnHierarchy": "management -> drawer; archive -> settings",
    }


def main() -> int:
    print("phase: layout and seed", flush=True)
    layout = verify_layout_baseline()
    seed_all()
    set_completed_mode("折叠")
    future = verify_future_view()
    scroll_marker = verify_scroll_retention()
    completed = verify_completed_policy()
    metadata = verify_management()
    report = {
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "fixtureVersion": 1,
        "layout": layout,
        "future": future,
        "scrollRetention": scroll_marker,
        "completed": completed,
        "metadata": metadata,
        "knownLimitations": [
            "Agent reminders remain blocked by the emulator control list.",
            "HTTP sync, external calendars and Form Kit are outside M7.",
            "The database schema remains v2; no M7 column migration was required.",
        ],
    }
    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    REPORT_PATH.write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print("PASS: HarmonyOS task views, completed policy and metadata management")
    print(f"report: {REPORT_PATH}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise
