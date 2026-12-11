#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SERIAL="${QH_TEST_SERIAL:-${QH_ANDROID_SERIAL:-}}"
if [ -z "$SERIAL" ]; then
  printf '请设置 QH_TEST_SERIAL 为独立验收设备的 adb serial\n' >&2
  exit 2
fi
if ! adb -s "$SERIAL" get-state >/dev/null 2>&1; then
  printf '设备不在线：%s\n' "$SERIAL" >&2
  exit 2
fi

APK="${QH_DEBUG_APK:-app/build/outputs/apk/debug/app-debug.apk}"
if [ ! -f "$APK" ]; then
  printf '找不到 debug APK：%s；先运行 ./gradlew :app:assembleDebug\n' "$APK" >&2
  exit 2
fi

printf '== 安装 %s 到 %s ==\n' "$APK" "$SERIAL"
adb -s "$SERIAL" install -r "$APK"

printf '== 运行 Compose instrumentation ==\n'
ANDROID_SERIAL="$SERIAL" ./gradlew :app:connectedDebugAndroidTest --console=plain

printf '== 运行页面视觉基线 ==\n'
QH_ANDROID_SERIAL="$SERIAL" bash tools/qh_page_goldens.sh

printf '设备测试完成：%s\n' "$SERIAL"
