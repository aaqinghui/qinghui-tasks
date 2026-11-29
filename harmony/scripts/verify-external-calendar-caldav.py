#!/usr/bin/env python3
"""Verify the HarmonyOS external-calendar CalDAV chain on the 390x844 device.

The script starts an isolated SQLite-backed Qinghui server and an isolated
CalDAV fixture, registers a throwaway account, drives the HarmonyOS settings and
calendar UI, and records redacted evidence under docs/harmony/evidence.
"""

from __future__ import annotations

import base64
import calendar
import hashlib
import importlib.util
import json
import os
import pathlib
import random
import re
import shutil
import socket
import sqlite3
import string
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from datetime import date, datetime, timezone
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE_DIR = REPO_DIR / "docs/harmony/evidence/external-calendar-caldav"
CALDAV_SERVER = REPO_DIR / "tools/caldav-e2e-server/server.py"
E2E_SERVER_DIR = REPO_DIR / "tools/external-calendar-e2e-server"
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
DAV_NS = "DAV:"
CALDAV_NS = "urn:ietf:params:xml:ns:caldav"
CS_NS = "http://calendarserver.org/ns/"


def load_ui():
    spec = importlib.util.spec_from_file_location(
        "harmony_ui",
        SCRIPT_DIR / "capture-m4b-evidence.py",
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load capture-m4b-evidence.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ui = load_ui()


class Checks:
    def __init__(self) -> None:
        self.items: list[dict[str, object]] = []

    def mark(self, key: str, passed: bool, detail: str) -> None:
        self.items.append({"id": key, "passed": passed, "detail": detail})
        if not passed:
            raise AssertionError(f"{key}: {detail}")

    def passed(self) -> int:
        return sum(1 for item in self.items if item["passed"])

    def total(self) -> int:
        return len(self.items)


class FixtureServer:
    def __init__(self, root: Path, today: str) -> None:
        self.root = root
        self.today = today
        self.user = "u" + random_hex(10)
        self.password = "P" + random_hex(18)
        self.admin = "a" + random_hex(20)
        self.process: subprocess.Popen[str] | None = None
        self.url = ""
        self.port = 0
        self.request_log = root / "caldav-requests.jsonl"
        self.output_log = root / "caldav-fixture.log"
        self._output_handle = None

    def start(self) -> None:
        self._output_handle = self.output_log.open("a", encoding="utf-8")
        self.process = subprocess.Popen(
            [
                "python3",
                str(CALDAV_SERVER),
                "--db",
                str(self.root / "caldav-fixture.db"),
                "--user",
                self.user,
                "--password",
                self.password,
                "--admin-token",
                self.admin,
                "--today",
                self.today,
                "--request-log",
                str(self.request_log),
            ],
            stdout=subprocess.PIPE,
            stderr=self._output_handle,
            text=True,
        )
        line = self.process.stdout.readline().strip() if self.process.stdout is not None else ""
        if not line.startswith("QH_CALDAV_READY "):
            self.stop()
            raise RuntimeError(f"CalDAV fixture did not start: {self.output_log.read_text()}")
        ready = json.loads(line.split(" ", 1)[1])
        self.url = str(ready["url"])
        self.port = int(ready["port"])

    def stop(self) -> None:
        stop_process(self.process)
        self.process = None
        if self._output_handle is not None:
            self._output_handle.close()
            self._output_handle = None

    def request(
        self,
        method: str,
        path: str,
        body: bytes | None = None,
        auth: bool = True,
        depth: str = "0",
    ) -> tuple[int, dict[str, str], bytes]:
        headers: dict[str, str] = {"Content-Type": "application/xml; charset=utf-8"}
        if depth:
            headers["Depth"] = depth
        if auth:
            token = base64.b64encode(
                f"{self.user}:{self.password}".encode("utf-8")
            ).decode("ascii")
            headers["Authorization"] = f"Basic {token}"
        origin = f"http://127.0.0.1:{self.port}"
        target = origin + path if path.startswith("/dav") else self.url + path
        request = urllib.request.Request(
            target,
            data=body,
            headers=headers,
            method=method,
        )
        try:
            with urllib.request.urlopen(request, timeout=10) as response:
                return response.status, dict(response.headers), response.read()
        except urllib.error.HTTPError as error:
            return error.code, dict(error.headers), error.read()

    def admin_refresh_event(self) -> dict[str, object]:
        request = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/__fixture/refresh-event",
            data=b"{}",
            headers={"X-Fixture-Admin-Token": self.admin},
            method="POST",
        )
        with urllib.request.urlopen(request, timeout=10) as response:
            return json.loads(response.read().decode("utf-8"))

    def admin_touch(self) -> dict[str, object]:
        request = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/__fixture/touch",
            data=b"{}",
            headers={"X-Fixture-Admin-Token": self.admin},
            method="POST",
        )
        with urllib.request.urlopen(request, timeout=10) as response:
            return json.loads(response.read().decode("utf-8"))

    def stats(self) -> dict[str, object]:
        request = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/__fixture/stats",
            headers={"X-Fixture-Admin-Token": self.admin},
        )
        with urllib.request.urlopen(request, timeout=10) as response:
            return json.loads(response.read().decode("utf-8"))


