#!/usr/bin/env python3
"""Compare Harmony behavior-vector results with the shared expectations."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any


CATEGORIES = ("quickAdd", "repeat", "matrix", "views", "dateLabels", "filters")


def expected_payload(category: str, vector: dict[str, Any]) -> dict[str, Any]:
    if category in ("quickAdd", "repeat", "views"):
        return vector["expected"]
    if category == "matrix":
        return {"quadrant": vector["expectedQuadrant"]}
    if category == "dateLabels":
        return {"label": vector["expected"]}
    if category == "filters":
        return {"matches": vector["expected"]}
    raise ValueError(f"unknown category: {category}")


def actual_payload(category: str, entry: dict[str, Any]) -> dict[str, Any]:
    if isinstance(entry.get("actual"), dict):
        payload = dict(entry["actual"])
    elif isinstance(entry.get("expected"), dict):
        # Compatibility with the example schema in the task document.
        payload = dict(entry["expected"])
    else:
        payload = {key: value for key, value in entry.items() if key != "id"}
    if category == "matrix" and "quadrant" not in payload and "expectedQuadrant" in payload:
        payload["quadrant"] = payload.pop("expectedQuadrant")
    if category == "dateLabels" and "label" not in payload and "expected" in payload:
        payload["label"] = payload.pop("expected")
    return payload


def same_scalar(expected: Any, actual: Any) -> bool:
    if isinstance(expected, bool) or isinstance(actual, bool):
        return type(expected) is type(actual) and expected == actual
    if isinstance(expected, (int, float)) and isinstance(actual, (int, float)):
        return expected == actual
    return type(expected) is type(actual) and expected == actual


def compare_value(
    expected: Any,
    actual: Any,
    path: str,
    failures: list[dict[str, Any]],
) -> None:
    if isinstance(expected, dict):
        if not isinstance(actual, dict):
            failures.append({"field": path, "expected": expected, "actual": actual})
            return
        for key, expected_value in expected.items():
            child_path = f"{path}.{key}" if path else key
            if key not in actual:
                failures.append(
                    {"field": child_path, "expected": expected_value, "actual": "<missing>"}
                )
            else:
                compare_value(expected_value, actual[key], child_path, failures)
        return
    if isinstance(expected, list):
        if not isinstance(actual, list):
            failures.append({"field": path, "expected": expected, "actual": actual})
            return
        if len(expected) != len(actual):
            failures.append(
                {
                    "field": f"{path}.length",
                    "expected": len(expected),
                    "actual": len(actual),
                }
            )
        for index, (expected_value, actual_value) in enumerate(zip(expected, actual)):
            compare_value(expected_value, actual_value, f"{path}[{index}]", failures)
        return
    if not same_scalar(expected, actual):
        failures.append({"field": path, "expected": expected, "actual": actual})


def load_json(path: Path) -> dict[str, Any]:
    with path.open(encoding="utf-8") as handle:
        value = json.load(handle)
    if not isinstance(value, dict):
        raise ValueError(f"{path} must contain a JSON object")
    return value


def entries_by_id(
    category: str,
    entries: Any,
    failures: list[dict[str, Any]],
) -> dict[str, dict[str, Any]]:
    if entries is None:
        return {}
    if not isinstance(entries, list):
        failures.append(
            {"category": category, "id": "<category>", "field": "<list>", "expected": "array", "actual": type(entries).__name__}
        )
        return {}
    indexed: dict[str, dict[str, Any]] = {}
    for entry in entries:
        if not isinstance(entry, dict) or not isinstance(entry.get("id"), str):
            failures.append(
                {"category": category, "id": "<unknown>", "field": "id", "expected": "string", "actual": entry}
            )
            continue
        entry_id = entry["id"]
        if entry_id in indexed:
            failures.append(
                {"category": category, "id": entry_id, "field": "<duplicate id>", "expected": "unique", "actual": "duplicate"}
            )
            continue
        indexed[entry_id] = entry
    return indexed


def compare(expected_path: Path, actual_path: Path) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    expected = load_json(expected_path)
    actual = load_json(actual_path)
    actual_results = actual.get("results", {})
    if not isinstance(actual_results, dict):
        raise ValueError("actual JSON field 'results' must be an object")

    failures: list[dict[str, Any]] = []
    summary = {
        "expectedVersion": expected.get("version"),
        "actualVersion": actual.get("version"),
        "expectedSource": str(expected_path),
        "actualSource": str(actual_path),
        "total": 0,
        "passed": 0,
        "failed": 0,
        "missingIds": 0,
        "extraIds": 0,
        "categories": {},
    }

    for category in CATEGORIES:
        expected_vectors = expected.get(category)
        if not isinstance(expected_vectors, list):
            raise ValueError(f"expected category '{category}' must be an array")
        summary["total"] += len(expected_vectors)
        expected_by_id = entries_by_id(category, expected_vectors, failures)
        actual_by_id = entries_by_id(category, actual_results.get(category), failures)

        missing = sorted(set(expected_by_id) - set(actual_by_id))
        extra = sorted(set(actual_by_id) - set(expected_by_id))
        summary["missingIds"] += len(missing)
        summary["extraIds"] += len(extra)
        for entry_id in missing:
            failures.append(
                {"category": category, "id": entry_id, "field": "<id>", "expected": "present", "actual": "<missing>"}
            )
        for entry_id in extra:
            failures.append(
                {"category": category, "id": entry_id, "field": "<id>", "expected": "<absent>", "actual": "present"}
            )

        category_passed = 0
        category_failed = 0
        for entry_id, vector in expected_by_id.items():
            entry_failures: list[dict[str, Any]] = []
            actual_entry = actual_by_id.get(entry_id)
            if actual_entry is None:
                category_failed += 1
                continue
            compare_value(
                expected_payload(category, vector),
                actual_payload(category, actual_entry),
                "",
                entry_failures,
            )
            if entry_failures:
                category_failed += 1
                for failure in entry_failures:
                    failures.append({"category": category, "id": entry_id, **failure})
            else:
                category_passed += 1
        summary["passed"] += category_passed
        summary["failed"] += category_failed + len(extra)
        summary["categories"][category] = {
            "total": len(expected_by_id),
            "passed": category_passed,
            "failed": category_failed,
            "missing": missing,
            "extra": extra,
        }

    return summary, failures


def render_value(value: Any) -> str:
    return json.dumps(value, ensure_ascii=False, sort_keys=True)


def print_report(summary: dict[str, Any], failures: list[dict[str, Any]]) -> None:
    print(
        f"behavior vectors: expected={summary['expectedSource']} actual={summary['actualSource']}"
    )
    print(f"总向量: {summary['total']}")
    print(f"通过: {summary['passed']}")
    print(f"失败: {summary['failed']}")
    print(f"缺少 id: {summary['missingIds']}")
    print(f"多余 id: {summary['extraIds']}")
    for category, stats in summary["categories"].items():
        print(
            f"- {category}: total={stats['total']} passed={stats['passed']} failed={stats['failed']}"
        )
    for failure in failures:
        print(
            f"[FAIL] {failure.get('category', '<root>')}/{failure.get('id', '<root>')} "
            f"field={failure.get('field', '<root>')} "
            f"expected={render_value(failure.get('expected'))} "
            f"actual={render_value(failure.get('actual'))}"
        )


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--expected",
        type=Path,
        default=root / "design/parity/behavior-vectors.json",
        help="shared expectation JSON",
    )
    parser.add_argument("--actual", type=Path, required=True, help="Harmony actual-results JSON")
    parser.add_argument("--json-out", type=Path, help="optional machine-readable report")
    args = parser.parse_args()

    try:
        summary, failures = compare(args.expected, args.actual)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"behavior vectors: {error}", file=sys.stderr)
        return 1

    print_report(summary, failures)
    if args.json_out:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(
            json.dumps({"summary": summary, "failures": failures}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
    return 0 if not failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
