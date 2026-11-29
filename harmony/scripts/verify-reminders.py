#!/usr/bin/env python3
"""Verify HarmonyOS reminder permission, publish outcome and task deep link."""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timedelta
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/reminders"
HAP = HARMONY_DIR / "build/debug-signing/entry-default-signed.hap"
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"
BLOCKED_MESSAGE = "系统未开放代理提醒或提醒数量已达上限，任务已保存但提醒未登记。"

SPEC = importlib.util.spec_from_file_location(
    "verify_task_flow",
    SCRIPT_DIR / "verify-task-flow.py",
)
verify = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(verify)


def capture(name: str) -> Path:
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    remote = f"/data/local/tmp/qh-reminder-{name}.jpeg"
    local_jpeg = Path(tempfile.gettempdir()) / f"qh-reminder-{name}.jpeg"
    raw = EVIDENCE / f"{name}.png"
    normalized = EVIDENCE / f"{name}-390.png"
    verify.hdc("shell", "snapshot_display", "-f", remote)
    verify.hdc("file", "recv", remote, str(local_jpeg))
    subprocess.run(
        ["sips", "-s", "format", "png", str(local_jpeg), "--out", str(raw)],
        check=True,
        capture_output=True,
        text=True,
    )
    subprocess.run(
        ["sips", "--resampleWidth", "390", str(raw), "--out", str(normalized)],
        check=True,
        capture_output=True,
        text=True,
    )
    return raw


def device_time() -> datetime:
    raw = verify.hdc("shell", "date", "+%Y-%m-%d %H:%M").stdout
    lines = [line.strip() for line in raw.splitlines() if line.strip()]
    if not lines:
        raise RuntimeError("device time is unavailable")
    return datetime.strptime(lines[-1], "%Y-%m-%d %H:%M")


def sqlite_tasks() -> list[str]:
    result = verify.hdc(
        "shell",
        f"sqlite3 {DB_PATH} "
        "'SELECT id,title,schedule_date,schedule_time,reminders_json,completed,deleted "
        "FROM tasks ORDER BY updated_at DESC;'",
    )
    return [line.strip() for line in result.stdout.splitlines() if line.strip()]


def task_id_for_title(title: str) -> str:
    escaped = title.replace("'", "''")
    result = verify.hdc(
        "shell",
        f"sqlite3 {DB_PATH} "
        f"\"SELECT id FROM tasks WHERE title = '{escaped}' "
        "ORDER BY updated_at DESC LIMIT 1;\"",
    )
    values = [line.strip() for line in result.stdout.splitlines() if line.strip()]
    if not values:
        raise AssertionError(f"task not found in database: {title}")
    return values[-1]


def reminder_logs() -> str:
    result = verify.hdc("shell", "hilog", "-x")
    return "\n".join(
        line for line in result.stdout.splitlines()
        if "QinghuiReminder" in line
    ) + "\n"


def wait_for_notice(timeout: float = 20.0) -> str:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if verify.find_label(BLOCKED_MESSAGE) is not None:
            return BLOCKED_MESSAGE
        time.sleep(0.3)
    return ""


def save_task_with_reminder(now: datetime) -> tuple[str, datetime]:
    target = (now + timedelta(minutes=2)).replace(second=0, microsecond=0)
    title = f"提醒验收{target.strftime('%H%M')}"
    day_word = "今天" if target.date() == now.date() else "明天"
    text = f"{day_word}{target.strftime('%H:%M')}{title}"

    verify.click_new_task()
    verify.wait_for_label("快速录入")
    title_input = verify.find_text_input(hint="准备做什么？")
    if title_input is None:
        raise AssertionError("quick-add title input not found")
    x, y = verify.bounds_center(title_input["attributes"]["bounds"])
    verify.input_at(x, y, text)
    verify.hide_keyboard()
    verify.click_label("保存任务")
    return title, target


def maybe_accept_notification_permission() -> bool:
    deadline = time.time() + 12
    while time.time() < deadline:
        permission = verify.find_label("允许")
        if permission is not None:
            capture("notification-permission")
            verify.click_node(permission)
            time.sleep(1.0)
            return True
        time.sleep(0.3)
    return False


def verify_deep_link(task_id: str, title: str) -> bool:
    verify.hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    time.sleep(0.8)
    verify.hdc(
        "shell",
        f"aa start -a EntryAbility -b com.qinghui.tasks --ps qh_task_id {task_id}",
    )
    deadline = time.time() + 12
    while time.time() < deadline:
        if verify.find_label("保存任务") is not None and verify.find_label(title) is not None:
            capture("deeplink-task-open")
            return True
        time.sleep(0.35)
    return False


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--keep-data",
        action="store_true",
        help="do not uninstall before running",
    )
    args = parser.parse_args()

    if not HAP.exists():
        raise SystemExit(f"signed HAP not found: {HAP}")
    EVIDENCE.mkdir(parents=True, exist_ok=True)

    if not args.keep_data:
        verify.hdc("uninstall", "com.qinghui.tasks", check=False)
        verify.hdc("install", "-r", str(HAP))
    verify.hdc("shell", "hilog", "-r", check=False)
    verify.hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
    verify.wait_for_label("今天还没有安排", timeout=15)

    now = device_time()
    title, target = save_task_with_reminder(now)
    permission_prompted = maybe_accept_notification_permission()
    verify.wait_for_label(title, timeout=12)
    notice = wait_for_notice()
    if notice:
        capture("agent-reminder-blocked")

    logs = reminder_logs()
    (EVIDENCE / "reminder-hilog.txt").write_text(logs, encoding="utf-8")
    task_id = task_id_for_title(title)
    deep_link_ok = verify_deep_link(task_id, title)

    published = "Reminder published:" in logs
    capacity_denied = "Reminder capacity rejected: valid=0" in logs
    report = {
        "timestamp": datetime.now().astimezone().isoformat(timespec="seconds"),
        "device": verify.TARGET,
        "taskTitle": title,
        "scheduledFor": target.isoformat(timespec="minutes"),
        "notificationPermissionPrompted": permission_prompted,
        "agentReminderPublished": published,
        "agentReminderCapacityDenied": capacity_denied,
        "blockedMessage": notice,
        "deepLinkOpenedTask": deep_link_ok,
        "taskRows": sqlite_tasks(),
        "databasePath": DB_PATH,
        "hapSha256": hashlib.sha256(HAP.read_bytes()).hexdigest(),
        "screenshots": [
            "notification-permission.png",
            "agent-reminder-blocked.png",
            "deeplink-task-open.png",
        ],
        "limitations": [
            "Agent reminder publish returned 1700002 with zero valid reminders.",
            "Notification delivery, notification actions and reminder cancellation "
            "could not be device-verified under the emulator control-list limit.",
        ] if capacity_denied else [],
    }
    (EVIDENCE / "reminder-report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0 if deep_link_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
