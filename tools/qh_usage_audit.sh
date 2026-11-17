#!/usr/bin/env bash
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

STRICT=0
if [[ "${1:-}" == "--strict" ]]; then
  STRICT=1
fi

APP_SRC="app/src/main/java/com/qinghui/tasks"
if ! command -v rg >/dev/null 2>&1; then
  echo "qh_usage_audit: rg is required" >&2
  exit 2
fi

VISUAL_PATTERN='androidx\.compose\.material3\.(Button|TextButton|OutlinedButton|IconButton|FloatingActionButton|OutlinedTextField|TextField|AlertDialog|DropdownMenu|DropdownMenuItem|Checkbox|Switch|RadioButton|FilterChip|AssistChip|InputChip|DatePickerDialog|TimePickerDialog|TopAppBar|CenterAlignedTopAppBar|NavigationBar|NavigationBarItem|TabRow|Tab)([[:space:]]|$)'
PLATFORM_DIALOG_PATTERN='android\.app\.(DatePickerDialog|TimePickerDialog)'
TEMP_MATERIAL_PATTERN='= Icons\.(AutoMirrored\.)?(Filled|Outlined)\.[A-Za-z0-9_]+'
PAGE_MATERIAL_ICON_IMPORT_PATTERN='^import androidx\.compose\.material\.icons'
DIRECT_ICON_IMPORT_PATTERN='^import androidx\.compose\.material3\.Icon$'
MATERIAL_COLOR_PATTERN='MaterialTheme\.colorScheme\.'
TARGET_FILES=(
  MainActivity.kt
  QuickAddDialog.kt
  QhTaskEditor.kt
  QhTaskEditorTopBar.kt
  QhTaskEditorAdvanced.kt
  QhTaskEditorPickers.kt
  TaskFilterUi.kt
  RepeatSettingsSheet.kt
  AppSettingsScreen.kt
  CompletedTasksArchiveScreen.kt
  ExternalCalendarScreen.kt
)

print_section() {
  printf '\n== %s ==\n' "$1"
}

collect_visual() {
  rg -n "$VISUAL_PATTERN" "$APP_SRC" \
    --glob '*.kt' \
    --glob '!**/design/**' || true
}

collect_platform_dialogs() {
  rg -n "$PLATFORM_DIALOG_PATTERN" "${TARGET_FILES[@]/#/$APP_SRC/}" 2>/dev/null || true
}

collect_temp_material_mappings() {
  rg -n -o "$TEMP_MATERIAL_PATTERN" "$APP_SRC/design/QhIcons.kt" || true
}

collect_page_material_icon_imports() {
  rg -n "$PAGE_MATERIAL_ICON_IMPORT_PATTERN" \
    app/src/main/java app/src/debug/java \
    --glob '*.kt' \
    --glob '!**/design/QhIcons.kt' || true
}

collect_direct_icon_imports() {
  rg -n "$DIRECT_ICON_IMPORT_PATTERN" app/src/main/java app/src/debug/java \
    --glob '*.kt' \
    --glob '!**/design/**' || true
}

collect_material_colors() {
  rg -n "$MATERIAL_COLOR_PATTERN" "$APP_SRC" --glob '*.kt' || true
}

VISUAL_DEBT="$(collect_visual)"
PLATFORM_DIALOG_DEBT="$(collect_platform_dialogs)"
TEMP_MATERIAL_DEBT="$(collect_temp_material_mappings)"
TEMP_MATERIAL_UNIQUE="$(printf '%s\n' "$TEMP_MATERIAL_DEBT" | sed -n 's/.*Icons\.//p' | sort -u)"
PAGE_MATERIAL_ICON_DEBT="$(collect_page_material_icon_imports)"
DIRECT_ICON_DEBT="$(collect_direct_icon_imports)"
MATERIAL_COLOR_DEBT="$(collect_material_colors)"
if [[ -f design/icons/icons.json ]]; then
  read -r SVG_SOURCE_COUNT TEMP_SOURCE_COUNT SVG_FILE_COUNT <<< "$(python3 - <<'PY'
import glob
import json

data = json.load(open("design/icons/icons.json"))
print(len(data["icons"]), len(data["temporaryMaterialIcons"]), len(glob.glob("design/icons/svg/*.svg")))
PY
)"
else
  SVG_SOURCE_COUNT=0
  TEMP_SOURCE_COUNT=0
  SVG_FILE_COUNT=0
fi

count_lines() {
  if [[ -z "$1" ]]; then
    printf '0'
  else
    printf '%s\n' "$1" | wc -l | tr -d ' '
  fi
}

printf 'Qh 页面层组件审计\n'
printf '仓库：%s\n' "$ROOT"
printf '范围：Android page layer（排除 app/src/main/java/com/qinghui/tasks/design）\n'

