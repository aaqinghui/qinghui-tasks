#!/usr/bin/env python3
"""Check the HarmonyOS behavior-vector adapter against the shared JSON source."""
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VECTORS = ROOT / "design/parity/behavior-vectors.json"
ADAPTER = ROOT / "harmony/entry/src/test/generated/BehaviorVectorsData.ets"
CATEGORIES = ("quickAdd", "repeat", "matrix", "views", "dateLabels", "filters", "sorting", "syncPull")


def main() -> int:
    source = VECTORS.read_text(encoding="utf-8")
    data = json.loads(source)
    ids = [item["id"] for category in CATEGORIES for item in data[category]]
    if len(ids) != len(set(ids)):
        print("Behavior vector ids are not unique")
        return 1
    adapter = ADAPTER.read_text(encoding="utf-8")
    match = re.search(r"BEHAVIOR_SOURCE_SHA256: string = '([0-9a-f]{64})'", adapter)
    if match is None:
        print("Behavior vector adapter is missing BEHAVIOR_SOURCE_SHA256")
        return 1
    expected = hashlib.sha256(source.encode("utf-8")).hexdigest()
    if match.group(1) != expected:
        print("Behavior vector adapter is stale; run node harmony/scripts/export-behavior-vectors.mjs")
        return 1
    print(f"Behavior vectors: {len(ids)} shared cases match the HarmonyOS adapter")
    return 0


if __name__ == "__main__":
    sys.exit(main())
