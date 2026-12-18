#!/bin/sh
set -eu

: "${FLUTTER_OHOS:?Set FLUTTER_OHOS to the CPF Flutter bin/flutter path}"
if [ -n "${OHOS_COMMAND_LINE_TOOLS:-}" ]; then
  PATH="$OHOS_COMMAND_LINE_TOOLS/bin:$PATH"
  export PATH
fi

backup="$(mktemp)"
cp pubspec.lock "$backup"
restore() {
  cp "$backup" pubspec.lock
  rm -f "$backup"
}
trap restore EXIT INT TERM

"$FLUTTER_OHOS" pub get
"$FLUTTER_OHOS" analyze
"$FLUTTER_OHOS" test
