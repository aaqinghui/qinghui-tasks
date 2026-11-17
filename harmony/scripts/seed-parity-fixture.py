#!/usr/bin/env python3
"""Seed HarmonyOS local tasks from design/parity/fixtures.json."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import date, timedelta
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
FIXTURES = REPO_DIR / "design/parity/fixtures.json"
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
REMOTE_SQL = "/data/local/tmp/qh_parity_fixture.sql"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"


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


def iso_date(base: date, offset: int | None) -> str:
    if offset is None:
        return ""
    return (base + timedelta(days=offset)).isoformat()


def compact_json(value: object) -> str:
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def build_sql(fixture: dict[str, object], screen: str, base: date) -> str:
    tasks = {
        task["id"]: task
        for task in fixture["tasks"]  # type: ignore[index]
    }
    screen_ids = fixture["screens"][screen]  # type: ignore[index]
    selected = [tasks[task_id] for task_id in screen_ids]
    now_ms = int(time.time() * 1000)
    lines = [
        "PRAGMA foreign_keys=OFF;",
        "BEGIN IMMEDIATE;",
        "DELETE FROM task_filters;",
        "DELETE FROM tasks;",
        "DELETE FROM tags;",
        "DELETE FROM categories;",
        "DELETE FROM projects;",
    ]
    for project in fixture["projects"]:  # type: ignore[index]
        lines.append(
            "INSERT INTO projects (id, name, archived, updated_at) VALUES "
            f"({quote(project['id'])}, {quote(project['name'])}, 0, {now_ms});"
        )
    for category in fixture["categories"]:  # type: ignore[index]
        lines.append(
            "INSERT INTO categories (id, name, color, icon, updated_at) VALUES "
            f"({quote(category['id'])}, {quote(category['name'])}, "
            f"{quote(category['color'])}, {quote(category['icon'])}, {now_ms});"
        )
    saved_filter_criteria = {
        "projectId": "全部",
        "categoryId": "全部",
        "tagId": "全部",
        "priority": "全部",
        "dateScope": "Next7Days",
        "includeCompleted": False,
    }
    lines.append(
        "INSERT INTO task_filters "
        "(id, name, criteria_json, version, updated_at, dirty, deleted) VALUES "
        f"('filter_week', '本周重点', {quote(compact_json(saved_filter_criteria))}, "
        f"1, {now_ms}, 0, 0);"
    )
    seen_tags: set[str] = set()
    for project in fixture["projects"]:  # type: ignore[index]
        for tag in project.get("tags", []):
            if tag["id"] in seen_tags:
                continue
            seen_tags.add(tag["id"])
            lines.append(
                "INSERT INTO tags (id, project_id, name, updated_at) VALUES "
                f"({quote(tag['id'])}, {quote(project['id'])}, "
                f"{quote(tag['name'])}, {now_ms});"
            )
    columns = [
        "id",
        "title",
        "note",
        "project_id",
        "category_id",
        "tag_ids_json",
        "schedule_date",
        "schedule_time",
        "end_date",
        "end_time",
        "url",
        "priority",
        "completed",
        "pinned",
        "parent_id",
        "checklist_json",
        "reminders_json",
        "repeat_json",
        "kanban_status",
        "version",
        "updated_at",
        "dirty",
        "deleted",
    ]
    for index, task in enumerate(selected):
        repeat = task.get("repeat")
        values = [
            task["id"],
            task["title"],
            task.get("note", ""),
            task["projectId"],
            task["categoryId"],
            compact_json(task.get("tagIds", [])),
            iso_date(base, task.get("dueOffsetDays")),
            task.get("time", ""),
            "",
            "",
            task.get("url", ""),
            task.get("priority", "none"),
            bool(task.get("completed", False)),
            False,
            "",
            compact_json(task.get("checklist", [])),
            "",
            compact_json(repeat) if repeat is not None else "",
            "",
            1,
            now_ms - index * 1000,
            False,
            False,
        ]
        lines.append(
            f"INSERT INTO tasks ({', '.join(columns)}) VALUES "
            f"({', '.join(quote(value) for value in values)});"
        )
    lines.extend([
        "COMMIT;",
        "PRAGMA wal_checkpoint(TRUNCATE);",
    ])
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "screen",
        choices=["today", "inbox", "quickAdd", "editor", "calendar", "matrix", "settings", "all"],
    )
    parser.add_argument("--fixtures", type=Path, default=FIXTURES)
    parser.add_argument("--base-date", type=date.fromisoformat, default=date.today())
    parser.add_argument("--no-restart", action="store_true")
    args = parser.parse_args()

    fixture = json.loads(args.fixtures.read_text(encoding="utf-8"))
    if args.screen == "all":
        screen_ids = [task["id"] for task in fixture["tasks"]]
        fixture_screen = fixture["screens"]
        fixture_screen["all"] = screen_ids
        screen = "all"
    else:
        screen = args.screen
    sql = build_sql(fixture, screen, args.base_date)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".sql", delete=False) as handle:
        handle.write(sql)
        local_sql = Path(handle.name)
    try:
        hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
        hdc("file", "send", str(local_sql), REMOTE_SQL)
        result = hdc("shell", f"cat {REMOTE_SQL} | sqlite3 {DB_PATH}")
        if result.stderr.strip():
            print(result.stderr.strip(), file=sys.stderr)
        count_output = hdc(
            "shell",
            f"sqlite3 {DB_PATH} 'SELECT COUNT(*) FROM tasks WHERE deleted = 0;'",
        ).stdout
        numbers = [
            line.strip()
            for line in count_output.splitlines()
            if line.strip().isdigit()
        ]
        count = numbers[-1] if numbers else "unknown"
        print(f"seeded screen={screen} tasks={count} baseDate={args.base_date.isoformat()}")
        if not args.no_restart:
            hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
            time.sleep(1.5)
    finally:
        local_sql.unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
