#!/usr/bin/env python3
"""Capture M4b HarmonyOS parity evidence from the 390x844 emulator."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
FIXTURES = REPO_DIR / "design/parity/fixtures.json"
EVIDENCE = REPO_DIR / "docs/harmony/evidence/parity-fix"
HDC = os.environ.get(
    "HDC_BIN",
    str(
        Path(os.environ.get("DEVECO_SDK_HOME", "")).expanduser()
        / "default/openharmony/toolchains/hdc"
    ),
)
if not Path(HDC).exists():
    HDC = shutil.which("hdc") or "hdc"
TARGET = os.environ.get("QH_HDC_TARGET", "127.0.0.1:15556")
REMOTE_LAYOUT = "/data/local/tmp/qh_m4b_layout.json"


def run(
    args: list[str],
    check: bool = True,
    env: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(args, text=True, capture_output=True, env=env, timeout=30)
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(args)}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def hdc(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return run([HDC, "-t", TARGET, *map(str, args)], check=check)


def wait(seconds: float = 0.8) -> None:
    time.sleep(seconds)


def all_nodes(root: dict) -> list[dict]:
    nodes = [root]
    for child in root.get("children", []):
        nodes.extend(all_nodes(child))
    return nodes


def dump_layout() -> dict:
    hdc("shell", "uitest", "dumpLayout", "-p", REMOTE_LAYOUT)
    local = Path(tempfile.gettempdir()) / "qh-m4b-layout.json"
    hdc("file", "recv", REMOTE_LAYOUT, str(local))
    return json.loads(local.read_text(encoding="utf-8"))


def node_label(node: dict) -> str:
    attributes = node.get("attributes", {})
    return (
        attributes.get("text")
        or attributes.get("originalText")
        or attributes.get("description")
        or ""
    )


def find_label(label: str, root: dict | None = None) -> dict | None:
    tree = root if root is not None else dump_layout()
    for node in all_nodes(tree):
        if node_label(node) == label or node.get("attributes", {}).get("key") == label:
            return node
    return None


def bounds_center(bounds: str) -> tuple[int, int]:
    values = bounds.replace("[", "").replace("]", ",").split(",")
    left, top, right, bottom = map(int, values[:4])
    return (left + right) // 2, (top + bottom) // 2


def click_point(x: int, y: int) -> None:
    hdc("shell", "uitest", "uiInput", "click", str(x), str(y))
    wait(0.65)


def click_label(label: str, timeout: float = 6.0) -> None:
    deadline = time.time() + timeout
    while time.time() < deadline:
        node = find_label(label)
        if node is not None:
            click_point(*bounds_center(node["attributes"]["bounds"]))
            return
        wait(0.3)
    raise AssertionError(f"label not found: {label}")


def wait_label(label: str, timeout: float = 10.0) -> dict:
    deadline = time.time() + timeout
    while time.time() < deadline:
        node = find_label(label)
        if node is not None:
            return node
        wait(0.3)
    raise AssertionError(f"timed out waiting for: {label}")


def wait_any(labels: list[str], timeout: float = 10.0) -> str:
    deadline = time.time() + timeout
    while time.time() < deadline:
        tree = dump_layout()
        for label in labels:
            if find_label(label, tree) is not None:
                return label
        wait(0.3)
    raise AssertionError(f"timed out waiting for any of: {', '.join(labels)}")


def find_text_input(hint: str) -> dict | None:
    for node in all_nodes(dump_layout()):
        attributes = node.get("attributes", {})
        if attributes.get("type") in ("TextInput", "TextArea") and attributes.get("hint") == hint:
            return node
    return None


def input_text(x: int, y: int, text: str) -> None:
    hdc("shell", "uitest", "uiInput", "inputText", str(x), str(y), text)
    wait(1.0)


def key_back() -> None:
    hdc("shell", "uitest", "uiInput", "keyEvent", "Back")
    wait(0.8)


def scroll_page(times: int = 1) -> None:
    for _ in range(times):
        hdc(
            "shell",
            "uitest",
            "uiInput",
            "fling",
            "585",
            "1900",
            "585",
            "760",
            "1200",
            "500",
        )
        wait(0.8)


def capture(relative_dir: str, name: str) -> None:
    target_dir = EVIDENCE / relative_dir
    target_dir.mkdir(parents=True, exist_ok=True)
    remote = f"/data/local/tmp/qh-m4b-{name}.jpeg"
    local_jpeg = Path(tempfile.gettempdir()) / f"qh-m4b-{name}.jpeg"
    raw_png = target_dir / f"{name}.png"
    normalized = target_dir / f"{name}-390.png"
    hdc("shell", "snapshot_display", "-f", remote)
    hdc("file", "recv", remote, str(local_jpeg))
    run(["sips", "-s", "format", "png", str(local_jpeg), "--out", str(raw_png)])
    run(["sips", "--resampleWidth", "390", str(raw_png), "--out", str(normalized)])
    print(f"captured {relative_dir}/{name}")


def force_stop(bundle: str = "com.qinghui.tasks") -> None:
    hdc("shell", "aa", "force-stop", bundle, check=False)


def launch_entry() -> None:
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
    wait(1.5)


def launch_gallery() -> None:
    hdc("shell", "aa", "start", "-a", "GalleryAbility", "-b", "com.qinghui.tasks")
    wait(1.5)


def seed(screen: str) -> None:
    env = os.environ.copy()
    env["QH_HDC_TARGET"] = TARGET
    run(
        [sys.executable, str(SCRIPT_DIR / "seed-parity-fixture.py"), screen],
        env=env,
    )


def set_product_theme(label: str) -> None:
    force_stop()
    wait(0.8)
    launch_entry()
    wait_label("今天")
    wait(0.8)
    open_drawer()
    settings = find_label("设置")
    if settings is not None:
        click_point(*bounds_center(settings["attributes"]["bounds"]))
    else:
        brand = find_label("清辉清单")
        brand_y = bounds_center(brand["attributes"]["bounds"])[1] if brand is not None else 264
        for y in [brand_y, brand_y + 10, brand_y - 10, brand_y + 20]:
            click_point(846, y)
            wait(0.8)
            if find_label("设置") is not None:
                break
    deadline = time.time() + 30
    while time.time() < deadline and find_label("外观") is None:
        scroll_page()
    wait_label("外观")
    click_label(label)
    wait()
    key_back()


def set_system_font_slider(position: float) -> None:
    force_stop("com.huawei.hmos.settings")
    hdc(
        "shell",
        "aa",
        "start",
        "-a",
        "com.huawei.hmos.settings.MainAbility",
        "-b",
        "com.huawei.hmos.settings",
        check=False,
    )
    wait_label("显示和亮度")
    click_label("显示和亮度")
    wait_label("字体大小和界面缩放")
    click_label("字体大小和界面缩放")
    wait(2.5)
    slider = None
    for node in all_nodes(dump_layout()):
        if node.get("attributes", {}).get("type") == "Slider":
            slider = node
            break
    if slider is None:
        raise AssertionError("font-size slider not found")
    values = slider["attributes"]["bounds"].replace("[", "").replace("]", ",").split(",")
    left, top, right, bottom = map(int, values[:4])
    x = right - 12 if position >= 0.9 else int(left + (right - left) * position)
    y = (top + bottom) // 2
    click_point(x, y)
    wait(2.0)
    slider_value = ""
    for node in all_nodes(dump_layout()):
        if node.get("attributes", {}).get("type") == "Slider":
            slider_value = node_label(node)
            break
    print(f"system font slider={slider_value}")
    hdc("shell", "uitest", "uiInput", "keyEvent", "Home")
    wait(1.5)


def open_quick_add() -> None:
    click_point(1040, 2190)
    wait_label("快速录入")


def open_drawer() -> None:
    for y in [155, 185, 215, 260]:
        click_point(82, y)
        if find_label("收集箱") is not None:
            return
    raise AssertionError("task drawer did not open")


def click_drawer_item(label: str) -> None:
    for _ in range(3):
        node = find_label(label)
        if node is not None:
            x, y = bounds_center(node["attributes"]["bounds"])
            if y < 2500:
                click_point(x, y)
                return
        scroll_page()
    raise AssertionError(f"drawer item not reachable: {label}")


def capture_quick_add(theme: str, suffix: str = "") -> None:
    title = "明天18:00整理本周项目计划 #本周 !高"
    input_node = find_text_input("准备做什么？")
    if input_node is None:
        raise AssertionError("quick-add title input not found")
    input_text(*bounds_center(input_node["attributes"]["bounds"]), title)
    key_back()
    capture("m4b", f"quick-add-{theme}{suffix}")
    key_back()
    wait_any(["新建任务", "今天还没有安排", "整理本周项目计划"])


def capture_today_and_quick_add(theme: str, suffix: str = "") -> None:
    seed("today")
    launch_entry()
    wait_label("整理本周项目计划")
    capture("m4b", f"today-{theme}{suffix}")
    open_quick_add()
    capture_quick_add(theme, suffix)


def capture_editor(theme: str, suffix: str = "") -> None:
    seed("today")
    launch_entry()
    fixture = json.loads(FIXTURES.read_text(encoding="utf-8"))
    task = next(task for task in fixture["tasks"] if task["id"] == "golden_today")
    wait_label(task["title"])
    click_label(task["title"])
    wait_label("保存任务")
    capture("m4b", f"editor-{theme}{suffix}")
    key_back()


def capture_empty(theme: str, suffix: str = "") -> None:
    seed("settings")
    launch_entry()
    wait_any(["今天还没有安排", "今天没有安排"])
    capture("m4b", f"today-empty-{theme}{suffix}")
    open_drawer()
    click_drawer_item("收集箱")
    wait_label("收集箱是空的")
    capture("m4b", f"inbox-empty-{theme}{suffix}")


def capture_gallery(theme: str, segment: bool = False, suffix: str = "") -> None:
    force_stop()
    wait(0.8)
    launch_gallery()
    wait_label("Qh Gallery")
    click_label("浅" if theme == "light" else "深")
    capture("m4b", f"gallery-{theme}{suffix}-top")
    if segment:
        scroll_page()
        capture("m4b", f"gallery-{theme}{suffix}-middle")
        scroll_page(2)
        capture("m4b", f"gallery-{theme}{suffix}-bottom")
        scroll_page(2)
        capture("m4b", f"gallery-{theme}{suffix}-end")
    click_label("图标")
    capture("icons", f"shared-icons-{theme}{suffix}")


def main() -> int:
    hdc("shell", "hidumper", "-s", "RenderService", "-a", "screen")
    set_system_font_slider(0.5)
    set_product_theme("浅色")
    capture_gallery("light", segment=True)
    capture_gallery("dark")
    set_product_theme("浅色")
    capture_today_and_quick_add("light")
    capture_editor("light")
    capture_empty("light")
    set_product_theme("深色")
    capture_today_and_quick_add("dark")
    capture_editor("dark")
    capture_empty("dark")
    set_system_font_slider(0.98)
    set_product_theme("浅色")
    capture_gallery("light", segment=False, suffix="-font200")
    capture_today_and_quick_add("light", "-font200")
    capture_editor("light", "-font200")
    capture_empty("light", "-font200")
    set_system_font_slider(0.5)
    print("M4b evidence complete")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
