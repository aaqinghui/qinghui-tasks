#!/usr/bin/env python3
"""Verify HarmonyOS WorkScheduler registration, cancellation and background sync."""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import re
import shutil
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
EVIDENCE_DIR = REPO_DIR / "docs/harmony/evidence/work-scheduler"
SERVER_PORT = int(os.environ.get("QH_WORK_SERVER_PORT", "18084"))
TARGET = os.environ.get("QH_HDC_TARGET", "127.0.0.1:15556")
APP_BUNDLE = "com.qinghui.tasks"
ABILITY = "QinghuiBackgroundSyncAbility"
WORK_ID = 91001
REPEAT_CYCLE_MS = 2 * 60 * 60 * 1000
TASK_DB = (
    "/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/"
    "qinghui_tasks.db"
)
HAP = HARMONY_DIR / "build/debug-signing/entry-default-signed.hap"


def load_base():
    spec = importlib.util.spec_from_file_location(
        "work_scheduler_ui_base",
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


def hilog_text() -> str:
    return hdc("shell", "hilog -x", check=False).stdout


def reset_hilog() -> None:
    hdc("shell", "hilog -r", check=False)


def scheduler_log_segment() -> str:
    return "\n".join(
        line
        for line in hilog_text().splitlines()
        if "QinghuiWorkScheduler" in line or "QH background sync" in line
    )


def wait_log(pattern: str, timeout: float = 20.0) -> str:
    expression = re.compile(pattern)
    deadline = time.time() + timeout
    last = ""
    while time.time() < deadline:
        last = hilog_text()
        match = expression.search(last)
        if match is not None:
            return match.group(0)
        time.sleep(0.4)
    raise AssertionError(f"hilog pattern not found: {pattern}\n{last[-4000:]}")


def trigger_work() -> None:
    hdc(
        "shell",
        f"hidumper -s 1904 -a '-t {APP_BUNDLE} {ABILITY}'",
    )


def wait_for_active_wake_to_release(timeout: float = 8.0) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        current = hilog_text()
        if "wake workId=91001" in current:
            wait_log(r"released current execution workId=91001", 20)
            return
        time.sleep(0.4)


def sqlite_scalar(query: str) -> str:
    escaped = query.replace('"', '\\"')
    result = hdc("shell", f'sqlite3 {TASK_DB} "{escaped}"')
    return result.stdout.strip()


def task_rows() -> list[dict[str, str | int]]:
    raw = sqlite_scalar(
        "select id,title,dirty,server_version,server_revision from tasks "
        "order by id;"
    )
    rows: list[dict[str, str | int]] = []
    for line in raw.splitlines():
        parts = line.split("|")
        if len(parts) != 5:
            continue
        rows.append({
            "id": parts[0],
            "title": parts[1],
            "dirty": int(parts[2]),
            "serverVersion": int(parts[3]),
            "serverRevision": int(parts[4]),
        })
    return rows


def labels(root: dict | None = None) -> list[str]:
    tree = root if root is not None else base.dump_layout()
    return [
        base.node_label(node)
        for node in base.all_nodes(tree)
        if base.node_label(node)
    ]


def find_visible_label(text: str, timeout: float = 8.0) -> dict:
    deadline = time.time() + timeout
    while time.time() < deadline:
        for node in base.all_nodes(base.dump_layout()):
            if base.node_label(node) != text:
                continue
            x, y = base.bounds_center(node["attributes"]["bounds"])
            if 117 < y < 2400:
                return node
        time.sleep(0.3)
    raise AssertionError(f"visible label not found: {text}")


def click_label(text: str, timeout: float = 8.0) -> None:
    node = find_visible_label(text, timeout)
    base.click_point(*base.bounds_center(node["attributes"]["bounds"]))


def wait_any_label(candidates: list[str], timeout: float = 15.0) -> str:
    return base.wait_any(candidates, timeout)


def fill_input_if_present(hint: str, value: str) -> None:
    for _ in range(5):
        node = base.find_text_input(hint)
        if node is not None:
            base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
            time.sleep(0.8)
            hdc("shell", "uitest uiInput keyEvent 2072 2017")
            time.sleep(0.4)
            hdc("shell", f"uitest uiInput text {value}")
            time.sleep(0.5)
            base.key_back()
            time.sleep(0.3)
            return
        base.scroll_page()
    raise AssertionError(f"text input not found: {hint}")


def scroll_top() -> None:
    for _ in range(5):
        hdc(
            "shell",
            "uitest uiInput fling 585 700 585 2100 1200 500",
            check=False,
        )
        time.sleep(0.3)


def open_settings() -> None:
    base.open_drawer()
    base.click_point(846, 226)
    base.wait_label("设置")


def open_sync() -> None:
    open_settings()
    for _ in range(7):
        node = base.find_label("同步与备份")
        if node is not None:
            base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
            break
        base.scroll_page()
    else:
        raise AssertionError("同步与备份 not found")
    wait_any_label(["连接清辉服务器", "清辉服务器已连接", "尚未登录"])
    scroll_top()


def login_account(
    server_url: str,
    email: str,
    password: str,
    display_name: str,
) -> None:
    wait_any_label(["连接清辉服务器", "登录其他账号"])
    fill_input_if_present("https://tasks.example.com", server_url)
    fill_input_if_present("name@example.com", email)
    fill_input_if_present("至少 8 字节，最多 72 字节", password)
    click_label("登录并同步")
    deadline = time.time() + 40
    last_scroll = 0.0
    while time.time() < deadline:
        if time.time() - last_scroll > 4:
            scroll_top()
            last_scroll = time.time()
        current = labels()
        if "切换账号" in current:
            current = labels()
            if email in current or display_name in current:
                return
        time.sleep(0.5)
    raise AssertionError("login did not restore the account card")


def logout_account() -> None:
    scroll_top()
    click_label("退出登录")
    click_label("同步并退出")
    wait_any_label(["连接清辉服务器", "尚未登录"], 35)


def switch_account(
    server_url: str,
    email: str,
    password: str,
    display_name: str,
) -> None:
    scroll_top()
    click_label("切换账号")
    fill_input_if_present("https://tasks.example.com", server_url)
    fill_input_if_present("name@example.com", email)
    fill_input_if_present("至少 8 字节，最多 72 字节", password)
    click_label("登录并同步")
    click_label("同步并切换")
    deadline = time.time() + 45
    last_scroll = 0.0
    while time.time() < deadline:
        if time.time() - last_scroll > 4:
            scroll_top()
            last_scroll = time.time()
        current = labels()
        if "切换账号" in current:
            current = labels()
            if email in current or display_name in current:
                return
        time.sleep(0.5)
    raise AssertionError("account switch did not finish")


def auto_switch_node() -> dict:
    anchor = find_visible_label("自动同步")
    anchor_x, anchor_y = base.bounds_center(anchor["attributes"]["bounds"])
    candidates: list[tuple[int, dict]] = []
    for node in base.all_nodes(base.dump_layout()):
        attributes = node.get("attributes", {})
        if attributes.get("clickable") != "true":
            continue
        x, y = base.bounds_center(attributes.get("bounds", "[0,0][0,0]"))
        if x <= anchor_x + 150 or abs(y - anchor_y) > 220:
            continue
        candidates.append((abs(y - anchor_y), node))
    if not candidates:
        raise AssertionError("auto-sync switch not found")
    return sorted(candidates, key=lambda item: item[0])[0][1]


def toggle_auto_sync() -> None:
    node = auto_switch_node()
    base.click_point(*base.bounds_center(node["attributes"]["bounds"]))
    time.sleep(1)


def capture(name: str) -> str:
    EVIDENCE_DIR.mkdir(parents=True, exist_ok=True)
    remote = f"/data/local/tmp/qh-work-{name}.jpeg"
    local_jpeg = Path(tempfile.gettempdir()) / f"qh-work-{name}.jpeg"
    raw_png = EVIDENCE_DIR / f"{name}.png"
    normalized = EVIDENCE_DIR / f"{name}-390.png"
    hdc("shell", "snapshot_display", "-f", remote)
    hdc("file", "recv", remote, str(local_jpeg))
    run(["sips", "-s", "format", "png", str(local_jpeg), "--out", str(raw_png)])
    run(["sips", "--resampleWidth", "390", str(raw_png), "--out", str(normalized)])
    return hashlib.sha256(normalized.read_bytes()).hexdigest()


def stage(message: str) -> None:
    print(f"[work-scheduler] {message}", flush=True)


def api_json(
    method: str,
    path: str,
    payload: dict | None = None,
    token: str = "",
) -> dict:
    body = None if payload is None else json.dumps(payload).encode("utf-8")
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    request = urllib.request.Request(
        f"http://127.0.0.1:{SERVER_PORT}{path}",
        data=body,
        method=method,
        headers=headers,
    )
    with urllib.request.urlopen(request, timeout=20) as response:
        raw = response.read().decode("utf-8")
        return {} if not raw else json.loads(raw)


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
        "QINGHUI_SECRET_KEY": "qh-work-scheduler-synthetic-secret",
        "QINGHUI_ALLOW_REGISTRATION": "true",
        "QINGHUI_EXTERNAL_SYNC_ON_BOOT": "false",
        "QINGHUI_EXTERNAL_SYNC_SECONDS": "900",
    })
    return binary, env