print_section "未封装的 Material 视觉组件"
if [[ -z "$VISUAL_DEBT" ]]; then
  echo "PASS：页面层没有直接导入 Material3 默认视觉组件。"
else
  printf '%s\n' "$VISUAL_DEBT"
fi

print_section "原生日期/时间选择器"
if [[ -z "$PLATFORM_DIALOG_DEBT" ]]; then
  echo "PASS：第一批页面没有直接使用 android.app 日期/时间选择器。"
else
  printf '%s\n' "$PLATFORM_DIALOG_DEBT"
fi

print_section "页面层直接 Material Icon 导入"
if [[ -z "$PAGE_MATERIAL_ICON_DEBT" ]]; then
  echo "PASS：页面与 Qh 组件没有直接导入 Material Icons。"
else
  printf '%s\n' "$PAGE_MATERIAL_ICON_DEBT"
fi

print_section "QhIcon 内部临时 Material 映射"
if [[ -z "$TEMP_MATERIAL_DEBT" ]]; then
  echo "PASS：没有临时 Material 映射。"
else
  printf '%s\n' "$TEMP_MATERIAL_DEBT"
  printf '\n唯一 Material 名称：%s\n' "$(printf '%s\n' "$TEMP_MATERIAL_UNIQUE" | wc -l | tr -d ' ')"
  printf '%s\n' "$TEMP_MATERIAL_UNIQUE"
fi

print_section "页面层 Icon 入口"
if [[ -z "$DIRECT_ICON_DEBT" ]]; then
  echo "PASS：页面层没有直接导入 Material3 Icon，统一经 QhIcon/QhIconButton。"
else
  printf '%s\n' "$DIRECT_ICON_DEBT"
fi

print_section "页面层语义色"
if [[ -z "$MATERIAL_COLOR_DEBT" ]]; then
  echo "PASS：页面层没有使用 MaterialTheme.colorScheme 作为品牌取色。"
else
  printf '%s\n' "$MATERIAL_COLOR_DEBT"
fi

print_section "统一 SVG 图标源"
if [[ -f design/icons/icons.json && -f design/icons/README.md && -f design/icons/LICENSE-APACHE-2.0 ]]; then
  printf 'SVG 图标：%s；临时 Material 语义：%s；SVG 文件：%s\n' \
    "$SVG_SOURCE_COUNT" "$TEMP_SOURCE_COUNT" "$SVG_FILE_COUNT"
  if python3 - <<'PY'
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

root = pathlib.Path("design/icons")
checks = []
for path in root.glob("svg/*.svg"):
    text = path.read_text()
    root_node = ET.fromstring(text)
    checks.append(root_node.get("viewBox") == "0 0 24 24")
    checks.append(root_node.get("stroke-width") == "2")
    checks.append(root_node.get("stroke-linecap") == "round")
    checks.append(root_node.get("stroke-linejoin") == "round")

sys.exit(0 if checks and all(checks) else 1)
PY
  then
    SVG_VALID=1
  else
    SVG_VALID=0
  fi
  if [[ "$SVG_SOURCE_COUNT" -eq "$SVG_FILE_COUNT" && "$TEMP_SOURCE_COUNT" -eq "$(count_lines "$TEMP_MATERIAL_DEBT")" && "$SVG_VALID" -eq 1 ]]; then
    echo "PASS：图标清单、SVG 文件和临时映射状态可追踪。"
  else
    echo "FAIL：图标清单、SVG 规格或临时映射不一致。"
  fi
else
  echo "MISSING：design/icons 源文件或许可证不存在。"
fi

print_section "页面级 Qh 结构"
for file in \
  "$APP_SRC/design/QhDrawer.kt" \
  "$APP_SRC/design/QhPageHeader.kt" \
  "$APP_SRC/design/QhIcon.kt" \
  "$APP_SRC/design/QhCalendarAgenda.kt" \
  "$APP_SRC/design/QhCalendarFilterStrip.kt" \
  "$APP_SRC/design/QhCalendarMonthPager.kt" \
  "$APP_SRC/design/QhCalendarMonthPage.kt" \
  "$APP_SRC/design/QhCalendarPageHeader.kt" \
  "$APP_SRC/design/QhCalendarOverflowMenu.kt" \
  "$APP_SRC/design/QhCalendarSelectedDayTasks.kt" \
  "$APP_SRC/design/QhCalendarYearView.kt" \
  "$APP_SRC/QhTaskEditor.kt" \
  "$APP_SRC/QhTaskEditorTopBar.kt" \
  "$APP_SRC/QhTaskEditorAdvanced.kt" \
  "$APP_SRC/QhTaskEditorPickers.kt"; do
  if [[ -f "$file" ]]; then
    echo "PASS：${file#"$APP_SRC"/}"
  else
    echo "MISSING：${file#"$APP_SRC"/}"
  fi
