#!/usr/bin/env python3
"""Verify HarmonyOS clean install, v1/v2 -> v3 upgrades and metadata retention."""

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

V2_SQL = """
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
  end_date TEXT NOT NULL DEFAULT '', end_time TEXT NOT NULL DEFAULT '',
  url TEXT NOT NULL DEFAULT '', priority TEXT NOT NULL DEFAULT 'none',
  completed INTEGER NOT NULL DEFAULT 0, pinned INTEGER NOT NULL DEFAULT 0,
  parent_id TEXT NOT NULL DEFAULT '', checklist_json TEXT NOT NULL DEFAULT '',
  reminders_json TEXT NOT NULL DEFAULT '', repeat_json TEXT NOT NULL DEFAULT '',
  kanban_status TEXT NOT NULL DEFAULT '', version INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL, dirty INTEGER NOT NULL DEFAULT 1,
  deleted INTEGER NOT NULL DEFAULT 0);
INSERT INTO projects VALUES ('inbox','收集箱',0,1);
INSERT INTO projects VALUES ('project-work','工作',0,2);
INSERT INTO categories VALUES ('life','生活','#4FAF91','☘️',1);
INSERT INTO categories VALUES ('work','工作分类','#4D6EF5','💼',2);
INSERT INTO tags VALUES ('tag-existing','project-work','旧标签',2);
INSERT INTO tasks (
  id,title,project_id,category_id,tag_ids_json,schedule_date,end_time,url,updated_at
) VALUES (
  'upgrade-task','迁移保留任务','project-work','work','["tag-existing"]',
  '2026-11-17','18:00','https://example.com',1
);
PRAGMA user_version=2;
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


def install_legacy_schema(sql: str) -> None:
    hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".sql", delete=False) as handle:
        handle.write(sql)
        local_sql = Path(handle.name)
    try:
        hdc("file", "send", str(local_sql), "/data/local/tmp/qh-legacy.sql")
        hdc("shell", f"cat /data/local/tmp/qh-legacy.sql | sqlite3 {DB_PATH}")
    finally:
        local_sql.unlink(missing_ok=True)
    launch()


def table_names() -> str:
    return query(
        "SELECT group_concat(name, ',') FROM "
        "(SELECT name FROM sqlite_master WHERE type='table' "
        "AND name IN ('tasks','projects','categories','tags','task_filters') ORDER BY name);"
    )


def retained_snapshot() -> dict[str, str]:
    return {
        "task": query("SELECT title FROM tasks WHERE id='upgrade-task';"),
        "project": query("SELECT name FROM projects WHERE id='project-work';"),
        "category": query("SELECT name FROM categories WHERE id='work';"),
        "tag": query("SELECT name FROM tags WHERE id='tag-existing';"),
        "endTime": query("SELECT end_time FROM tasks WHERE id='upgrade-task';"),
        "url": query("SELECT url FROM tasks WHERE id='upgrade-task';"),
    }


def main() -> int:
    if not HAP.exists():
        raise SystemExit(f"signed HAP not found: {HAP}")
    hdc("uninstall", "com.qinghui.tasks", check=False)
    hdc("install", "-r", str(HAP))
    launch()
    fresh_version = query("PRAGMA user_version;")
    fresh_tables = table_names()
    if fresh_version != "3" or fresh_tables != "categories,projects,tags,task_filters,tasks":
        raise AssertionError(f"fresh install mismatch: {fresh_version} {fresh_tables}")

    install_legacy_schema(V1_SQL)
    v1_version = query("PRAGMA user_version;")
    v1_columns = query(
        "SELECT group_concat(name, ',') FROM pragma_table_info('tasks') "
        "WHERE name IN ('end_time','url') ORDER BY name;"
    )
    v1_retained = query("SELECT title FROM tasks WHERE id='upgrade-task';")
    if v1_version != "3" or v1_columns != "end_time,url" or \
        v1_retained != "升级保留任务" or "task_filters" not in table_names().split(","):
        raise AssertionError(
            f"v1 upgrade mismatch: {v1_version} {v1_columns} {v1_retained}"
        )

    install_legacy_schema(V2_SQL)
    v2_version = query("PRAGMA user_version;")
    v2_tables = table_names()
    snapshot = retained_snapshot()
    filter_columns = query(
        "SELECT group_concat(name, ',') FROM pragma_table_info('task_filters') ORDER BY cid;"
    )
    if v2_version != "3" or "task_filters" not in v2_tables.split(","):
        raise AssertionError(f"v2 -> v3 table mismatch: {v2_version} {v2_tables}")
    if filter_columns != "id,name,criteria_json,version,updated_at,deleted":
        raise AssertionError(f"v3 filter schema mismatch: {filter_columns}")
    if snapshot != {
        "task": "迁移保留任务",
        "project": "工作",
        "category": "工作分类",
        "tag": "旧标签",
        "endTime": "18:00",
        "url": "https://example.com",
    }:
        raise AssertionError(f"v2 migration lost data: {snapshot}")
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(
        json.dumps({
            "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
            "freshInstall": {
                "schemaVersion": int(fresh_version),
                "tables": fresh_tables.split(","),
            },
            "v1ToV3": {
                "schemaVersion": int(v1_version),
                "addedColumns": v1_columns.split(","),
                "retainedTask": v1_retained,
                "taskFiltersCreated": True,
            },
            "v2ToV3": {
                "from": 2,
                "to": int(v2_version),
                "taskFiltersColumns": filter_columns.split(","),
                "retained": snapshot,
            },
            "m8SchemaChange": True,
        }, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print("PASS: fresh install, v1 -> v3 and v2 -> v3 database upgrades")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
