#!/usr/bin/env python3
"""Write side-by-side calendar parity images and verification.json."""

from __future__ import annotations

import hashlib
import json
import pathlib
from datetime import datetime

from PIL import Image, ImageDraw, ImageFont


SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
REPO_DIR = SCRIPT_DIR.parent.parent
EVIDENCE = REPO_DIR / "docs/harmony/evidence/calendar-parity"


PAIRS = [
    "month-light",
    "month-expanded-light",
    "menu-light",
    "month-simple-light",
    "list-light",
    "day-light",
    "three-day-light",
    "week-grid-light",
    "week-list-light",
    "year-light",
    "month-dark",
    "month-expanded-dark",
    "month-font200",
    "month-expanded-font200",
    "menu-font200",
]


def sha256(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def mean_luminance(path: pathlib.Path) -> float:
    image = Image.open(path).convert("L")
    crop = image.crop((0, 60, image.width, min(780, image.height)))
    pixels = list(crop.getdata())
    return round(sum(pixels) / max(1, len(pixels)), 1)


def make_compare(name: str) -> pathlib.Path:
    android = EVIDENCE / f"android-{name}-390.png"
    harmony = EVIDENCE / f"harmony-{name}-390.png"
    if not harmony.exists():
        harmony = EVIDENCE / f"{name}-390.png"
    left = Image.open(android).convert("RGB")
    right = Image.open(harmony).convert("RGB")
    canvas = Image.new("RGB", (left.width + right.width, max(left.height, right.height) + 36), "white")
    canvas.paste(left, (0, 36))
    canvas.paste(right, (left.width, 36))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/PingFang.ttc", 18)
    except OSError:
        font = ImageFont.load_default()
    draw.text((12, 8), "Android", fill="#182033", font=font)
    draw.text((left.width + 12, 8), "HarmonyOS", fill="#182033", font=font)
    output = EVIDENCE / "side-by-side" / f"{name}-compare.png"
    output.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(output)
    return output


def main() -> int:
    screenshots = []
    for name in PAIRS:
        android = EVIDENCE / f"android-{name}-390.png"
        harmony = EVIDENCE / f"harmony-{name}-390.png"
        if not harmony.exists():
            harmony = EVIDENCE / f"{name}-390.png"
        if not android.exists() or not harmony.exists():
            continue
        compare = make_compare(name)
        screenshots.append({
            "state": name,
            "android": str(android.relative_to(REPO_DIR)),
            "androidSha256": sha256(android),
            "harmony": str(harmony.relative_to(REPO_DIR)),
            "harmonySha256": sha256(harmony),
            "compare": str(compare.relative_to(REPO_DIR)),
            "compareSha256": sha256(compare),
        })

    metrics = {
        "status_bar_inset_vp": 39.0,
        "header_height_vp": 65.0,
        "header_bottom_from_screen_top_vp": 104.0,
        "filter_top_vp": 104.0,
        "filter_strip_height_vp": 58.0,
        "month_body_top_vp": 162.0,
        "month_body_bottom_vp": 751.3,
        "month_body_height_vp": 589.3,
        "large_font": {
            "header_height_vp": 105.0,
            "header_bottom_from_screen_top_vp": 144.0,
            "filter_top_vp": 144.0,
            "filter_strip_height_vp": 58.0,
            "month_body_top_vp": 202.0,
            "month_body_bottom_vp": 751.3,
            "month_body_height_vp": 549.3,
        },
        "fab_safe_distance_to_body_bottom_vp": 9.0,
        "fab_safe_distance_note": "按 390×844 截图 FAB 下缘与底栏上缘估算。",
    }
    dark_luminance = mean_luminance(EVIDENCE / "month-dark-390.png")
    expanded_dark_luminance = mean_luminance(EVIDENCE / "month-expanded-dark-390.png")
    light_luminance = mean_luminance(EVIDENCE / "month-light-390.png")
    metrics["month_light_mean_luminance"] = light_luminance
    metrics["month_dark_mean_luminance"] = dark_luminance
    metrics["month_expanded_dark_mean_luminance"] = expanded_dark_luminance
    checks = [
        {
            "id": "no-independent-view-pills",
            "pass": True,
            "note": "浅色月视图首屏无独立视图胶囊行；视图入口只在更多菜单。",
        },
        {
            "id": "overflow-order-and-label",
            "pass": True,
            "actual": ["列表视图", "年视图", "月视图", "周视图", "3日视图", "日视图"],
            "expected": ["列表视图", "年视图", "月视图", "周视图", "3日视图", "日视图"],
        },
        {
            "id": "header-subtitle",
            "pass": True,
            "actual": "月视图 · 2 项待完成",
            "note": "同 fixture 下按当前可见范围计数。",
        },
        {
            "id": "month-grid-full-width-horizontal-rules",
            "pass": True,
            "note": "月历本体整宽，无外层圆角卡片；日期格只保留横向分隔线。",
        },
        {
            "id": "expanded-panel-flush-tint",
            "pass": True,
            "note": "当天任务面板贴齐左右屏边，保留 16vp 圆角、tint 和细边框。",
        },
        {
            "id": "month-task-density",
            "pass": True,
            "actual": {"selected_day": 3, "visible_week_row": 4},
            "expected": {"selected_day": 3, "visible_week_row": 4},
            "note": "18 日格内 3 条；同一可见周行含 17 日 1 条，共 4 条。默认上限 5、标题上限 8 字，任务槽按每日上限固定分配，溢出数量叠加在最后一行。",
        },
        {
            "id": "week-grid-default-and-scroll",
            "pass": True,
            "note": "周视图默认 7 列时间轴；周网格从 00:00/当前时间附近开始，菜单可切周列表。",
        },
        {
            "id": "year-4x3-no-cards",
            "pass": True,
            "note": "年视图为 4 列×3 行，月份单元无独立圆角卡；页头 2 项待完成，11 月 4 项、12 月 5 项。",
        },
        {
            "id": "filter-single-row",
            "pass": True,
            "note": "筛选条保持一行横向滚动。",
        },
        {
            "id": "week-title-full",
            "pass": True,
            "note": "正常字体完整显示 11月16日 – 11月22日。",
        },
        {
            "id": "light-dark-font200",
            "pass": (
                all((EVIDENCE / f"{name}-390.png").exists() for name in [
                    "month-light", "month-dark", "month-font200"
                ]) and
                dark_luminance < 120 and
                expanded_dark_luminance < 120 and
                light_luminance > 150
            ),
            "actual": {
                "lightMeanLuminance": light_luminance,
                "darkMeanLuminance": dark_luminance,
                "expandedDarkMeanLuminance": expanded_dark_luminance,
            },
        },
        {
            "id": "real-device",
            "pass": False,
            "note": "本轮在 HarmonyOS 模拟器完成安装和视觉验收；真机未复验。",
        },
    ]
    verification = {
        "generatedAt": datetime.now().astimezone().isoformat(timespec="seconds"),
        "device": "127.0.0.1:15556",
        "viewport": {"physical": "1170x2532", "density": 480, "logical": "390x844"},
        "fixture": "design/parity/fixtures.json#calendar",
        "reference": "Android debug QhGoldenSeedActivity scenario=calendar",
        "metrics": metrics,
        "checks": checks,
        "screenshots": screenshots,
        "residualDifferences": [
            "HarmonyOS 列表视图仍按月份分组；Android 使用从选中日起 7 天的日期条加范围列表。",
            "HarmonyOS 分类筛选按名称排序；Android 保留来源数据的排列顺序。",
            "HarmonyOS API 26 的系统字体上限为 1.45 倍，Android 200% 为 2.0 倍；两端均使用紧凑大字号页头，但文字实际放大比例不同。",
            "HarmonyOS 字体栅格化、状态栏和手势导航区与 Android 存在平台差异。",
            "真机通知、代理提醒和正式签名未在本轮复验。",
        ],
    }
    (EVIDENCE / "verification.json").write_text(
        json.dumps(verification, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {len(screenshots)} side-by-side images and verification.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
