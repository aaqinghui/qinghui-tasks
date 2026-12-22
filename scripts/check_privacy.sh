#!/bin/sh
set -eu

command -v rg >/dev/null 2>&1 || {
  echo "check_privacy: ripgrep (rg) is required." >&2
  exit 1
}

forbidden_files="$(
  find . \
    \( -path './.git' -o -path './.dart_tool' -o -path './ios/Pods' \
       -o -path './android/.gradle' -o -name build -o -name node_modules \) \
    -prune -o -type f \
    \( -name '.env' -o -name '.env.*' -o -name '*.db' -o -name '*.sqlite' \
       -o -name '*.sqlite3' -o -name '*.db-wal' -o -name '*.db-shm' \
       -o -name 'key.properties' -o -name '*.jks' -o -name '*.keystore' \
       -o -name '*.p12' -o -name '*.pem' -o -name '*.key' \
       -o -name '*.mobileprovision' -o -name '*.apk' -o -name '*.aab' \
       -o -name '*.hap' -o -name '*.ipa' \) \
    ! -name '*.example' -print
)"
if [ -n "$forbidden_files" ]; then
  echo "Sensitive files must not live in the repository:" >&2
  printf '%s\n' "$forbidden_files" >&2
  exit 1
fi

run_scan() {
  label="$1"
  pattern="$2"
  status=0
  rg -n --hidden \
    --glob '!.git/**' \
    --glob '!.git' \
    --glob '!build/**' \
    --glob '!.dart_tool/**' \
    --glob '!ohos/**/build/**' \
    --glob '!ios/Pods/**' \
    --glob '!scripts/check_privacy.sh' \
    --glob '!*.png' \
    --glob '!*.jpg' \
    --glob '!*.jpeg' \
    --glob '!*.pdf' \
    "$pattern" . || status=$?
  if [ "$status" -eq 0 ]; then
    echo "$label" >&2
    exit 1
  fi
  if [ "$status" -ne 1 ]; then
    echo "check_privacy: rg failed with status $status." >&2
    exit 1
  fi
}

run_scan \
  "Local absolute user paths must not be committed." \
  '(/(Users|home)/[A-Za-z0-9._-]+|[A-Za-z]:\\Users\\)'
run_scan \
  "Likely credentials must not be committed." \
  '(-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----|sk-[A-Za-z0-9_]{20,}|ghp_[A-Za-z0-9]{30,}|AKIA[0-9A-Z]{16})'
