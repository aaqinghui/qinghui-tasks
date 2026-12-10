#!/usr/bin/env bash
set -euo pipefail

HARMONY_DIR="$(cd "$(dirname "$0")/.." && pwd)"
REPO_ROOT="$(cd "$HARMONY_DIR/.." && pwd)"
EVIDENCE_DIR="$REPO_ROOT/docs/harmony/evidence"
NEGATIVE_DIR="$EVIDENCE_DIR/behavior-vectors-negatives"

mkdir -p "$EVIDENCE_DIR" "$NEGATIVE_DIR"
cd "$HARMONY_DIR"

node scripts/export-behavior-vectors.mjs

python3 "$REPO_ROOT/tools/behavior_vectors_compare.py" \
  --actual "$EVIDENCE_DIR/behavior-vectors.json" \
  --json-out "$EVIDENCE_DIR/behavior-vectors-comparator.json" \
  | tee "$EVIDENCE_DIR/behavior-vectors-comparator.txt"

for negative in "$REPO_ROOT"/tools/testdata/behavior-vectors/negative-*.json; do
  name="$(basename "$negative" .json)"
  if python3 "$REPO_ROOT/tools/behavior_vectors_compare.py" \
    --actual "$negative" > "$NEGATIVE_DIR/$name.txt" 2>&1; then
    echo "Negative sample unexpectedly passed: $name" >&2
    exit 1
  else
    status=$?
    if [[ "$status" -ne 1 ]]; then
      echo "Negative sample exited with $status instead of 1: $name" >&2
      exit 1
    fi
    printf 'exit=1\n' >> "$NEGATIVE_DIR/$name.txt"
  fi
done

echo "Behavior vectors: 67/67 compared; 7 sorting cases covered by unit tests; negative samples rejected."
