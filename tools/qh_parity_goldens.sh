#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HARMONY_ROOT="${HARMONY_ROOT:-$ROOT/../qinghui-harmony}"
ANDROID_EVIDENCE="$ROOT/docs/android/evidence"
HARMONY_EVIDENCE="$HARMONY_ROOT/docs/harmony/evidence"
OUT="$ANDROID_EVIDENCE/parity"
COMPARE="$ROOT/tools/parity_compare.py"

require_file() {
  if [[ ! -f "$1" ]]; then
    printf 'missing required screenshot: %s\n' "$1" >&2
    exit 1
  fi
}

compare() {
  local android="$1"
  local harmony="$2"
  local output="$3"
  require_file "$android"
  require_file "$harmony"
  python3 "$COMPARE" "$android" "$harmony" "$OUT/$output" --diff
}

mkdir -p "$OUT"

compare \
  "$ANDROID_EVIDENCE/gallery-light.png" \
  "$HARMONY_EVIDENCE/gallery-light-390.png" \
  "gallery-light-compare.png"
compare \
  "$ANDROID_EVIDENCE/gallery-dark.png" \
  "$HARMONY_EVIDENCE/gallery-dark-390.png" \
  "gallery-dark-compare.png"
compare \
  "$ANDROID_EVIDENCE/pages/today-light.png" \
  "$HARMONY_EVIDENCE/tasks/today-three-sections-390.png" \
  "today-compare.png"
compare \
  "$ANDROID_EVIDENCE/pages/quick-add-light.png" \
  "$HARMONY_EVIDENCE/tasks/quick-add-390.png" \
  "quick-add-compare.png"
compare \
  "$ANDROID_EVIDENCE/pages/task-editor-top.png" \
  "$HARMONY_EVIDENCE/tasks/task-editor-390.png" \
  "task-editor-compare.png"
compare \
  "$ANDROID_EVIDENCE/pages/today-empty.png" \
  "$HARMONY_EVIDENCE/tasks/today-empty-390.png" \
  "empty-state-compare.png"

python3 - "$ROOT" "$HARMONY_ROOT" "$OUT" <<'PY'
from pathlib import Path
import json
import os
import re
import sys

from PIL import Image, ImageDraw, ImageFont

root = Path(sys.argv[1])
harmony_root = Path(sys.argv[2])
out = Path(sys.argv[3])
glyph_source = harmony_root / "harmony/entry/src/main/ets/components/QhGlyph.ets"
text = glyph_source.read_text()
kinds = sorted(set(re.findall(r"this\.kind === '([^']+)'", text)))

aliases = {
    "plus": "add",
    "more": "more_vertical",
    "task": "list",
    "back": "arrow_back",
    "left": "arrow_back",
    "right": "arrow_right*",
    "chevron": "chevron_right",
}
if not kinds:
    semantics_source = harmony_root / "harmony/entry/src/main/ets/data/IconSemantics.ets"
    if semantics_source.is_file():
        semantics = semantics_source.read_text()
        mappings = re.findall(
            r"kind === '([^']+)'\)\s*\{\s*return '([^']+)'",
            semantics,
        )
        kinds = sorted({kind for kind, _ in mappings})
        aliases.update(dict(mappings))
entries = []
for kind in kinds:
    label = aliases.get(kind, kind)
    if label in [entry[1] for entry in entries]:
        continue
    entries.append((kind, label))
manifest = json.loads((root / "design/icons/icons.json").read_text())
semantic_names = {icon["semanticName"] for icon in manifest["icons"]}
mapped_names = {label.rstrip("*") for _, label in entries if label.rstrip("*") in semantic_names}
uncovered = len(semantic_names) - len(mapped_names)

font_candidates = [
    os.environ.get("QH_FONT", ""),
    "/System/Library/Fonts/Hiragino Sans GB.ttc",
    "/System/Library/Fonts/STHeiti Medium.ttc",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
]
font_path = next((path for path in font_candidates if path and Path(path).is_file()), None)

def font(size: int, bold: bool = False):
    path = font_path
    if not path:
        return ImageFont.load_default()
    return ImageFont.truetype(path, size)

W, SECTION_H = 1500, 875
image = Image.new("RGB", (W, SECTION_H * 2), "#F4F6FA")
draw = ImageDraw.Draw(image)

def rounded(draw, box, radius, fill, outline=None, width=1):
    draw.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=width)

