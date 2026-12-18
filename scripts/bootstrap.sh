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

flutter --version
flutter pub get
if [ "${1:-}" = "--generate" ]; then
  dart run build_runner build --delete-conflicting-outputs
fi
