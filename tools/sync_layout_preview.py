"""Update or check the appearance tokens embedded in the offline layout preview."""

import argparse
import json
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Verify the preview without writing")
    args = parser.parse_args()
    design = Path(__file__).resolve().parents[1] / "design"
    tokens = json.loads((design / "tokens.json").read_text(encoding="utf-8"))["appearanceV2"]
    catalog = json.loads((design / "layout-v2.json").read_text(encoding="utf-8"))
    if set(tokens["roleRadius"]) != set(catalog["roles"]):
        parser.exit(1, "The layout catalog and the default corner radii must name the same roles.\n")

    preview = design / "layout-preview-v2.html"
    html = preview.read_text(encoding="utf-8")
    marker = '<script id="appearance-tokens" type="application/json">'
    if html.count(marker) != 1:
        parser.exit(1, "Expected one embedded token block in the preview.\n")
    start = html.index(marker) + len(marker)
    end = html.index("</script>", start)
    encoded = json.dumps(tokens, ensure_ascii=False, separators=(",", ":"))
    if html[start:end] != encoded:
        if args.check:
            parser.exit(1, "Refresh the preview by running tools/sync_layout_preview.py.\n")
        preview.write_text(html[:start] + encoded + html[end:], encoding="utf-8")


if __name__ == "__main__":
    main()
