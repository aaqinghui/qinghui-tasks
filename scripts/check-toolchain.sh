#!/bin/sh
set -eu

expected_version="3.50.3"
expected_revision="493b58a7f990b9f69491a0116208c713946ece77"
expected_dart="3.14.3"
machine="$(flutter --version --machine 2>/dev/null)"

value() {
  printf '%s\n' "$machine" |
    sed -n "s/^[[:space:]]*\"$1\": \"\\([^\"]*\\)\".*/\\1/p" |
    head -n 1
}

actual_version="$(value frameworkVersion)"
actual_revision="$(value frameworkRevision)"
actual_dart="$(value dartSdkVersion)"
if [ "$actual_version" != "$expected_version" ] ||
  [ "$actual_revision" != "$expected_revision" ] ||
  [ "$actual_dart" != "$expected_dart" ]; then
  echo "Expected official Flutter $expected_version ($expected_revision, Dart $expected_dart)." >&2
  echo "Found ${actual_version:-unknown} (${actual_revision:-unknown}, Dart ${actual_dart:-unknown})." >&2
  echo "The pinned SDK is recorded in docs/adr/0002-dual-flutter-toolchain.md." >&2
  exit 1
fi

if command -v xcodebuild >/dev/null 2>&1; then
  xcode_major="$(xcodebuild -version 2>/dev/null | awk 'NR == 1 { split($2, v, "."); print v[1] }')"
  if [ "$xcode_major" != "27" ]; then
    echo "Expected Xcode 27, found ${xcode_major:-unknown}." >&2
    exit 1
  fi
fi
