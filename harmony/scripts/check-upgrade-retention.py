#!/usr/bin/env python3
"""Compare an existing HarmonyOS workspace before and after an in-place HAP upgrade."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shlex
import subprocess

DB = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
TABLES = ("projects", "categories", "tags", "tasks", "task_filters", "organizer_cursor", "organizer_entities")


def read_schema(read):
    columns = {}
    keys = {}
    for table in TABLES:
        rows = [line.split("|") for line in read(f"PRAGMA table_info({table});").splitlines()]
        if not rows:
            raise ValueError(f"missing table {table}")
        columns[table] = [row[1] for row in rows]
        keys[table] = [row[1] for row in sorted(rows, key=lambda row: int(row[5])) if int(row[5])]
    return columns, keys


def digest_tables(read, columns, keys):
    statements = []
    for table in TABLES:
        # Type and hex bytes keep null, empty text, embedded newlines and delimiters distinct.
        fields = [f"""typeof("{col}") || ':' || hex("{col}")""" for col in columns[table]]
        order = ','.join(f'"{key}"' for key in keys[table]) or ','.join(fields)
        statements.append(f"SELECT '{table}', {','.join(fields)} FROM {table} ORDER BY {order};")
    rows = {table: 0 for table in TABLES}
    hashes = {table: hashlib.sha256() for table in TABLES}
    for line in read("BEGIN; " + " ".join(statements) + " COMMIT;").splitlines():
        table, data = line.split("|", 1)
        rows[table] += 1
        hashes[table].update((data + "\n").encode())
    return {table: {"rows": rows[table], "sha256": hashes[table].hexdigest()} for table in TABLES}


def before(read, path):
    version = int(read("PRAGMA user_version;"))
    if version not in (10, 11, 12):
        raise ValueError(f"expected an existing v10, v11 or v12 installation, got v{version}")
    columns, keys = read_schema(read)
    snapshot = {"version": version, "columns": columns, "tables": digest_tables(read, columns, keys)}
    with path.open("x", encoding="utf-8") as output:
        json.dump(snapshot, output, ensure_ascii=False, indent=2)
    print(json.dumps({"version": version, "rows": {k: v["rows"] for k, v in snapshot["tables"].items()}}))


def after(read, path):
    prior = json.loads(path.read_text(encoding="utf-8"))
    version = int(read("PRAGMA user_version;"))
    if version != 13:
        raise ValueError(f"expected v13 after the upgraded app opens, got v{version}")
    current, keys = read_schema(read)
    columns = prior["columns"]
    for table in TABLES:
        if any(name not in current[table] for name in columns[table]):
            raise ValueError(f"missing previously recorded columns in {table}")
    actual = digest_tables(read, columns, keys)
    changed = [table for table in TABLES if actual[table] != prior["tables"][table]]
    if changed:
        raise ValueError(f"previously recorded rows or values changed in {', '.join(changed)}")
    if not {"color", "color_custom"} <= set(current["projects"]) or not {
        "created_at", "purged_at"
    } <= set(current["tasks"]):
        raise ValueError("missing new project or task columns")
    invalid = read("SELECT COUNT(*) FROM projects WHERE color IS NULL OR color_custom NOT IN (0,1);")
    if int(invalid) or int(read(
        "SELECT COUNT(*) FROM tasks WHERE created_at IS NULL OR created_at < 0 OR purged_at IS NULL;"
    )):
        raise ValueError("invalid values in migrated project or task columns")
    print(json.dumps({"from": prior["version"], "to": version, "unchanged": actual}))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", required=True, help="isolated device serial")
    parser.add_argument("--hdc", default=os.environ.get("HDC_BIN", "hdc"))
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--before", type=Path, help="write a new host-side file of counts and digests")
    group.add_argument("--after", type=Path, help="compare against the original host-side snapshot")
    args = parser.parse_args()

    def read(sql):
        query = "PRAGMA query_only=ON; " + sql
        command = f"sqlite3 -batch -bail -readonly {shlex.quote(DB)} {shlex.quote(query)}"
        return subprocess.run([args.hdc, "-t", args.target, "shell", command],
                              capture_output=True, text=True, check=True).stdout.strip()

    if args.before:
        before(read, args.before)
    else:
        after(read, args.after)


if __name__ == "__main__":
    main()