class QinghuiServer:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.process: subprocess.Popen[str] | None = None
        self.url = ""
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
            probe.bind(("127.0.0.1", 0))
            self.port = int(probe.getsockname()[1])
        self.binary = root / "qinghui-e2e-server"
        self.env: dict[str, str] = {}
        self.log = root / "qinghui-server.log"
        self._output_handle = None

    def build(self) -> None:
        run(
            ["go", "build", "-o", str(self.binary), "."],
            cwd=E2E_SERVER_DIR,
            timeout=180,
        )

    def start(self) -> None:
        self.env = os.environ.copy()
        self.env.update(
            {
                "QINGHUI_DATABASE_URL": f"sqlite://{self.root / 'qinghui.db'}",
                "QINGHUI_SECRET_KEY": random_hex(32),
                "QINGHUI_ALLOW_REGISTRATION": "true",
                "QINGHUI_EXTERNAL_SYNC_ON_BOOT": "false",
                "QINGHUI_EXTERNAL_SYNC_SECONDS": "900",
                "QINGHUI_E2E_PORT": str(self.port),
            }
        )
        self._output_handle = self.log.open("a", encoding="utf-8")
        self.process = subprocess.Popen(
            [str(self.binary)],
            cwd=self.root,
            env=self.env,
            stdout=self._output_handle,
            stderr=subprocess.STDOUT,
            text=True,
        )
        deadline = time.time() + 20
        ready_text = ""
        while time.time() < deadline:
            ready_text = self.log.read_text(encoding="utf-8")
            for line in ready_text.splitlines():
                if "QINGHUI_E2E_READY " in line:
                    self.url = line.split("QINGHUI_E2E_READY ", 1)[1].strip()
                    self.port = int(self.url.rsplit(":", 1)[1])
                    return
            time.sleep(0.1)
        self.stop()
        raise RuntimeError(f"Qinghui server did not start: {ready_text}")

    def stop(self) -> None:
        stop_process(self.process)
        self.process = None
        if self._output_handle is not None:
            self._output_handle.close()
            self._output_handle = None

    def device_url(self) -> str:
        return f"http://10.0.2.2:{self.port}"

    def request(
        self,
        method: str,
        path: str,
        token: str = "",
        payload: dict[str, object] | None = None,
    ) -> tuple[int, dict[str, object]]:
        headers: dict[str, str] = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"
        data = None if payload is None else json.dumps(payload).encode("utf-8")
        request = urllib.request.Request(
            self.url + path,
            data=data,
            headers=headers,
            method=method,
        )
        with urllib.request.urlopen(request, timeout=30) as response:
            raw = response.read()
            return response.status, {} if not raw else json.loads(raw.decode("utf-8"))

    def register(self) -> tuple[dict[str, object], str, str]:
        stamp = random_hex(8)
        email = f"caldav.harmony.{stamp}@example.invalid"
        password = "Qh-" + random_hex(18) + "-9"
        _, account = self.request(
            "POST",
            "/v1/auth/register",
            payload={
                "email": email,
                "password": password,
                "displayName": "CalDAV A",
            },
        )
        return account, email, password

    def register_named(self, name: str) -> tuple[dict[str, object], str, str]:
        stamp = random_hex(8)
        slug = re.sub(r"[^a-z0-9]", "", name.lower())
        email = f"caldav.{slug}.{stamp}@example.invalid"
        password = "Qh-" + random_hex(18) + "-9"
        _, account = self.request(
            "POST",
            "/v1/auth/register",
            payload={
                "email": email,
                "password": password,
                "displayName": name,
            },
        )
        return account, email, password

    def revoke_sessions(self) -> None:
        connection = sqlite3.connect(self.root / "qinghui.db")
        try:
            connection.execute("DELETE FROM auth_sessions")
            connection.commit()
        finally:
            connection.close()


def random_hex(length: int) -> str:
    alphabet = string.ascii_lowercase + string.digits
    return "".join(random.choice(alphabet) for _ in range(length))


def header_value(headers: dict[str, str], name: str) -> str:
    for key, value in headers.items():
        if key.lower() == name.lower():
            return value
    return ""


