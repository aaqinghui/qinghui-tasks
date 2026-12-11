#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HARMONY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$HARMONY/build/device-tests"
TARGET="${QH_HDC_TARGET:-127.0.0.1:5555}"
export QH_HDC_TARGET="$TARGET"
mkdir -p "$OUT"

if [ "${QH_SKIP_INSTALL:-0}" != "1" ]; then
  printf '== 构建、签名并安装 1.11.x HAP ==\n'
  (cd "$HARMONY" && QH_HDC_TARGET="$TARGET" bash scripts/build-sign-install.sh) | tee "$OUT/install.log"
fi

DEFAULT_TESTS=(
  verify-task-flow.py
  verify-drawer-drag.py
)
if [ -n "${QH_DEVICE_TESTS:-}" ]; then
  # shellcheck disable=SC2206
  TESTS=(${QH_DEVICE_TESTS})
else
  TESTS=("${DEFAULT_TESTS[@]}")
fi

FAILED=0
for test in "${TESTS[@]}"; do
  printf '\n== %s ==\n' "$test"
  read -r -a parts <<< "$test"
  script="${parts[0]}"
  if python3 "$HARMONY/scripts/$script" "${parts[@]:1}" 2>&1 | tee "$OUT/${script%.py}.log"; then
    printf 'PASS %s\n' "$test"
  else
    printf 'FAIL %s\n' "$test" >&2
    FAILED=1
  fi
done

if [ "$FAILED" != "0" ]; then
  printf '\n鸿蒙设备测试失败；日志目录：%s\n' "$OUT" >&2
  exit 1
fi
printf '\n鸿蒙设备测试通过：%d 个脚本；日志目录：%s\n' "${#TESTS[@]}" "$OUT"
