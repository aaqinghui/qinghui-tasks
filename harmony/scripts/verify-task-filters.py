#!/usr/bin/env python3
"""Verify HarmonyOS M8 combined filters, saved filters and scoped search."""

from __future__ import annotations

import importlib.util
import json
import os
import re
import sys
import time
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
REPO_DIR = SCRIPT_DIR.parent.parent
REPORT_PATH = REPO_DIR / "docs/harmony/evidence/task-filters/verification.json"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
FILTER_NAME = "本周重点"
FILTER_EDITED = "本周重点-改"


def load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


meta = load_module("task_filter_meta", SCRIPT_DIR / "verify-tasks-meta.py")
base = meta.base


def sql(query: str) -> str:
    return meta.sql(query)


def labels() -> list[str]:
    return meta.tree_labels()


def assert_tree(present: tuple[str, ...], absent: tuple[str, ...]) -> None:
    current = set(labels())
    missing = [label for label in present if label not in current]
    unexpected = [label for label in absent if label in current]
    if missing:
        raise AssertionError(f"labels missing: {missing}")
    if unexpected:
        raise AssertionError(f"labels should be absent: {unexpected}")


def click_last(label: str) -> None:
    nodes = meta.nodes_by_label(label)
    if not nodes:
        raise AssertionError(f"label not found: {label}")
    base.click_point(*meta.node_center(nodes[-1]))


def accept_notification_permission_if_present() -> None:
    allow = base.find_label("允许")
    if allow is None:
        return
    base.click_point(*meta.node_center(allow))
    base.wait(0.8)


def wait_meta_count(expected: int, timeout: float = 8.0) -> None:
    expected_label = f"{expected} 项待完成"
    if base.find_label(expected_label) is not None:
        return
    try:
        base.wait_label(expected_label, timeout)
    except AssertionError:
        counts = [label for label in labels() if label.endswith("项待完成")]
        raise AssertionError(f"pending count mismatch, expected {expected}, labels={counts}")


def open_filter_sheet() -> None:
    click_last("筛选")
    base.wait_label("筛选任务")


def scroll_sheet_down() -> None:
    base.hdc(
        "shell", "uitest", "uiInput", "fling",
        "600", "1950", "600", "950", "900", "450",
    )
    base.wait(0.6)


def scroll_sheet_top() -> None:
    for _ in range(2):
        base.hdc(
            "shell", "uitest", "uiInput", "fling",
            "600", "1050", "600", "2050", "900", "450",
        )
        base.wait(0.35)


def enter_filter_name(name: str) -> None:
    field = base.find_text_input("例如：本周工作重点")
    if field is None:
        scroll_sheet_top()
        field = base.find_text_input("例如：本周工作重点")
    if field is None:
        raise AssertionError("filter name input not found")
    x, y = base.bounds_center(field["attributes"]["bounds"])
    base.click_point(x, y)
    base.input_text(x, y, name)
    base.key_back()


def create_today_combined_filter() -> None:
    print("phase: combined today filter", flush=True)
    open_filter_sheet()
    click_last("工作")
    click_last("工作分类")
    click_last("#会议")
    scroll_sheet_down()
    click_last("高")
    click_last("今天")
    enter_filter_name(FILTER_NAME)
    click_last("保存筛选器")
    meta.wait_absent_label("筛选任务")
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天")
    wait_meta_count(1)
    first = sql(
        "SELECT name || '|' || criteria_json || '|' || version || '|' || deleted "
        "FROM task_filters WHERE name='本周重点';"
    )
    if not first.startswith(
        '本周重点|{"projectId":"project-work","categoryId":"category-work",'
    ):
        raise AssertionError(f"saved filter payload mismatch: {first}")
    if not first.endswith("|1|0"):
        raise AssertionError(f"saved filter version/deleted mismatch: {first}")
    assert_tree(
        ("提交周报", "今天"),
        ("回复合作方邮件", "购买牛奶", "跨日冲刺", "今天已完成"),
    )


def reset_filter() -> None:
    open_filter_sheet()
    click_last("重置")
    click_last("应用")
    meta.wait_absent_label("筛选任务")
    wait_meta_count(9)
    base.wait_label("全部任务")


def apply_saved_chip(name: str) -> None:
    for _ in range(3):
        node = base.find_label(name)
        if node is not None:
            base.click_point(*meta.node_center(node))
            base.wait(0.9)
            return
        base.hdc(
            "shell", "uitest", "uiInput", "fling",
            "1000", "386", "160", "386", "700", "450",
        )
        base.wait(0.45)
    raise AssertionError(f"saved filter chip not reachable: {name}")


def restart_and_verify_filter() -> dict[str, object]:
    print("phase: restart and state retention", flush=True)
    base.force_stop()
    base.wait(0.6)
    base.launch_entry()
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天", 12)
    accept_notification_permission_if_present()
    wait_meta_count(1)

    base.click_label("矩阵")
    base.wait_label("矩阵")
    base.click_label("任务")
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天")
    wait_meta_count(1)

    base.click_label("提交周报")
    base.wait_label("保存任务")
    base.key_back()
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天")
    wait_meta_count(1)
    reset_filter()
    apply_saved_chip(FILTER_NAME)
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天")
    wait_meta_count(1)
    return {
        "restart": "active filter restored",
        "savedChip": "quick switch restored combined criteria",
        "tabSwitch": "filter retained across matrix and tasks",
        "editorReturn": "filter retained after editor",
    }


