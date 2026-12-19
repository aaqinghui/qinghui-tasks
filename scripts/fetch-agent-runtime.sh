#!/bin/sh
set -eu

runtime_commit="b98f06d6b63af9380f3cd0d1c95bae50ad01cd58"
runtime_sha256="550197de65835d730496a41237ab04b3930670394ff113fca340b3f3ee1a5731"
runtime_url="https://raw.githubusercontent.com/aaqinghui/qinghui-tasks/${runtime_commit}/app/src/main/assets/agent/index.html"
output="assets/agent/index.html"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

if [ -f "$output" ] && [ "$(sha256 "$output")" = "$runtime_sha256" ]; then
  exit 0
fi

mkdir -p "$(dirname "$output")"
temporary="${output}.tmp"
trap 'rm -f "$temporary"' EXIT INT TERM
curl -fsSL "$runtime_url" -o "$temporary"
actual="$(sha256 "$temporary")"
if [ "$actual" != "$runtime_sha256" ]; then
  echo "Pi runtime bundle checksum mismatch: $actual" >&2
  exit 1
fi
mv "$temporary" "$output"
