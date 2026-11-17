#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
ADB=(adb -s emulator-5556)
OUT="docs/android/evidence/reference"
UI_XML="/tmp/qh-reference-ui.xml"

mkdir -p "$OUT"

if ! cmp -s design/parity/fixtures.json app/src/debug/assets/qh_parity_fixtures.json; then
  printf 'debug parity fixture is stale; copy design/parity/fixtures.json first\n' >&2
  exit 1
fi

restore_device() {
  "${ADB[@]}" shell settings put system font_scale 1.0 >/dev/null 2>&1 || true
  "${ADB[@]}" shell cmd uimode night no >/dev/null 2>&1 || true
  "${ADB[@]}" shell wm size reset >/dev/null 2>&1 || true
  "${ADB[@]}" shell wm density reset >/dev/null 2>&1 || true
}
trap restore_device EXIT

"${ADB[@]}" shell wm size 1170x2532 >/dev/null
"${ADB[@]}" shell wm density 480 >/dev/null
"${ADB[@]}" shell settings put system font_scale 1.0 >/dev/null
"${ADB[@]}" shell cmd uimode night no >/dev/null

dump_ui() {
  "${ADB[@]}" shell uiautomator dump /sdcard/qh-reference-ui.xml >/dev/null
  "${ADB[@]}" exec-out cat /sdcard/qh-reference-ui.xml > "$UI_XML"
}