def edit_filter_in_management() -> dict[str, object]:
    print("phase: management edit and tombstone", flush=True)
    meta.open_management()
    base.click_label("筛选器")
    base.wait_label(FILTER_NAME)
    meta.nearest_action(FILTER_NAME, "编辑")
    base.wait_label("编辑筛选器")
    field = base.find_text_input("例如：本周工作重点")
    if field is None:
        raise AssertionError("edit filter name input not found")
    bounds = field["attributes"]["bounds"]
    values = bounds.replace("[", "").replace("]", ",").split(",")
    left, top, right, bottom = map(int, values[:4])
    x = right - 40
    y = (top + bottom) // 2
    base.click_point(x, y)
    base.input_text(x, y, "-改")
    base.key_back()
    click_last("保存修改")
    meta.wait_absent_label("编辑筛选器")
    base.wait_label(FILTER_EDITED)
    version = int(sql(
        "SELECT version FROM task_filters WHERE name='本周重点-改';"
    ))
    if version < 2:
        raise AssertionError(f"edited filter version did not increase: {version}")
    base.key_back()
    base.wait_label("清辉清单")
    base.key_back()
    base.wait_label("工作 · 工作分类 · #会议 · 高优先级 · 今天")
    wait_meta_count(1)

    meta.open_management()
    base.click_label("筛选器")
    meta.nearest_action(FILTER_EDITED, "删除")
    base.wait_label("删除筛选器？")
    click_last("删除")
    meta.wait_absent_label(FILTER_EDITED)
    tombstone = sql(
        "SELECT deleted || '|' || version FROM task_filters "
        "WHERE name='本周重点-改';"
    )
    if not tombstone.endswith("|3"):
        raise AssertionError(f"filter tombstone version mismatch: {tombstone}")
    base.key_back()
    base.wait_label("清辉清单")
    base.key_back()
    base.wait_label("全部任务")
    wait_meta_count(9)
    return {
        "edit": "name and version persisted",
        "delete": "row hidden, tombstone retained",
        "activeDeleteReturn": "active criteria returned to all",
        "tombstone": tombstone,
    }


def create_category_only_filter(
    name: str,
    categoryLabel: str,
    expectedSummary: str,
) -> None:
    open_filter_sheet()
    click_last(categoryLabel)
    enter_filter_name(name)
    click_last("保存筛选器")
    meta.wait_absent_label("筛选任务")
    base.wait_label(expectedSummary)


def open_search() -> None:
    base.click_point(925, 178)
    base.wait_label("搜索")


def delete_current_filter() -> None:
    open_filter_sheet()
    if base.find_label("删除筛选器") is None:
        raise AssertionError("active filter delete action missing")
    click_last("删除筛选器")
    base.wait_label("删除筛选器？")
    click_last("删除")
    meta.wait_absent_label("筛选任务")
    base.wait_label("全部任务")
    wait_meta_count(9)


def verify_dangling_tag_label() -> dict[str, object]:
    print("phase: dangling tag", flush=True)
    create_category_only_filter("仅会议", "#会议", "#会议")
    meta.open_management()
    base.click_label("标签")
    base.wait_label("工作")
    meta.nearest_action("会议", "删除")
    base.wait_label("删除标签？")
    click_last("删除")
    meta.wait_absent_label("会议")
    if sql("SELECT COUNT(*) FROM tags WHERE id='tag-meeting';") != "0":
        raise AssertionError("meeting tag was not deleted")
    accept_notification_permission_if_present()
    base.key_back()
    base.wait_label("清辉清单")
    base.key_back()
    base.wait_label("全部任务")
    if any("#会议" in label for label in labels()):
        raise AssertionError("dangling tag remained in the current filter summary")
    wait_meta_count(9)
    return {"tag": "deleted; active filter fell back to all without dangling #会议"}


def verify_dangling_category_label() -> dict[str, object]:
    print("phase: dangling category", flush=True)
    create_category_only_filter("临时筛选", "临时分类", "临时分类")
    wait_meta_count(0)
    meta.open_management()
    base.click_label("分类")
    base.wait_label("临时分类")
    meta.nearest_action("临时分类", "删除")
    base.wait_label("删除分类？")
    click_last("删除")
    meta.wait_absent_label("临时分类")
    if sql("SELECT COUNT(*) FROM categories WHERE id='category-temp';") != "0":
        raise AssertionError("temporary category was not deleted")
    accept_notification_permission_if_present()
    base.key_back()
    base.wait_label("清辉清单")
    base.key_back()
    base.wait_label("全部任务")
    wait_meta_count(9)
    return {"category": "deleted; active filter fell back to all"}


