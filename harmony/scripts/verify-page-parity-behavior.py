#!/usr/bin/env python3
"""Verify task, drawer and matrix interactions on the HarmonyOS emulator."""

from __future__ import annotations

import importlib.util
import json
import pathlib
import subprocess
import sys
import tempfile
import time
import argparse
from datetime import datetime


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/page-parity/task-drawer-matrix"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
REMOTE_SQL = "/data/local/tmp/qh_page_parity_behavior.sql"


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


def hdc(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return base.hdc(*args, check=check)


def labels() -> list[tuple[str, tuple[int, int, int, int]]]:
    result = []
    for node in base.all_nodes(base.dump_layout()):
        label = base.node_label(node)
        if not label:
            continue
        raw = node.get("attributes", {}).get("bounds", "[0,0][0,0]")
        values = [
            int(part)
            for part in raw.replace("[", ",").replace("]", ",").split(",")
            if part
        ]
        if len(values) < 4:
            continue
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


def click_bottom_tab(index: int) -> None:
    x = 195 + index * 390
    base.click_point(x, 2400)
    base.wait(0.9)


def ensure_drawer_closed() -> None:
    if find("本周重点", 700) is not None or find("收集箱", 700) is not None:
        base.key_back()
        base.wait(0.8)


def wait_label(label: str, timeout: float = 10.0) -> None:
    base.wait_label(label, timeout)


def reset_filter_today() -> None:
    base.open_drawer()
    click_label("收集箱", 700)
    base.wait(1.0)
    base.open_drawer()
    click_label("今天", 700)
    base.wait(1.0)


def open_inbox() -> None:
    base.open_drawer()
    click_label("收集箱", 700)
    base.wait(1.0)


def apply_inbox_filter() -> None:
    click_label("筛选")
    wait_label("筛选任务")
    base.wait(0.5)
    click_label("工作", 1000)
    base.wait(0.4)
    click_label("#本周", 1450)
    base.wait(0.4)
    click_label("应用", 2150)
    base.wait(1.5)


def reset_filter_sheet() -> None:
    click_label("筛选")
    wait_label("筛选任务")
    base.wait(0.4)
    click_label("重置", 2000)
    base.wait(0.4)
    click_label("应用", 2150)
    base.wait(1.5)


def insert_tasks(prefix: str, count: int) -> None:
    now = int(time.time() * 1000)
    today = datetime.now().date().isoformat()
    lines = ["BEGIN IMMEDIATE;"]
    for index in range(count):
        task_id = f"{prefix}-{index + 1:02d}"
        title = f"滚动测试-{index + 1:02d}"
        lines.append(
            "INSERT OR REPLACE INTO tasks "
            "(id, title, note, project_id, category_id, tag_ids_json, "
            "schedule_date, schedule_time, end_date, end_time, url, priority, "
            "completed, pinned, parent_id, checklist_json, reminders_json, "
            "repeat_json, kanban_status, version, updated_at, dirty, deleted) VALUES "
            f"('{task_id}', '{title}', '', 'inbox', 'work', '[]', "
            f"'{today}', '', '', '', '', 'high', 0, 0, '', '', '', '', '', "
            f"1, {now - index * 1000}, 0, 0);"
        )
    lines.extend(["COMMIT;", "PRAGMA wal_checkpoint(TRUNCATE);"])
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".sql", delete=False) as handle:
        handle.write("\n".join(lines) + "\n")
        local_sql = pathlib.Path(handle.name)
    try:
        hdc("file", "send", str(local_sql), REMOTE_SQL)
        hdc("shell", f"cat {REMOTE_SQL} | sqlite3 {DB_PATH}")
    finally:
        local_sql.unlink(missing_ok=True)


def scroll_visible(prefix: str) -> dict[str, int]:
    result = {}
    for label, bounds in labels():
        if label.startswith(prefix):
            result[label] = (bounds[1] + bounds[3]) // 2
    return result


