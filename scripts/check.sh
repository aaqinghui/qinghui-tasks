#!/bin/sh
set -eu

files="lib test"
if [ -d tool ]; then
  files="$files tool"
fi

dart run tool/generate_design.dart --check
dart format --output=none --set-exit-if-changed $files
flutter analyze
flutter test
./scripts/check_privacy.sh
