#!/usr/bin/env python3
"""Capture HarmonyOS Form Kit refresh evidence on the API 26 emulator."""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/form-kit-refresh"
STATE_PATH = EVIDENCE / "verification.json"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
REMOTE_LAYOUT = "/data/local/tmp/qh_form_refresh_layout.json"
TARGET = os.environ.get("QH_HDC_TARGET", "127.0.0.1:15556")


def load_ui():
    spec = importlib.util.spec_from_file_location(
        "capture_m4b",
        SCRIPT_DIR / "capture-m4b-evidence.py",
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load capture-m4b-evidence.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ui = load_ui()


def run(args: list[str], check: bool = True) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(args, text=True, capture_output=True, timeout=60)
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(args)}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def hdc(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return run([ui.HDC, "-t", TARGET, *map(str, args)], check=check)


def now_iso() -> str:
    return datetime.now(timezone.utc).astimezone().isoformat(timespec="seconds")


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load_state() -> dict[str, object]:
    if STATE_PATH.exists():
        return json.loads(STATE_PATH.read_text(encoding="utf-8"))
    return {
        "format": "qinghui.harmony.form-kit-refresh.verification",
        "milestone": "HarmonyOS M12 Form Kit refresh and restart verification",
        "createdAt": now_iso(),
        "device": {},
        "cards": [],
        "captures": {},
        "database": {},
        "scheduledRefresh": {},
        "unverified": [],
    }


def save_state(state: dict[str, object]) -> None:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    STATE_PATH.write_text(
        json.dumps(state, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def dump_layout() -> dict:
    hdc("shell", "uitest", "dumpLayout", "-p", REMOTE_LAYOUT)
    local = Path(tempfile.gettempdir()) / "qh-form-refresh-layout.json"
    hdc("file", "recv", REMOTE_LAYOUT, str(local))
    return json.loads(local.read_text(encoding="utf-8"))


def all_nodes(root: dict) -> list[dict]:
    nodes = [root]
    for child in root.get("children", []):
        nodes.extend(all_nodes(child))
    return nodes


def bounds(node: dict) -> tuple[int, int, int, int]:
    values = [
        int(part)
        for part in node.get("attributes", {}).get("bounds", "[0,0][0,0]")
        .replace("[", ",").replace("]", ",")
        .split(",")
        if part
    ]
    return values[0], values[1], values[2], values[3]


def center(node: dict) -> tuple[int, int]:
    left, top, right, bottom = bounds(node)
    return (left + right) // 2, (top + bottom) // 2


def node_label(node: dict) -> str:
    attributes = node.get("attributes", {})
    return (
        attributes.get("text")
        or attributes.get("originalText")
        or attributes.get("description")
        or ""
    )


def visible_form(tree: dict) -> tuple[dict, str] | None:
    for node in all_nodes(tree):
        attributes = node.get("attributes", {})
        if attributes.get("type") != "FormComponent":
            continue
        left, top, right, bottom = bounds(node)
        if right <= left or bottom <= top:
            continue
        return node, "4*4" if right - left > 700 else "2*2"
    return None


def swipe_page(direction: str) -> None:
    if direction == "left":
        hdc("shell", "uitest", "uiInput", "swipe", "1000", "1900", "100", "1900", "600")
    else:
        hdc("shell", "uitest", "uiInput", "swipe", "100", "1900", "1000", "1900", "600")
    time.sleep(0.8)


def goto_form(dimension: str) -> tuple[dict, dict]:
    hdc("shell", "uitest", "uiInput", "keyEvent", "Home")
    time.sleep(1.2)
    tree = dump_layout()
    found = visible_form(tree)
    if found is not None:
        node, current = found
        if current == dimension:
            return tree, node
        swipe_page("right" if current == "4*4" else "left")
    for _ in range(10):
        tree = dump_layout()
        found = visible_form(tree)
        if found is not None:
            node, current = found
            if current == dimension:
                return tree, node
            swipe_page("right" if current == "4*4" else "left")
            continue
        swipe_page("left")
    for _ in range(10):
        tree = dump_layout()
        found = visible_form(tree)
        if found is not None:
            node, current = found
            if current == dimension:
                return tree, node
        swipe_page("right")
    raise AssertionError(f"form page not found: {dimension}")


def form_labels(tree: dict, form_node: dict) -> list[str]:
    labels: list[str] = []
    for node in all_nodes(form_node):
        label = node_label(node).strip()
        if label and label not in labels:
            labels.append(label)
    return labels


def capture_screenshot(name: str) -> list[dict[str, object]]:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    remote = f"/data/local/tmp/{name}.jpeg"
    local_jpeg = Path(tempfile.gettempdir()) / f"{name}.jpeg"
    raw_png = EVIDENCE / f"{name}.png"
    normalized = EVIDENCE / f"{name}-390.png"
    hdc("shell", "snapshot_display", "-f", remote)
    hdc("file", "recv", remote, str(local_jpeg))
    run(["sips", "-s", "format", "png", str(local_jpeg), "--out", str(raw_png)])
    run(["sips", "--resampleWidth", "390", str(raw_png), "--out", str(normalized)])
    local_jpeg.unlink(missing_ok=True)
    return [
        {
            "file": raw_png.name,
            "sha256": sha256(raw_png),
            "width": 1170,
            "height": 2532,
        },
        {
            "file": normalized.name,
            "sha256": sha256(normalized),
            "width": 390,
            "height": 844,
        },
    ]


def capture_form(dimension: str, name: str) -> dict[str, object]:
    tree, node = goto_form(dimension)
    labels = form_labels(tree, node)
    count_match = next(
        (
            value for value in labels
            if "项待办" in value or "项安排" in value or "没有待办" in value
        ),
        "",
    )
    layout_path = EVIDENCE / f"{name}-layout.json"
    layout_path.write_text(
        json.dumps(tree, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    entry = {
        "dimension": dimension,
        "capturedAt": now_iso(),
        "countLabel": count_match,
        "labels": labels,
        "screenshots": capture_screenshot(name),
        "layout": layout_path.name,
        "layoutSha256": sha256(layout_path),
    }
    return entry


def db_counts() -> dict[str, int]:
    def scalar(sql: str) -> int:
        escaped = sql.replace('"', '\\"')
        result = hdc("shell", f'sqlite3 {DB_PATH} "{escaped}"')
        return int(result.stdout.strip() or "0")

    return {
        "nonDeleted": scalar("SELECT COUNT(*) FROM tasks WHERE deleted=0;"),
        "pendingScheduled": scalar(
            "SELECT COUNT(*) FROM tasks WHERE deleted=0 AND completed=0 "
            "AND schedule_date<>'' AND kanban_status<>'abandoned';"
        ),
    }


def form_record_text() -> str:
    return hdc(
        "shell",
        "hidumper -s FormMgr -a '-n com.qinghui.tasks'",
    ).stdout


def parse_form_records(raw: str) -> list[dict[str, object]]:
    records: list[dict[str, object]] = []
    for block in raw.split("================FormRecord================")[1:]:
        form_id = re.search(r"FormId \[(\d+)\]", block)
        dimension = re.search(r"specification \[(\d+)\]", block)
        update_duration = re.search(r"updateDuration \[(\d+)\]", block)
        refresh_count = re.search(r"refreshCount \[(\d+)\]", block)
        need_refresh = re.search(r"needRefresh \[(\d+)\]", block)
        visible = re.search(r"formVisibleNotifyState \[(\d+)\]", block)
        status = re.search(r"formStatus \[ ([A-Z]+) \]", block)
        if form_id is None:
            continue
        records.append(
            {
                "formId": form_id.group(1),
                "dimension": "4*4" if dimension and dimension.group(1) == "4" else "2*2",
                "updateDurationMs": int(update_duration.group(1)) if update_duration else 0,
                "refreshCount": int(refresh_count.group(1)) if refresh_count else 0,
                "needRefresh": int(need_refresh.group(1)) if need_refresh else 0,
                "visibleState": int(visible.group(1)) if visible else 0,
                "status": status.group(1) if status else "",
            }
        )
    return records


def init_state() -> dict[str, object]:
    state = load_state()
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    version = hdc("shell", "param", "get", "const.product.software.version").stdout.strip()
    model = hdc("shell", "param", "get", "const.product.model").stdout.strip()
    density = hdc("shell", "hidumper", "-s", "RenderService", "-a", "screen").stdout
    state["device"] = {
        "target": TARGET,
        "model": model,
        "systemVersion": version,
        "apiVersion": "26",
        "densityOutput": density.strip().splitlines()[-6:],
    }
    raw = form_record_text()
    (EVIDENCE / "form-manager-init.txt").write_text(raw, encoding="utf-8")
    state["cards"] = parse_form_records(raw)
    form_config = HARMONY_DIR / "entry/src/main/resources/base/profile/form_config.json"
    state["formConfig"] = json.loads(form_config.read_text(encoding="utf-8"))
    state["database"] = {"path": DB_PATH, "counts": db_counts()}
    save_state(state)
    return state


def capture_step(step: str) -> dict[str, object]:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    state = init_state()
    started = time.time()
    captures = {
        "2*2": capture_form("2*2", f"{step}-2x2"),
        "4*4": capture_form("4*4", f"{step}-4x4"),
    }
    raw = form_record_text()
    (EVIDENCE / f"{step}-form-manager.txt").write_text(raw, encoding="utf-8")
    entry = {
        "at": now_iso(),
        "elapsedSeconds": round(time.time() - started, 2),
        "database": db_counts(),
        "cards": captures,
        "formRecords": parse_form_records(raw),
        "formManagerFile": f"{step}-form-manager.txt",
    }
    state["captures"][step] = entry
    state["database"] = {"path": DB_PATH, "counts": entry["database"]}
    save_state(state)
    return entry


def insert_scheduled_task(title: str, schedule_time: str) -> None:
    now = int(time.time() * 1000)
    today = hdc("shell", "date", "+%F").stdout.strip().splitlines()[-1]
    sql = (
        "INSERT OR REPLACE INTO tasks "
        "(id,title,note,project_id,category_id,tag_ids_json,schedule_date,"
        "schedule_time,end_date,end_time,url,priority,completed,pinned,parent_id,"
        "checklist_json,reminders_json,repeat_json,kanban_status,version,updated_at,"
        "dirty,deleted) VALUES "
        f"('form-scheduled-refresh','{title}','','inbox','life','[]','{today}',"
        f"'{schedule_time}','','','', 'none',0,0,'','[]','[]','','',1,{now},0,0);"
    )
    escaped = sql.replace("'", "'\\''")
    hdc("shell", f"sqlite3 {DB_PATH} '{escaped}'")
    hdc("shell", "power-shell", "timeout", "-o", "3600000")
    hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    hdc("shell", "hilog", "-r", check=False)


def scheduled_begin(title: str, schedule_time: str) -> dict[str, object]:
    state = init_state()
    before = capture_step("scheduled-before")
    hdc("shell", "uitest", "uiInput", "keyEvent", "Home")
    time.sleep(1)
    insert_scheduled_task(title, schedule_time)
    record = parse_form_records(form_record_text())
    started = now_iso()
    state["scheduledRefresh"] = {
        "status": "waiting",
        "title": title,
        "configuredUpdateDurationMs": 1800000,
        "startedAt": started,
        "startedEpoch": time.time(),
        "before": before,
        "beforeRecords": record,
    }
    save_state(state)
    return state["scheduledRefresh"]


def wait_scheduled(timeout_seconds: int, interval_seconds: int) -> dict[str, object]:
    state = load_state()
    scheduled = state.get("scheduledRefresh", {})
    if scheduled.get("status") not in ("waiting", "running"):
        raise SystemExit("scheduled refresh was not started")
    started_epoch = float(scheduled["startedEpoch"])
    title = str(scheduled["title"])
    baseline = {
        item["dimension"]: int(item["refreshCount"])
        for item in scheduled.get("beforeRecords", [])
    }
    deadline = time.time() + timeout_seconds
    observations: list[dict[str, object]] = []
    while time.time() < deadline:
        tree, node = goto_form("4*4")
        labels = form_labels(tree, node)
        records = parse_form_records(form_record_text())
        changed = title in labels
        refresh_changed = any(
            item["dimension"] == "4*4"
            and int(item["refreshCount"]) > baseline.get("4*4", 0)
            for item in records
        )
        observation = {
            "at": now_iso(),
            "elapsedSeconds": round(time.time() - started_epoch, 1),
            "titleVisible": changed,
            "refreshCountChanged": refresh_changed,
            "labels": labels,
            "records": records,
        }
        observations.append(observation)
        if changed:
            EVIDENCE.mkdir(parents=True, exist_ok=True)
            after = capture_form("4*4", "scheduled-after-4x4")
            raw = form_record_text()
            (EVIDENCE / "scheduled-after-form-manager.txt").write_text(
                raw,
                encoding="utf-8",
            )
            hdc("shell", "hilog", "-x")
            (EVIDENCE / "hilog-form-scheduled-refresh.txt").write_text(
                hdc("shell", "hilog", "-x").stdout,
                encoding="utf-8",
            )
            scheduled.update(
                {
                    "status": "passed",
                    "passedAt": now_iso(),
                    "elapsedSeconds": round(time.time() - started_epoch, 1),
                    "after": after,
                    "observations": observations,
                }
            )
            state["scheduledRefresh"] = scheduled
            save_state(state)
            return scheduled
        scheduled["status"] = "running"
        scheduled["observations"] = observations
        state["scheduledRefresh"] = scheduled
        save_state(state)
        time.sleep(interval_seconds)
    scheduled.update(
        {
            "status": "unverified",
            "timeoutSeconds": timeout_seconds,
            "finishedAt": now_iso(),
            "observations": observations,
            "note": "No platform onUpdateForm was observed before the timeout.",
        }
    )
    state["scheduledRefresh"] = scheduled
    save_state(state)
    return scheduled


def main() -> int:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("init")
    capture_parser = sub.add_parser("capture")
    capture_parser.add_argument("step")
    begin_parser = sub.add_parser("scheduled-begin")
    begin_parser.add_argument("--title", default="定时刷新-平台调度")
    begin_parser.add_argument("--time", default="06:45")
    wait_parser = sub.add_parser("scheduled-wait")
    wait_parser.add_argument("--timeout", type=int, default=2100)
    wait_parser.add_argument("--interval", type=int, default=60)
    args = parser.parse_args()
    if args.command == "capture":
        result = capture_step(args.step)
    elif args.command == "scheduled-begin":
        result = scheduled_begin(args.title, args.time)
    elif args.command == "scheduled-wait":
        result = wait_scheduled(args.timeout, args.interval)
    else:
        result = init_state()
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