def glyph(draw, kind, cx, cy, size, color):
    s = size / 24.0
    width = max(2, round(2.2 * s))

    def p(x, y):
        return (cx + x * s, cy + y * s)

    def line(points, line_width=width):
        draw.line([p(x, y) for x, y in points], fill=color, width=line_width, joint="curve")

    if kind == "plus":
        line([(-7, 0), (7, 0)])
        line([(0, -7), (0, 7)])
    elif kind == "search":
        r = 6.5 * s
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=color, width=width)
        line([(5, 5), (10, 10)])
    elif kind == "check":
        line([(-7, 0), (-2, 5), (8, -6)])
    elif kind == "task":
        rounded(draw, (cx - 8 * s, cy - 8 * s, cx + 8 * s, cy + 8 * s), 4 * s, None, color, width)
        line([(-4, 0), (5, 0)])
        line([(-4, -4), (4, -4)])
        line([(-4, 4), (2, 4)])
    elif kind == "matrix":
        cell = 5 * s
        for ox in (-6, 2):
            for oy in (-6, 2):
                draw.rounded_rectangle(
                    (cx + ox * s, cy + oy * s, cx + ox * s + cell, cy + oy * s + cell),
                    radius=1.2 * s,
                    fill=color,
                )
    elif kind == "calendar":
        rounded(draw, (cx - 8 * s, cy - 7 * s, cx + 8 * s, cy + 8 * s), 4 * s, None, color, width)
        line([(-7, -2), (7, -2)])
        line([(-4, -9), (-4, -5)])
        line([(4, -9), (4, -5)])
        draw.ellipse((cx - 2 * s, cy + 1 * s, cx + 2 * s, cy + 5 * s), outline=color, width=width)
    elif kind == "inbox":
        rounded(draw, (cx - 9 * s, cy - 7 * s, cx + 9 * s, cy + 8 * s), 3 * s, None, color, width)
        line([(-8, 1), (-2, 1), (0, 4), (2, 1), (8, 1)])
    elif kind == "more":
        for ox in (-7, 0, 7):
            r = 1.6 * s
            draw.ellipse((cx + ox * s - r, cy - r, cx + ox * s + r, cy + r), fill=color)
    elif kind in ("back", "left"):
        line([(-9, 0), (9, 0)])
        line([(-9, 0), (-3, -6)])
        line([(-9, 0), (-3, 6)])
    elif kind == "right":
        line([(-9, 0), (9, 0)])
        line([(3, -6), (9, 0)])
        line([(3, 6), (9, 0)])
    elif kind == "chevron":
        line([(-4, -7), (3, 0), (-4, 7)])
    elif kind == "close":
        line([(-7, -7), (7, 7)])
        line([(7, -7), (-7, 7)])
    elif kind == "menu":
        line([(-8, -6), (8, -6)])
        line([(-8, 0), (8, 0)])
        line([(-8, 6), (1, 6)])
    else:
        draw.ellipse((cx - 8 * s, cy - 8 * s, cx + 8 * s, cy + 8 * s), outline=color, width=width)

def panel(dark: bool, top: int):
    background = "#171C2B" if dark else "#F4F6FA"
    card = "#1E2434" if dark else "#FFFFFF"
    ink = "#F7F8FC" if dark else "#182033"
    muted = "#9AA3B8" if dark else "#6F778A"
    accent = "#5B7CFA"
    title = f"清辉 QhGlyph 覆盖 · {'深色' if dark else '浅色'}"
    subtitle = (
        f"{len(entries)} 个可见图形 · {len(mapped_names)}/{len(semantic_names)} 共享语义 · "
        f"{uncovered} 个 SVG 语义未覆盖"
    )
    draw.rectangle((0, top, W, top + SECTION_H), fill=background)
    draw.text((32, top + 28), title, fill=ink, font=font(28, True))
    draw.text((32, top + 72), subtitle, fill=muted, font=font(17))
    columns = 7
    cell_w, cell_h = 196, 132
    start_x, start_y = 32, top + 118
    for index, (kind, label) in enumerate(entries):
        row, column = divmod(index, columns)
        x = start_x + column * (cell_w + 10)
        y = start_y + row * (cell_h + 10)
        rounded(draw, (x, y, x + cell_w, y + cell_h), 18, card, "#2B3246" if dark else "#E6EAF2")
        glyph(draw, kind, x + cell_w / 2, y + 48, 46, ink if not dark else "#F7F8FC")
        label_font = font(14)
        box = draw.textbbox((0, 0), label, font=label_font)
        draw.text(
            (x + (cell_w - (box[2] - box[0])) / 2, y + 88),
            label,
            fill=muted,
            font=label_font,
        )
    footer_y = top + SECTION_H - 38
    draw.text(
        (32, footer_y),
        f"{len(entries)} 个可见绘制入口；left=back 别名；right 为带杆箭头，不等同 chevron_right。",
        fill=muted,
        font=font(15),
    )

panel(False, 0)
panel(True, SECTION_H)
coverage = out / "harmony-qhglyph-coverage.png"
image.save(coverage)
print(f"wrote {coverage} ({image.width}x{image.height})")
print(f"QhGlyph kinds: {len(kinds)}; visible entries: {len(entries)}")
PY

compare \
  "$ANDROID_EVIDENCE/icons/qh-icons-overview.png" \
  "$OUT/harmony-qhglyph-coverage.png" \
  "icons-compare.png"
