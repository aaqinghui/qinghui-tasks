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
ICON_PATTERN='Icons\.(AutoMirrored\.)?(Filled|Outlined)\.[A-Za-z0-9_]+'
DIRECT_ICON_IMPORT_PATTERN='^import androidx\.compose\.material3\.Icon$'
TARGET_FILES=(
  MainActivity.kt
  QuickAddDialog.kt
  TaskEditorSheet.kt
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

collect_icons() {
  rg -n -o "$ICON_PATTERN" "$APP_SRC" --glob '*.kt' || true
}

collect_direct_icon_imports() {
  rg -n "$DIRECT_ICON_IMPORT_PATTERN" "$APP_SRC" \
    --glob '*.kt' \
    --glob '!**/design/**' || true
}

VISUAL_DEBT="$(collect_visual)"
PLATFORM_DIALOG_DEBT="$(collect_platform_dialogs)"
ICON_DEBT="$(collect_icons)"
ICON_UNIQUE="$(printf '%s\n' "$ICON_DEBT" | sed -n 's/.*Icons\.//p' | sort -u)"
DIRECT_ICON_DEBT="$(collect_direct_icon_imports)"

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

print_section "Material 图标清单"
if [[ -z "$ICON_DEBT" ]]; then
  echo "PASS：没有 Material 图标使用。"
else
  printf '%s\n' "$ICON_DEBT"
  printf '\n唯一图标：%s\n' "$(printf '%s\n' "$ICON_UNIQUE" | wc -l | tr -d ' ')"
  printf '%s\n' "$ICON_UNIQUE"
fi

print_section "页面层 Icon 入口"
if [[ -z "$DIRECT_ICON_DEBT" ]]; then
  echo "PASS：页面层没有直接导入 Material3 Icon，统一经 QhIcon/QhIconButton。"
else
  printf '%s\n' "$DIRECT_ICON_DEBT"
fi

print_section "页面级 Qh 结构"
for file in \
  "$APP_SRC/design/QhDrawer.kt" \
  "$APP_SRC/design/QhPageHeader.kt" \
  "$APP_SRC/design/QhIcon.kt"; do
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
ICON_COUNT="$(printf '%s\n' "$ICON_UNIQUE" | sed '/^$/d' | wc -l | tr -d ' ')"

print_section "汇总"
printf 'Material 视觉组件欠账：%s\n' "$VISUAL_COUNT"
printf '原生日期/时间选择器欠账：%s\n' "$PLATFORM_COUNT"
printf 'Material 图标欠账：%s 个唯一图标\n' "$ICON_COUNT"
printf '页面层直接 Material3 Icon 导入：%s\n' "$(count_lines "$DIRECT_ICON_DEBT")"

if [[ "$STRICT" -eq 1 && $((VISUAL_COUNT + PLATFORM_COUNT)) -gt 0 ]]; then
  exit 1
fi
exit 0
