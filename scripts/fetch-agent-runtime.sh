#!/bin/sh
set -eu

# Legacy filename kept for existing build entry points. The runtime source now
# lives in this Flutter repository; never fetch a prebuilt bundle from another repo.
root="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
runtime_dir="$root/tools/agent-runtime"

if [ ! -d "$runtime_dir/node_modules" ]; then
  (cd "$runtime_dir" && npm ci --no-audit --no-fund)
fi

(cd "$runtime_dir" && npm run build)
mkdir -p "$root/assets/agent"
cp "$runtime_dir/dist/index.html" "$root/assets/agent/index.html"
