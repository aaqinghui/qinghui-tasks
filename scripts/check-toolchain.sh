#!/bin/sh
set -eu

expected="3.50.3"
actual="$(flutter --version 2>/dev/null | awk 'NR == 1 { print $2 }')"
if [ "$actual" != "$expected" ]; then
  echo "Expected Flutter $expected, found ${actual:-unknown}." >&2
  echo "The pinned SDK is recorded in docs/adr/0002-dual-flutter-toolchain.md." >&2
  exit 1
fi
