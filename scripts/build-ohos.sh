#!/bin/sh
set -eu

./scripts/fetch-agent-runtime.sh

: "${FLUTTER_OHOS:?Set FLUTTER_OHOS to the CPF Flutter bin/flutter path}"
if [ -n "${OHOS_COMMAND_LINE_TOOLS:-}" ]; then
  if [ ! -d "$OHOS_COMMAND_LINE_TOOLS" ]; then
    echo "OHOS_COMMAND_LINE_TOOLS does not exist: $OHOS_COMMAND_LINE_TOOLS" >&2
    exit 1
  fi
  PATH="$OHOS_COMMAND_LINE_TOOLS/bin:$PATH"
  export PATH
fi

./scripts/check-ohos.sh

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
"$FLUTTER_OHOS" build hap --debug --no-codesign
