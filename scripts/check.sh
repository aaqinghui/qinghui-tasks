#!/bin/sh
set -eu

export PUB_HOSTED_URL="https://pub.dev"

files="lib test"
if [ -d tool ]; then
  files="$files tool"
fi

backup="$(mktemp)"
cp pubspec.lock "$backup"
restore() {
  cp "$backup" pubspec.lock
  rm -f "$backup"
}
trap restore EXIT INT TERM

./scripts/check-toolchain.sh
./scripts/fetch-agent-runtime.sh
(cd tools/agent-runtime && npm test)
dart run tool/generate_design.dart --check
dart run tool/generate_lunar_calendar.dart --check
dart run tool/generate_control_policy.dart --check
dart run tool/generate_interaction_rules.dart --check
dart run tool/check_acceptance_docs.dart --check
dart run tool/check_test_integrity.dart
dart run tool/check_file_budgets.dart
dart run tool/check_comments.dart
dart format --output=none --set-exit-if-changed $files
flutter analyze
flutter test
./scripts/check_privacy.sh
