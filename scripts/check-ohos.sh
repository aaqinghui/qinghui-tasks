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
expected_revision="fda3a43c32"
version_output="$("$FLUTTER_OHOS" --version 2>/dev/null)"
actual_version="$(printf '%s\n' "$version_output" | awk 'NR == 1 { print $2 }')"
actual_revision="$(printf '%s\n' "$version_output" | awk '/^Framework/ { print $4; exit }')"
if [ "$actual_version" != "$expected_version" ] ||
  [ "$actual_revision" != "$expected_revision" ]; then
  echo "Expected CPF Flutter $expected_version ($expected_revision), found ${actual_version:-unknown} (${actual_revision:-unknown})." >&2
  exit 1
fi
if [ ! -f pubspec.lock.ohos ]; then
  echo "Missing pubspec.lock.ohos for the pinned CPF toolchain." >&2
  exit 1
fi

backup="$(mktemp)"
cp pubspec.lock "$backup"
restore() {
  cp "$backup" pubspec.lock
  rm -f "$backup"
}
trap restore EXIT INT TERM

cp pubspec.lock.ohos pubspec.lock
export PUB_HOSTED_URL="https://pub.dev"
"$FLUTTER_OHOS" pub get --enforce-lockfile
"$FLUTTER_OHOS" analyze
"$FLUTTER_OHOS" test
