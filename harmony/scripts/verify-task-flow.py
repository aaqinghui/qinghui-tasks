#!/usr/bin/env python3
import json
import os
import shutil
import subprocess
import sys
import time
from datetime import date
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
HARMONY_DIR = SCRIPT_DIR.parent
REPO_DIR = HARMONY_DIR.parent
HDC = os.environ.get(
    "HDC_BIN",
    str(Path(os.environ.get("DEVECO_SDK_HOME", "")).expanduser()
        / "default/openharmony/toolchains/hdc"),
)
if not Path(HDC).exists():
    HDC = shutil.which("hdc") or "hdc"
TARGET = os.environ.get("QH_HDC_TARGET", "127.0.0.1:5555")
HAP = Path(os.environ.get(
    "QH_HAP",
    HARMONY_DIR / "build/debug-signing/entry-default-signed.hap",
))
EVIDENCE = REPO_DIR / "docs/harmony/evidence/tasks"
REMOTE_LAYOUT = "/data/local/tmp/qh_task_verify_layout.json"


def run(args, check=True):
    result = subprocess.run(args, text=True, capture_output=True)
    if check and result.returncode != 0:
        raise RuntimeError(
            f"command failed: {' '.join(map(str, args))}\n"
            f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
        )
    return result


def hdc(*args, check=True):
    return run([HDC, "-t", TARGET, *map(str, args)], check=check)


def dump_layout():
    hdc("shell", "uitest", "dumpLayout", "-p", REMOTE_LAYOUT)
    local = Path("/tmp/qh-task-verify-layout.json")
    hdc("file", "recv", REMOTE_LAYOUT, str(local))
    return json.loads(local.read_text(encoding="utf-8"))


def all_nodes(root):
    yield root
    for child in root.get("children", []):
        yield from all_nodes(child)


def app_tree(tree):
    for node in all_nodes(tree):
        if node.get("attributes", {}).get("bundleName") == "com.qinghui.tasks":
            return node
    return tree


def node_label(node):
    attrs = node.get("attributes", {})
    return (
        attrs.get("text")
        or attrs.get("originalText")
        or attrs.get("description")
        or ""
    )


def find_label(label, root=None):
    tree = root if root is not None else dump_layout()
    for node in all_nodes(app_tree(tree)):
        if node_label(node) == label:
            return node
    return None


def find_text_input(hint=None, text=None):
    tree = dump_layout()
    for node in all_nodes(app_tree(tree)):
        attrs = node.get("attributes", {})
        if attrs.get("type") not in ("TextInput", "TextArea"):
            continue
        if hint is not None and attrs.get("hint") != hint:
            continue
        if text is not None and attrs.get("text") != text:
            continue
        return node
    return None


def bounds_center(bounds):
    values = bounds.replace("[", "").replace("]", ",").split(",")
    left, top, right, bottom = map(int, values[:4])
    return (left + right) // 2, (top + bottom) // 2


def click_node(node):
    x, y = bounds_center(node.get("attributes", {}).get("bounds", "[0,0][0,0]"))
    hdc("shell", "uitest", "uiInput", "click", str(x), str(y))
    time.sleep(0.6)


