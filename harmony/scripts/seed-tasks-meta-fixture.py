#!/usr/bin/env python3
"""Seed deterministic HarmonyOS M7 task-view and metadata fixtures."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import tempfile
import time
from datetime import date, timedelta
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
REPO_DIR = SCRIPT_DIR.parent.parent
HDC = os.environ.get(
    "HDC_BIN",
    str(
        Path(os.environ.get("DEVECO_SDK_HOME", "")).expanduser()
        / "default/openharmony/toolchains/hdc"
    ),
)
if not Path(HDC).exists():
    HDC = shutil.which("hdc") or "hdc"
TARGET = os.environ.get("QH_HDC_TARGET", "127.0.0.1:15556")
REMOTE_SQL = "/data/local/tmp/qh_tasks_meta_fixture.sql"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"

COLUMNS = [
    "id", "title", "note", "project_id", "category_id", "tag_ids_json",
    "schedule_date", "schedule_time", "end_date", "end_time", "url",
    "priority", "completed", "pinned", "parent_id", "checklist_json",
    "reminders_json", "repeat_json", "kanban_status", "version",
    "updated_at", "dirty", "deleted",
]


def run(args: list[str], check: bool = True) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(args, text=True, capture_output=True)
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(args)}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def hdc(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return run([HDC, "-t", TARGET, *map(str, args)], check=check)


def quote(value: object) -> str:
    if value is None:
        return "NULL"
    if isinstance(value, bool):
        return "1" if value else "0"
    if isinstance(value, (int, float)):
        return str(value)
    return "'" + str(value).replace("'", "''") + "'"


def iso(base: date, delta: int | None) -> str:
    return "" if delta is None else (base + timedelta(days=delta)).isoformat()


def compact(value: object) -> str:
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def repeat_daily(base: date) -> str:
    return compact({
        "enabled": True,
        "type": "daily",
        "interval": 1,
        "endType": "never",
        "excludeDates": [],
        "instances": {},
        "baseDate": base.isoformat(),
    })


def fixture_tasks(base: date, scenario: str) -> list[dict[str, object]]:
    now = int(time.time() * 1000)
    daily = {
        "id": "repeat-daily",
        "title": "每日复盘",
        "note": "重复任务按查询窗口动态投影",
        "projectId": "project-work",
        "categoryId": "category-work",
        "tagIds": ["tag-meeting"],
        "scheduleDate": iso(base, 0),
        "scheduleTime": "21:30",
        "repeatJson": repeat_daily(base),
        "priority": "medium",
    }
    common = [
        {
            "id": "today-only",
            "title": "今天任务",
            "note": "今天页负责，不进入未来分组",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "09:00",
            "priority": "high",
        },
        {
            "id": "overdue-only",
            "title": "逾期任务",
            "note": "逾期任务不进入未来分组",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, -2),
            "priority": "high",
        },
        {
            "id": "future-one",
            "title": "明天交付",
            "note": "未来第一天",
            "projectId": "project-work",
            "categoryId": "category-work",
            "tagIds": ["tag-meeting", "tag-delete"],
            "scheduleDate": iso(base, 1),
            "scheduleTime": "10:00",
            "priority": "high",
        },
        {
            "id": "cross-day",
            "title": "跨日冲刺",
            "note": "覆盖未来三个日期",
            "projectId": "project-work",
            "categoryId": "category-study",
            "scheduleDate": iso(base, 1),
            "scheduleTime": "14:00",
            "endDate": iso(base, 3),
            "endTime": "18:00",
            "priority": "medium",
        },
        {
            "id": "future-six",
            "title": "第六天复盘",
            "note": "窗口最后一天",
            "projectId": "inbox",
            "categoryId": "category-study",
            "scheduleDate": iso(base, 6),
            "scheduleTime": "18:00",
            "priority": "low",
        },
        {
            "id": "future-seven",
            "title": "窗口外任务",
            "note": "不应出现在未来视图",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 7),
        },
        {
            "id": "future-completed",
            "title": "未来已完成",
            "note": "验证展开、折叠和隐藏",
            "projectId": "project-work",
            "categoryId": "category-work",
            "scheduleDate": iso(base, 2),
            "scheduleTime": "11:00",
            "completed": True,
        },
        {
            "id": "archive-completed",
            "title": "归档已完成",
            "note": "归档页可取消完成",
            "projectId": "project-old",
            "categoryId": "category-life",
            "scheduleDate": iso(base, -4),
            "completed": True,
        },
        daily,
    ]
    if scenario == "empty":
        return []
    return common


def build_sql(base: date, scenario: str) -> str:
    now = int(time.time() * 1000)
    tasks = fixture_tasks(base, scenario)
    lines = [
        "PRAGMA foreign_keys=OFF;",
        "BEGIN IMMEDIATE;",
        "DELETE FROM tasks;",
        "DELETE FROM tags;",
        "DELETE FROM categories;",
        "DELETE FROM projects;",
    ]
    projects = [
        ("inbox", "收集箱", 0),
        ("project-work", "工作", 0),
        ("project-old", "旧项目", 1),
    ]
    for index, (project_id, name, archived) in enumerate(projects):
        lines.append(
            "INSERT INTO projects (id, name, archived, updated_at) VALUES "
            f"({quote(project_id)}, {quote(name)}, {archived}, {now - index});"
        )
    categories = [
        ("category-life", "生活", "#4FAF91", "☘️"),
        ("category-work", "工作", "#4D6EF5", "💼"),
        ("category-study", "学习", "#0F7C83", "📖"),
    ]
    for index, (category_id, name, color, icon) in enumerate(categories):
        lines.append(
            "INSERT INTO categories (id, name, color, icon, updated_at) VALUES "
            f"({quote(category_id)}, {quote(name)}, {quote(color)}, "
            f"{quote(icon)}, {now - index});"
        )
    tags = [
        ("tag-meeting", "project-work", "会议"),
        ("tag-delete", "project-work", "待删"),
        ("tag-inbox", "inbox", "稍后"),
    ]
    for index, (tag_id, project_id, name) in enumerate(tags):
        lines.append(
            "INSERT INTO tags (id, project_id, name, updated_at) VALUES "
            f"({quote(tag_id)}, {quote(project_id)}, {quote(name)}, {now - index});"
        )
    for index, task in enumerate(tasks):
        values = [
            task["id"],
            task["title"],
            task.get("note", ""),
            task.get("projectId", "inbox"),
            task.get("categoryId", "category-life"),
            compact(task.get("tagIds", [])),
            task.get("scheduleDate", ""),
            task.get("scheduleTime", ""),
            task.get("endDate", ""),
            task.get("endTime", ""),
            task.get("url", ""),
            task.get("priority", "none"),
            bool(task.get("completed", False)),
            bool(task.get("pinned", False)),
            task.get("parentId", ""),
            compact(task.get("checklist", [])),
            compact(task.get("reminders", [])),
            task.get("repeatJson", ""),
            task.get("kanbanStatus", ""),
            1,
            now - index * 1000,
            1,
            0,
        ]
        lines.append(
            f"INSERT INTO tasks ({', '.join(COLUMNS)}) VALUES "
            f"({', '.join(quote(value) for value in values)});"
        )
    lines.extend(["COMMIT;", "PRAGMA wal_checkpoint(TRUNCATE);"])
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("scenario", choices=["all", "empty"])
    parser.add_argument("--base-date", type=date.fromisoformat, default=date.today())
    parser.add_argument("--no-restart", action="store_true")
    args = parser.parse_args()
    sql = build_sql(args.base_date, args.scenario)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".sql", delete=False) as handle:
        handle.write(sql)
        local_sql = Path(handle.name)
    try:
        hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
        hdc("file", "send", str(local_sql), REMOTE_SQL)
        result = hdc("shell", f"cat {REMOTE_SQL} | sqlite3 {DB_PATH}")
        if result.stderr.strip():
            print(result.stderr.strip())
        count = hdc(
            "shell",
            f"sqlite3 {DB_PATH} 'SELECT COUNT(*) FROM tasks WHERE deleted = 0;'",
        ).stdout
        print(f"seeded scenario={args.scenario} baseDate={args.base_date.isoformat()}")
        print(f"tasks={count.strip()}")
        if not args.no_restart:
            hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
            time.sleep(1.5)
    finally:
        local_sql.unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
