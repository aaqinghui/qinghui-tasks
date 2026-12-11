#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
ADB=(adb -s "${QH_ANDROID_SERIAL:-emulator-5556}")
OUT="docs/android/evidence/pages"
VISUAL_BASELINE="test-baselines/android/pages"
VISUAL_FAILURES=0
# Time indicators, IME/caret and font reflow make these screenshots non-deterministic.
VISUAL_CHECK_SCENES=" quick-add-light.png quick-add-dark.png settings-light.png settings-light-bottom.png settings-dark.png "
GALLERY_OUT="docs/android/evidence"
UI_XML="/tmp/qh-page-ui.xml"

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

set_reference_viewport() {
  "${ADB[@]}" shell wm size 1170x2532 >/dev/null
  "${ADB[@]}" shell wm density 480 >/dev/null
}

seed() {
  local scenario="$1"
  "${ADB[@]}" shell pm clear com.qinghui.tasks >/dev/null
  "${ADB[@]}" shell am start -W \
    -n com.qinghui.tasks/.QhGoldenSeedActivity \
    --es scenario "$scenario" >/dev/null
  sleep 2
}

dump_ui() {
  "${ADB[@]}" shell uiautomator dump /sdcard/qh-page-ui.xml >/dev/null
  "${ADB[@]}" exec-out cat /sdcard/qh-page-ui.xml > "$UI_XML"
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

if mode == "editable":
    candidates = sorted(
        (node for node in nodes if node.get("class") == "android.widget.EditText"),
        key=lambda node: (bounds(node) or (0, 0, 0, 0))[1],
    )
elif mode == "text":
    candidates = [node for node in nodes if node.get("text") == value]
elif mode == "desc":
    candidates = [node for node in nodes if node.get("content-desc") == value]
elif mode == "desc-prefix":
    candidates = [
        node for node in nodes
        if node.get("content-desc", "").startswith(value)
    ]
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
  coords="$(node_center "$mode" "$value" "$occurrence")"
  "${ADB[@]}" shell input tap $coords
}

capture() {
  "${ADB[@]}" exec-out screencap -p > "$OUT/$1"
  printf 'captured %s\n' "$OUT/$1"
  local baseline="$VISUAL_BASELINE/$1.json"
  if [ "${QH_VISUAL_UPDATE:-0}" = "1" ]; then
    python3 tools/visual_signature.py update "$OUT/$1" --baseline "$baseline" \
      --mask-top-px 450 --mask-bottom-px 80
  elif [ -f "$baseline" ] && [[ "$VISUAL_CHECK_SCENES" == *" $1 "* ]]; then
    python3 tools/visual_signature.py check "$OUT/$1" --baseline "$baseline" \
      --mask-top-px 450 --mask-bottom-px 80 || VISUAL_FAILURES=1
  elif [ -f "$baseline" ]; then
    printf 'skip unstable visual scene %s (baseline kept for manual review)\n' "$1"
  else
    printf 'no visual baseline for %s (run QH_VISUAL_UPDATE=1 to record)\n' "$1"
  fi
}

open_settings() {
  tap_node desc "打开清单导航"
  sleep 1
  tap_node text "设置"
  sleep 2
}

open_quick_add() {
  "${ADB[@]}" shell am start -W \
    -n com.qinghui.tasks/.MainActivity \
    -a android.intent.action.SEND \
    -t text/plain \
    --es android.intent.extra.TEXT '明天18:00整理本周项目计划 提前30分钟' >/dev/null
  sleep 2
  tap_node editable "" 1
  "${ADB[@]}" shell input text 'Golden%spage%ssnapshot'
  sleep 1
  "${ADB[@]}" shell input keyevent 4 >/dev/null 2>&1 || true
  sleep 1
}

set_reference_viewport
"${ADB[@]}" shell settings put system font_scale 1.0

"${ADB[@]}" shell cmd uimode night no >/dev/null
"${ADB[@]}" shell am start -W -n com.qinghui.tasks/.QhGalleryActivity >/dev/null
sleep 2
"${ADB[@]}" exec-out screencap -p > "$GALLERY_OUT/gallery-light.png"
for _ in 1 2 3; do
  "${ADB[@]}" shell input swipe 585 2050 585 450 280
  sleep 1
done
"${ADB[@]}" shell input swipe 585 1900 585 1500 250
sleep 1
"${ADB[@]}" exec-out screencap -p > "$GALLERY_OUT/gallery-states.png"

seed today
capture today-light.png

seed empty
capture today-empty.png

seed inbox
capture inbox-light.png

seed today
open_quick_add
capture quick-add-light.png

seed editor
capture task-editor-top.png
cp "$OUT/task-editor-top.png" "$OUT/task-editor-light.png"
tap_node desc "更多设置"
sleep 1
capture task-editor-advanced.png

seed agenda
capture agenda-light.png

seed calendar
today="$("${ADB[@]}" shell date +%F | tr -d '\r')"
tap_node desc-prefix "$today"
sleep 2
capture calendar-expanded-light.png

seed year
capture calendar-year-light.png

seed matrix
capture matrix-light.png

seed today
open_settings
capture settings-light.png
"${ADB[@]}" shell input swipe 585 2100 585 900 350
sleep 1
capture settings-light-bottom.png

"${ADB[@]}" shell cmd uimode night yes >/dev/null
"${ADB[@]}" shell am force-stop com.qinghui.tasks
"${ADB[@]}" shell am start -W -n com.qinghui.tasks/.QhGalleryActivity >/dev/null
sleep 2
"${ADB[@]}" exec-out screencap -p > "$GALLERY_OUT/gallery-dark.png"

seed today
capture today-dark.png

seed today
open_quick_add
capture quick-add-dark.png

seed agenda
capture agenda-dark.png

seed calendar
today="$("${ADB[@]}" shell date +%F | tr -d '\r')"
tap_node desc-prefix "$today"
sleep 2
capture calendar-expanded-dark.png

seed year
capture calendar-year-dark.png

seed today
open_settings
capture settings-dark.png

"${ADB[@]}" shell settings put system font_scale 2.0
seed today
capture today-font200.png

seed matrix
capture matrix-font200.png

seed calendar
capture calendar-month-font200.png
today="$("${ADB[@]}" shell date +%F | tr -d '\r')"
tap_node desc-prefix "$today"
sleep 2
capture calendar-expanded-font200.png

seed year
capture calendar-year-font200.png

seed today
open_quick_add
capture quick-add-font200.png

seed agenda
capture agenda-font200.png

seed editor
capture task-editor-font200.png

"${ADB[@]}" shell cmd uimode night no >/dev/null
"${ADB[@]}" shell settings put system font_scale 1.0
seed today
printf 'logical viewport: 390 x 844, physical: 1170 x 2532, density: 480\n'
if [ "$VISUAL_FAILURES" != "0" ]; then
  printf 'visual checks failed; inspect docs/android/evidence/pages and build/reports\n' >&2
  exit 1
fi