def click_label(label, timeout=5.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        node = find_label(label)
        if node is not None:
            click_node(node)
            return
        time.sleep(0.3)
    raise AssertionError(f"label not found: {label}")


def click_new_task():
    accessible = find_label("新建任务")
    if accessible is not None:
        click_node(accessible)
        return
    tree = dump_layout()
    root_attrs = app_tree(tree).get("attributes", {})
    root_bounds = root_attrs.get("bounds", "[0,0][1170,2532]")
    values = root_bounds.replace("[", "").replace("]", ",").split(",")
    _, _, screen_width, screen_height = map(int, values[:4])
    candidates = []
    for node in all_nodes(app_tree(tree)):
        attrs = node.get("attributes", {})
        if attrs.get("clickable") != "true":
            continue
        bounds = attrs.get("bounds", "[0,0][0,0]")
        values = bounds.replace("[", "").replace("]", ",").split(",")
        left, top, right, bottom = map(int, values[:4])
        width = right - left
        height = bottom - top
        if (left > screen_width * 0.7 and
                top > screen_height * 0.65 and
                bottom < screen_height * 0.92 and
                120 <= width <= 190 and
                120 <= height <= 190):
            candidates.append((right + bottom, node))
    if not candidates:
        raise AssertionError("new-task action not found")
    click_node(sorted(candidates, key=lambda item: item[0])[-1][1])


def input_at(x, y, text):
    hdc("shell", "uitest", "uiInput", "inputText", str(x), str(y), text)
    time.sleep(0.8)


def hide_keyboard():
    hdc("shell", "uitest", "uiInput", "keyEvent", "Back")
    time.sleep(0.8)


def scroll_up(x=660, start_y=1700, end_y=900, times=1):
    for _ in range(times):
        hdc("shell", "uitest", "uiInput", "fling", str(x), str(start_y), str(x), str(end_y), "900", "600")
        time.sleep(0.6)


def wait_for_label(label, timeout=8.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        node = find_label(label)
        if node is not None:
            return node
        time.sleep(0.35)
    raise AssertionError(f"timed out waiting for: {label}")


def assert_absent(label):
    if find_label(label) is not None:
        raise AssertionError(f"label should be absent: {label}")


def capture(name):
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    remote = f"/data/local/tmp/{name}.jpeg"
    local_jpeg = Path("/tmp") / f"{name}.jpeg"
    local_png = EVIDENCE / f"{name}.png"
    local_normalized = EVIDENCE / f"{name}-390.png"
    hdc("shell", "snapshot_display", "-f", remote)
    hdc("file", "recv", remote, str(local_jpeg))
    run(["sips", "-s", "format", "png", str(local_jpeg), "--out", str(local_png)])
    run(["sips", "--resampleWidth", "390", str(local_png), "--out", str(local_normalized)])


def restart():
    hdc("shell", "aa", "force-stop", "com.qinghui.tasks", check=False)
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
    time.sleep(2.0)


def main():
    if not HAP.exists():
        raise SystemExit(f"signed HAP not found: {HAP}")

    hdc("uninstall", "com.qinghui.tasks", check=False)
    hdc("install", "-r", str(HAP))
    hdc("shell", "aa", "start", "-a", "EntryAbility", "-b", "com.qinghui.tasks")
    wait_for_label("今天没有安排", 12)
    capture("today-empty")

    click_new_task()
    wait_for_label("快速录入")
    capture("quick-add")

    title_input = find_text_input(hint="准备做什么？")
    if title_input is None:
        raise AssertionError("quick-add title input not found")
    input_node = title_input.get("attributes", {})
    x, y = bounds_center(input_node["bounds"])
    input_at(x, y, "整理本周项目计划")
    note_input = find_text_input(hint="把本周要交付的页面和接口列清楚。")
    if note_input is None:
        raise AssertionError("quick-add note input not found")
    note_attrs = note_input.get("attributes", {})
    note_x, note_y = bounds_center(note_attrs["bounds"])
    input_at(note_x, note_y, "把本周要交付的页面和接口列清楚。")
    capture("quick-add-ime")
    hide_keyboard()

    for _ in range(4):
        if find_label("高") is not None:
            break
        scroll_up(times=1)
    wait_for_label("高")

    date_button = find_label("选择日期")
    if date_button is None:
        date_button = find_label(date.today().isoformat())
    if date_button is not None:
        click_node(date_button)
        wait_for_label("完成")
        click_label("完成")
    click_label("高")
    click_label("保存任务")

    wait_for_label("整理本周项目计划")
    wait_for_label("1 项待完成")
    capture("today-task")

    click_label("整理本周项目计划")
    wait_for_label("保存")
    capture("task-editor")
    title_input = find_text_input(text="整理本周项目计划")
    if title_input is None:
        raise AssertionError("editor title input not found")
    attrs = title_input.get("attributes", {})
    bounds = attrs["bounds"]
    values = bounds.replace("[", "").replace("]", ",").split(",")
    input_at(int(values[2]) - 40, (int(values[1]) + int(values[3])) // 2, "（验收）")
    hide_keyboard()
    click_label("保存")
    wait_for_label("整理本周项目计划（验收）")

    task_title = find_label("整理本周项目计划（验收）")
    if task_title is None:
        raise AssertionError("task title not found for completion")
    title_bounds = task_title.get("attributes", {})["bounds"]
    title_values = title_bounds.replace("[", "").replace("]", ",").split(",")
    check_x = int(title_values[0]) - 90
    check_y = (int(title_values[1]) + int(title_values[3])) // 2
    hdc("shell", "uitest", "uiInput", "click", str(check_x), str(check_y))
    time.sleep(0.8)
    wait_for_label("任务已完成")
    wait_for_label("撤销")
    capture("completion-snackbar")
    click_label("撤销")
    wait_for_label("整理本周项目计划（验收）")
    assert_absent("任务已完成")

    restart()
    wait_for_label("整理本周项目计划（验收）")

    click_label("整理本周项目计划（验收）")
    wait_for_label("保存")
    for _ in range(4):
        if find_label("删除任务") is not None:
            break
        scroll_up(times=1)
    wait_for_label("删除任务")
    click_label("删除任务")
    wait_for_label("删除这个任务？")
    click_label("删除")
    wait_for_label("今天没有安排")
    assert_absent("整理本周项目计划（验收）")

    restart()
    wait_for_label("今天没有安排")
    assert_absent("整理本周项目计划（验收）")
    print("PASS: HarmonyOS task flow, soft delete and restart persistence verified")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
