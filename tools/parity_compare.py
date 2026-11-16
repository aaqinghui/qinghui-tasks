#!/usr/bin/env python3
"""Normalize two screenshots and build a side-by-side parity sheet."""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageOps


def load_normalized(path: Path, width: int) -> Image.Image:
    image = Image.open(path).convert("RGB")
    height = round(image.height * width / image.width)
    return image.resize((width, height), Image.Resampling.LANCZOS)


def make_sheet(
    android: Image.Image,
    harmony: Image.Image,
    label_left: str,
    label_right: str,
    gap: int,
    header: int,
    background: str,
) -> Image.Image:
    height = max(android.height, harmony.height)
    sheet = Image.new(
        "RGB",
        (android.width + gap + harmony.width, height + header),
        background,
    )
    sheet.paste(android, (0, header))
    sheet.paste(harmony, (android.width + gap, header))
    draw = ImageDraw.Draw(sheet)
    draw.text((8, 12), label_left, fill="#FFFFFF")
    draw.text((android.width + gap + 8, 12), label_right, fill="#FFFFFF")
    return sheet


def make_diff(
    android: Image.Image,
    harmony: Image.Image,
    gap: int,
    header: int,
    background: str,
) -> Image.Image:
    height = max(android.height, harmony.height)
    left = Image.new("RGB", (android.width, height), background)
    right = Image.new("RGB", (harmony.width, height), background)
    left.paste(android, (0, 0))
    right.paste(harmony, (0, 0))
    diff = ImageChops.difference(left, right)
    diff = ImageOps.autocontrast(diff)
    sheet = Image.new(
        "RGB",
        (android.width + gap + harmony.width, height + header),
        background,
    )
    sheet.paste(diff, (0, header))
    draw = ImageDraw.Draw(sheet)
    draw.text((8, 12), "PIXEL DIFFERENCE (normalized width)", fill="#FFFFFF")
    return sheet


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("android", type=Path)
    parser.add_argument("harmony", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--width", type=int, default=390)
    parser.add_argument("--gap", type=int, default=24)
    parser.add_argument("--header", type=int, default=40)
    parser.add_argument("--background", default="#202430")
    parser.add_argument("--diff", action="store_true")
    args = parser.parse_args()

    android = load_normalized(args.android, args.width)
    harmony = load_normalized(args.harmony, args.width)
    sheet = make_sheet(
        android,
        harmony,
        "ANDROID",
        "HARMONY",
        args.gap,
        args.header,
        args.background,
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.output)
    print(f"wrote {args.output} ({sheet.width}x{sheet.height})")

    if args.diff:
        diff_path = args.output.with_name(f"{args.output.stem}-diff{args.output.suffix}")
        diff = make_diff(
            android,
            harmony,
            args.gap,
            args.header,
            args.background,
        )
        diff.save(diff_path)
        print(f"wrote {diff_path} ({diff.width}x{diff.height})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
