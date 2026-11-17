#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVICE="${QINGHUI_E2E_DEVICE:-emulator-5556}"
EVIDENCE="$ROOT/docs/android/evidence/external-calendar"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/qinghui-extcal-e2e.XXXXXX")"
SCREENS="$EVIDENCE/.work/screens"
REMOTE_XML="/sdcard/qinghui-extcal-e2e.xml"
SKIP_BUILD=0

if [[ "${1:-}" == "--skip-build" ]]; then
  SKIP_BUILD=1
elif [[ $# -gt 0 ]]; then
  echo "usage: $0 [--skip-build]" >&2
  exit 2
fi

umask 077
mkdir -p "$SCREENS"
find "$EVIDENCE" -maxdepth 1 -type f \( -name '*.png' -o -name 'verification.json' \) -delete

RESULT="failed"
FAILED_STEP=""
SERVER_PID=""
ICS_PID=""
ORIGINAL_SIZE=""
ORIGINAL_DENSITY=""
SCREENSHOT_NAMES=()

LOGIN_STATUS="not-run"
CREATE_STATUS="not-run"
REFRESH_STATUS="not-run"
READ_ONLY_STATUS="not-run"
ISOLATION_STATUS="not-run"
ERROR_STATUS="not-run"
DELETE_STATUS="not-run"
RESTART_STATUS="not-run"

CLIENT_TASK_ROWS=""
CLIENT_EXTERNAL_EVENT_ROWS=""
CLIENT_EXTERNAL_SUBSCRIPTION_ROWS=""
SERVER_TASK_ROWS=""
SERVER_EXTERNAL_EVENT_ROWS=""
ERROR_CACHE_BEFORE=""
ERROR_CACHE_AFTER=""

log() {
  printf '[external-calendar-e2e] %s\n' "$*"
}

die() {
  FAILED_STEP="$*"
  printf '[external-calendar-e2e] FAILED: %s\n' "$*" >&2
  exit 1
}

adb_device() {
  adb -s "$DEVICE" "$@"
}

restore_display() {
  if [[ -n "$ORIGINAL_DENSITY" ]]; then
    adb_device shell wm density "$ORIGINAL_DENSITY" >/dev/null 2>&1 || true
  fi
  if [[ -n "$ORIGINAL_SIZE" ]]; then
    adb_device shell wm size "$ORIGINAL_SIZE" >/dev/null 2>&1 || true
  fi
}

cleanup() {
  restore_display
  if [[ -n "$ICS_PID" ]]; then
    kill "$ICS_PID" >/dev/null 2>&1 || true
    wait "$ICS_PID" >/dev/null 2>&1 || true
  fi
  if [[ -n "$SERVER_PID" ]]; then
    kill "$SERVER_PID" >/dev/null 2>&1 || true
    wait "$SERVER_PID" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK" "$EVIDENCE/.work"
}

write_report() {
  REPORT_RESULT="$RESULT" \
  REPORT_FAILED_STEP="$FAILED_STEP" \
  REPORT_DEVICE="$DEVICE" \
  REPORT_ANDROID_VERSION="${ANDROID_VERSION:-}" \
  REPORT_APP_VERSION="${APP_VERSION:-}" \
  REPORT_DAY="${DAY:-}" \
  REPORT_LOGIN="$LOGIN_STATUS" \
  REPORT_CREATE="$CREATE_STATUS" \
  REPORT_REFRESH="$REFRESH_STATUS" \
  REPORT_READ_ONLY="$READ_ONLY_STATUS" \
  REPORT_ISOLATION="$ISOLATION_STATUS" \
  REPORT_ERROR="$ERROR_STATUS" \
  REPORT_DELETE="$DELETE_STATUS" \
  REPORT_RESTART="$RESTART_STATUS" \
  REPORT_CLIENT_TASKS="$CLIENT_TASK_ROWS" \
  REPORT_CLIENT_EVENTS="$CLIENT_EXTERNAL_EVENT_ROWS" \
  REPORT_CLIENT_SUBSCRIPTIONS="$CLIENT_EXTERNAL_SUBSCRIPTION_ROWS" \
  REPORT_SERVER_TASKS="$SERVER_TASK_ROWS" \
  REPORT_SERVER_EVENTS="$SERVER_EXTERNAL_EVENT_ROWS" \
  REPORT_CACHE_BEFORE="$ERROR_CACHE_BEFORE" \
  REPORT_CACHE_AFTER="$ERROR_CACHE_AFTER" \
  python3 - "$EVIDENCE" <<'PY'
import datetime
import hashlib
import json
import os
import pathlib
import struct
import sys

evidence = pathlib.Path(sys.argv[1])
shots = []
for path in sorted(evidence.glob("*.png")):
    raw = path.read_bytes()
    if len(raw) < 24 or raw[:8] != b"\x89PNG\r\n\x1a\n":
        width = height = 0
    else:
        width, height = struct.unpack(">II", raw[16:24])
    shots.append(
        {
            "file": path.name,
            "sha256": hashlib.sha256(raw).hexdigest(),
            "pixels": f"{width}x{height}",
            "logicalViewport": "390x844",
        }
    )

def status(name):
    return os.environ.get(name, "not-run")

read_only = status("REPORT_READ_ONLY") == "pass"
isolated = status("REPORT_ISOLATION") == "pass"

report = {
    "schemaVersion": 1,
    "generatedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "result": os.environ["REPORT_RESULT"],
    "failedStep": os.environ.get("REPORT_FAILED_STEP") or None,
    "device": {
        "serial": os.environ["REPORT_DEVICE"],
        "androidVersion": os.environ.get("REPORT_ANDROID_VERSION", ""),
    },
    "app": {
        "package": "com.qinghui.tasks",
        "version": os.environ.get("REPORT_APP_VERSION", ""),
        "build": "debug",
    },
    "viewport": {
        "logical": "390x844",
        "physical": "1170x2532",
        "densityDpi": 480,
    },
    "service": {
        "implementation": "server/internal/httpapi",
        "launcher": "tools/external-calendar-e2e-server",
        "database": "temporary SQLite",
        "listen": "random loopback port",
        "account": "generated synthetic account",
    },
    "ics": {
        "synthetic": True,
        "calendarName": "合成日历源",
        "dailyRecurring": True,
        "recurrenceOverride": True,
        "allDay": True,
        "locationAndDescription": True,
    },
    "scenarios": [
        {"id": "login", "status": status("REPORT_LOGIN")},
        {"id": "create-subscription", "status": status("REPORT_CREATE")},
        {"id": "refresh-success", "status": status("REPORT_REFRESH")},
        {"id": "calendar-read-only", "status": status("REPORT_READ_ONLY")},
        {"id": "task-and-matrix-isolation", "status": status("REPORT_ISOLATION")},
        {"id": "error-retains-cache", "status": status("REPORT_ERROR")},
        {"id": "delete-subscription", "status": status("REPORT_DELETE")},
        {"id": "restart-restores-cache", "status": status("REPORT_RESTART")},
    ],
    "counts": {
        "taskTableRows": int(os.environ["REPORT_CLIENT_TASKS"] or 0),
        "serverTaskTableRows": int(os.environ["REPORT_SERVER_TASKS"] or 0),
        "clientExternalEventRows": int(os.environ["REPORT_CLIENT_EVENTS"] or 0),
        "clientExternalSubscriptionRows": int(
            os.environ["REPORT_CLIENT_SUBSCRIPTIONS"] or 0
        ),
        "serverExternalEventRows": int(os.environ["REPORT_SERVER_EVENTS"] or 0),
        "errorCacheBefore": int(os.environ["REPORT_CACHE_BEFORE"] or 0),
        "errorCacheAfter": int(os.environ["REPORT_CACHE_AFTER"] or 0),
    },
    "readOnlyChecks": {
        "detailMarkedReadOnly": read_only,
        "completionControlAbsent": read_only,
        "taskEditAbsent": read_only,
        "taskDeleteAbsent": read_only,
        "eventAbsentFromTasks": isolated,
        "eventAbsentFromMatrix": isolated,
    },
    "privacy": {
        "containsPassword": False,
        "containsToken": False,
        "containsCookie": False,
        "containsRealCalendarAddress": False,
        "serviceAddressesRedacted": True,
    },
    "screenshots": shots,
}

(evidence / "verification.json").write_text(
    json.dumps(report, ensure_ascii=False, indent=2) + "\n",
    encoding="utf-8",
)
PY
}

on_exit() {
  local exit_code=$?
  trap - EXIT
  set +e
  if [[ -n "${SERVER_BASE:-}" ]]; then
    SERVER_TASK_ROWS="$(sqlite3 "$WORK/qinghui.db" "SELECT COUNT(*) FROM tasks;" 2>/dev/null || true)"
    SERVER_EXTERNAL_EVENT_ROWS="$(sqlite3 "$WORK/qinghui.db" "SELECT COUNT(*) FROM external_events;" 2>/dev/null || true)"
  fi
  if [[ $exit_code -ne 0 ]]; then
    RESULT="failed"
  elif [[ "$LOGIN_STATUS" == "pass" &&
          "$CREATE_STATUS" == "pass" &&
          "$REFRESH_STATUS" == "pass" &&
          "$READ_ONLY_STATUS" == "pass" &&
          "$ISOLATION_STATUS" == "pass" &&
          "$ERROR_STATUS" == "pass" &&
          "$DELETE_STATUS" == "pass" &&
          "$RESTART_STATUS" == "pass" ]]; then
    RESULT="pass"
  fi
  write_report
  cleanup
  exit "$exit_code"
}
trap on_exit EXIT

ui_dump() {
  local target="$1"
  local attempt
  for attempt in 1 2 3; do
    if adb_device exec-out uiautomator dump /dev/tty 2>/dev/null \
      | sed 's|</hierarchy>.*|</hierarchy>|' >"$target" \
      && grep -q '</hierarchy>' "$target"; then
      return 0
    fi
    sleep 0.5
  done
  return 1
}

cat >"$WORK/ui_tool.py" <<'PY'
import sys
import xml.etree.ElementTree as ET


def bounds(node):
    raw = node.get("bounds", "")
    if not raw.startswith("[") or "][" not in raw or not raw.endswith("]"):
        return None
    left_top, right_bottom = raw[1:-1].split("][")
    try:
        x1, y1 = (int(value) for value in left_top.split(","))
        x2, y2 = (int(value) for value in right_bottom.split(","))
    except ValueError:
        return None
    return x1, y1, x2, y2


def matches(node, mode, needle):
    text = node.get("text", "")
    desc = node.get("content-desc", "")
    if mode == "text":
        return text == needle
    if mode == "desc":
        return desc == needle
    if mode == "text-contains":
        return needle in text
    if mode == "desc-contains":
        return needle in desc
    if mode == "text-or-desc":
        return text == needle or desc == needle
    return False


root = ET.parse(sys.argv[1]).getroot()
mode = sys.argv[2]
needle = sys.argv[3]

if mode == "edit":
    nodes = sorted(
        (node for node in root.iter("node") if node.get("class") == "android.widget.EditText"),
        key=lambda node: bounds(node)[1] if bounds(node) else 0,
    )
    index = int(needle)
    if index < 0 or index >= len(nodes):
        raise SystemExit(1)
    box = bounds(nodes[index])
    if not box:
        raise SystemExit(1)
    print(*box)
    raise SystemExit(0)

found = [node for node in root.iter("node") if matches(node, mode, needle) and bounds(node)]
if not found:
    raise SystemExit(1)

box = max(bounds(node) for node in found)
print(*box)
PY

ui_query() {
  local mode="$1"
  local needle="$2"
  ui_dump "$WORK/ui.xml" || return 1
  python3 "$WORK/ui_tool.py" "$WORK/ui.xml" "$mode" "$needle"
}

ui_present() {
  local mode="$1"
  local needle="$2"
  ui_query "$mode" "$needle" >/dev/null 2>&1
}

tap_bounds() {
  local bounds="$1"
  local x1 y1 x2 y2
  read -r x1 y1 x2 y2 <<<"$bounds"
  adb_device shell input tap "$(((x1 + x2) / 2))" "$(((y1 + y2) / 2))"
}

tap_query() {
  local mode="$1"
  local needle="$2"
  local bounds
  bounds="$(ui_query "$mode" "$needle")" || die "找不到可点击节点：$needle"
  tap_bounds "$bounds"
}

tap_text() {
  tap_query text "$1"
}

tap_desc() {
  tap_query desc "$1"
}

wait_query() {
  local mode="$1"
  local needle="$2"
  local timeout="${3:-30}"
  local deadline=$((SECONDS + timeout))
  while (( SECONDS < deadline )); do
    if ui_present "$mode" "$needle"; then
      return 0
    fi
    sleep 0.6
  done
  die "等待超时：$needle"
}

wait_text() {
  wait_query text "$1" "${2:-30}"
}

wait_desc() {
  wait_query desc "$1" "${2:-30}"
}

wait_desc_contains() {
  wait_query desc-contains "$1" "${2:-30}"
}

wait_text_contains() {
  wait_query text-contains "$1" "${2:-30}"
}

assert_text_absent() {
  if ui_present text "$1"; then
    die "不应出现的文本：$1"
  fi
}

assert_desc_absent() {
  if ui_present desc "$1"; then
    die "不应出现的节点：$1"
  fi
}

assert_desc_contains_absent() {
  if ui_present desc-contains "$1"; then
    die "不应包含的节点：$1"
  fi
}

tap_edit_index() {
  tap_query edit "$1"
}

input_text() {
  adb_device shell input text "$1"
}

hide_keyboard() {
  adb_device shell input keyevent 4
  sleep 0.5
}

press_back() {
  adb_device shell input keyevent 4
  sleep 0.7
}

scroll_to_text() {
  local needle="$1"
  local attempts="${2:-10}"
  local index
  for ((index = 0; index < attempts; index++)); do
    if ui_present text "$needle"; then
      return 0
    fi
    adb_device shell input swipe 585 2050 585 650 420
    sleep 0.7
  done
  if ui_present text "$needle"; then
    return 0
  fi
  die "滚动后仍未找到：$needle"
}

screenshot() {
  local name="$1"
  adb_device exec-out screencap -p >"$SCREENS/$name"
  [[ -s "$SCREENS/$name" ]] || die "截图失败：$name"
  SCREENSHOT_NAMES+=("$name")
  log "截图 $name"
}

publish_evidence() {
  local name
  mkdir -p "$EVIDENCE"
  for name in "${SCREENSHOT_NAMES[@]}"; do
    cp "$SCREENS/$name" "$EVIDENCE/$name"
  done
}

open_settings() {
  tap_desc "打开清单导航"
  wait_desc "设置"
  tap_desc "设置"
  wait_text "设置"
}

open_external_calendars() {
  open_settings
  scroll_to_text "外部日历订阅"
  tap_text "外部日历订阅"
  wait_text "外部日历订阅"
  wait_text "订阅由清辉服务器抓取"
}

close_settings_to_main() {
  press_back
  wait_text "外部日历订阅"
  press_back
  wait_desc "打开清单导航"
}

pull_client_database() {
  local database="$1"
  local output="$2"
  adb_device exec-out run-as com.qinghui.tasks cat "databases/$database" >"$output"
  sqlite3 "$output" "PRAGMA quick_check;" | grep -qx "ok" || die "客户端数据库校验失败：$database"
}

open_calendar() {
  tap_desc "日历"
  wait_text "$MONTH_LABEL" 20
}

open_today_in_calendar() {
  wait_desc_contains "$DAY" 20
  tap_query desc-contains "$DAY"
  wait_text "$DAILY_TITLE" 20
}

add_subscription_from_dialog() {
  local name="$1"
  local url="$2"
  wait_text "添加外部日历"
  tap_edit_index 0
  input_text "$name"
  tap_edit_index 1
  input_text "$url"
  hide_keyboard
  tap_text "保存并同步"
}

server_subscription_json() {
  curl --silent --show-error --fail \
    -H "Authorization: Bearer $TOKEN" \
    "$SERVER_BASE/v1/external-calendars"
}

if ! command -v adb >/dev/null || ! command -v curl >/dev/null ||
  ! command -v jq >/dev/null || ! command -v go >/dev/null ||
  ! command -v python3 >/dev/null || ! command -v sqlite3 >/dev/null ||
  ! command -v openssl >/dev/null; then
  die "缺少 adb、curl、jq、go、python3、sqlite3 或 openssl"
fi

adb_device get-state >/dev/null 2>&1 || die "设备不可用：$DEVICE"
[[ "$DEVICE" != "emulator-5554" ]] || die "禁止操作 emulator-5554"

ORIGINAL_SIZE="$(adb_device shell wm size | sed -n 's/^Physical size: //p' | tr -d '\r')"
ORIGINAL_DENSITY="$(adb_device shell wm density | sed -n 's/^Physical density: //p' | tr -d '\r')"
[[ -n "$ORIGINAL_SIZE" && -n "$ORIGINAL_DENSITY" ]] || die "无法读取模拟器显示参数"

DAY="$(adb_device shell date +%Y-%m-%d | tr -d '\r')"
[[ "$DAY" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "无法读取模拟器日期"
YEAR="${DAY:0:4}"
MONTH_NUMBER="$((10#${DAY:5:2}))"
MONTH_LABEL="${YEAR}年${MONTH_NUMBER}月"
WEB_DAY="${DAY//-/}"
DAILY_TITLE="合成每日站会"
OVERRIDE_TITLE="合成每日站会（改期）"
ALL_DAY_TITLE="合成全天评审"

log "构建隔离服务启动器和 Debug APK"
(
  cd "$ROOT/tools/external-calendar-e2e-server"
  go build -o "$WORK/e2e-server" .
)
if [[ $SKIP_BUILD -eq 0 ]]; then
  (
    cd "$ROOT"
    ./gradlew :app:assembleDebug
  )
fi
[[ -f "$ROOT/app/build/outputs/apk/debug/app-debug.apk" ]] || die "Debug APK 不存在"

cat >"$WORK/feed.ics" <<ICS
BEGIN:VCALENDAR
VERSION:2.0
PRODID:-//Qinghui E2E//Synthetic//CN
CALSCALE:GREGORIAN
X-WR-CALNAME:合成日历源
BEGIN:VEVENT
UID:daily-qinghui-e2e@example.invalid
DTSTAMP:${WEB_DAY}T000000Z
DTSTART;TZID=Asia/Shanghai:${WEB_DAY}T090000
DTEND;TZID=Asia/Shanghai:${WEB_DAY}T093000
RRULE:FREQ=DAILY;COUNT=10
SUMMARY:${DAILY_TITLE}
DESCRIPTION:仅用于清辉清单自动化验收
LOCATION:合成会议室 A
END:VEVENT
END:VCALENDAR
ICS

python3 - "$DAY" "$OVERRIDE_TITLE" "$ALL_DAY_TITLE" "$WORK/feed.ics" <<'PY'
import datetime
import pathlib
import sys

day = datetime.date.fromisoformat(sys.argv[1])
override_title = sys.argv[2]
all_day_title = sys.argv[3]
path = pathlib.Path(sys.argv[4])
raw = path.read_text(encoding="utf-8")
next_day = day + datetime.timedelta(days=1)
all_day = day + datetime.timedelta(days=2)
all_day_end = all_day + datetime.timedelta(days=1)
base = day.strftime("%Y%m%d")
override = next_day.strftime("%Y%m%d")
all_day_raw = all_day.strftime("%Y%m%d")
all_day_end_raw = all_day_end.strftime("%Y%m%d")
extra = f"""BEGIN:VEVENT
UID:daily-qinghui-e2e@example.invalid
RECURRENCE-ID;TZID=Asia/Shanghai:{override}T090000
DTSTAMP:{base}T000000Z
DTSTART;TZID=Asia/Shanghai:{override}T140000
DTEND;TZID=Asia/Shanghai:{override}T143000
SUMMARY:{override_title}
DESCRIPTION:单次改期例外
LOCATION:合成会议室 B
END:VEVENT
BEGIN:VEVENT
UID:allday-qinghui-e2e@example.invalid
DTSTAMP:{base}T000000Z
DTSTART;VALUE=DATE:{all_day_raw}
DTEND;VALUE=DATE:{all_day_end_raw}
SUMMARY:{all_day_title}
DESCRIPTION:全天事件说明
LOCATION:线上合成会议室
END:VEVENT
"""
path.write_text(raw.replace("END:VCALENDAR\n", extra + "END:VCALENDAR\n"), encoding="utf-8")
PY

cat >"$WORK/ics_server.py" <<'PY'
import http.server
import os
import socketserver
import sys

os.chdir(sys.argv[1])


class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass


with socketserver.TCPServer(("127.0.0.1", 0), Handler) as httpd:
    print(httpd.server_address[1], flush=True)
    httpd.serve_forever()
PY

python3 "$WORK/ics_server.py" "$WORK" >"$WORK/ics.port" 2>"$WORK/ics.log" &
ICS_PID=$!
for _ in $(seq 1 50); do
  [[ -s "$WORK/ics.port" ]] && break
  sleep 0.1
done
[[ -s "$WORK/ics.port" ]] || die "合成 ICS 服务未启动"
ICS_PORT="$(cat "$WORK/ics.port")"
curl --silent --show-error --fail "http://127.0.0.1:$ICS_PORT/feed.ics" \
  | grep -q "X-WR-CALNAME:合成日历源" || die "合成 ICS 内容无效"

SECRET="$(openssl rand -hex 32)"
QINGHUI_DATABASE_URL="sqlite:///$WORK/qinghui.db" \
QINGHUI_SECRET_KEY="$SECRET" \
QINGHUI_TIMEZONE="Asia/Shanghai" \
QINGHUI_ALLOW_REGISTRATION=true \
QINGHUI_EXTERNAL_SYNC_SECONDS=3600 \
QINGHUI_EXTERNAL_SYNC_ON_BOOT=false \
  "$WORK/e2e-server" >"$WORK/server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 100); do
  SERVER_BASE="$(sed -n 's/.*QINGHUI_E2E_READY //p' "$WORK/server.log" | tail -1)"
  [[ -n "$SERVER_BASE" ]] && break
  sleep 0.1
done
[[ -n "${SERVER_BASE:-}" ]] || die "隔离 Go 服务未启动"
SERVER_PORT="${SERVER_BASE##*:}"
curl --silent --show-error --fail "$SERVER_BASE/health" | grep -q '"ok"' ||
  die "隔离 Go 服务健康检查失败"

EMAIL="e2e-$(openssl rand -hex 6)@example.invalid"
PASSWORD="Qh$(openssl rand -hex 12)"
jq -nc \
  --arg email "$EMAIL" \
  --arg password "$PASSWORD" \
  --arg displayName "Synthetic E2E" \
  '{email:$email,password:$password,displayName:$displayName,deviceName:"android-e2e-setup"}' \
  >"$WORK/register-request.json"
curl --silent --show-error --fail \
  -X POST \
  -H 'Content-Type: application/json' \
  --data-binary @"$WORK/register-request.json" \
  "$SERVER_BASE/v1/auth/register" >"$WORK/register.json"
TOKEN="$(jq -r '.token // empty' "$WORK/register.json")"
[[ -n "$TOKEN" ]] || die "合成账号注册失败"

log "安装 Debug 包并清理应用数据"
adb_device install -r "$ROOT/app/build/outputs/apk/debug/app-debug.apk" >/dev/null
adb_device shell pm clear com.qinghui.tasks >/dev/null
adb_device shell wm size 1170x2532 >/dev/null
adb_device shell wm density 480 >/dev/null
ANDROID_VERSION="$(adb_device shell getprop ro.build.version.release | tr -d '\r')"
APP_VERSION="$(
  adb_device shell dumpsys package com.qinghui.tasks \
    | sed -n 's/.*versionName=//p' \
    | head -1 \
    | tr -d '\r'
)"
adb_device shell am start -W -n com.qinghui.tasks/.MainActivity >/dev/null
wait_text "今天没有安排" 30

log "配置真实清辉服务器并登录"
open_settings
scroll_to_text "同步与备份"
tap_text "同步与备份"
wait_text "清辉服务器"
tap_text "配置"
wait_text "服务器地址"
tap_edit_index 0
input_text "http://10.0.2.2:$SERVER_PORT"
tap_edit_index 1
input_text "$EMAIL"
tap_edit_index 2
input_text "$PASSWORD"
hide_keyboard
tap_text "登录并同步"
wait_text "服务器已配置" 30
LOGIN_STATUS="pass"

wait_text "关闭"
press_back
wait_text "外部日历订阅"
press_back
wait_desc "打开清单导航"

log "新增 ICS 订阅并验证成功刷新"
open_external_calendars
wait_text "还没有外部日历"
tap_desc "添加订阅"
wait_text "添加外部日历"
screenshot "02-add-subscription.png"
add_subscription_from_dialog "Synthetic-Qinghui-ICS" "http://127.0.0.1:$ICS_PORT/feed.ics"
wait_text "Synthetic-Qinghui-ICS" 45
wait_text "合成日历源" 30
wait_text "只读"
CREATE_STATUS="pass"
screenshot "01-subscription-list.png"

SUBSCRIPTION_JSON="$(server_subscription_json)"
SUBSCRIPTION_ID="$(printf '%s' "$SUBSCRIPTION_JSON" | jq -r '.subscriptions[0].id // empty')"
[[ -n "$SUBSCRIPTION_ID" ]] || die "服务端未返回订阅 ID"
BEFORE_SYNC_AT="$(printf '%s' "$SUBSCRIPTION_JSON" | jq -r '.subscriptions[0].lastSyncedAt // ""')"
tap_desc "立即刷新"
for _ in $(seq 1 100); do
  CURRENT_JSON="$(server_subscription_json)"
  CURRENT_SYNC_AT="$(printf '%s' "$CURRENT_JSON" | jq -r '.subscriptions[0].lastSyncedAt // ""')"
  CURRENT_STATUS="$(printf '%s' "$CURRENT_JSON" | jq -r '.subscriptions[0].status // ""')"
  if [[ "$CURRENT_STATUS" == "ok" && -n "$CURRENT_SYNC_AT" && "$CURRENT_SYNC_AT" != "$BEFORE_SYNC_AT" ]]; then
    break
  fi
  sleep 0.1
done
[[ "$CURRENT_STATUS" == "ok" ]] || die "真实订阅刷新未成功"
wait_text "合成日历源" 20
REFRESH_STATUS="pass"
screenshot "03-refresh-success.png"

EVENT_JSON="$(
  curl --silent --show-error --fail \
    -H "Authorization: Bearer $TOKEN" \
    "$SERVER_BASE/v1/external-events?from=$DAY&to=$DAY"
)"
printf '%s' "$EVENT_JSON" | jq -e \
  --arg daily "$DAILY_TITLE" \
  '.events[] | select(.title == $daily and .recurring == true and .startTime == "09:00" and .location == "合成会议室 A")' \
  >/dev/null || die "服务端未返回每日重复事件"

log "验证日历只读展示、详情和领域隔离"
close_settings_to_main
open_calendar
wait_desc_contains "$DAILY_TITLE" 30
open_today_in_calendar
screenshot "04-calendar-readonly.png"
tap_text "$DAILY_TITLE"
wait_text "外部日历 · 只读"
wait_text "合成会议室 A"
wait_text "仅用于清辉清单自动化验收"
assert_text_absent "完成：$DAILY_TITLE"
assert_text_absent "编辑任务"
assert_text_absent "删除任务"
assert_text_absent "矩阵"
screenshot "05-event-detail.png"
READ_ONLY_STATUS="pass"

press_back
wait_text "$DAILY_TITLE"
press_back
wait_text "$MONTH_LABEL"
tap_desc "任务"
wait_text "0 项待完成"
assert_text_absent "$DAILY_TITLE"
assert_text_absent "$OVERRIDE_TITLE"
assert_text_absent "$ALL_DAY_TITLE"
tap_desc "矩阵"
wait_text_contains "项待整理" 20
assert_text_absent "$DAILY_TITLE"
assert_text_absent "$OVERRIDE_TITLE"
assert_text_absent "$ALL_DAY_TITLE"

pull_client_database "qinghui_tasks.db" "$WORK/client-tasks.db"
pull_client_database "qinghui_external_calendars.db" "$WORK/client-external.db"
CLIENT_TASK_ROWS="$(sqlite3 "$WORK/client-tasks.db" "SELECT COUNT(*) FROM tasks;")"
CLIENT_EXTERNAL_EVENT_ROWS="$(sqlite3 "$WORK/client-external.db" "SELECT COUNT(*) FROM external_events;")"
CLIENT_EXTERNAL_SUBSCRIPTION_ROWS="$(sqlite3 "$WORK/client-external.db" "SELECT COUNT(*) FROM external_subscriptions;")"
SERVER_TASK_ROWS="$(sqlite3 "$WORK/qinghui.db" "SELECT COUNT(*) FROM tasks;")"
SERVER_EXTERNAL_EVENT_ROWS="$(sqlite3 "$WORK/qinghui.db" "SELECT COUNT(*) FROM external_events;")"
[[ "$CLIENT_TASK_ROWS" == "0" ]] || die "外部日历写入客户端任务表"
[[ "$SERVER_TASK_ROWS" == "0" ]] || die "外部日历写入服务端任务表"
(( CLIENT_EXTERNAL_EVENT_ROWS > 0 )) || die "客户端外部事件缓存为空"
ISOLATION_STATUS="pass"

log "验证不可达地址刷新失败时保留缓存"
ERROR_CACHE_BEFORE="$CLIENT_EXTERNAL_EVENT_ROWS"
jq -nc '{url:"http://127.0.0.1:1/unreachable.ics"}' >"$WORK/patch-error.json"
curl --silent --show-error --fail \
  -X PATCH \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  --data-binary @"$WORK/patch-error.json" \
  "$SERVER_BASE/v1/external-calendars/$SUBSCRIPTION_ID" >"$WORK/patch-error-response.json"
[[ "$(jq -r '.subscription.status' "$WORK/patch-error-response.json")" == "error" ]] ||
  die "服务端未记录不可达订阅错误"

open_external_calendars
tap_desc "立即刷新"
wait_text "同步失败，已保留上次缓存。请检查订阅地址、网络或凭据后重试。" 30
screenshot "06-error-retains-cache.png"
pull_client_database "qinghui_external_calendars.db" "$WORK/client-external-error.db"
ERROR_CACHE_AFTER="$(sqlite3 "$WORK/client-external-error.db" "SELECT COUNT(*) FROM external_events;")"
[[ "$ERROR_CACHE_AFTER" == "$ERROR_CACHE_BEFORE" ]] || die "刷新失败后客户端缓存发生变化"
ERROR_STATUS="pass"

press_back
wait_text "外部日历订阅"
press_back
wait_desc "打开清单导航"
open_calendar
wait_desc_contains "$DAILY_TITLE" 20
screenshot "07-error-cache-calendar.png"

log "删除订阅并验证列表、日历和缓存清理"
open_external_calendars
tap_desc "删除订阅"
wait_text "删除外部日历订阅？"
tap_text "删除"
wait_text "还没有外部日历" 30
[[ "$(server_subscription_json | jq '.subscriptions | length')" == "0" ]] ||
  die "服务端订阅未删除"
pull_client_database "qinghui_external_calendars.db" "$WORK/client-external-deleted.db"
[[ "$(sqlite3 "$WORK/client-external-deleted.db" "SELECT COUNT(*) FROM external_subscriptions;")" == "0" ]] ||
  die "客户端订阅缓存未删除"
[[ "$(sqlite3 "$WORK/client-external-deleted.db" "SELECT COUNT(*) FROM external_events;")" == "0" ]] ||
  die "客户端事件缓存未删除"
screenshot "08-subscription-deleted.png"
close_settings_to_main
open_calendar
assert_desc_contains_absent "$DAILY_TITLE"
assert_text_absent "$DAILY_TITLE"
DELETE_STATUS="pass"

log "重新添加有效订阅并重启恢复缓存"
open_external_calendars
tap_desc "添加订阅"
add_subscription_from_dialog "Synthetic-Qinghui-ICS" "http://127.0.0.1:$ICS_PORT/feed.ics"
wait_text "Synthetic-Qinghui-ICS" 45
wait_text "合成日历源" 30
adb_device shell am force-stop com.qinghui.tasks
adb_device shell am start -W -n com.qinghui.tasks/.MainActivity >/dev/null
sleep 2
open_calendar
wait_desc_contains "$DAILY_TITLE" 30
screenshot "09-restart-recovered.png"
pull_client_database "qinghui_external_calendars.db" "$WORK/client-external-restart.db"
RESTART_EVENTS="$(sqlite3 "$WORK/client-external-restart.db" "SELECT COUNT(*) FROM external_events;")"
(( RESTART_EVENTS > 0 )) || die "重启后外部事件缓存未恢复"
pull_client_database "qinghui_tasks.db" "$WORK/client-tasks-restart.db"
[[ "$(sqlite3 "$WORK/client-tasks-restart.db" "SELECT COUNT(*) FROM tasks;")" == "0" ]] ||
  die "重启后任务表包含外部事件"
RESTART_STATUS="pass"

publish_evidence
RESULT="pass"
log "验收通过"
