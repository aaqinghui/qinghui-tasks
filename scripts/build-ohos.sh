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
"$FLUTTER_OHOS" build hap --debug --no-codesign