node_center() {
  local mode="$1"
  local value="$2"
  local occurrence="${3:-0}"
  python3 - "$mode" "$value" "$occurrence" "$UI_XML" <<'PY'
import re
import sys
import xml.etree.ElementTree as ET

mode, value, occurrence, path = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
root = ET.parse(path).getroot()
nodes = list(root.iter("node"))

def bounds(node):
    match = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
    return tuple(map(int, match.groups())) if match else None

if mode == "text":
    candidates = [node for node in nodes if node.get("text") == value]
elif mode == "text-prefix":
    candidates = [node for node in nodes if node.get("text", "").startswith(value)]
elif mode == "desc":
    candidates = [node for node in nodes if node.get("content-desc") == value]
elif mode == "desc-prefix":
    candidates = [node for node in nodes if node.get("content-desc", "").startswith(value)]
else:
    raise SystemExit(f"unknown mode: {mode}")

if occurrence >= len(candidates):
    raise SystemExit(1)
box = bounds(candidates[occurrence])
if not box:
    raise SystemExit(1)
left, top, right, bottom = box
print((left + right) // 2, (top + bottom) // 2)
PY
}

tap_node() {
  local mode="$1"
  local value="$2"
  local occurrence="${3:-0}"
  dump_ui
  local coords
  coords="$(node_center "$mode" "$value" "$occurrence")" || return 1
  "${ADB[@]}" shell input tap $coords
  sleep 1
}

ensure_node() {
  local mode="$1"
  local value="$2"
  local occurrence="${3:-0}"
  local attempts="${4:-4}"
  local swipe_from="${5:-1900}"
  local swipe_to="${6:-700}"
  local index
  for index in $(seq 1 "$attempts"); do
    if tap_node "$mode" "$value" "$occurrence"; then
      return 0
    fi
    "${ADB[@]}" shell input swipe 540 "$swipe_from" 540 "$swipe_to" 350
    sleep 1
  done
  printf 'reference golden: node not found (%s=%s)\n' "$mode" "$value" >&2
  return 1
}

capture() {
  local name="$1"
  "${ADB[@]}" exec-out screencap -p > "$OUT/$name.png"
  python3 - "$OUT/$name.png" "$OUT/$name-390.png" <<'PY'
import sys
from PIL import Image

source, target = sys.argv[1], sys.argv[2]
image = Image.open(source).convert("RGB")
if image.size != (1170, 2532):
    raise SystemExit(f"unexpected screenshot size {image.size}: {source}")
image.resize((390, 844), Image.LANCZOS).save(target)
PY
  printf 'captured %s\n' "$OUT/$name.png"
}

seed() {
  local scenario="$1"
  "${ADB[@]}" shell pm clear com.qinghui.tasks >/dev/null
  "${ADB[@]}" shell am start -W \
    -n com.qinghui.tasks/.QhGoldenSeedActivity \
    --es scenario "$scenario" >/dev/null
  sleep 3
}

open_settings_top() {
  ensure_node desc "打开清单导航" 0 3 1900 1200
  ensure_node desc "设置" 0 3 1900 700
  sleep 2
}

scroll_settings_to_services() {
  "${ADB[@]}" shell input swipe 540 1900 540 700 350
  sleep 1
  "${ADB[@]}" shell input swipe 540 1900 540 700 350
  sleep 1
}

open_settings() {
  open_settings_top
  scroll_settings_to_services
}

open_sync_settings() {
  ensure_node text "同步与备份" 0 4
  sleep 1
}

close_dialog() {
  tap_node text "取消" 0 || tap_node text "关闭" 0 || true
}

open_management() {
  ensure_node desc "打开清单导航" 0 3 1900 1200
  ensure_node text "管理" 0 3
  sleep 1
  tap_node text "清单" 0 || true
}

open_reference_external() {
  seed reference-external
  ensure_node desc "打开清单导航" 0 3 1900 1200
  ensure_node desc "设置" 0 3 1900 700
  sleep 2
  "${ADB[@]}" shell input swipe 540 1900 540 700 350
  sleep 1
  "${ADB[@]}" shell input swipe 540 1900 540 700 350
  sleep 1
  ensure_node text "外部日历订阅" 0 4
  sleep 1
}

open_completed_archive() {
  seed reference-completed
  ensure_node desc "打开清单导航" 0 3 1900 1200
  ensure_node text "已完成" 0 3
  sleep 2
}

# 同步与备份：空态、已登录、错误态、思源和 S3。
printf 'section sync\n'
seed reference-sync-empty
open_settings
open_sync_settings
capture sync-settings-empty
tap_node text "配置"
sleep 1
capture sync-server-empty
close_dialog
tap_node text "关闭"

seed reference-sync-filled
open_settings
open_sync_settings
capture sync-settings-filled
tap_node text "管理"
sleep 1
capture sync-server-logged-in
close_dialog
ensure_node text "配置 S3 兼容存储同步" 0 4 1600 900
sleep 1
capture s3-settings-filled
tap_node text "关闭"

seed reference-sync-error
open_settings
open_sync_settings
tap_node text "配置"
sleep 1
capture sync-server-error
close_dialog
tap_node text "关闭"

# 同步冲突。
printf 'section conflict\n'
seed reference-conflict
open_settings
open_sync_settings
ensure_node text-prefix "处理同步冲突" 0 4 1600 900
sleep 1
capture sync-conflict
tap_node text "完成"

# 清单、分类、标签管理弹窗。
printf 'section management\n'
seed reference-manage
open_management
tap_node text "新建"
sleep 1
capture manage-new-project
close_dialog
tap_node text "编辑"
sleep 1
capture manage-edit-project
close_dialog
tap_node text "分类"
sleep 1
tap_node text "新建"
sleep 1
capture manage-new-category
close_dialog
tap_node desc "编辑分类"
sleep 1
capture manage-edit-category
close_dialog
tap_node text "标签"
sleep 1
tap_node text "新建"
sleep 1
capture manage-new-tag
close_dialog
tap_node desc "重命名标签"
sleep 1
capture manage-rename-tag
close_dialog

# 筛选器新建、编辑和删除确认。
printf 'section filters\n'
seed reference-filter
open_management
tap_node text "筛选器"
sleep 1
tap_node text "新建"
sleep 1
capture filter-new
tap_node desc "关闭筛选"
sleep 1
tap_node desc "编辑筛选器"
sleep 1
capture filter-edit
tap_node desc "删除筛选器"
sleep 1
capture filter-delete-confirm
close_dialog
tap_node desc "关闭筛选"

# 任务编辑器高级字段。
printf 'section task editor\n'
seed editor
tap_node desc "更多设置"
sleep 1
capture task-editor-advanced

# 外部日历订阅列表、新增和只读详情。
printf 'section external calendars\n'
open_reference_external
capture external-calendar-list
tap_node desc "添加订阅"
sleep 1
capture external-calendar-add
close_dialog

seed reference-external
ensure_node text "产品评审会" 0 4
sleep 1
capture external-event-detail
tap_node text "关闭"

# 设置浅色、深色和底栏顺序。
printf 'section settings\n'
seed reference-settings
open_settings_top
capture settings-light
"${ADB[@]}" shell input swipe 540 2100 540 900 350
sleep 1
"${ADB[@]}" shell input swipe 540 2100 540 900 350
sleep 1
capture settings-bottom-order-light

"${ADB[@]}" shell cmd uimode night yes >/dev/null
seed reference-settings
open_settings_top
capture settings-dark
"${ADB[@]}" shell cmd uimode night no >/dev/null

# 已完成归档。
printf 'section completed archive\n'
open_completed_archive
capture completed-archive

printf 'reference goldens: 390 x 844 logical / 1170 x 2532 physical\n'
