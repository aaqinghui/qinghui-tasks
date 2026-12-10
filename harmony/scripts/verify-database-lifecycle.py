#!/usr/bin/env python3
"""Verify HarmonyOS clean install and v1/v2/v3/v4/v5/v10/v11 -> v13 upgrades."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HAP = SCRIPT_DIR.parent / "build/debug-signing/entry-default-signed.hap"
REPORT = SCRIPT_DIR.parent / "build/verification/database-lifecycle.json"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
EXTERNAL_DB_PATH = str(Path(DB_PATH).with_name('qinghui_external_calendar.db'))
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
DROP TABLE IF EXISTS organizer_cursor;
DROP TABLE IF EXISTS organizer_entities;
DROP TABLE IF EXISTS task_filters;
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
DROP TABLE IF EXISTS organizer_cursor;
DROP TABLE IF EXISTS organizer_entities;
DROP TABLE IF EXISTS task_filters;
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

V3_SQL = """
BEGIN IMMEDIATE;
DROP TABLE IF EXISTS organizer_cursor;
DROP TABLE IF EXISTS organizer_entities;
DROP TABLE IF EXISTS task_filters;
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
CREATE TABLE task_filters (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL,
  criteria_json TEXT NOT NULL DEFAULT '{}', version INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0);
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
INSERT INTO task_filters VALUES (
  'filter-existing','旧筛选器','{"categoryId":"work"}',4,1700000000000,0
);
PRAGMA user_version=3;
COMMIT;
PRAGMA wal_checkpoint(TRUNCATE);
"""

V4_SQL = V3_SQL.replace("PRAGMA user_version=3;", """
ALTER TABLE tasks ADD COLUMN server_version INTEGER NOT NULL DEFAULT 0;
ALTER TABLE tasks ADD COLUMN server_revision INTEGER NOT NULL DEFAULT 0;
ALTER TABLE tasks ADD COLUMN updated_by TEXT NOT NULL DEFAULT '';
ALTER TABLE tasks ADD COLUMN conflict_json TEXT NOT NULL DEFAULT '';
ALTER TABLE task_filters ADD COLUMN dirty INTEGER NOT NULL DEFAULT 1;
UPDATE tasks SET server_version=7, server_revision=21, dirty=0 WHERE id='upgrade-task';
PRAGMA user_version=4;
""")
V5_SQL = V4_SQL.replace("PRAGMA user_version=4;", """
ALTER TABLE tasks ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0;
UPDATE tasks SET sort_order=2048 WHERE id='upgrade-task';
INSERT INTO tasks (id,title,project_id,category_id,updated_at,deleted,dirty,server_version)
  VALUES ('local-trash','本机删除任务','inbox','life',100,1,1,0);
INSERT INTO tasks (id,title,project_id,category_id,updated_at,deleted,dirty,server_version)
  VALUES ('server-trash','远端删除任务','inbox','life',200,1,0,5);
