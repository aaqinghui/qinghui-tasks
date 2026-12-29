#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PUB_HOSTED_URL=https://pub.dev
case "${1:-all}" in
  all)
    "$0" admin
    "$0" server
    "$0" cli
    ./scripts/check.sh
    "$0" integration
    ;;
  server)
    (cd server && go test -count=1 ./... && go vet ./...)
    (cd tools/sync-contract-runner && go test -count=1 -v ./... && go vet ./...)
    (cd tools/external-calendar-e2e-server && go test ./... && go vet ./...)
    (cd tools/caldav-e2e-server && python3 test_fixture.py)
    ;;
  cli)
    test -s .agents/skills/qinghui-tasks/SKILL.md
    test -s .agents/skills/qinghui-tasks/agents/openai.yaml
    (cd tools/qinghui-cli && go test -count=1 ./... && go vet ./...)
    ;;
  admin)
    cd web/admin
    npx --yes pnpm@11.25.0 install --frozen-lockfile
    for step in typecheck test build:embed; do
      npx --yes pnpm@11.25.0 "$step"
    done
    ;;
  integration)
    test -s server/internal/adminui/dist/index.html || "$0" admin
    (cd server && go test -tags=integration -count=1 -v ./internal/httpapi -run '^(TestUnifiedRepository|TestHistoryFlutterRoundTrip|TestMatrixFlutterRoundTrip)$')
    ;;
  *) echo 'Usage: scripts/check-all.sh [admin|server|cli|integration]' >&2; exit 64 ;;
esac
