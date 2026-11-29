#!/usr/bin/env python3
"""Verify HarmonyOS M10 external calendars on emulator-5556.

The script starts an isolated SQLite-backed server, serves a synthetic local ICS,
drives the HarmonyOS UI, captures 390x844 evidence and checks the independent
external-calendar database plus account cleanup.
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
from datetime import date, datetime, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE_DIR = REPO_DIR / "docs/harmony/evidence/external-calendar"
SERVER_PORT = int(os.environ.get("QH_M10_SERVER_PORT", "18082"))
ICS_PORT = int(os.environ.get("QH_M10_ICS_PORT", "18083"))
TARGET = os.environ.get("QH_HDC_TARGET", "127.0.0.1:15556")
APP_BUNDLE = "com.qinghui.tasks"
EXTERNAL_DB = (
    "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/"
    "qinghui_external_calendar.db"
)
TASK_DB = (
    "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/"
    "qinghui_tasks.db"
)


def load_base():
    spec = importlib.util.spec_from_file_location(
        "external_calendar_ui_base",
        SCRIPT_DIR / "capture-m4b-evidence.py",
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load capture-m4b-evidence.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


base = load_base()


def run(
    args: list[str],
    check: bool = True,
    env: dict[str, str] | None = None,
    cwd: Path | None = None,
) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(
        args,
        text=True,
        capture_output=True,
        env=env,
        cwd=cwd,
        timeout=120,
    )
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(args)}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def hdc(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return run([base.HDC, "-t", TARGET, *map(str, args)], check=check)


def labels(root: dict | None = None) -> list[str]:
    tree = root if root is not None else base.dump_layout()
    return [
        base.node_label(node)
        for node in base.all_nodes(tree)
        if base.node_label(node)
    ]


def find_label_contains(text: str, timeout: float = 8.0) -> dict:
    deadline = time.time() + timeout
    while time.time() < deadline:
        for node in base.all_nodes(base.dump_layout()):
            if text in base.node_label(node):
                return node
        time.sleep(0.3)
    raise AssertionError(f"label containing {text!r} not found")


def wait_label_contains(text: str, timeout: float = 10.0) -> None:
    find_label_contains(text, timeout)


def wait_label_absent(text: str, timeout: float = 8.0) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if base.find_label(text) is None:
            return
        time.sleep(0.3)
    raise AssertionError(f"label should be absent: {text}")


def click_label_contains(text: str, timeout: float = 8.0) -> None:
    node = find_label_contains(text, timeout)
    base.click_point(*base.bounds_center(node["attributes"]["bounds"]))


def fill_input(hint: str, text: str) -> None:
    node = base.find_text_input(hint)
    attempts = 0
    while node is None and attempts < 4:
        base.scroll_page()
        node = base.find_text_input(hint)
        attempts += 1
    if node is None:
        raise AssertionError(f"text input not found: {hint}")
    base.input_text(*base.bounds_center(node["attributes"]["bounds"]), text)
    base.key_back()
    time.sleep(0.4)


def click_button_after_scroll(label: str, attempts: int = 5) -> None:
    for _ in range(attempts):
        node = base.find_label(label)
        if node is not None:
            base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
            return
        base.scroll_page()
    raise AssertionError(f"button not reachable: {label}")


def capture(slug: str, captures: list[dict[str, str]]) -> Path:
    EVIDENCE_DIR.mkdir(parents=True, exist_ok=True)
    remote = f"/data/local/tmp/qh-m10-{slug}.jpeg"
    local_jpeg = Path(tempfile.gettempdir()) / f"qh-m10-{slug}.jpeg"
    raw_png = EVIDENCE_DIR / f"{slug}.png"
    normalized = EVIDENCE_DIR / f"{slug}-390.png"
    hdc("shell", "snapshot_display", "-f", remote)
    hdc("file", "recv", remote, str(local_jpeg))
    run(["sips", "-s", "format", "png", str(local_jpeg), "--out", str(raw_png)])
    run(["sips", "--resampleWidth", "390", str(raw_png), "--out", str(normalized)])
    digest = hashlib.sha256(normalized.read_bytes()).hexdigest()
    captures.append({"name": normalized.name, "sha256": digest})
    print(f"captured {normalized.name}")
    return normalized


def clean_and_launch() -> None:
    hdc("shell", "bm", "clean", "-n", APP_BUNDLE, "-d", check=False)
    hdc("shell", "aa", "force-stop", APP_BUNDLE, check=False)
    time.sleep(0.8)
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", APP_BUNDLE)
    time.sleep(1.5)
    base.wait_any(["今天", "收集箱", "任务"], 12)


def force_stop_launch() -> None:
    hdc("shell", "aa", "force-stop", APP_BUNDLE, check=False)
    time.sleep(0.8)
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", APP_BUNDLE)
    time.sleep(1.5)
    base.wait_any(["今天", "收集箱", "任务"], 12)


def open_settings() -> None:
    base.open_drawer()
    base.click_drawer_item("设置")
    base.wait_label("设置")


def open_sync() -> None:
    open_settings()
    base.click_label("同步与备份")
    base.wait_any(["连接清辉服务器", "清辉服务器已连接", "尚未登录"])


def login_account(server_url: str, email: str, password: str, display_name: str) -> None:
    open_sync()
    base.wait_label("连接清辉服务器")
    fill_input("https://tasks.example.com", server_url)
    fill_input("name@example.com", email)
    fill_input("至少 8 字节，最多 72 字节", password)
    click_button_after_scroll("登录并同步")
    deadline = time.time() + 35
    while time.time() < deadline:
        tree = base.dump_layout()
        if base.find_label("清辉服务器已连接", tree) is not None:
            base.wait_label(display_name, 8)
            return
        time.sleep(0.5)
    raise AssertionError("account login and initial sync did not finish")


def open_external_from_settings() -> None:
    base.click_label("外部日历")
    time.sleep(3)


def open_external_from_main() -> None:
    open_settings()
    open_external_from_settings()


def add_subscription(name: str, url: str, first: bool) -> None:
    if first:
        find_label_contains("还没有外部日历", 60)
        base.click_label("添加订阅")
    else:
        click_button_after_scroll("添加外部日历")
    base.wait_label("新增外部日历")
    fill_input("例如：项目日历", name)
    fill_input("https://example.com/calendar.ics", url)
    click_button_after_scroll("保存订阅")
    base.wait_label(name, 30)
    wait_label_absent("保存订阅", 8)


def ensure_main() -> None:
    for _ in range(4):
        tree = base.dump_layout()
        current = labels(tree)
        if "筛选" in current and "任务" in current and "矩阵" in current:
            return
        if "设置" in current or "外部日历" in current or "同步与备份" in current:
            base.key_back()
            time.sleep(0.6)
            continue
        break
    # Calendar is a root tab, so switching back to tasks restores the same shell.
    base.click_point(195, 2265)
    time.sleep(0.8)
    base.wait_any(["筛选", "今天还没有安排", "今天任务"], 8)


def go_calendar() -> None:
    ensure_main()
    base.click_point(975, 2265)
    time.sleep(1.5)
    base.wait_any(["列表", "日", "三日", "周", "月", "年"], 10)


def switch_calendar_view(label: str) -> None:
    base.click_label(label)
    time.sleep(0.8)


def scroll_timeline_to_review() -> None:
    for _ in range(7):
        if "外部评审" in labels():
            return
        hdc(
            "shell", "uitest", "uiInput", "fling",
            "585", "1400", "585", "2250", "1200", "600",
        )
        time.sleep(0.55)
    for _ in range(3):
        if "外部评审" in labels():
            return
        hdc(
            "shell", "uitest", "uiInput", "fling",
            "585", "1700", "585", "1100", "1200", "600",
        )
        time.sleep(0.55)
    raise AssertionError("external timed event is not visible in agenda")


def set_theme(label: str) -> None:
    ensure_main()
    open_settings()
    base.wait_label("外观")
    base.click_label(label)
    time.sleep(0.8)
    base.key_back()
    time.sleep(0.6)


def nearest_action(anchor_label: str, action_label: str, max_dy: int = 420) -> None:
    deadline = time.time() + 60
    while time.time() < deadline:
        tree = base.dump_layout()
        anchors = [
            node for node in base.all_nodes(tree)
            if base.node_label(node) == anchor_label
        ]
        actions = [
            node for node in base.all_nodes(tree)
            if base.node_label(node) == action_label
        ]
        candidates: list[tuple[int, dict]] = []
        for anchor in anchors:
            anchor_y = base.bounds_center(anchor["attributes"]["bounds"])[1]
            for action in actions:
                action_y = base.bounds_center(action["attributes"]["bounds"])[1]
                delta = abs(action_y - anchor_y)
                if delta <= max_dy:
                    candidates.append((delta, action))
        if candidates:
            selected = sorted(candidates, key=lambda item: item[0])[0][1]
            base.click_point(*base.bounds_center(selected["attributes"]["bounds"]))
            return
        time.sleep(1.5)
    raise AssertionError(f"action {action_label!r} near {anchor_label!r} not found")


def sqlite_scalar(db_path: str, query: str) -> str:
    escaped = query.replace('"', '\\"')
    result = hdc("shell", f'sqlite3 {db_path} "{escaped}"')
    return result.stdout.strip()


def database_counts() -> dict[str, int]:
    raw = sqlite_scalar(
        EXTERNAL_DB,
        "select (select count(*) from external_subscriptions),"
        "(select count(*) from external_events),"
        "(select count(*) from external_cache_windows);",
    )
    parts = raw.split("|")
    if len(parts) != 3:
        raise AssertionError(f"unexpected external database counts: {raw!r}")
    return {
        "subscriptions": int(parts[0]),
        "events": int(parts[1]),
        "windows": int(parts[2]),
    }


def register_account(server_url: str) -> tuple[dict[str, object], str, str]:
    email = f"m10.harmony.{int(time.time())}@example.invalid"
    password = f"M10-synthetic-{int(time.time())}-pass"
    payload = {
        "email": email,
        "password": password,
        "displayName": "M10 A",
    }
    request = urllib.request.Request(
        f"{server_url}/v1/auth/register",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=10) as response:
        body = json.load(response)
    return body, email, password


def api_request(
    token: str,
    method: str,
    url: str,
    payload: dict[str, object] | None = None,
) -> dict[str, object]:
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    request = urllib.request.Request(
        url,
        data=data,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
        method=method,
    )
    with urllib.request.urlopen(request, timeout=20) as response:
        raw = response.read()
        return {} if len(raw) == 0 else json.loads(raw.decode("utf-8"))


def make_ics(base_date: date) -> str:
    def stamp(day: date, clock: str) -> str:
        return day.strftime("%Y%m%d") + "T" + clock.replace(":", "") + "00"

    review_start = stamp(base_date, "09:30")
    review_end = stamp(base_date, "10:30")
    repeat_day = base_date + timedelta(days=1)
    repeat_start = stamp(repeat_day, "14:00")
    repeat_end = stamp(repeat_day, "15:00")
    all_day_start = (base_date + timedelta(days=3)).strftime("%Y%m%d")
    all_day_end = (base_date + timedelta(days=4)).strftime("%Y%m%d")
    return "\r\n".join([
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Qinghui Harmony M10//Synthetic//CN",
        "CALSCALE:GREGORIAN",
        "X-WR-CALNAME:合成项目日历",
        "BEGIN:VEVENT",
        "UID:qh-m10-review",
        "DTSTAMP:" + base_date.strftime("%Y%m%d") + "T000000Z",
        f"DTSTART;TZID=Asia/Shanghai:{review_start}",
        f"DTEND;TZID=Asia/Shanghai:{review_end}",
        "SUMMARY:外部评审",
        "LOCATION:会议室 A",
        "DESCRIPTION:合成只读日程，用于 Harmony M10 验收",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:qh-m10-repeat",
        "DTSTAMP:" + base_date.strftime("%Y%m%d") + "T000000Z",
        f"DTSTART;TZID=Asia/Shanghai:{repeat_start}",
        f"DTEND;TZID=Asia/Shanghai:{repeat_end}",
        "RRULE:FREQ=DAILY;COUNT=3",
        "SUMMARY:外部每日同步",
        "DESCRIPTION:重复日程由服务器展开",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:qh-m10-allday",
        "DTSTAMP:" + base_date.strftime("%Y%m%d") + "T000000Z",
        f"DTSTART;VALUE=DATE:{all_day_start}",
        f"DTEND;VALUE=DATE:{all_day_end}",
        "SUMMARY:外部全天活动",
        "DESCRIPTION:合成全天日程",
        "END:VEVENT",
        "END:VCALENDAR",
        "",
    ])


class IcsHandler(BaseHTTPRequestHandler):
    body: str = ""

    def do_GET(self) -> None:
        if self.path.split("?", 1)[0] != "/feed.ics":
            self.send_response(404)
            self.end_headers()
            return
        encoded = self.body.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/calendar; charset=utf-8")
        self.send_header("Content-Length", str(len(encoded)))
        self.end_headers()
        self.wfile.write(encoded)

    def log_message(self, _format: str, *_args: object) -> None:
        return


def start_ics_server(base_date: date) -> tuple[ThreadingHTTPServer, threading.Thread]:
    IcsHandler.body = make_ics(base_date)
    server = ThreadingHTTPServer(("127.0.0.1", ICS_PORT), IcsHandler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    return server, thread


def build_temp_server(root: Path) -> tuple[Path, dict[str, str]]:
    source = root / "server-source"
    shutil.copytree(
        REPO_DIR / "server",
        source,
        ignore=shutil.ignore_patterns("data", "bin", ".env", "*.db"),
    )
    main_path = source / "cmd/qinghui/main.go"
    text = main_path.read_text(encoding="utf-8")
    text = re.sub(r'Addr:\s+":8080"', f'Addr:              ":{SERVER_PORT}"', text)
    main_path.write_text(text, encoding="utf-8")
    binary = root / "qinghui-server"
    run(["go", "build", "-o", str(binary), "./cmd/qinghui"], cwd=source)
    env = os.environ.copy()
    env.update({
        "QINGHUI_DATABASE_URL": f"sqlite://{root / 'qinghui.db'}",
        "QINGHUI_SECRET_KEY": "qh-m10-synthetic-isolated-secret",
        "QINGHUI_ALLOW_REGISTRATION": "true",
        "QINGHUI_EXTERNAL_SYNC_ON_BOOT": "false",
        "QINGHUI_EXTERNAL_SYNC_SECONDS": "900",
    })
    return binary, env


def start_server(
    binary: Path,
    env: dict[str, str],
    root: Path,
) -> subprocess.Popen[str]:
    log = open(root / "server.log", "a", encoding="utf-8")
    process = subprocess.Popen(
        [str(binary)],
        cwd=root,
        env=env,
        text=True,
        stdout=log,
        stderr=subprocess.STDOUT,
    )
    deadline = time.time() + 15
    while time.time() < deadline:
        try:
            with urllib.request.urlopen(
                f"http://127.0.0.1:{SERVER_PORT}/health",
                timeout=2,
            ) as response:
                if response.status == 200:
                    return process
        except (urllib.error.URLError, ConnectionError):
            time.sleep(0.3)
    process.terminate()
    raise AssertionError("isolated server did not become healthy")


def stop_process(process: subprocess.Popen[str] | None) -> None:
    if process is None or process.poll() is not None:
        return
    process.terminate()
    try:
        process.wait(timeout=8)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait(timeout=5)


def assert_true(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def main() -> int:
    accounts: dict[str, object] = {}
    captures: list[dict[str, str]] = []
    checks: dict[str, object] = {}
    server_process: subprocess.Popen[str] | None = None
    ics_server: ThreadingHTTPServer | None = None
    temp_root = Path(tempfile.mkdtemp(prefix="qh-m10-"))
    report_path = EVIDENCE_DIR / "verification.json"
    base_date = date.today()
    try:
        ics_server, _ = start_ics_server(base_date)
        server_binary, server_env = build_temp_server(temp_root)
        server_process = start_server(server_binary, server_env, temp_root)
        server_url = f"http://127.0.0.1:{SERVER_PORT}"
        account, email, password = register_account(server_url)
        token = str(account["token"])
        accounts["workspace_id"] = str(account["workspace"]["id"])
        checks["isolated_server_and_synthetic_ics"] = True

        clean_and_launch()
        login_account(
            f"http://10.0.2.2:{SERVER_PORT}",
            email,
            password,
            "M10 A",
        )
        checks["login"] = True
        ensure_main()
        open_external_from_main()
        add_subscription(
            "合成项目日历",
            f"http://127.0.0.1:{ICS_PORT}/feed.ics",
            True,
        )
        wait_label_contains("1 个订阅", 12)
        wait_label_contains("同步正常", 20)
        checks["subscription_create_and_refresh"] = True
        base.click_label("立即刷新")
        wait_label_contains("已刷新「合成项目日历」", 20)
        capture("external-list-light", captures)

        add_subscription(
            "不可达订阅",
            "http://127.0.0.1:9/missing.ics",
            False,
        )
        wait_label_contains("同步失败", 20)
        error_labels = labels()
        joined = "\n".join(error_labels)
        assert_true("无法连接订阅地址" in joined, "actionable external URL error is missing")
        assert_true("dial tcp" not in joined and "Get [" not in joined,
                    "raw upstream error leaked into UI")
        capture("external-error-light", captures)
        checks["actionable_error_and_cache_preserved"] = True

        ensure_main()
        go_calendar()
        switch_calendar_view("月")
        meta_labels = labels()
        assert_true(any(label.startswith("0 项任务 · ") for label in meta_labels),
                    "external events were counted as tasks")
        click_label_contains("外部评审", 10)
        base.wait_label("只读日程", 8)
        detail_labels = labels()
        assert_true("保存任务" not in detail_labels, "read-only detail exposes task editing")
        assert_true("已确认" in detail_labels, "event status is not localized")
        capture("external-detail-light", captures)
        hdc("shell", "uitest", "uiInput", "click", "1070", "900")
        time.sleep(0.6)
        switch_calendar_view("月")
        capture("calendar-month-light", captures)

        switch_calendar_view("日")
        scroll_timeline_to_review()
        assert_true("外部评审" in labels(), "day view missed external event")
        capture("calendar-day-light", captures)
        switch_calendar_view("三日")
        scroll_timeline_to_review()
        capture("calendar-three-day-light", captures)
        switch_calendar_view("周")
        scroll_timeline_to_review()
        capture("calendar-week-light", captures)
        switch_calendar_view("列表")
        wait_label_contains("外部评审", 10)
        capture("calendar-list-light", captures)
        switch_calendar_view("月")
        checks["calendar_views_read_only"] = True

        base.click_point(195, 2265)
        time.sleep(0.7)
        assert_true(any("0 项待完成" in label for label in labels()),
                    "today count changed after external events")
        base.click_point(585, 2265)
        time.sleep(0.7)
        assert_true(any("0 项待整理" in label for label in labels()),
                    "matrix count changed after external events")
        checks["today_and_matrix_unchanged"] = True

        open_external_from_main()
        nearest_action("合成项目日历", "编辑", 900)
        base.wait_label("编辑外部日历", 8)
        hdc(
            "shell", "uitest", "uiInput", "fling",
            "585", "1900", "585", "900", "1100", "500",
        )
        time.sleep(0.7)
        color_stacks = []
        for node in base.all_nodes(base.dump_layout()):
            attrs = node.get("attributes", {})
            if attrs.get("clickable") != "true":
                continue
            x, y = base.bounds_center(attrs["bounds"])
            left, top, right, bottom = map(
                int,
                attrs["bounds"].replace("[", "").replace("]", ",").split(",")[:4],
            )
            if 1700 <= y <= 1950 and 100 <= right - left <= 150:
                color_stacks.append((x, y))
        color_stacks.sort()
        assert_true(len(color_stacks) >= 2, "subscription color choices not found")
        base.click_point(*color_stacks[1])
        time.sleep(0.4)
        click_button_after_scroll("保存订阅")
        wait_label_contains("已更新「合成项目日历」", 15)
        deadline = time.time() + 10
        updated_color = ""
        while time.time() < deadline:
            listing = api_request(
                token,
                "GET",
                f"{server_url}/v1/external-calendars",
            )
            subscriptions = listing.get("subscriptions", [])
            for item in subscriptions:
                if item.get("name") == "合成项目日历":
                    updated_color = str(item.get("color", ""))
                    break
            if updated_color != "#5479D4":
                break
            time.sleep(0.4)
        assert_true(updated_color != "#5479D4", "subscription edit did not reach server")
        checks["subscription_edit_updates_list"] = True

        nearest_action("不可达订阅", "删除", 500)
        base.wait_label("删除外部日历订阅？", 8)
        base.click_label("删除订阅")
        wait_label_contains("已删除订阅「不可达订阅」", 15)
        assert_true("1 个订阅" in labels(), "deleted subscription remained in list")
        checks["subscription_delete_updates_list"] = True

        ensure_main()
        go_calendar()
        switch_calendar_view("月")
        click_label_contains("外部评审", 12)
        base.wait_label("只读日程", 8)
        checks["valid_cache_survives_other_subscription_failure"] = True
        hdc("shell", "uitest", "uiInput", "click", "1070", "900")
        time.sleep(0.5)

        set_theme("深色")
        open_external_from_main()
        wait_label_contains("合成项目日历", 60)
        capture("external-list-dark", captures)
        ensure_main()
        go_calendar()
        switch_calendar_view("月")
        capture("calendar-month-dark", captures)
        set_theme("浅色")
        checks["light_and_dark"] = True

        counts_before_logout = database_counts()
        assert_true(counts_before_logout["subscriptions"] == 1,
                    "unexpected cached subscription count")
        assert_true(counts_before_logout["events"] >= 5,
                    "external event cache was not populated")
        task_tables = sqlite_scalar(TASK_DB, ".tables")
        external_tables = sqlite_scalar(EXTERNAL_DB, ".tables")
        assert_true("external_events" not in task_tables,
                    "external table leaked into task database")
        assert_true("tasks" not in external_tables,
                    "task table leaked into external calendar database")
        checks["independent_database"] = True

        stop_process(server_process)
        server_process = None
        force_stop_launch()
        go_calendar()
        switch_calendar_view("月")
        wait_label_contains("外部评审", 60)
        capture("calendar-offline-cache-light", captures)
        open_external_from_main()
        wait_label_contains("合成项目日历", 60)
        wait_label_contains("无法连接服务器", 60)
        capture("external-offline-cache-light", captures)
        checks["restart_restores_cached_subscriptions_and_events"] = True

        server_process = start_server(server_binary, server_env, temp_root)
        ensure_main()
        open_sync()
        base.wait_label("清辉服务器已连接", 15)
        base.click_label("退出登录")
        base.wait_label("退出并清理本机数据？", 8)
        base.click_label("同步并退出")
        base.wait_label("尚未登录", 25)
        checks["logout"] = True
        base.key_back()
        time.sleep(0.7)
        base.wait_label("设置")
        open_external_from_settings()
        base.wait_label("需要登录清辉服务器", 60)
        capture("external-after-logout", captures)
        counts_after_logout = database_counts()
        assert_true(counts_after_logout["subscriptions"] == 0,
                    "logout left cached subscriptions")
        assert_true(counts_after_logout["events"] == 0,
                    "logout left cached external events")
        assert_true(counts_after_logout["windows"] == 0,
                    "logout left cached external windows")
        assert_true(sqlite_scalar(TASK_DB, "select count(*) from tasks;") == "0",
                    "logout mixed external data into tasks")
        checks["account_cleanup"] = True

        report = {
            "status": "pass",
            "device": TARGET,
            "display": "1170x2532 physical / 390x844 logical",
            "synthetic_data_only": True,
            "checks": checks,
            "database": {
                "external_before_logout": counts_before_logout,
                "external_after_logout": counts_after_logout,
                "external_tables": external_tables.split(),
                "task_tables": task_tables.split(),
                "task_rows_after_logout": 0,
            },
            "screenshots": captures,
        }
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"M10 external calendar verification passed: {report_path}")
        return 0
    except Exception as error:
        report = {
            "status": "fail",
            "device": TARGET,
            "error": str(error),
            "checks": checks,
            "screenshots": captures,
        }
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        raise
    finally:
        stop_process(server_process)
        if ics_server is not None:
            ics_server.shutdown()
            ics_server.server_close()
        shutil.rmtree(temp_root, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
