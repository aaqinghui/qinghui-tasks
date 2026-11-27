#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT_DIR="docs/android/evidence/icons"
HTML="/tmp/qh-icons-overview.html"
PNG="$OUT_DIR/qh-icons-overview.png"
mkdir -p "$OUT_DIR"

python3 - "$HTML" <<'PY'
import html
import json
import pathlib
import sys

root = pathlib.Path("design/icons")
data = json.loads((root / "icons.json").read_text())
cards = []
for icon in data["icons"]:
    svg = (root / icon["file"]).read_text()
    svg = svg.replace('width="24" height="24"', 'width="44" height="44"')
    cards.append(
        f'<figure><div class="glyph">{svg}</div>'
        f'<figcaption>{html.escape(icon["semanticName"])}</figcaption></figure>'
    )

body = "\n".join(cards)
document = f"""<!doctype html>
<html lang="zh-CN">
<meta charset="utf-8">
<style>
  * {{ box-sizing: border-box; }}
  body {{ margin: 0; font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif; }}
  section {{ padding: 32px 40px; }}
  .light {{ background: #F7F8FB; color: #182033; }}
  .dark {{ background: #0E1118; color: #E7EBF5; }}
  h1 {{ margin: 0 0 6px; font-size: 24px; }}
  p {{ margin: 0 0 24px; color: #8B93A7; font-size: 14px; }}
  .grid {{ display: grid; grid-template-columns: repeat(8, 1fr); gap: 16px; }}
  figure {{ margin: 0; min-height: 96px; display: flex; flex-direction: column; align-items: center; justify-content: center;
            border-radius: 16px; background: rgba(255,255,255,.72); border: 1px solid rgba(139,147,167,.18); }}
  .dark figure {{ background: #171B24; border-color: #2A3040; }}
  .glyph {{ height: 48px; display: flex; align-items: center; justify-content: center; }}
  figcaption {{ margin-top: 8px; font-size: 12px; color: #6F778A; }}
  .dark figcaption {{ color: #BCC5D5; }}
</style>
<section class="light">
  <h1>清辉图标源 · 浅色</h1>
  <p>24×24 · 2px stroke · round cap/join · Material Symbols Rounded 400 reference · Apache-2.0</p>
  <div class="grid">{body}</div>
</section>
<section class="dark">
  <h1>清辉图标源 · 深色</h1>
  <p>同一路径和 currentColor tint；{len(data["icons"])} 个统一语义图标。</p>
  <div class="grid">{body}</div>
</section>
</html>"""
pathlib.Path(sys.argv[1]).write_text(document)
PY

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
if [[ ! -x "$CHROME" ]]; then
  echo "Google Chrome is required to render the icon overview" >&2
  exit 2
fi
"$CHROME" --headless --disable-gpu --hide-scrollbars \
  --window-size=1500,1750 \
  --screenshot="$PNG" \
  "file://$HTML" >/tmp/qh-icons-chrome.log 2>&1

file "$PNG"
