#!/usr/bin/env python3
"""Seed deterministic HarmonyOS M8 filter/search fixtures."""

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
REMOTE_SQL = "/data/local/tmp/qh_task_filter_fixture.sql"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
PREFERENCES_PATH = (
    "/data/app/el2/100/base/com.qinghui.tasks/haps/entry/preferences/qinghui_settings"
)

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


def repeat_daily(base: date, start_delta: int) -> str:
    return compact({
        "enabled": True,
        "type": "daily",
        "interval": 1,
        "endType": "never",
        "excludeDates": [],
        "instances": {},
        "baseDate": iso(base, start_delta),
    })


def fixture_tasks(base: date) -> list[dict[str, object]]:
    return [
        {
            "id": "today-work-high",
            "title": "提交周报",
            "note": "整理发布范围并确认负责人",
            "projectId": "project-work",
            "categoryId": "category-work",
            "tagIds": ["tag-meeting"],
            "scheduleDate": iso(base, 0),
            "scheduleTime": "09:30",
            "priority": "high",
        },
        {
            "id": "today-work-low",
            "title": "回复合作方邮件",
            "note": "确认明天会议时间",
            "projectId": "project-work",
            "categoryId": "category-work",
            "tagIds": ["tag-meeting"],
            "scheduleDate": iso(base, 0),
            "scheduleTime": "11:00",
            "priority": "low",
        },
        {
            "id": "today-life-high",
            "title": "购买牛奶",
            "note": "回家的路上",
            "projectId": "inbox",
            "categoryId": "category-life",
            "tagIds": ["tag-home"],
            "scheduleDate": iso(base, 0),
            "scheduleTime": "18:00",
            "priority": "high",
        },
        {
            "id": "inbox-publish",
            "title": "检查发布清单",
            "note": "发布后回归首页和搜索",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "20:00",
            "priority": "high",
        },
        {
            "id": "overdue-work-high",
            "title": "逾期评审",
            "note": "上周遗留",
            "projectId": "project-work",
            "categoryId": "category-work",
            "tagIds": ["tag-meeting"],
            "scheduleDate": iso(base, -2),
            "endDate": iso(base, -1),
            "priority": "high",
        },
        {
            "id": "future-work-medium",
            "title": "下周方案",
            "note": "未来三天内",
            "projectId": "project-work",
            "categoryId": "category-work",
            "tagIds": ["tag-meeting"],
            "scheduleDate": iso(base, 3),
            "scheduleTime": "14:00",
            "priority": "medium",
        },
        {
            "id": "future-window-edge",
            "title": "第七天边界",
            "note": "未来七天包含今天",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 6),
            "priority": "none",
        },
        {
            "id": "future-outside",
            "title": "窗口外计划",
            "note": "不应进入未来七天筛选",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 7),
            "priority": "none",
        },
        {
            "id": "undated-life",
            "title": "随手整理",
            "note": "没有日期的任务",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": "",
            "priority": "none",
        },
        {
            "id": "cross-day",
            "title": "跨日冲刺",
            "note": "覆盖今天和未来两天",
            "projectId": "project-work",
            "categoryId": "category-study",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "16:00",
            "endDate": iso(base, 2),
            "endTime": "18:00",
            "priority": "medium",
        },
        {
            "id": "repeat-daily",
            "title": "每日复盘",
            "note": "重复实例按日期窗口投影",
            "projectId": "project-work",
            "categoryId": "category-work",
            "tagIds": ["tag-meeting"],
            "scheduleDate": iso(base, -3),
            "scheduleTime": "21:30",
            "repeatJson": repeat_daily(base, -3),
            "priority": "medium",
        },
        {
            "id": "completed-today",
            "title": "今天已完成",
            "note": "默认筛选应隐藏",
            "projectId": "project-work",
            "categoryId": "category-work",
            "tagIds": ["tag-meeting"],
            "scheduleDate": iso(base, 0),
            "priority": "high",
            "completed": True,
        },
        {
            "id": "meeting-note",
            "title": "会议纪要",
            "note": "只带会议标签",
            "projectId": "project-work",
            "categoryId": "category-work",
            "tagIds": ["tag-meeting"],
            "scheduleDate": iso(base, 0),
            "scheduleTime": "15:00",
            "priority": "none",
        },
    ]


def build_sql(base: date) -> str:
    now = int(time.time() * 1000)
    lines = [
        "PRAGMA foreign_keys=OFF;",
        "BEGIN IMMEDIATE;",
        "DELETE FROM task_filters;",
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
        ("category-work", "工作分类", "#4D6EF5", "💼"),
        ("category-study", "学习", "#0F7C83", "📖"),
        ("category-temp", "临时分类", "#B86A18", "📝"),
    ]
    for index, (category_id, name, color, icon) in enumerate(categories):
        lines.append(
            "INSERT INTO categories (id, name, color, icon, updated_at) VALUES "
            f"({quote(category_id)}, {quote(name)}, {quote(color)}, "
            f"{quote(icon)}, {now - index});"
        )
    tags = [
        ("tag-meeting", "project-work", "会议"),
        ("tag-home", "inbox", "家庭"),
    ]
    for index, (tag_id, project_id, name) in enumerate(tags):
        lines.append(
            "INSERT INTO tags (id, project_id, name, updated_at) VALUES "
            f"({quote(tag_id)}, {quote(project_id)}, {quote(name)}, {now - index});"
        )
    for index, task in enumerate(fixture_tasks(base)):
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
    parser.add_argument("--base-date", type=date.fromisoformat, default=date.today())
    parser.add_argument("--no-restart", action="store_true")
    args = parser.parse_args()
    sql = build_sql(args.base_date)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".sql", delete=False) as handle:
        handle.write(sql)
        local_sql = Path(handle.name)
    try:
        hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
        hdc(
            "shell",
            f"rm -f {PREFERENCES_PATH} {PREFERENCES_PATH}.lock "
            f"{PREFERENCES_PATH}-wal {PREFERENCES_PATH}-shm",
            check=False,
        )
        hdc("file", "send", str(local_sql), REMOTE_SQL)
        result = hdc("shell", f"cat {REMOTE_SQL} | sqlite3 {DB_PATH}")
        if result.stderr.strip():
            print(result.stderr.strip())
        count = hdc(
            "shell",
            f"sqlite3 {DB_PATH} 'SELECT COUNT(*) FROM tasks WHERE deleted = 0;'",
        ).stdout.strip()
        print(f"seeded M8 filters scenario baseDate={args.base_date.isoformat()}")
        print(f"tasks={count}")
        if not args.no_restart:
            hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
            time.sleep(1.8)
    finally:
        local_sql.unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
