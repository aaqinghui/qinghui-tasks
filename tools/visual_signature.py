#!/usr/bin/env python3
"""Compare screenshots against small JSON visual signatures.

Screenshots are evidence, not repository content.  The signature keeps a
perceptual hash, a coarse colour grid and system-bar colours in a few hundred
bytes of JSON so a baseline can live in Git without committing images.

Usage:
    python3 tools/visual_signature.py update shot.png --baseline base.json
    python3 tools/visual_signature.py check shot.png --baseline base.json
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from PIL import Image
import numpy as np

GRID = 16
HASH_SIZE = 8
DEFAULT_MAX_HASH_DISTANCE = 8
DEFAULT_MAX_CELL_DELTA = 12
DEFAULT_MAX_REGION_DELTA = 8


def load_rgb(path: Path) -> Image.Image:
    image = Image.open(path).convert("RGB")
    return image


def dhash(image: Image.Image, mask_top: int, mask_bottom: int) -> str:
    width, height = image.size
    top = min(max(mask_top, 0), height)
    bottom = max(0, height - max(mask_bottom, 0))
    if bottom <= top:
        top, bottom = 0, height
    cropped = image.crop((0, top, width, bottom)).convert("L")
    small = cropped.resize((HASH_SIZE + 1, HASH_SIZE), Image.Resampling.LANCZOS)
    pixels = np.asarray(small, dtype=np.int16)
    bits = (pixels[:, 1:] > pixels[:, :-1]).flatten()
    value = 0
    for bit in bits:
        value = (value << 1) | int(bit)
    return f"{value:016x}"


def hash_distance(left: str, right: str) -> int:
    return bin(int(left, 16) ^ int(right, 16)).count("1")


def colour_grid(image: Image.Image, mask_top: int, mask_bottom: int) -> list[list[int]]:
    width, height = image.size
    top = min(max(mask_top, 0), height)
    bottom = max(0, height - max(mask_bottom, 0))
    if bottom <= top:
        top, bottom = 0, height
    cropped = image.crop((0, top, width, bottom))
    small = cropped.resize((GRID, GRID), Image.Resampling.BOX)
    return np.asarray(small, dtype=np.uint8).reshape(GRID, GRID, 3).tolist()


def region_colour(image: Image.Image, top: float, bottom: float) -> list[int]:
    width, height = image.size
    y0 = max(0, min(height, int(height * top)))
    y1 = max(y0 + 1, min(height, int(height * bottom)))
    cropped = image.crop((0, y0, width, y1))
    small = cropped.resize((1, 1), Image.Resampling.BOX)
    return np.asarray(small, dtype=np.uint8).reshape(3).tolist()


def signature(path: Path, mask_top: int, mask_bottom: int) -> dict:
    image = load_rgb(path)
    width, height = image.size
    return {
        "version": 1,
        "width": width,
        "height": height,
        "maskTopPx": mask_top,
        "maskBottomPx": mask_bottom,
        "dhash": dhash(image, mask_top, mask_bottom),
        "grid": colour_grid(image, mask_top, mask_bottom),
        "regions": {
            "status": region_colour(image, 0.0, 0.06),
            "content": region_colour(image, 0.12, 0.88),
            "navigation": region_colour(image, 0.95, 1.0),
        },
    }


def compare(expected: dict, actual: dict, max_hash: int, max_cell: int, max_region: int) -> list[str]:
    problems: list[str] = []
    if expected.get("version") != actual.get("version"):
        problems.append(f"版本不一致：{expected.get('version')} != {actual.get('version')}")
        return problems
    if (expected.get("width"), expected.get("height")) != (actual.get("width"), actual.get("height")):
        problems.append(
            f"尺寸不一致：{expected.get('width')}x{expected.get('height')} != "
            f"{actual.get('width')}x{actual.get('height')}"
        )
    distance = hash_distance(expected["dhash"], actual["dhash"])
    if distance > max_hash:
        problems.append(f"感知哈希差异过大：{distance} > {max_hash}")
    expected_grid = np.asarray(expected["grid"], dtype=np.int16)
    actual_grid = np.asarray(actual["grid"], dtype=np.int16)
    if expected_grid.shape != actual_grid.shape:
        problems.append("颜色网格尺寸不一致")
    else:
        delta = np.abs(expected_grid - actual_grid)
        if int(delta.max()) > max_cell:
            row, col, channel = np.unravel_index(int(delta.argmax()), delta.shape)
            problems.append(
                f"颜色网格差异过大：格 ({row},{col}) 通道 {channel} 差 {int(delta.max())} > {max_cell}"
            )
    for name in ("status", "content", "navigation"):
        expected_region = expected.get("regions", {}).get(name)
        actual_region = actual.get("regions", {}).get(name)
        if expected_region is None or actual_region is None:
            problems.append(f"缺少区域颜色：{name}")
            continue
        delta = max(abs(int(a) - int(b)) for a, b in zip(expected_region, actual_region))
        if delta > max_region:
            problems.append(f"区域 {name} 颜色差异过大：{delta} > {max_region}")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("update", "check"))
    parser.add_argument("image", type=Path)
    parser.add_argument("--baseline", type=Path, required=True)
    parser.add_argument("--mask-top-px", type=int, default=0)
    parser.add_argument("--mask-bottom-px", type=int, default=0)
    parser.add_argument("--max-hash-distance", type=int, default=DEFAULT_MAX_HASH_DISTANCE)
    parser.add_argument("--max-cell-delta", type=int, default=DEFAULT_MAX_CELL_DELTA)
    parser.add_argument("--max-region-delta", type=int, default=DEFAULT_MAX_REGION_DELTA)
    parser.add_argument("--actual-out", type=Path, default=None)
    args = parser.parse_args()

    actual = signature(args.image, args.mask_top_px, args.mask_bottom_px)
    if args.actual_out is not None:
        args.actual_out.parent.mkdir(parents=True, exist_ok=True)
        args.actual_out.write_text(json.dumps(actual, ensure_ascii=False, separators=(",", ":")) + "\n")

    if args.action == "update":
        args.baseline.parent.mkdir(parents=True, exist_ok=True)
        args.baseline.write_text(json.dumps(actual, ensure_ascii=False, separators=(",", ":")) + "\n")
        print(f"updated {args.baseline}")
        return 0

    if not args.baseline.is_file():
        print(f"缺少基线：{args.baseline}", file=sys.stderr)
        return 2
    expected = json.loads(args.baseline.read_text())
    problems = compare(expected, actual, args.max_hash_distance, args.max_cell_delta, args.max_region_delta)
    if problems:
        for problem in problems:
            print(f"FAIL {args.image}: {problem}", file=sys.stderr)
        return 1
    print(f"ok {args.image}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