def run(
    args: list[str],
    check: bool = True,
    env: dict[str, str] | None = None,
    cwd: Path | None = None,
    timeout: float = 120,
) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(
        args,
        text=True,
        capture_output=True,
        env=env,
        cwd=cwd,
        timeout=timeout,
    )
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(args)}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def hdc(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return ui.hdc(*args, check=check)


def stop_process(process: subprocess.Popen[str] | None) -> None:
    if process is None or process.poll() is not None:
        return
    process.terminate()
    try:
        process.wait(timeout=8)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait(timeout=5)


def labels(root: dict | None = None) -> list[str]:
    tree = root if root is not None else ui.dump_layout()
    return [ui.node_label(node) for node in ui.all_nodes(tree) if ui.node_label(node)]


def wait_contains(text: str, timeout: float = 12.0) -> dict:
    deadline = time.time() + timeout
    while time.time() < deadline:
        for node in ui.all_nodes(ui.dump_layout()):
            if text in ui.node_label(node):
                return node
        time.sleep(0.3)
    raise AssertionError(f"label containing {text!r} not found")


def wait_absent(text: str, timeout: float = 8.0) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if ui.find_label(text) is None:
            return
        time.sleep(0.3)
    raise AssertionError(f"label should be absent: {text}")


def click_contains(text: str, timeout: float = 10.0) -> None:
    node = wait_contains(text, timeout)
    ui.click_point(*ui.bounds_center(node["attributes"]["bounds"]))


def fill_input(hint: str, text: str) -> None:
    node = ui.find_text_input(hint)
    attempts = 0
    while node is None and attempts < 6:
        ui.scroll_page()
        node = ui.find_text_input(hint)
        attempts += 1
    if node is None:
        raise AssertionError(f"text input not found: {hint}")
    current = node.get("attributes", {}).get("text", "")
    if isinstance(current, str) and current.strip():
        replace_input(hint, text)
        return
    ui.input_text(*ui.bounds_center(node["attributes"]["bounds"]), text)
    ui.key_back()
    time.sleep(0.3)


def replace_input(hint: str, text: str) -> None:
    node = ui.find_text_input(hint)
    attempts = 0
    while node is None and attempts < 6:
        ui.scroll_page()
        node = ui.find_text_input(hint)
        attempts += 1
    if node is None:
        raise AssertionError(f"text input not found: {hint}")
    x, y = ui.bounds_center(node["attributes"]["bounds"])
    ui.click_point(x + 380, y)
    time.sleep(0.2)
    ui.hdc("shell", "uitest", "uiInput", "keyEvent", "2072", "2017")
    time.sleep(0.2)
    ui.hdc("shell", "uitest", "uiInput", "text", text)
    time.sleep(0.5)
    ui.key_back()
    time.sleep(0.3)


def clear_input(hint: str, count: int = 80) -> None:
    node = ui.find_text_input(hint)
    attempts = 0
    while node is None and attempts < 6:
        ui.scroll_page()
        node = ui.find_text_input(hint)
        attempts += 1
    if node is None:
        raise AssertionError(f"text input not found: {hint}")
    x, y = ui.bounds_center(node["attributes"]["bounds"])
    ui.click_point(x + 380, y)
    time.sleep(0.2)
    ui.hdc("shell", "uitest", "uiInput", "keyEvent", "2072", "2017")
    time.sleep(0.2)
    ui.hdc("shell", "uitest", "uiInput", "keyEvent", "2055")
    time.sleep(0.5)


def click_button_after_scroll(label: str, attempts: int = 10) -> dict:
    for _ in range(attempts):
        node = ui.find_label(label)
        if node is not None:
            ui.click_point(*ui.bounds_center(node["attributes"]["bounds"]))
            return node
        ui.scroll_page()
    raise AssertionError(f"button not reachable: {label}")


def scroll_to_top(attempts: int = 5) -> None:
    for _ in range(attempts):
        hdc(
            "shell",
            "uitest",
            "uiInput",
            "fling",
            "585",
            "700",
            "585",
            "2100",
            "1200",
            "500",
        )
        time.sleep(0.35)


def capture(slug: str, captures: list[dict[str, object]]) -> Path:
    EVIDENCE_DIR.mkdir(parents=True, exist_ok=True)
    suffix = random_hex(4)
    remote = f"/data/local/tmp/qh-caldav-{slug}-{suffix}.jpeg"
    local_jpeg = Path(tempfile.gettempdir()) / f"qh-caldav-{slug}-{suffix}.jpeg"
    raw_png = EVIDENCE_DIR / f"{slug}.png"
    normalized = EVIDENCE_DIR / f"{slug}-390.png"
    hdc("shell", "snapshot_display", "-f", remote)
    hdc("file", "recv", remote, str(local_jpeg))
    run(["sips", "-s", "format", "png", str(local_jpeg), "--out", str(raw_png)])
    run(["sips", "--resampleWidth", "390", str(raw_png), "--out", str(normalized)])
    size = run(
        ["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(normalized)]
    ).stdout
    width = int(re.search(r"pixelWidth: (\d+)", size).group(1))
    height = int(re.search(r"pixelHeight: (\d+)", size).group(1))
    digest = hashlib.sha256(normalized.read_bytes()).hexdigest()
    captures.append(
        {
            "name": normalized.name,
            "sha256": digest,
            "width": width,
            "height": height,
            "normalizedFrom": raw_png.name,
        }
    )
    hdc("shell", "rm", remote, check=False)
    local_jpeg.unlink(missing_ok=True)
    print(f"captured {normalized.name}")
    return normalized


def clean_and_launch() -> None:
    hdc("shell", "bm", "clean", "-n", APP_BUNDLE, "-d", check=False)
    hdc("shell", "aa", "force-stop", APP_BUNDLE, check=False)
    time.sleep(0.8)
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", APP_BUNDLE)
    time.sleep(1.5)
    ui.wait_any(["今天", "收集箱", "任务"], 15)


def force_stop_launch() -> None:
    hdc("shell", "aa", "force-stop", APP_BUNDLE, check=False)
    time.sleep(0.8)
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", APP_BUNDLE)
    time.sleep(1.5)
    ui.wait_any(["今天", "收集箱", "任务"], 15)


def open_drawer() -> None:
    for y in (155, 185, 215, 260):
        ui.click_point(82, y)
        if ui.find_label("收集箱") is not None:
            return
    raise AssertionError("task drawer did not open")


def open_settings() -> None:
    ensure_main()
    open_drawer()
    for x in (870, 850, 890):
        ui.click_point(x, 247)
        try:
            ui.wait_label("设置", 3)
            return
        except AssertionError:
            if ui.find_label("收集箱") is None:
                open_drawer()
    raise AssertionError("settings page did not open")


def open_sync() -> None:
    open_settings()
    click_button_after_scroll("同步与备份")
    ui.wait_any(["连接清辉服务器", "清辉服务器已连接", "尚未登录", "退出登录"], 12)


def login_account(server_url: str, email: str, password: str, display_name: str) -> None:
    open_sync()
    form_titles = ("连接清辉服务器", "登录其他账号")
    has_form = any(ui.find_label(title) is not None for title in form_titles)
    if (
        not has_form
        and ui.find_label("清辉服务器已连接") is not None
    ):
        ui.key_back()
        time.sleep(0.6)
        ui.wait_label("设置")
        return
    if not has_form:
        login_entry = ui.find_label("登录")
        if login_entry is not None:
            ui.click_point(*ui.bounds_center(login_entry["attributes"]["bounds"]))
            time.sleep(0.6)
    ui.wait_any(list(form_titles), 10)
    fill_input("https://tasks.example.com", server_url)
    fill_input("name@example.com", email)
    fill_input("至少 8 字节，最多 72 字节", password)
    click_button_after_scroll("登录并同步")
    scroll_to_top()
    deadline = time.time() + 45
    while time.time() < deadline:
        tree = ui.dump_layout()
        if (
            ui.find_label("退出登录", tree) is not None
            or ui.find_label(display_name, tree) is not None
        ):
            return
        time.sleep(0.4)
    raise AssertionError("account login and initial sync did not finish")


def open_external_from_settings() -> None:
    click_button_after_scroll("外部日历订阅")
    ui.wait_any(["添加订阅", "添加外部日历", "还没有外部日历"], 15)
    time.sleep(1)


def open_external_from_main() -> None:
    ensure_main()
    open_settings()
    open_external_from_settings()


def ensure_main() -> None:
    for _ in range(6):
        tree = ui.dump_layout()
        current = labels(tree)
        if (
            "任务" in current
            and "矩阵" in current
            and "日历" in current
            and "设置" not in current
            and "同步与备份" not in current
            and "外部日历订阅" not in current
        ):
            return
        if "设置" in current or "外部日历订阅" in current or "同步与备份" in current:
            ui.key_back()
            time.sleep(0.6)
            continue
        if "收集箱" in current:
            ui.click_point(585, 500)
            time.sleep(0.5)
            continue
        break
    node = ui.find_label("任务")
    if node is not None:
        ui.click_point(195, 2265)
        time.sleep(0.8)
        ui.wait_any(
            ["筛选", "今天没有安排", "今天还没有安排", "今天任务", "新建任务", "新增任务"],
            8,
        )


def go_calendar() -> None:
    ensure_main()
    ui.click_point(975, 2265)
    time.sleep(1.5)
    wait_contains("全部来源", 10)


def switch_calendar_view(label: str) -> None:
    if label == "三日":
        menu_label = "3日视图"
    else:
        menu_label = label if label.endswith("视图") else f"{label}视图"
    if ui.find_label(menu_label) is None:
        ui.click_point(1086, 213)
        time.sleep(0.6)
    ui.wait_label(menu_label, 8)
    ui.click_label(menu_label)
    wait_absent(menu_label, 8)
    time.sleep(0.8)


def scroll_timeline_to(title: str) -> None:
    for _ in range(7):
        if title in labels():
            return
        hdc(
            "shell",
            "uitest",
            "uiInput",
            "fling",
            "585",
            "1400",
            "585",
            "2250",
            "1200",
            "600",
        )
        time.sleep(0.55)
    for _ in range(3):
        if title in labels():
            return
        hdc(
            "shell",
            "uitest",
            "uiInput",
            "fling",
            "585",
            "1700",
            "585",
            "1100",
            "1200",
            "600",
        )
        time.sleep(0.55)
    raise AssertionError(f"{title} is not visible in the timeline")


def set_theme(label: str) -> None:
    ensure_main()
    open_settings()
    ui.wait_label("外观")
    ui.click_label(label)
    time.sleep(0.8)
    ui.key_back()
    time.sleep(0.6)


def nearest_action(anchor_label: str, action_label: str, max_dy: int = 420) -> None:
    deadline = time.time() + 60
    while time.time() < deadline:
        tree = ui.dump_layout()
        anchors = [
            node for node in ui.all_nodes(tree)
            if ui.node_label(node) == anchor_label
        ]
        actions = [
            node for node in ui.all_nodes(tree)
            if ui.node_label(node) == action_label
        ]
        candidates: list[tuple[int, dict]] = []
        for anchor in anchors:
            anchor_y = ui.bounds_center(anchor["attributes"]["bounds"])[1]
            for action in actions:
                action_y = ui.bounds_center(action["attributes"]["bounds"])[1]
                delta = abs(action_y - anchor_y)
                if delta <= max_dy:
                    candidates.append((delta, action))
        if candidates:
            selected = sorted(candidates, key=lambda item: item[0])[0][1]
            ui.click_point(*ui.bounds_center(selected["attributes"]["bounds"]))
            return
        time.sleep(1.2)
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


def task_count() -> int:
    raw = sqlite_scalar(TASK_DB, "select count(*) from tasks;")
    return int(raw or "0")


def server_task_count(server: QinghuiServer) -> int:
    connection = sqlite3.connect(server.root / "qinghui.db")
    try:
        row = connection.execute("SELECT COUNT(*) FROM tasks").fetchone()
        return int(row[0])
    finally:
        connection.close()


def add_caldav_subscription(
    name: str,
    url: str,
    username: str,
    password: str,
) -> None:
    first = ui.find_label("添加外部日历") is None
    if first:
        click_button_after_scroll("添加订阅")
    else:
        click_button_after_scroll("添加外部日历")
    ui.wait_label("新增外部日历", 10)
    ui.click_label("CalDAV")
    time.sleep(0.4)
    fill_input("例如：项目日历", name)
    fill_input("https://dav.example.com", url)
    fill_input("CalDAV 账号；公开订阅可留空", username)
    fill_input("凭据只提交到清辉服务器", password)
    click_button_after_scroll("保存订阅")
    ui.wait_label(name, 30)
    wait_absent("保存订阅", 10)


def expand_subcalendars() -> None:
    node = click_button_after_scroll("查看子日历与显示开关")
    label_y = ui.bounds_center(node["attributes"]["bounds"])[1]
    candidates: list[tuple[int, dict]] = []
    for item in ui.all_nodes(ui.dump_layout()):
        attrs = item.get("attributes", {})
        if attrs.get("clickable") != "true":
            continue
        x, y = ui.bounds_center(attrs["bounds"])
        if abs(y - label_y) <= 90:
            candidates.append((x, item))
    if candidates:
        selected = sorted(candidates, key=lambda pair: pair[0])[-1][1]
        ui.click_point(*ui.bounds_center(selected["attributes"]["bounds"]))
    else:
        ui.click_point(999, label_y)
    time.sleep(0.8)


def patch_subscription(
    server: QinghuiServer,
    token: str,
    subscription_id: str,
    payload: dict[str, object],
) -> dict[str, object]:
    _, response = server.request(
        "PATCH",
        f"/v1/external-calendars/{subscription_id}",
        token,
        payload,
    )
    return response


def list_subscriptions(server: QinghuiServer, token: str) -> list[dict[str, object]]:
    _, response = server.request("GET", "/v1/external-calendars", token)
    return list(response.get("subscriptions", []))


def external_events(server: QinghuiServer, token: str, today: str) -> list[dict[str, object]]:
    first = date.fromisoformat(today).replace(day=1)
    last = first.replace(day=calendar.monthrange(first.year, first.month)[1])
    _, response = server.request(
        "GET",
        f"/v1/external-events?from={first.isoformat()}&to={last.isoformat()}",
        token,
    )
    return list(response.get("events", []))


def request_summary(request_log: Path, user: str, port: int) -> dict[str, object]:
    rows: list[dict[str, object]] = []
    if request_log.exists():
        for line in request_log.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            row = json.loads(line)
            path = str(row.get("path", ""))
            path = path.replace(f"/dav/calendars/{user}/", "/dav/calendars/{user}/")
            path = path.replace(f"/dav/principals/{user}/", "/dav/principals/{user}/")
            rows.append(
                {
                    "method": row.get("method"),
                    "path": path,
                    "status": row.get("status"),
                    "depth": row.get("depth"),
                    "authenticated": row.get("authenticated"),
                }
            )
    by_method: dict[str, int] = {}
    by_status: dict[str, int] = {}
    paths: dict[str, int] = {}
    for row in rows:
        method = str(row.get("method"))
        status = str(row.get("status"))
        path = str(row.get("path"))
        by_method[method] = by_method.get(method, 0) + 1
        by_status[status] = by_status.get(status, 0) + 1
        paths[path] = paths.get(path, 0) + 1
    return {
        "total": len(rows),
        "byMethod": by_method,
        "byStatus": by_status,
        "paths": paths,
        "containsSecrets": False,
        "redaction": [
            "Basic Auth credentials are never logged",
            "caldav user name is replaced with {user}",
            f"loopback port {port} is not stored in this report",
        ],
    }


def hilog_snapshot(path: Path) -> list[str]:
    result = hdc("shell", "hilog", "-x", "-T", "QinghuiExternal", check=False)
    text = result.stdout
    if not text.strip():
        result = hdc("shell", "hilog", "-x", "-T", "Qinghui", check=False)
        text = result.stdout
    path.write_text(text, encoding="utf-8")
    return [line for line in text.splitlines() if "QinghuiExternal" in line or "Qinghui" in line][-80:]


def protocol_checks(fixture: FixtureServer, checks: Checks) -> dict[str, object]:
    status, headers, _ = fixture.request("PROPFIND", "", auth=False)
    checks.mark(
        "caldav_basic_auth_required",
        status == 401 and "Basic" in header_value(headers, "WWW-Authenticate"),
        "PROPFIND without credentials must return Basic Auth challenge",
    )

    status, _, body = fixture.request("PROPFIND", "", depth="0")
    checks.mark("caldav_principal", status == 207, f"principal PROPFIND returned {status}")
    principal_root = ET.fromstring(body)
    principal_node = principal_root.find(f".//{{{DAV_NS}}}current-user-principal")
    principal = ""
    if principal_node is not None:
        href_node = principal_node.find(f"{{{DAV_NS}}}href")
        if href_node is not None and href_node.text:
            principal = href_node.text.strip()
    checks.mark(
        "caldav_principal_href",
        principal == f"/dav/principals/{fixture.user}/",
        "current-user-principal href is stable",
    )

    status, _, body = fixture.request("PROPFIND", principal, depth="0")
    checks.mark("caldav_home_discovery", status == 207, f"principal PROPFIND returned {status}")
    home = ""
    home_node = ET.fromstring(body).find(f".//{{{CALDAV_NS}}}calendar-home-set")
    if home_node is not None:
        href_node = home_node.find(f"{{{DAV_NS}}}href")
        if href_node is not None and href_node.text:
            home = href_node.text.strip()
    checks.mark(
        "caldav_home_href",
        home == f"/dav/calendars/{fixture.user}/",
        "calendar-home-set href is stable",
    )

    status, _, body = fixture.request("PROPFIND", home, depth="1")
    checks.mark("caldav_calendar_list", status == 207, f"home PROPFIND returned {status}")
    home_root = ET.fromstring(body)
    calendar_paths: list[str] = []
    ctags: dict[str, str] = {}
    for response in home_root.findall(f"{{{DAV_NS}}}response"):
        href_node = response.find(f"{{{DAV_NS}}}href")
        if href_node is None or not href_node.text:
            continue
        href = href_node.text.strip()
        if href.endswith("/work/") or href.endswith("/personal/"):
            calendar_paths.append(href)
            ctag_node = response.find(
                f".//{{{CS_NS}}}getctag"
            )
            if ctag_node is not None and ctag_node.text:
                ctags[href] = ctag_node.text
    checks.mark(
        "caldav_multi_calendar_discovery",
        len(calendar_paths) == 2 and len(ctags) == 2,
        "two sub-calendars with ctag were discovered",
    )

    query = (
        '<?xml version="1.0" encoding="utf-8"?>'
        f'<C:calendar-query xmlns:D="{DAV_NS}" xmlns:C="{CALDAV_NS}">'
        "<D:prop><D:getcontenttype/></D:prop>"
        '<C:filter><C:comp-filter name="VCALENDAR">'
        '<C:comp-filter name="VEVENT"/></C:comp-filter></C:filter>'
        "</C:calendar-query>"
    ).encode("utf-8")
    work_path = f"/dav/calendars/{fixture.user}/work/"
    status, _, body = fixture.request("REPORT", work_path, query, depth="1")
    checks.mark("caldav_calendar_query", status == 207, f"calendar-query returned {status}")
    query_root = ET.fromstring(body)
    hrefs: list[str] = []
    etags: list[str] = []
    for response in query_root.findall(f"{{{DAV_NS}}}response"):
        href_node = response.find(f"{{{DAV_NS}}}href")
        etag_node = response.find(f".//{{{DAV_NS}}}getetag")
        if href_node is not None and href_node.text:
            hrefs.append(href_node.text.strip())
        if etag_node is not None and etag_node.text:
            etags.append(etag_node.text.strip())
    checks.mark(
        "caldav_query_objects",
        len(hrefs) >= 3 and len(etags) == len(hrefs),
        "calendar-query returned VEVENT hrefs with ETag",
    )

    escaped_hrefs = "".join(f"<D:href>{href}</D:href>" for href in hrefs)
    multiget = (
        '<?xml version="1.0" encoding="utf-8"?>'
        f'<C:calendar-multiget xmlns:D="{DAV_NS}" xmlns:C="{CALDAV_NS}">'
        "<D:prop><C:calendar-data/></D:prop>"
        f"{escaped_hrefs}</C:calendar-multiget>"
    ).encode("utf-8")
    status, _, body = fixture.request("REPORT", work_path, multiget, depth="1")
    checks.mark("caldav_multiget", status == 207, f"calendar-multiget returned {status}")
    multiget_text = body.decode("utf-8")
    checks.mark(
        "caldav_multiget_vevent",
        "BEGIN:VCALENDAR" in multiget_text and "BEGIN:VEVENT" in multiget_text,
        "calendar-multiget returned synthetic VEVENT data",
    )

    object_path = hrefs[0]
    status, headers, body = fixture.request("GET", object_path, depth="")
    checks.mark(
        "caldav_get_etag",
        status == 200 and header_value(headers, "ETag") in etags and b"BEGIN:VEVENT" in body,
        "GET returned VEVENT with ETag",
    )
    status, headers, _ = fixture.request(
        "GET",
        object_path,
        depth="",
    )
    request = urllib.request.Request(
        f"http://127.0.0.1:{fixture.port}{object_path}",
        headers={"If-None-Match": header_value(headers, "ETag")},
        method="GET",
    )
    token = base64.b64encode(
        f"{fixture.user}:{fixture.password}".encode("utf-8")
    ).decode("ascii")
    request.add_header("Authorization", f"Basic {token}")
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            conditional_status = response.status
    except urllib.error.HTTPError as error:
        conditional_status = error.code
    checks.mark(
        "caldav_conditional_get",
        conditional_status == 304,
        "If-None-Match returns 304",
    )

    verify = fixture.admin_touch()
    checks.mark(
        "caldav_ctag_changes",
        bool(verify.get("ctag")) and verify.get("ctag") != ctags.get(work_path, ""),
        "ctag changes after a synthetic event is added",
    )
    return {
        "principal": "/dav/principals/{user}/",
        "calendarHome": "/dav/calendars/{user}/",
        "calendars": 2,
        "queryObjects": len(hrefs),
        "ctagObserved": True,
        "etagObserved": True,
    }


def main() -> int:
    checks = Checks()
    captures: list[dict[str, object]] = []
    fixture: FixtureServer | None = None
    server: QinghuiServer | None = None
    temp_root = Path(tempfile.mkdtemp(prefix="qh-caldav-harmony-"))
    report_path = EVIDENCE_DIR / "verification.json"
    device_date = run(
        [ui.HDC, "-t", TARGET, "shell", "date", "+%Y-%m-%d"]
    ).stdout.strip()
    if not re.match(r"^\d{4}-\d{2}-\d{2}$", device_date):
        raise RuntimeError(f"unexpected device date: {device_date!r}")
    account: dict[str, object] = {}
    EVIDENCE_DIR.mkdir(parents=True, exist_ok=True)
    for stale in EVIDENCE_DIR.glob("*.png"):
        stale.unlink(missing_ok=True)
    for stale in EVIDENCE_DIR.glob("*.json"):
        stale.unlink(missing_ok=True)
    for stale in EVIDENCE_DIR.glob("hilog-*.txt"):
        stale.unlink(missing_ok=True)
    try:
        fixture = FixtureServer(temp_root, device_date)
        fixture.start()
        server = QinghuiServer(temp_root)
        server.build()
        server.start()
        account, email, account_password = server.register()
        token = str(account["token"])
        checks.mark(
            "isolated_caldav_fixture",
            fixture.stats()["calendars"] == 2,
            "temporary fixture has two synthetic calendars",
        )
        protocol = protocol_checks(fixture, checks)

        clean_and_launch()
        login_account(server.device_url(), email, account_password, "CalDAV A")
        checks.mark("account_login", True, "temporary account logged in")
        ensure_main()
        open_external_from_main()
        add_caldav_subscription(
            "CalDAV 合成日历",
            fixture.url,
            fixture.user,
            fixture.password,
        )
        wait_contains("1 个订阅", 15)
        wait_contains("CalDAV", 10)
        wait_contains("2 个日历", 15)
        wait_contains("同步正常", 20)
        checks.mark(
            "caldav_subscription_created",
            True,
            "CalDAV subscription was created and refreshed",
        )
        capture("01-subscription-created-light", captures)

        expand_subcalendars()
        wait_contains("工作日程", 10)
        wait_contains("个人日程", 10)
        checks.mark(
            "caldav_subcalendars_visible",
            True,
            "both sub-calendars and read-only state are visible",
        )
        capture("02-subcalendars-light", captures)

        ensure_main()
        go_calendar()
        switch_calendar_view("月")
        wait_contains("外部评审", 15)
        checks.mark("calendar_month_read_only", True, "month view shows a CalDAV event")
        capture("03-calendar-month-light", captures)
        click_contains("外部评审", 10)
        ui.wait_label("只读日程", 8)
        detail_labels = labels()
        checks.mark(
            "caldav_event_detail_read_only",
            "保存任务" not in detail_labels and "已确认" in detail_labels,
            "detail sheet has no task editing controls",
        )
        capture("04-event-detail-light", captures)
        ui.click_point(1070, 900)
        time.sleep(0.6)

        switch_calendar_view("日")
        scroll_timeline_to("外部评审")
        checks.mark("calendar_day_read_only", "外部评审" in labels(), "day view shows the event")
        capture("05-calendar-day-light", captures)
        switch_calendar_view("三日")
        scroll_timeline_to("外部评审")
        checks.mark(
            "calendar_three_day_read_only",
            "外部评审" in labels(),
            "three-day view shows the event",
        )
        capture("06-calendar-three-day-light", captures)
        switch_calendar_view("周")
        scroll_timeline_to("外部评审")
        checks.mark("calendar_week_read_only", "外部评审" in labels(), "week view shows the event")
        capture("07-calendar-week-light", captures)
        switch_calendar_view("列表")
        wait_contains("外部评审", 12)
        checks.mark("calendar_list_read_only", "外部评审" in labels(), "list view shows the event")
        capture("08-calendar-list-light", captures)
        switch_calendar_view("月")

        ui.click_point(195, 2265)
        time.sleep(0.8)
        checks.mark(
            "today_count_unchanged",
            any("0 项待完成" in label for label in labels()),
            "Today remains empty after external events",
        )
        ui.click_point(585, 2265)
        time.sleep(0.8)
        checks.mark(
            "matrix_count_unchanged",
            any("0 项待整理" in label for label in labels()),
            "matrix remains empty after external events",
        )
        checks.mark(
            "task_table_empty",
            task_count() == 0 and server_task_count(server) == 0,
            "client and server task tables contain zero rows",
        )
        task_tables = sqlite_scalar(TASK_DB, ".tables")
        external_tables = sqlite_scalar(EXTERNAL_DB, ".tables")
        checks.mark(
            "independent_external_database",
            "external_events" not in task_tables and "tasks" not in external_tables,
            "external cache and tasks use separate databases",
        )

        before_refresh = database_counts()
        server_events_before = len(external_events(server, token, device_date))
        fixture.admin_refresh_event()
        open_external_from_main()
        click_button_after_scroll("立即刷新")
        wait_contains("已刷新", 25)
        time.sleep(2)
        after_refresh = database_counts()
        server_events_after = len(external_events(server, token, device_date))
        checks.mark(
            "refresh_updates_cache",
            after_refresh["events"] > before_refresh["events"]
            and server_events_after > server_events_before,
            "refresh added the synthetic event to server and client caches",
        )
        ensure_main()
        go_calendar()
        wait_contains("刷新新增", 15)
        capture("09-refresh-added-light", captures)

        subscriptions = list_subscriptions(server, token)
        subscription = subscriptions[0]
        subscription_id = str(subscription["id"])
        cache_before_auth = database_counts()
        patch_subscription(
            server,
            token,
            subscription_id,
            {"password": "wrong-" + random_hex(12)},
        )
        open_external_from_main()
        click_button_after_scroll("立即刷新")
        wait_contains("刷新失败", 30)
        cache_after_auth = database_counts()
        checks.mark(
            "auth_failure_preserves_cache",
            cache_after_auth["events"] == cache_before_auth["events"]
            and cache_after_auth["events"] > 0,
            "failed CalDAV authentication keeps the previous event cache",
        )
        capture("10-auth-error-cache-light", captures)
        patch_subscription(
            server,
            token,
            subscription_id,
            {"password": fixture.password},
        )
        click_button_after_scroll("立即刷新")
        wait_contains("已刷新", 25)

        cache_before_url = database_counts()
        patch_subscription(
            server,
            token,
            subscription_id,
            {"url": "http://127.0.0.1:9/unreachable-dav"},
        )
        open_external_from_main()
        click_button_after_scroll("立即刷新")
        wait_contains("刷新失败", 30)
        cache_after_url = database_counts()
        checks.mark(
            "bad_url_preserves_cache",
            cache_after_url["events"] == cache_before_url["events"]
            and cache_after_url["events"] > 0,
            "unreachable CalDAV URL keeps the previous event cache",
        )
        capture("11-url-error-cache-light", captures)
        patch_subscription(
            server,
            token,
            subscription_id,
            {"url": fixture.url},
        )
        open_external_from_main()
        click_button_after_scroll("立即刷新")
        wait_contains("已刷新", 25)

        set_theme("深色")
        open_external_from_main()
        wait_contains("CalDAV 合成日历", 15)
        capture("12-subscriptions-dark", captures)
        ensure_main()
        go_calendar()
        switch_calendar_view("月")
        wait_contains("外部评审", 15)
        capture("13-calendar-month-dark", captures)
        set_theme("浅色")

        open_external_from_main()
        nearest_action("CalDAV 合成日历", "删除", 900)
        ui.wait_label("删除外部日历订阅？", 8)
        ui.click_label("删除订阅")
        wait_contains("已删除订阅", 20)
        time.sleep(1)
        after_delete = database_counts()
        checks.mark(
            "delete_subscription_clears_cache",
            after_delete["subscriptions"] == 0
            and after_delete["events"] == 0,
            "subscription deletion clears subscription and event rows; "
            "an empty refreshed window marker may remain",
        )
        checks.mark(
            "delete_subscription_remote",
            len(list_subscriptions(server, token)) == 0,
            "server subscription was deleted",
        )
        capture("14-subscription-deleted-light", captures)

        ensure_main()
        open_external_from_main()
        add_caldav_subscription(
            "CalDAV 恢复日历",
            fixture.url,
            fixture.user,
            fixture.password,
        )
        wait_contains("2 个日历", 20)
        ensure_main()
        go_calendar()
        wait_contains("外部评审", 15)
        counts_before_restart = database_counts()
        server.stop()
        force_stop_launch()
        go_calendar()
        wait_contains("外部评审", 25)
        checks.mark(
            "restart_restores_cached_events",
            True,
            "calendar displays cached CalDAV events after restart",
        )
        open_external_from_main()
        wait_contains("CalDAV 恢复日历", 20)
        wait_contains("无法连接服务器", 25)
        counts_after_restart = database_counts()
        checks.mark(
            "restart_restores_subscription_cache",
            counts_after_restart == counts_before_restart,
            "subscription and event cache counts survive restart",
        )
        capture("15-restart-cache-light", captures)

        server.start()
        server.revoke_sessions()
        click_button_after_scroll("重新读取")
        wait_contains("登录已失效", 25)
        after_401 = database_counts()
        checks.mark(
            "unauthorized_clears_cache",
            after_401["subscriptions"] == 0
            and after_401["events"] == 0
            and after_401["windows"] == 0,
            "401 clears the external calendar cache",
        )
        checks.mark(
            "unauthorized_task_table_empty",
            task_count() == 0,
            "401 does not mix external data into tasks",
        )
        capture("16-session-401-cleared-light", captures)

        login_account(server.device_url(), email, account_password, "CalDAV A")
        open_external_from_main()
        add_caldav_subscription(
            "CalDAV 切换前",
            fixture.url,
            fixture.user,
            fixture.password,
        )
        wait_contains("2 个日历", 20)
        checks.mark(
            "account_switch_fixture_ready",
            database_counts()["events"] > 0,
            "cache is populated before account switch",
        )

        second_account, second_email, second_password = server.register_named("CalDAV B")
        open_sync()
        click_button_after_scroll("切换账号")
        ui.wait_label("登录其他账号", 10)
        clear_input("name@example.com")
        fill_input("name@example.com", second_email)
        fill_input("至少 8 字节，最多 72 字节", second_password)
        click_button_after_scroll("登录并同步")
        deadline = time.time() + 20
        while time.time() < deadline:
            if ui.find_label("切换清辉账号？") is not None:
                ui.click_label("同步并切换")
                break
            if ui.find_label("CalDAV B") is not None:
                break
            time.sleep(0.4)
        deadline = time.time() + 45
        while time.time() < deadline:
            tree = ui.dump_layout()
            if ui.find_label("CalDAV B", tree) is not None:
                break
            time.sleep(0.4)
        after_switch = database_counts()
        checks.mark(
            "account_switch_clears_cache",
            after_switch["subscriptions"] == 0
            and after_switch["events"] == 0
            and after_switch["windows"] == 0,
            "switching to another account clears the previous external cache",
        )
        ui.key_back()
        time.sleep(0.8)
        open_external_from_main()
        wait_contains("0 个订阅", 15)
        checks.mark(
            "account_switch_external_empty",
            True,
            "new account sees no previous subscriptions",
        )
        capture("17-account-switch-cleared-light", captures)

        add_caldav_subscription(
            "CalDAV 退出前",
            fixture.url,
            fixture.user,
            fixture.password,
        )
        wait_contains("2 个日历", 20)
        open_sync()
        click_button_after_scroll("退出登录")
        ui.wait_label("退出并清理本机数据？", 8)
        ui.click_label("同步并退出")
        wait_contains("尚未登录", 30)
        after_logout = database_counts()
        checks.mark(
            "logout_clears_cache",
            after_logout["subscriptions"] == 0
            and after_logout["events"] == 0
            and after_logout["windows"] == 0,
            "logout clears the external calendar cache",
        )
        checks.mark(
            "logout_task_table_empty",
            task_count() == 0,
            "logout leaves zero task rows",
        )
        capture("18-logout-cleared-light", captures)

        summary = request_summary(fixture.request_log, fixture.user, fixture.port)
        hilog_lines = hilog_snapshot(EVIDENCE_DIR / "hilog-external-calendar.txt")
        report = {
            "status": "pass",
            "device": TARGET,
            "display": "1170x2532 physical / 390x844 logical",
            "app": APP_BUNDLE,
            "syntheticDataOnly": True,
            "fixture": {
                "kind": "local-caldav",
                "capabilities": protocol,
                "data": "two calendars, timed events, all-day events, daily recurrence, override",
            },
            "scenarios": checks.items,
            "scenarioPassed": checks.passed(),
            "scenarioTotal": checks.total(),
            "cache": {
                "beforeRefresh": before_refresh,
                "afterRefresh": after_refresh,
                "beforeAuthError": cache_before_auth,
                "afterAuthError": cache_after_auth,
                "beforeUrlError": cache_before_url,
                "afterUrlError": cache_after_url,
                "beforeRestart": counts_before_restart,
                "afterRestart": counts_after_restart,
                "after401": after_401,
                "afterAccountSwitch": after_switch,
                "afterLogout": after_logout,
            },
            "tasks": {
                "clientRows": task_count(),
                "serverRows": server_task_count(server),
                "externalTablesInTaskDb": False,
                "taskTablesInExternalDb": False,
            },
            "requests": summary,
            "screenshots": captures,
            "hilog": {
                "file": "hilog-external-calendar.txt",
                "lines": len(hilog_lines),
            },
            "unverified": [
                "real third-party CalDAV providers are not contacted",
                "TLS, reverse proxy and public DNS are not covered",
                "VTIMEZONE expansion is not implemented by the fixture; IANA TZID is used",
                "CalDAV writes, invitations and reminders are out of scope",
            ],
        }
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"CalDAV external calendar verification passed: {report_path}")
        return 0
    except Exception as error:
        report = {
            "status": "fail",
            "device": TARGET,
            "error": str(error),
            "scenarios": checks.items,
            "scenarioPassed": checks.passed(),
            "scenarioTotal": checks.total(),
            "screenshots": captures,
        }
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        raise
    finally:
        if fixture is not None:
            fixture.stop()
        if server is not None:
            server.stop()
        shutil.rmtree(temp_root, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
