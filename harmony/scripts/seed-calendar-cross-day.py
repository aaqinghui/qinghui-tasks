#!/usr/bin/env python3
"""Seed the calendar fixture and extend two tasks across dates for M5 evidence."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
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
DB_PATH = "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db"


def run(
    args: list[str],
    check: bool = True,
    env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(args, text=True, capture_output=True, env=env)
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(args)}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def hdc(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return run([HDC, "-t", TARGET, *map(str, args)], check=check)


def main() -> int:
    env = os.environ.copy()
    env["QH_HDC_TARGET"] = TARGET
    run(
        [sys.executable, str(SCRIPT_DIR / "seed-parity-fixture.py"), "calendar"],
        env=env,
    )
    base = date.today()
    first_end = (base + timedelta(days=2)).isoformat()
    second_end = (base + timedelta(days=1)).isoformat()
    hdc(
        "shell",
        f"sqlite3 {DB_PATH} \"UPDATE tasks SET end_date='{first_end}', "
        "end_time='10:00' WHERE id='golden_today';\"",
    )
    hdc(
        "shell",
        f"sqlite3 {DB_PATH} \"UPDATE tasks SET end_date='{second_end}', "
        "end_time='12:00' WHERE id='golden_harmony';\"",
    )
    hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
    time.sleep(1.5)
    print(f"cross-day calendar fixture ready: {base} -> {first_end}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
