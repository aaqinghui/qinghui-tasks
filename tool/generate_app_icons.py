#!/usr/bin/env python3
"""Generate launcher icon rasters from the Qinghui geometric master."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
BACKGROUND = "#5479D4"
CARD = "#FFFFFF"
CHECK = "#5479D4"
UNDERLINE = "#B7C5E4"


def scaled(value: float, size: int) -> float:
    return value * size / 108.0


def draw_master(size: int = 2048) -> Image.Image:
    image = Image.new("RGB", (size, size), BACKGROUND)
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle(
        (
            scaled(22, size),
            scaled(20, size),
            scaled(86, size),
            scaled(88, size),
        ),
        radius=scaled(10, size),
        fill=CARD,
    )

    check_width = max(1, round(scaled(7, size)))
    check_points = [
        (scaled(34, size), scaled(54, size)),
        (scaled(45, size), scaled(65, size)),
        (scaled(71, size), scaled(38, size)),
    ]
    draw.line(check_points, fill=CHECK, width=check_width, joint="curve")
    cap = check_width / 2
    for x, y in check_points:
        draw.ellipse((x - cap, y - cap, x + cap, y + cap), fill=CHECK)

    underline_width = max(1, round(scaled(4, size)))
    line_y = scaled(77, size)
    start_x = scaled(34, size)
    end_x = scaled(74, size)
    draw.line(
        (start_x, line_y, end_x, line_y),
        fill=UNDERLINE,
        width=underline_width,
    )
    cap = underline_width / 2
    for x in (start_x, end_x):
        draw.ellipse((x - cap, line_y - cap, x + cap, line_y + cap), fill=UNDERLINE)
    return image


def save_icon(master: Image.Image, path: Path, size: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = master.resize((size, size), Image.Resampling.LANCZOS)
    resized.save(path, format="PNG", optimize=True)


def main() -> None:
    master = draw_master()
    master_square = master.resize((1024, 1024), Image.Resampling.LANCZOS)

    ios_dir = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    contents = json.loads((ios_dir / "Contents.json").read_text(encoding="utf-8"))
    for image in contents["images"]:
        filename = image.get("filename")
        if not filename:
            continue
        points = float(image["size"].split("x")[0])
        scale = int(image["scale"].rstrip("x"))
        save_icon(master_square, ios_dir / filename, round(points * scale))

    android_densities = {
        "mdpi": 48,
        "hdpi": 72,
        "xhdpi": 96,
        "xxhdpi": 144,
        "xxxhdpi": 192,
    }
    for density, size in android_densities.items():
        save_icon(
            master_square,
            ROOT / f"android/app/src/main/res/mipmap-{density}/ic_launcher.png",
            size,
        )

    for relative in (
        "ohos/AppScope/resources/base/media/app_icon.png",
        "ohos/entry/src/main/resources/base/media/icon.png",
    ):
        save_icon(master_square, ROOT / relative, 216)


if __name__ == "__main__":
    main()