def complete_and_undo() -> dict[str, object]:
    base.seed("today")
    base.launch_entry()
    wait_label("整理本周项目计划")
    reset_filter_today()
    box = find("提交上季度报销")
    if box is None:
        raise AssertionError("overdue task is missing")
    base.click_point(120, (box[1] + box[3]) // 2)
    wait_label("任务已完成")
    wait_label("撤销")
    click_label("撤销")
    base.wait(1.2)
    if find("提交上季度报销") is None:
        raise AssertionError("undo did not restore the completed task")
    return {"pass": True, "note": "完成逾期任务后出现撤销，撤销后任务恢复。"}


def apply_and_clear_filter() -> dict[str, object]:
    base.seed("inbox")
    base.launch_entry()
    open_inbox()
    apply_inbox_filter()
    wait_label("归档本周会议记录")
    if find("工作 · #本周") is None:
        raise AssertionError("filter summary did not update")
    if find("提交上季度报销") is not None:
        raise AssertionError("filtered-out overdue task is still visible")
    reset_filter_sheet()
    wait_label("归档本周会议记录")
    if find("全部任务") is None:
        raise AssertionError("filter reset did not restore the default summary")
    if find("提交上季度报销") is None:
        raise AssertionError("filter reset did not restore the overdue task")
    return {"pass": True, "note": "筛选应用后只保留工作/#本周任务，重置后恢复全部任务。"}


def switch_views() -> dict[str, object]:
    base.open_drawer()
    wait_label("本周重点")
    click_label("今天", 700)
    base.wait(0.8)
    if find("今天") is None:
        raise AssertionError("today view did not open")
    base.open_drawer()
    click_label("未来 7 天", 700)
    base.wait(0.8)
    if find("未来 7 天") is None:
        raise AssertionError("upcoming view did not open")
    click_bottom_tab(1)
    if find("矩阵") is None:
        raise AssertionError("matrix view did not open")
    click_bottom_tab(0)
    if find("未来 7 天") is None:
        raise AssertionError("task shell did not restore the previous task view")
    return {"pass": True, "note": "今天、未来 7 天、矩阵和任务底栏切换正常，返回任务保留当前视图。"}


def open_close_drawer() -> dict[str, object]:
    base.open_drawer()
    wait_label("收集箱")
    wait_label("本周重点")
    base.click_point(1080, 1200)
    base.wait(0.9)
    if find("本周重点", 700) is not None:
        raise AssertionError("drawer did not close from scrim")
    return {"pass": True, "note": "抽屉可通过菜单打开，点击遮罩关闭。"}


def task_rows_survive_tab_switch() -> dict[str, object]:
    base.seed("today")
    base.force_stop()
    base.launch_entry()
    wait_label("整理本周项目计划")
    reset_filter_today()
    ensure_drawer_closed()
    base.wait(0.8)
    before = {
        "overdue": find("提交上季度报销"),
        "current": find("整理本周项目计划"),
    }
    if before["overdue"] is None or before["current"] is None:
        raise AssertionError("task rows are missing before tab switch")
    click_bottom_tab(1)
    if find("重要且紧急") is None:
        raise AssertionError("matrix tab did not open")
    click_bottom_tab(0)
    base.wait(0.8)
    after = {
        "overdue": find("提交上季度报销"),
        "current": find("整理本周项目计划"),
    }
    if after["overdue"] is None or after["current"] is None:
        raise AssertionError("task rows disappeared after tab switch")
    delta = max(
        abs(before[key][1] - after[key][1])
        for key in before
        if before[key] is not None and after[key] is not None
    )
    if delta > 3:
        raise AssertionError(f"task rows moved after tab switch: {delta}px")
    return {
        "pass": True,
        "note": "任务→矩阵→任务切换后，逾期和今天任务行仍存在且位置不变。",
        "maxDeltaPx": delta,
    }


def task_scroll_restore() -> dict[str, object]:
    base.seed("today")
    insert_tasks("task-scroll", 20)
    base.force_stop()
    base.launch_entry()
    wait_label("整理本周项目计划")
    reset_filter_today()
    ensure_drawer_closed()
    base.wait(0.8)
    hdc("shell", "uitest", "uiInput", "swipe", "585", "2000", "585", "600", "1200")
    base.wait(1.0)
    after_scroll = scroll_visible("滚动测试-")
    if not after_scroll:
        raise AssertionError("task list did not expose dense rows after scrolling")
    click_bottom_tab(1)
    click_bottom_tab(0)
    restored = scroll_visible("滚动测试-")
    if not restored:
        raise AssertionError("task list rows are missing after tab restoration")
    delta = max(abs(after_scroll[key] - restored.get(key, -10000)) for key in after_scroll)
    if delta > 3:
        raise AssertionError(f"task scroll position changed after tab switch: {delta}")
    return {
        "pass": True,
        "note": "任务列表滚动后切到矩阵再返回，可见滚动测试行位置保持在 3px 内。",
        "visibleRows": len(restored),
        "maxDeltaPx": delta,
    }


def matrix_scroll_restore() -> dict[str, object]:
    base.seed("matrix")
    insert_tasks("matrix-scroll", 20)
    base.force_stop()
    base.launch_entry()
    wait_label("矩阵")
    click_bottom_tab(1)
    ensure_drawer_closed()
    control_before = find("规划下季度路线并整理跨端组件验收计划")
    if control_before is None:
        raise AssertionError("second-quadrant control task is missing")
    before = scroll_visible("滚动测试-")
    if not before:
        raise AssertionError("first quadrant dense rows are missing")
    hdc("shell", "uitest", "uiInput", "swipe", "300", "1200", "300", "800", "600")
    base.wait(1.0)
    after = scroll_visible("滚动测试-")
    control_after = find("规划下季度路线并整理跨端组件验收计划")
    if after == before:
        raise AssertionError("first quadrant did not scroll independently")
    if control_after is None or abs(control_after[1] - control_before[1]) > 2:
        raise AssertionError("second quadrant moved while scrolling the first quadrant")
    click_bottom_tab(0)
    click_bottom_tab(1)
    restored = scroll_visible("滚动测试-")
    if not restored:
        raise AssertionError("matrix rows are missing after tab restoration")
    delta = max(abs(after[key] - restored.get(key, -10000)) for key in after)
    if delta > 3:
        raise AssertionError(f"matrix scroll position changed after tab switch: {delta}")
    return {
        "pass": True,
        "note": "第一象限独立滚动，第二象限位置不变；切到任务再返回后滚动位置保持。",
        "firstQuadrantRows": len(restored),
        "maxDeltaPx": delta,
    }


def font200_labels() -> dict[str, object]:
    base.set_system_font_slider(0.98)
    base.set_product_theme("浅色")
    base.seed("today")
    base.launch_entry()
    wait_label("整理本周项目计划")
    reset_filter_today()
    today_title = find("今天")
    if today_title is None or today_title[2] > 1170:
        raise AssertionError("today title is missing or outside the viewport")
    if find("整理本周项目计划") is None:
        raise AssertionError("task title is missing at maximum font scale")
    base.seed("inbox")
    base.force_stop()
    base.launch_entry()
    open_inbox()
    apply_inbox_filter()
    wait_label("归档本周会议记录")
    if find("筛选") is None or find("工作 · #本周") is None:
        raise AssertionError("filter labels are missing at maximum font scale")
    if find("归档本周会议记录") is None:
        raise AssertionError("inbox task title is missing at maximum font scale")
    base.open_drawer()
    wait_label("本周重点")
    drawer_labels = ["未来 7 天", "本周重点", "产品发布"]
    for label in drawer_labels:
        box = find(label, 700)
        if box is None or box[2] > 984:
            raise AssertionError(f"drawer label is missing or clipped: {label}")
    base.key_back()
    base.wait(0.6)
    click_bottom_tab(1)
    if find("矩阵") is None or find("重要且紧急") is None:
        raise AssertionError("matrix title is missing at maximum font scale")
    return {
        "pass": True,
        "note": "最大系统字号下今天标题、筛选、任务标题、抽屉入口和矩阵标题均在视口内。",
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--skip-font", action="store_true")
    parser.add_argument("--font-only", action="store_true")
    args = parser.parse_args()
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    report_path = EVIDENCE / "behavior-verification.json"
    if report_path.exists():
        report = json.loads(report_path.read_text(encoding="utf-8"))
    else:
        report = {
            "generatedAt": datetime.now().astimezone().isoformat(timespec="seconds"),
            "device": "127.0.0.1:15556",
            "viewport": "390x844",
            "pass": False,
            "status": "partial",
            "steps": {},
        }

    def save_report(status: str = "partial") -> None:
        steps = report.get("steps", {})
        values = [
            value for value in steps.values()
            if isinstance(value, dict) and value.get("pass") is not None
        ]
        report["status"] = status
        report["pass"] = bool(values) and all(value.get("pass") for value in values) and (
            status == "complete"
        )
        report_path.write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )

    def run_step(name: str, action) -> None:
        try:
            report["steps"][name] = action()
        except Exception as error:
            report["steps"][name] = {"pass": False, "note": str(error)}
            print(f"WARN {name}: {error}", file=sys.stderr)
        save_report()

    try:
        if not args.font_only:
            base.set_system_font_slider(0.5)
            base.set_product_theme("浅色")
            run_step("completeUndo", complete_and_undo)
            run_step("filterApplyClear", apply_and_clear_filter)
            run_step("switchTaskViews", switch_views)
            run_step("drawerOpenClose", open_close_drawer)
            run_step("taskRowsSurviveTabSwitch", task_rows_survive_tab_switch)
            run_step("taskScrollRestore", task_scroll_restore)
            run_step("matrixIndependentScrollRestore", matrix_scroll_restore)
        if not args.skip_font:
            run_step("font200Labels", font200_labels)
        save_report("partial" if args.skip_font and not args.font_only else "complete")
    except Exception as error:
        report["steps"]["error"] = {"pass": False, "note": str(error)}
        save_report("partial")
        print(f"ERROR: {error}", file=sys.stderr)
    finally:
        try:
            if not args.skip_font or args.font_only:
                base.set_system_font_slider(0.5)
                base.set_product_theme("浅色")
        except Exception as restore_error:
            print(f"WARN restore failed: {restore_error}", file=sys.stderr)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0 if report.get("pass") else 1


if __name__ == "__main__":
    raise SystemExit(main())
