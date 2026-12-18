#!/bin/sh
set -eu

if rg -n --hidden \
  --glob '!.git/**' \
  --glob '!build/**' \
  --glob '!.dart_tool/**' \
  --glob '!scripts/check_privacy.sh' \
  --glob '!*.png' \
  --glob '!*.jpg' \
  --glob '!*.pdf' \
  '(/(Users|home)/[A-Za-z0-9._-]+|[A-Za-z]:\\Users\\)' .; then
  echo "Local absolute user paths must not be committed." >&2
  exit 1
fi
