#!/usr/bin/env python3
"""Seed deterministic HarmonyOS M12 Form Kit fixtures."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import tempfile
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
REMOTE_SQL = "/data/local/tmp/qh_form_fixture.sql"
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


def weekly_repeat(base: date, start_delta: int) -> str:
    start = base + timedelta(days=start_delta)
    return compact({
        "enabled": True,
        "type": "weekly",
        "interval": 1,
        "weekDays": [(start.weekday() + 1) % 7],
        "endType": "never",
        "excludeDates": [],
        "instances": {},
        "baseDate": start.isoformat(),
    })


def today_tasks(base: date) -> list[dict[str, object]]:
    return [
        {
            "id": "card-overdue",
            "title": "逾期合同复盘",
            "note": "固定合成逾期任务",
            "projectId": "project-work",
            "categoryId": "category-work",
            "scheduleDate": iso(base, -2),
            "scheduleTime": "09:30",
            "priority": "high",
        },
        {
            "id": "card-today-anytime",
            "title": "整理桌面",
            "note": "无具体时间",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "priority": "none",
        },
        {
            "id": "card-today-early",
            "title": "晨会纪要",
            "note": "08:30 合成任务",
            "projectId": "project-work",
            "categoryId": "category-work",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "08:30",
            "priority": "high",
        },
        {
            "id": "card-today-mid",
            "title": "发布评审",
            "note": "10:00 合成任务",
            "projectId": "project-work",
            "categoryId": "category-work",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "10:00",
            "priority": "medium",
        },
        {
            "id": "card-long",
            "title": "这是一条用于验证超长标题不会撑破桌面卡片布局的固定合成任务标题",
            "note": "超长标题截断",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "15:00",
            "priority": "none",
        },
        {
            "id": "card-repeat",
            "title": "每周项目复盘",
            "note": "重复实例应同时覆盖逾期与今天",
            "projectId": "project-work",
            "categoryId": "category-work",
            "scheduleDate": iso(base, -14),
            "scheduleTime": "17:30",
            "repeatJson": weekly_repeat(base, -14),
            "priority": "medium",
        },
        {
            "id": "card-today-late",
            "title": "购买牛奶",
            "note": "18:30 合成任务",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "18:30",
            "priority": "low",
        },
        {
            "id": "card-completed",
            "title": "今天已完成",
            "note": "不应进入卡片",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "07:00",
            "completed": True,
        },
        {
            "id": "card-deleted",
            "title": "今天已删除",
            "note": "不应进入卡片",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "06:30",
            "deleted": True,
        },
        {
            "id": "card-abandoned",
            "title": "今天已放弃",
            "note": "不应进入卡片",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "scheduleTime": "06:00",
            "kanbanStatus": "abandoned",
        },
        {
            "id": "card-undated",
            "title": "无日期任务",
            "note": "不应进入卡片",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": "",
        },
    ]


def upcoming_tasks(base: date) -> list[dict[str, object]]:
    return [
        {
            "id": "card-next-1",
            "title": "明天评审材料",
            "note": "未来第一天",
            "projectId": "project-work",
            "categoryId": "category-work",
            "scheduleDate": iso(base, 1),
            "scheduleTime": "09:00",
            "priority": "high",
        },
        {
            "id": "card-next-3",
            "title": "三天后的客户回访",
            "note": "未来第三天",
            "projectId": "project-work",
            "categoryId": "category-work",
            "scheduleDate": iso(base, 3),
            "scheduleTime": "18:00",
            "priority": "medium",
        },
        {
            "id": "card-next-7",
            "title": "第七天归档",
            "note": "未来第七天",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 7),
            "priority": "low",
        },
        {
            "id": "card-next-outside",
            "title": "窗口外计划",
            "note": "不应进入未来七天卡片",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 8),
        },
    ]


def empty_tasks(base: date) -> list[dict[str, object]]:
    return [
        {
            "id": "card-empty-completed",
            "title": "卡片空态已完成",
            "note": "不应显示",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "completed": True,
        },
        {
            "id": "card-empty-abandoned",
            "title": "卡片空态已放弃",
            "note": "不应显示",
            "projectId": "inbox",
            "categoryId": "category-life",
            "scheduleDate": iso(base, 0),
            "kanbanStatus": "abandoned",
        },
    ]


def single_account_task(base: date, account: str) -> list[dict[str, object]]:
    return [{
        "id": f"card-account-{account.lower()}",
        "title": f"账号 {account} 私有任务",
        "note": "账号切换卡片隔离固定数据",
        "projectId": "inbox",
        "categoryId": "category-life",
        "scheduleDate": iso(base, 0),
        "scheduleTime": "11:00",
        "priority": "high",
    }]


def fixture_tasks(base: date, scenario: str) -> list[dict[str, object]]:
    if scenario == "today":
        return today_tasks(base)
    if scenario == "upcoming":
        return upcoming_tasks(base)
    if scenario == "empty":
        return empty_tasks(base)
    if scenario == "account-a":
        return single_account_task(base, "A")
    if scenario == "account-b":
        return single_account_task(base, "B")
    raise ValueError(f"unknown scenario: {scenario}")


def build_sql(base: date, scenario: str) -> str:
    import time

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
    ]
    for index, (project_id, name, archived) in enumerate(projects):
        lines.append(
            "INSERT INTO projects (id, name, archived, updated_at) VALUES "
            f"({quote(project_id)}, {quote(name)}, {archived}, {now - index});"
        )
    categories = [
        ("category-life", "生活", "#4FAF91", "☘️"),
        ("category-work", "工作", "#4D6EF5", "💼"),
    ]
    for index, (category_id, name, color, icon) in enumerate(categories):
        lines.append(
            "INSERT INTO categories (id, name, color, icon, updated_at) VALUES "
            f"({quote(category_id)}, {quote(name)}, {quote(color)}, "
            f"{quote(icon)}, {now - index});"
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
            bool(task.get("deleted", False)),
        ]
        lines.append(
            f"INSERT INTO tasks ({', '.join(COLUMNS)}) VALUES "
            f"({', '.join(quote(value) for value in values)});"
        )
    lines.extend(["COMMIT;", "PRAGMA wal_checkpoint(TRUNCATE);"])
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "scenario",
        choices=["today", "upcoming", "empty", "account-a", "account-b"],
    )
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
    finally:
        local_sql.unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
