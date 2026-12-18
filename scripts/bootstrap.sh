#!/bin/sh
set -eu

command -v flutter >/dev/null 2>&1 || {
  echo "flutter is required" >&2
  exit 1
}
command -v dart >/dev/null 2>&1 || {
  echo "dart is required" >&2
  exit 1
}

./scripts/check-toolchain.sh
flutter --version
flutter pub get
if [ "${1:-}" = "--generate" ]; then
  dart run tool/generate_design.dart
  dart run tool/generate_lunar_calendar.dart
fi