def verify_search_scope() -> dict[str, object]:
    print("phase: scoped search", flush=True)
    create_category_only_filter("搜索范围", "工作分类", "工作分类")
    wait_meta_count(6)
    open_search()
    base.click_label("当前范围")
    base.wait_label("6 个结果")
    assert_tree(
        ("提交周报", "回复合作方邮件", "会议纪要", "每日复盘"),
        ("检查发布清单",),
    )

    field = base.find_text_input("搜索标题或描述")
    if field is None:
        raise AssertionError("search input not found")
    x, y = base.bounds_center(field["attributes"]["bounds"])
    base.click_point(x, y)
    base.input_text(x, y, "发布")
    base.key_back()
    base.wait_label("1 个结果")
    assert_tree(("提交周报",), ("检查发布清单",))

    base.click_label("提交周报")
    base.wait_label("保存任务")
    base.key_back()
    base.wait_label("搜索")
    base.wait_label("发布")
    base.wait_label("1 个结果")
    meta.require_label("提交周报")

    task = base.find_label("提交周报")
    if task is None:
        raise AssertionError("search result disappeared before completion")
    _, task_y = meta.node_center(task)
    base.click_point(145, task_y)
    base.wait_label("0 个结果")
    base.wait_label("发布")
    if sql("SELECT completed FROM tasks WHERE id='today-work-high';") != "1":
        raise AssertionError("search completion did not persist")
    base.key_back()
    base.wait_label("工作分类")
    sql("UPDATE tasks SET completed=0 WHERE id='today-work-high';")
    base.force_stop()
    base.wait(0.5)
    base.launch_entry()
    base.wait_label("工作分类", 12)
    accept_notification_permission_if_present()
    wait_meta_count(6)
    return {
        "scope": "Today + category=工作分类 only",
        "titleDescription": "note match returned 提交周报",
        "editorReturn": "query 发布 and one result retained",
        "completion": "result count changed to 0 without clearing query",
    }


def verify_date_scopes() -> dict[str, object]:
    print("phase: date scopes", flush=True)
    reset_filter()
    meta.open_future()
    open_filter_sheet()
    scroll_sheet_down()
    click_last("未来 7 天")
    click_last("应用")
    meta.wait_absent_label("筛选任务")
    wait_meta_count(9)
    meta.scroll_to_top()
    assert_tree(("每日复盘", "跨日冲刺"), ("窗口外计划",))
    meta.scroll_until_label("下周方案")
    meta.scroll_until_label("第七天边界")
    meta.require_absent("窗口外计划")

    meta.open_drawer_safe()
    meta.click_drawer_item_safe("今天")
    meta.wait_absent_label("清辉清单")
    base.wait_label("今天")
    open_filter_sheet()
    scroll_sheet_down()
    click_last("已逾期")
    click_last("应用")
    meta.wait_absent_label("筛选任务")
    wait_meta_count(2)
    assert_tree(
        ("逾期评审", "每日复盘"),
        ("提交周报", "跨日冲刺"),
    )
    reset_filter()
    return {
        "nextSevenDaysUpcoming": "9 pending; daily, cross-day and day-6 tasks present",
        "overdueToday": "2 pending; latest repeat and ended cross-day task only",
    }


def verify_dangling_project_label() -> dict[str, object]:
    print("phase: dangling project", flush=True)
    create_category_only_filter("项目筛选", "工作", "工作")
    base.force_stop()
    base.wait(0.5)
    sql("DELETE FROM projects WHERE id='project-work';")
    base.launch_entry()
    base.wait_label("全部任务", 12)
    accept_notification_permission_if_present()
    wait_meta_count(9)
    if sql("SELECT COUNT(*) FROM tasks WHERE project_id='project-work';") == "0":
        raise AssertionError("simulated remote project delete also removed tasks")
    return {
        "project": "simulated remote delete; saved filter fell back to all",
        "tasksRetained": True,
    }


def main() -> int:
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
    accept_notification_permission_if_present()
    wait_meta_count(9)

    create_today_combined_filter()
    restart = restart_and_verify_filter()
    management = edit_filter_in_management()
    tag = verify_dangling_tag_label()
    category = verify_dangling_category_label()
    search = verify_search_scope()
    dates = verify_date_scopes()
    project = verify_dangling_project_label()

    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    REPORT_PATH.write_text(
        json.dumps({
            "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
            "target": base.TARGET,
            "schemaVersion": int(sql("PRAGMA user_version;")),
            "combinedFilter": {
                "pendingCount": 1,
                "summary": "工作 · 工作分类 · #会议 · 高优先级 · 今天",
            },
            "restart": restart,
            "management": management,
            "dangling": {
                "tag": tag,
                "category": category,
                "project": project,
            },
            "search": search,
            "dates": dates,
            "knownLimitations": [
                "The project delete path is simulated at SQLite level because the current product exposes archive, not hard delete.",
                "HTTP synchronization of task_filters remains outside M8.",
            ],
        }, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print("PASS: HarmonyOS filters, saved filters, tombstones and scoped search")
    print(f"report: {REPORT_PATH}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise
