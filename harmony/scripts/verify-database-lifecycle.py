#!/usr/bin/env python3
"""Verify HarmonyOS clean install and v1 -> v2 database upgrade."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
REPO_DIR = SCRIPT_DIR.parent.parent
HAP = SCRIPT_DIR.parent / "build/debug-signing/entry-default-signed.hap"
REPORT = REPO_DIR / "docs/harmony/evidence/tasks-meta/database-lifecycle.json"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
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

V1_SQL = """
BEGIN IMMEDIATE;
DROP TABLE IF EXISTS tasks;
DROP TABLE IF EXISTS tags;
DROP TABLE IF EXISTS categories;
DROP TABLE IF EXISTS projects;
CREATE TABLE projects (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL,
  archived INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL);
CREATE TABLE categories (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL,
  color TEXT NOT NULL, icon TEXT NOT NULL, updated_at INTEGER NOT NULL);
CREATE TABLE tags (id TEXT PRIMARY KEY NOT NULL, project_id TEXT NOT NULL,
  name TEXT NOT NULL, updated_at INTEGER NOT NULL);
CREATE TABLE tasks (id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '', project_id TEXT NOT NULL DEFAULT 'inbox',
  category_id TEXT NOT NULL DEFAULT 'life', tag_ids_json TEXT NOT NULL DEFAULT '[]',
  schedule_date TEXT NOT NULL DEFAULT '', schedule_time TEXT NOT NULL DEFAULT '',
  end_date TEXT NOT NULL DEFAULT '', priority TEXT NOT NULL DEFAULT 'none',
  completed INTEGER NOT NULL DEFAULT 0, pinned INTEGER NOT NULL DEFAULT 0,
  parent_id TEXT NOT NULL DEFAULT '', checklist_json TEXT NOT NULL DEFAULT '',
  reminders_json TEXT NOT NULL DEFAULT '', repeat_json TEXT NOT NULL DEFAULT '',
  kanban_status TEXT NOT NULL DEFAULT '', version INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL, dirty INTEGER NOT NULL DEFAULT 1,
  deleted INTEGER NOT NULL DEFAULT 0);
INSERT INTO projects VALUES ('inbox','收集箱',0,1);
INSERT INTO categories VALUES ('life','生活','#4FAF91','☘️',1);
INSERT INTO tasks (id,title,project_id,category_id,updated_at)
  VALUES ('upgrade-task','升级保留任务','inbox','life',1);
PRAGMA user_version=1;
COMMIT;
PRAGMA wal_checkpoint(TRUNCATE);
"""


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


def query(sql: str) -> str:
    escaped = sql.replace('"', '\\"')
    return hdc("shell", f'sqlite3 {DB_PATH} "{escaped}"').stdout.strip()


def launch() -> None:
    hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
    time.sleep(2.2)


def main() -> int:
    if not HAP.exists():
        raise SystemExit(f"signed HAP not found: {HAP}")
    hdc("uninstall", "com.qinghui.tasks", check=False)
    hdc("install", "-r", str(HAP))
    launch()
    fresh_version = query("PRAGMA user_version;")
    fresh_tables = query(
        "SELECT group_concat(name, ',') FROM "
        "(SELECT name FROM sqlite_master WHERE type='table' "
        "AND name IN ('tasks','projects','categories','tags') ORDER BY name);"
    )
    if fresh_version != "2" or fresh_tables != "categories,projects,tags,tasks":
        raise AssertionError(f"fresh install mismatch: {fresh_version} {fresh_tables}")

    hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".sql", delete=False) as handle:
        handle.write(V1_SQL)
        local_sql = Path(handle.name)
    try:
        hdc("file", "send", str(local_sql), "/data/local/tmp/qh-v1.sql")
        hdc("shell", f"cat /data/local/tmp/qh-v1.sql | sqlite3 {DB_PATH}")
    finally:
        local_sql.unlink(missing_ok=True)
    launch()
    upgraded_version = query("PRAGMA user_version;")
    upgraded_columns = query(
        "SELECT group_concat(name, ',') FROM pragma_table_info('tasks') "
        "WHERE name IN ('end_time','url') ORDER BY name;"
    )
    retained = query("SELECT title FROM tasks WHERE id='upgrade-task';")
    if upgraded_version != "2" or upgraded_columns != "end_time,url" or retained != "升级保留任务":
        raise AssertionError(
            f"upgrade mismatch: {upgraded_version} {upgraded_columns} {retained}"
        )
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(
        json.dumps({
            "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
            "freshInstall": {
                "schemaVersion": int(fresh_version),
                "tables": fresh_tables.split(","),
            },
            "upgrade": {
                "from": 1,
                "to": int(upgraded_version),
                "addedColumns": upgraded_columns.split(","),
                "retainedTask": retained,
            },
            "m7SchemaChange": False,
        }, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print("PASS: fresh install and v1 -> v2 database upgrade")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
