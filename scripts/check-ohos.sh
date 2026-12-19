#!/bin/sh
set -eu

: "${FLUTTER_OHOS:?Set FLUTTER_OHOS to the CPF Flutter bin/flutter path}"
if [ -n "${OHOS_COMMAND_LINE_TOOLS:-}" ]; then
  if [ ! -d "$OHOS_COMMAND_LINE_TOOLS" ]; then
    echo "OHOS_COMMAND_LINE_TOOLS does not exist: $OHOS_COMMAND_LINE_TOOLS" >&2
    exit 1
  fi
  PATH="$OHOS_COMMAND_LINE_TOOLS/bin:$PATH"
  export PATH
fi

expected_version="3.44.9+ohos-1.0.0"
expected_revision="fda3a43c32421c5cba9bcd5488b82903575e448d"
expected_dart="3.12.2"
machine="$("$FLUTTER_OHOS" --version --machine 2>/dev/null)"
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
  echo "Expected CPF Flutter $expected_version ($expected_revision, Dart $expected_dart)." >&2
  echo "Found ${actual_version:-unknown} (${actual_revision:-unknown}, Dart ${actual_dart:-unknown})." >&2
  exit 1
fi
if [ -n "${OHOS_COMMAND_LINE_TOOLS:-}" ] && [ ! -x "$OHOS_COMMAND_LINE_TOOLS/bin/hvigorw" ]; then
  echo "hvigorw is missing under OHOS_COMMAND_LINE_TOOLS/bin." >&2
  exit 1
fi
if [ ! -f pubspec.lock.ohos ]; then
  echo "Missing pubspec.lock.ohos for the pinned CPF toolchain." >&2
  exit 1
fi
./scripts/fetch-agent-runtime.sh

backup="$(mktemp -d)"
cp pubspec.lock "$backup/pubspec.lock"
for path in \
  .flutter-plugins \
  .flutter-plugins-dependencies \
  .dart_tool/package_config.json \
  .dart_tool/package_graph.json \
  .dart_tool/package_config_subset \
  .dart_tool/version \
  .dart_tool/native_assets.yaml; do
  if [ -f "$path" ]; then
    mkdir -p "$backup/$(dirname "$path")"
    cp "$path" "$backup/$path"
  fi
done
restore() {
  cp "$backup/pubspec.lock" pubspec.lock
  for path in \
    .flutter-plugins \
    .flutter-plugins-dependencies \
    .dart_tool/package_config.json \
    .dart_tool/package_graph.json \
    .dart_tool/package_config_subset \
    .dart_tool/version \
    .dart_tool/native_assets.yaml; do
    if [ -f "$backup/$path" ]; then
      cp "$backup/$path" "$path"
    else
      rm -f "$path"
    fi
  done
  rm -rf "$backup"
}
trap restore EXIT INT TERM

cp pubspec.lock.ohos pubspec.lock
export PUB_HOSTED_URL="https://pub.dev"
"$FLUTTER_OHOS" pub get --enforce-lockfile
"$FLUTTER_OHOS" analyze
"$FLUTTER_OHOS" test