PRAGMA user_version=5;
""")
SCHEMA_VERSION = "15"
LIFECYCLE_COLUMNS = "all_day,completed_at,deadline_date,deleted_at,purged_at,restore_json,server_deleted,timezone"
EXPECTED_TABLES = "agent_operations,categories,organizer_cursor,organizer_entities,project_folders,projects,tags,task_filters,tasks"
SORT_DEFAULT_SQL = "SELECT dflt_value FROM pragma_table_info('tasks') WHERE name='sort_order';"
SORT_VALUE_SQL = "SELECT sort_order FROM tasks WHERE id='upgrade-task';"

SYNC_COLUMNS = "server_version,server_revision,updated_by,conflict_json"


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
    started = hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
    output = started.stdout + started.stderr
    if "error:" in output.lower() or "[fail]" in output.lower():
        raise RuntimeError(output.strip())
    deadline = time.monotonic() + 25
    while time.monotonic() < deadline:
        if query("PRAGMA user_version;") == SCHEMA_VERSION:
            return
        time.sleep(0.4)
    raise AssertionError("RDB did not finish opening the expected schema")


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
        "AND name IN ('tasks','projects','categories','tags','task_filters',"
        "'organizer_entities','organizer_cursor','agent_operations','project_folders') ORDER BY name);"
    )


def retained_snapshot() -> dict[str, str]:
    return {
        "task": query("SELECT title FROM tasks WHERE id='upgrade-task';"),
        "project": query("SELECT name FROM projects WHERE id='project-work';"),
        "category": query("SELECT name FROM categories WHERE id='work';"),
        "tag": query("SELECT name FROM tags WHERE id='tag-existing';"),
        "endTime": query("SELECT end_time FROM tasks WHERE id='upgrade-task';"),
        "url": query("SELECT url FROM tasks WHERE id='upgrade-task';"),
        "serverVersion": sync_snapshot("server_version"),
        "serverRevision": sync_snapshot("server_revision"),
        "updatedBy": sync_snapshot("updated_by"),
        "conflict": sync_snapshot("conflict_json"),
    }


def sync_snapshot(column: str) -> str:
    if column not in SYNC_COLUMNS:
        raise AssertionError(f"unsupported sync column: {column}")
    return query(f"SELECT {column} FROM tasks WHERE id='upgrade-task';")


def task_sync_columns() -> str:
    return query(
        "SELECT group_concat(name, ',') FROM pragma_table_info('tasks') "
        "WHERE name IN ('server_version','server_revision','updated_by','conflict_json') "
        "ORDER BY name;"
    )


def wait_for_initial_external_cache() -> None:
    # The app opens the independent external cache after the task database.
    sql = "SELECT user_version,(SELECT COUNT(*) FROM pragma_table_info('external_events') " \
          "WHERE name='source_url') FROM pragma_user_version;"
    deadline = time.monotonic() + 15
    while time.monotonic() < deadline:
        result = hdc("shell", f'sqlite3 -readonly {EXTERNAL_DB_PATH} "{sql}"', check=False)
        if result.stdout.strip() == "2|1":
            return
        time.sleep(0.4)
    raise AssertionError("new external calendar cache did not initialize with the v2 source_url column")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--use-installed", action="store_true",
                        help="use an already-installed fresh HAP on the isolated emulator")
    args = parser.parse_args()
    if not args.use_installed:
        if not HAP.exists():
            raise SystemExit(f"signed HAP not found: {HAP}")
        hdc("uninstall", "com.qinghui.tasks", check=False)
        hdc("install", "-r", str(HAP))
    launch()
    wait_for_initial_external_cache()
    fresh_version = query("PRAGMA user_version;")
    fresh_tables = table_names()
    fresh_sync_columns = task_sync_columns()
    fresh_sort_default = query(SORT_DEFAULT_SQL)
    lifecycle_columns = query(
        "SELECT group_concat(name, ',') FROM (SELECT name FROM pragma_table_info('tasks') "
        "WHERE name IN ('completed_at','deadline_date','deleted_at','purged_at','restore_json','server_deleted','timezone','all_day') ORDER BY name);"
    )
    if lifecycle_columns != LIFECYCLE_COLUMNS:
        raise AssertionError(f"fresh lifecycle columns mismatch: {lifecycle_columns}")
    if fresh_version != SCHEMA_VERSION or fresh_tables != EXPECTED_TABLES:
        raise AssertionError(f"fresh install mismatch: {fresh_version} {fresh_tables}")
    if fresh_sync_columns != SYNC_COLUMNS or fresh_sort_default != "0":
        raise AssertionError(f"fresh columns mismatch: {fresh_sync_columns} sort={fresh_sort_default}")

    install_legacy_schema("""
        BEGIN IMMEDIATE;
        CREATE TABLE projects_v10 (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL,
            archived INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL);
        INSERT INTO projects_v10 SELECT id, name, archived, updated_at FROM projects;
        INSERT INTO projects_v10 VALUES ('v10-color', '升级保留清单', 1, 1000);
        DROP TABLE projects;
        ALTER TABLE projects_v10 RENAME TO projects;
        PRAGMA user_version=10;
        COMMIT;
    """)
    migrated = query("SELECT name, archived, updated_at, color, color_custom FROM projects WHERE id='v10-color';")
    if migrated != "升级保留清单|1|1000|#5479D4|0":
        raise AssertionError(f"v10 project migration lost data: {migrated}")
    install_legacy_schema("""
        UPDATE projects SET color='#E26D68', color_custom=1 WHERE id='v10-color';
        PRAGMA user_version=10;
    """)
    if query("SELECT color, color_custom FROM projects WHERE id='v10-color';") != "#E26D68|1":
        raise AssertionError("restarting the v10 migration overwrote the selected colour")

    install_legacy_schema("""
        BEGIN IMMEDIATE;
        ALTER TABLE tasks DROP COLUMN created_at;
        INSERT INTO tasks (id, title, updated_at) VALUES ('v11-unknown', '未知创建时间', 1234567);
        INSERT INTO tasks (id, title, updated_at, conflict_json) VALUES
          ('v11-remote', '冲突中的服务端创建时间', 1234567,
           '{"serverEntity":{"id":"v11-remote","createdAt":"2020-01-01T00:00:00Z"}}');
        PRAGMA user_version=11;
        COMMIT;
    """)
    created = query("SELECT group_concat(created_at, ',') FROM (SELECT created_at FROM tasks "
                    "WHERE id LIKE 'v11-%' ORDER BY id);")
    if created != "1577836800000,0":
        raise AssertionError(f"creation migration mismatch: {created}")
    v11_purged = query(
        "SELECT group_concat(purged_at, ',') FROM (SELECT purged_at FROM tasks "
        "WHERE id LIKE 'v11-%' ORDER BY id);"
    )
    if v11_purged != "0,0":
        raise AssertionError(f"trash purge migration mismatch: {v11_purged}")
    install_legacy_schema("UPDATE tasks SET created_at=333 WHERE id='v11-unknown'; PRAGMA user_version=11;")
    if query("SELECT created_at FROM tasks WHERE id='v11-unknown';") != "333":
        raise AssertionError("repeat migration changed an existing creation time")

    install_legacy_schema(V1_SQL)
    v1_version = query("PRAGMA user_version;")
    v1_columns = query(
        "SELECT group_concat(name, ',') FROM pragma_table_info('tasks') "
        "WHERE name IN ('end_time','url') ORDER BY name;"
    )
    v1_retained = query("SELECT title FROM tasks WHERE id='upgrade-task';")
    if v1_version != SCHEMA_VERSION or v1_columns != "end_time,url" or \
        v1_retained != "升级保留任务" or "task_filters" not in table_names().split(","):
        raise AssertionError(
            f"v1 upgrade mismatch: {v1_version} {v1_columns} {v1_retained}"
        )
    if task_sync_columns() != SYNC_COLUMNS:
        raise AssertionError(f"v1 -> v13 sync columns mismatch: {task_sync_columns()}")

    install_legacy_schema(V2_SQL)
    v2_version = query("PRAGMA user_version;")
    v2_tables = table_names()
    snapshot = retained_snapshot()
    filter_columns = query(
        "SELECT group_concat(name, ',') FROM pragma_table_info('task_filters') ORDER BY cid;"
    )
    if v2_version != SCHEMA_VERSION or "task_filters" not in v2_tables.split(","):
        raise AssertionError(f"v2 -> v13 table mismatch: {v2_version} {v2_tables}")
    if filter_columns != "id,name,criteria_json,version,updated_at,dirty,deleted":
        raise AssertionError(f"v3 filter schema mismatch: {filter_columns}")
    if snapshot != {
        "task": "迁移保留任务",
        "project": "工作",
        "category": "工作分类",
        "tag": "旧标签",
        "endTime": "18:00",
        "url": "https://example.com",
        "serverVersion": "0",
        "serverRevision": "0",
        "updatedBy": "",
        "conflict": "",
    }:
        raise AssertionError(f"v2 -> v13 migration lost data: {snapshot}")
    if task_sync_columns() != SYNC_COLUMNS:
        raise AssertionError(f"v2 -> v13 sync columns mismatch: {task_sync_columns()}")

    install_legacy_schema(V3_SQL)
    v3_version = query("PRAGMA user_version;")
    v3_snapshot = retained_snapshot()
    v3_filter = query(
        "SELECT name || '|' || criteria_json || '|' || version || '|' || deleted || '|' || dirty "
        "FROM task_filters WHERE id='filter-existing';"
    )
    if v3_version != SCHEMA_VERSION or task_sync_columns() != SYNC_COLUMNS:
        raise AssertionError(f"v3 -> v13 schema mismatch: {v3_version} {task_sync_columns()}")
    if v3_snapshot != {
        "task": "迁移保留任务",
        "project": "工作",
        "category": "工作分类",
        "tag": "旧标签",
        "endTime": "18:00",
        "url": "https://example.com",
        "serverVersion": "0",
        "serverRevision": "0",
        "updatedBy": "",
        "conflict": "",
    }:
        raise AssertionError(f"v3 -> v13 migration lost task data: {v3_snapshot}")
    if v3_filter != '旧筛选器|{"categoryId":"work"}|4|0|1':
        raise AssertionError(f"v3 -> v13 migration lost filter: {v3_filter}")
    install_legacy_schema(V4_SQL)
    v4_version = query("PRAGMA user_version;")
    v4_sort = query(SORT_VALUE_SQL)
    v4_snapshot = retained_snapshot()
    v4_dirty = query("SELECT dirty FROM tasks WHERE id='upgrade-task';")
    if v4_version != SCHEMA_VERSION or v4_sort != "0" or v4_dirty != "0":
        raise AssertionError(f"v4 -> v13 migration mismatch: {v4_version} sort={v4_sort} dirty={v4_dirty}")
    expected_v4 = dict(v3_snapshot, serverVersion="7", serverRevision="21")
    if v4_snapshot != expected_v4:
        raise AssertionError(f"v4 -> v13 migration lost task data: {v4_snapshot}")

    # Simulate a stop after committing the column addition and before recording the version.
    hdc("shell", "aa", "force-stop", "com.qinghui.tasks")
    query("UPDATE tasks SET sort_order=2048 WHERE id='upgrade-task'; PRAGMA user_version=4;")
    launch()
    resumed_version = query("PRAGMA user_version;")
    resumed_sort = query(SORT_VALUE_SQL)
    if resumed_version != SCHEMA_VERSION or resumed_sort != "2048":
        raise AssertionError(f"retry reset an existing order: {resumed_version} sort={resumed_sort}")

    install_legacy_schema(V5_SQL)
    v5_version = query("PRAGMA user_version;")
    v5_order = query(SORT_VALUE_SQL)
    v5_trash = query(
        "SELECT group_concat(id || ':' || deleted_at || ':' || server_deleted || ':' || dirty, ',') "
        "FROM (SELECT * FROM tasks WHERE deleted = 1 ORDER BY id);"
    )
    if v5_version != SCHEMA_VERSION or v5_order != "2048" or v5_trash != "local-trash:100:0:0,server-trash:200:1:0":
        raise AssertionError(f"v5 migration mismatch: {v5_version} sort={v5_order} trash={v5_trash}")

    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(
        json.dumps({
            "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
            "freshInstall": {
                "schemaVersion": int(fresh_version),
                "tables": fresh_tables.split(","),
                "taskSyncColumns": fresh_sync_columns.split(","),
                "sortOrderDefault": int(fresh_sort_default),
                "lifecycleColumns": lifecycle_columns.split(","),
            },
            "v11ToV13": {
                "creationTimes": created,
                "purgedAt": v11_purged.split(","),
                "repeatUpgradeRetainedTime": True
            },
            "v10ToV13": {"retainedProject": migrated, "repeatUpgradeRetainedColor": True},
            "v1ToV11": {
                "schemaVersion": int(v1_version),
                "addedColumns": v1_columns.split(","),
                "retainedTask": v1_retained,
                "taskFiltersCreated": True,
                "taskSyncColumns": task_sync_columns().split(","),
            },
            "v2ToV11": {
                "from": 2,
                "to": int(v2_version),
                "taskFiltersColumns": filter_columns.split(","),
                "retained": snapshot,
            },
            "v3ToV11": {
                "from": 3,
                "to": int(v3_version),
                "retained": v3_snapshot,
                "retainedFilter": v3_filter,
                "taskSyncColumns": task_sync_columns().split(","),
            },
            "v4ToV11": {
                "from": 4,
                "to": int(v4_version),
                "sortOrder": int(v4_sort),
                "dirty": int(v4_dirty),
                "retained": v4_snapshot,
            },
            "v5ToV11": {
                "schemaVersion": int(v5_version),
                "sortOrder": int(v5_order),
                "tombstones": v5_trash.split(","),
            },
            "retryAfterColumnCommit": {
                "schemaVersion": int(resumed_version),
                "sortOrder": int(resumed_sort),
            },
        }, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print("PASS: fresh install, v1/v2/v3/v4/v5/v10/v11 upgrades and migration retry")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