done

print_section "第一批页面 Qh 别名接入"
for file in "${TARGET_FILES[@]}"; do
  path="$APP_SRC/$file"
  if [[ ! -f "$path" ]]; then
    printf 'MISSING  %s\n' "$file"
    continue
  fi
  aliases="$(rg -c '^import com\.qinghui\.tasks\.design\.Qh.* as ' "$path" 2>/dev/null || true)"
  printf 'QH-ALIAS %-34s %s\n' "$file" "${aliases:-0}"
done

print_section "Gallery 契约文件"
if [[ -f design/parity/gallery-data.json && -f app/src/debug/assets/qh_gallery_data.json ]]; then
  if cmp -s design/parity/gallery-data.json app/src/debug/assets/qh_gallery_data.json; then
    echo "PASS：debug Gallery 数据与 design/parity/gallery-data.json 一致。"
  else
    echo "FAIL：debug Gallery 数据与共享数据不一致。"
  fi
else
  echo "MISSING：共享数据或 debug Gallery 数据不存在。"
fi

print_section "双端页面 fixture"
FIXTURE_VALID=0
if [[ -f design/parity/fixtures.json && -f app/src/debug/assets/qh_parity_fixtures.json ]]; then
  if cmp -s design/parity/fixtures.json app/src/debug/assets/qh_parity_fixtures.json; then
    FIXTURE_VALID=1
    FIXTURE_VERSION="$(python3 - <<'PY'
import json
print(json.load(open("design/parity/fixtures.json"))["version"])
PY
)"
    printf 'PASS：fixture v%s；debug asset 与 design/parity/fixtures.json 字节一致。\n' "$FIXTURE_VERSION"
  else
    echo "FAIL：debug fixture 与 design/parity/fixtures.json 不一致。"
  fi
else
  echo "MISSING：共享 fixture 或 debug fixture asset 不存在。"
fi

if [[ -f app/src/debug/java/com/qinghui/tasks/QhGalleryActivity.kt ]]; then
  echo "PASS：QhGalleryActivity debug 源集存在。"
else
  echo "MISSING：QhGalleryActivity debug 源集不存在。"
fi

if [[ -f app/src/debug/java/com/qinghui/tasks/QhGoldenSeedActivity.kt ]]; then
  echo "PASS：QhGoldenSeedActivity 页面金标测试数据入口存在。"
else
  echo "MISSING：QhGoldenSeedActivity 页面金标测试数据入口不存在。"
fi

if rg -q 'android:name="\.QhGalleryActivity"' app/src/debug/AndroidManifest.xml 2>/dev/null; then
  echo "PASS：QhGalleryActivity 只在 debug Manifest 注册。"
else
  echo "MISSING：debug Manifest 未注册 QhGalleryActivity。"
fi

if [[ -f "$APP_SRC/design/QhTaskRow.kt" ]]; then
  echo "PASS：QhTaskRow 已独立到 design/QhTaskRow.kt。"
else
  echo "MISSING：QhTaskRow 独立组件不存在。"
fi

VISUAL_COUNT="$(count_lines "$VISUAL_DEBT")"
PLATFORM_COUNT="$(count_lines "$PLATFORM_DIALOG_DEBT")"
PAGE_MATERIAL_ICON_COUNT="$(count_lines "$PAGE_MATERIAL_ICON_DEBT")"
TEMP_MATERIAL_COUNT="$(count_lines "$TEMP_MATERIAL_DEBT")"
MATERIAL_COLOR_COUNT="$(count_lines "$MATERIAL_COLOR_DEBT")"

print_section "汇总"
printf 'Material 视觉组件欠账：%s\n' "$VISUAL_COUNT"
printf '原生日期/时间选择器欠账：%s\n' "$PLATFORM_COUNT"
printf '页面层直接 Material Icons 导入：%s\n' "$PAGE_MATERIAL_ICON_COUNT"
printf 'QhIcon 内部临时 Material 映射：%s\n' "$TEMP_MATERIAL_COUNT"
printf '统一 SVG 图标：%s\n' "$SVG_SOURCE_COUNT"
printf '页面层直接 Material3 Icon 导入：%s\n' "$(count_lines "$DIRECT_ICON_DEBT")"
printf '页面层 MaterialTheme.colorScheme 取色：%s\n' "$MATERIAL_COLOR_COUNT"

if [[ "$STRICT" -eq 1 ]]; then
  if [[ $((VISUAL_COUNT + PLATFORM_COUNT + PAGE_MATERIAL_ICON_COUNT + TEMP_MATERIAL_COUNT + MATERIAL_COLOR_COUNT)) -gt 0 ]]; then
    exit 1
  fi
  if [[ "$FIXTURE_VALID" -ne 1 ]]; then
    exit 1
  fi
fi
exit 0