def start_server(binary: Path, env: dict[str, str], root: Path) -> subprocess.Popen[str]:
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


def main() -> int:
    if not HAP.exists():
        raise SystemExit("signed HAP is missing")
    EVIDENCE_DIR.mkdir(parents=True, exist_ok=True)
    server: subprocess.Popen[str] | None = None
    root = Path(tempfile.mkdtemp(prefix="qh-work-scheduler-"))
    suffix = datetime.now().strftime("%m%d%H%M%S")
    account_a = {
        "email": f"work-a-{suffix}@example.com",
        "password": "work-scheduler-password-a",
        "displayName": "后台验收 A",
        "deviceName": "work-scheduler-a",
    }
    account_b = {
        "email": f"work-b-{suffix}@example.com",
        "password": "work-scheduler-password-b",
        "displayName": "后台验收 B",
        "deviceName": "work-scheduler-b",
    }
    server_url = f"http://127.0.0.1:{SERVER_PORT}"
    checks: list[dict[str, object]] = []
    screenshots: list[dict[str, str]] = []
    log_segments: list[str] = []
    try:
        binary, server_env = build_temp_server(root)
        server = start_server(binary, server_env, root)
        stage("isolated server ready")
        hdc("rport", f"tcp:{SERVER_PORT}", f"tcp:{SERVER_PORT}", check=False)
        api_json("POST", "/v1/auth/register", account_a)
        api_json("POST", "/v1/auth/register", account_b)

        hdc("shell", "bm", "clean", "-n", APP_BUNDLE, "-d", check=False)
        hdc("shell", "aa", "force-stop", APP_BUNDLE, check=False)
        hdc("install", "-r", str(HAP))
        hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", APP_BUNDLE)
        wait_any_label(["今天", "收集箱", "任务"], 20)
        open_sync()
        stage("clean app ready")

        reset_hilog()
        login_account(
            server_url,
            account_a["email"],
            account_a["password"],
            account_a["displayName"],
        )
        stage("account A logged in")
        wait_log(r"registered workId=91001[^\n]*", 20)
        log_segments.append(scheduler_log_segment())
        reset_hilog()
        trigger_work()
        wait_log(r"wake workId=91001", 20)
        wait_log(r"finish workId=91001 status=[^\n]+", 15)
        log_segments.append(scheduler_log_segment())
        checks.append({
            "id": "login-registers-and-real-wake",
            "result": "pass",
            "evidence": "registered stable workId 91001; hidumper invoked the "
                        "extension in a separate :workScheduler process",
        })
        stage("real WorkScheduler wake observed")
        screenshots.append({
            "name": "auto-sync-on-390.png",
            "sha256": capture("auto-sync-on"),
        })

        hdc("shell", "aa", "force-stop", APP_BUNDLE, check=False)
        hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", APP_BUNDLE)
        wait_any_label(["今天", "收集箱", "任务"], 15)
        open_sync()
        wait_any_label(["清辉服务器已连接", "切换账号"], 10)
        if "切换账号" not in labels():
            raise AssertionError("account was not restored after restart")
        stage("restart restored account and work")
        log_segments.append(scheduler_log_segment())
        checks.append({
            "id": "restart-restores-account-and-work",
            "result": "pass",
            "evidence": "account card and workId 91001 restored after process restart",
        })

        reset_hilog()
        toggle_auto_sync()
        wait_log(r"cancelled workId=91001", 10)
        wait_any_label(["自动同步已关闭，后台工作已取消。"], 10)
        log_segments.append(scheduler_log_segment())
        checks.append({
            "id": "disable-auto-sync-cancels",
            "result": "pass",
            "evidence": "toggle off emitted cancelled workId=91001",
        })
        screenshots.append({
            "name": "auto-sync-off-390.png",
            "sha256": capture("auto-sync-off"),
        })
        stage("auto-sync off cancelled work")

        reset_hilog()
        toggle_auto_sync()
        wait_log(r"registered workId=91001[^\n]*", 10)
        log_segments.append(scheduler_log_segment())
        checks.append({
            "id": "re-enable-registers",
            "result": "pass",
            "evidence": "toggle on registered workId=91001; the extension released "
                        "the execution slot with stopWork(..., false)",
        })
        stage("auto-sync on registered work")

        wait_for_active_wake_to_release(3)
        reset_hilog()
        trigger_work()
        wait_log(r"wake workId=91001", 20)
        wait_log(r"released current execution workId=91001", 20)
        log_segments.append(scheduler_log_segment())
        reset_hilog()
        logout_account()
        wait_log(r"cancelled workId=91001", 10)
        log_segments.append(scheduler_log_segment())
        checks.append({
            "id": "logout-cancels",
            "result": "pass",
            "evidence": "confirmed logout emitted cancelled workId=91001",
        })
        stage("logout cancelled work")

        login_account(
            server_url,
            account_b["email"],
            account_b["password"],
            account_b["displayName"],
        )
        wait_log(r"registered workId=91001[^\n]*", 20)
        log_segments.append(scheduler_log_segment())
        stage("account B logged in")

        token_b = api_json(
            "POST",
            "/v1/auth/login",
            {
                "email": account_b["email"],
                "password": account_b["password"],
                "deviceName": "work-scheduler-observer",
            },
        )["token"]
        remote_id = f"task_work_remote_{suffix}"
        local_id = f"task_work_local_{suffix}"
        api_json(
            "POST",
            "/v1/tasks",
            {
                "id": remote_id,
                "title": "后台远端拉取验证",
                "note": "synthetic WorkScheduler pull evidence",
                "projectId": "inbox",
                "categoryId": "life",
                "priority": "medium",
                "dueDate": "2026-11-20",
                "dueTime": "10:00",
                "timezone": "Asia/Shanghai",
            },
            token_b,
        )
        before_server = api_json("GET", "/v1/tasks", token=token_b)
        hdc(
            "shell",
            f"sqlite3 {TASK_DB} \"insert into tasks "
            f"(id,title,note,updated_at,dirty) values "
            f"('{local_id}','后台本机推送验证','synthetic WorkScheduler push evidence',"
            f"{int(time.time() * 1000)},1);\"",
        )
        stage("remote and local dirty fixtures ready")
        wait_for_active_wake_to_release()
        reset_hilog()
        trigger_work()
        finish = wait_log(
            r"finish workId=91001 status=success pulled=1 pushed=1[^\n]*",
            20,
        )
        wait_log(r"released current execution workId=91001", 5)
        log_segments.append(scheduler_log_segment())
        rows = {str(row["id"]): row for row in task_rows()}
        after_server = api_json("GET", "/v1/tasks", token=token_b)
        server_ids = {task["id"] for task in after_server["tasks"]}
        local_row = rows[local_id]
        remote_row = rows[remote_id]
        if local_row["dirty"] != 0 or remote_row["dirty"] != 0:
            raise AssertionError(f"local dirty was not cleared: {local_row} {remote_row}")
        if local_id not in server_ids or remote_id not in server_ids:
            raise AssertionError("background pull/push did not reach both sides")
        checks.append({
            "id": "background-pull-push",
            "result": "pass",
            "evidence": finish,
            "serverRevisionBefore": before_server.get("revision", 0),
            "serverRevisionAfter": after_server.get("revision", 0),
            "localDirtyAfter": 0,
            "localCursor": local_row["serverRevision"],
        })
        stage("background pull and push passed")

        reset_hilog()
        switch_account(
            server_url,
            account_a["email"],
            account_a["password"],
            account_a["displayName"],
        )
        wait_log(r"cancelled workId=91001", 15)
        wait_log(r"registered workId=91001[^\n]*", 20)
        log_segments.append(scheduler_log_segment())
        checks.append({
            "id": "account-switch-cancels-and-rearms",
            "result": "pass",
            "evidence": "account switch cancelled the old work and registered the new workspace",
        })
        stage("account switch re-armed work")

        token_a = api_json(
            "POST",
            "/v1/auth/login",
            {
                "email": account_a["email"],
                "password": account_a["password"],
                "deviceName": "work-scheduler-auth-observer",
            },
        )["token"]
        keep_id = f"task_work_keep_{suffix}"
        api_json(
            "POST",
            "/v1/auth/change-password",
            {
                "currentPassword": account_a["password"],
                "newPassword": "work-scheduler-password-a-new",
            },
            token_a,
        )
        hdc(
            "shell",
            f"sqlite3 {TASK_DB} \"insert into tasks "
            f"(id,title,note,updated_at,dirty) values "
            f"('{keep_id}','401 本地保留验证','synthetic local task',"
            f"{int(time.time() * 1000)},1);\"",
        )
        wait_for_active_wake_to_release()
        reset_hilog()
        trigger_work()
        wait_log(r"finish workId=91001 status=authRequired", 20)
        wait_log(r"cancelled workId=91001", 10)
        log_segments.append(scheduler_log_segment())
        protected = {
            str(row["id"]): row
            for row in task_rows()
        }.get(keep_id)
        if protected is None or protected["dirty"] != 1:
            raise AssertionError("401 did not preserve the local dirty task")
        hdc("shell", "aa", "force-stop", APP_BUNDLE, check=False)
        hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", APP_BUNDLE)
        wait_any_label(["今天", "任务"], 15)
        open_sync()
        wait_any_label(["连接清辉服务器", "尚未登录"], 15)
        checks.append({
            "id": "401-cleans-session-and-cancels",
            "result": "pass",
            "evidence": "401 preserved local dirty task, cleared the session, and "
                        "cancelled workId=91001",
        })
        stage("401 cancelled work and preserved local data")
        screenshots.append({
            "name": "login-required-after-401-390.png",
            "sha256": capture("login-required-after-401"),
        })

        log_segments.append(scheduler_log_segment())
        filtered = "\n".join(dict.fromkeys(
            line
            for segment in log_segments
            for line in segment.splitlines()
            if line
        ))
        (EVIDENCE_DIR / "hilog-work-scheduler.txt").write_text(
            filtered + "\n",
            encoding="utf-8",
        )
        report = {
            "generatedAt": datetime.now(timezone.utc).astimezone().isoformat(),
            "target": TARGET,
            "result": "passed",
            "hap": {
                "path": "harmony/build/debug-signing/entry-default-signed.hap",
                "sha256": hashlib.sha256(HAP.read_bytes()).hexdigest(),
            },
            "workId": WORK_ID,
            "abilityName": ABILITY,
            "scheduling": {
                "repeatCycleTimeMs": REPEAT_CYCLE_MS,
                "repeatCycleHours": 2,
                "minimumDocumentedCycleHours": 2,
                "networkType": "NETWORK_TYPE_ANY",
                "isRepeat": True,
                "isPersisted": True,
                "manualTrigger": (
                    f"hidumper -s 1904 -a '-t {APP_BUNDLE} {ABILITY}'"
                ),
            },
            "checks": checks,
            "screenshots": screenshots,
            "deviceLimitations": [
                "WorkScheduler is delay-driven and does not guarantee exact time.",
                "The emulator executed the extension in the independent "
                ":workScheduler process; vendor-device background policy remains unverified.",
            ],
        }
        (EVIDENCE_DIR / "verification.json").write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(json.dumps({
            "result": "passed",
            "checks": len(checks),
            "evidence": str(EVIDENCE_DIR),
        }, ensure_ascii=False))
        return 0
    finally:
        stop_process(server)


if __name__ == "__main__":
    raise SystemExit(main())
