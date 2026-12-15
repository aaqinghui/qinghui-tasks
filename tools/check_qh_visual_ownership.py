#!/usr/bin/env python3
"""Guard the Qh visual boundary and freeze existing native-widget debt.

Brand pages may use Qh* components. Native visual widgets are allowed only
inside the Qh implementation that owns that role. Existing page-level debt is
frozen in design/parity/native-visual-baseline.json: new or increased native
usage fails the build.
"""

import argparse
import json
import re
from pathlib import Path


ANDROID_MATERIAL = {
    "Button",
    "TextButton",
    "IconButton",
    "Icon",
    "Checkbox",
    "Switch",
    "RadioButton",
    "OutlinedTextField",
    "TextField",
    "AlertDialog",
    "DropdownMenu",
    "TopAppBar",
    "NavigationBar",
    "TabRow",
    "Tab",
    "CircularProgressIndicator",
    "LinearProgressIndicator",
    "ModalBottomSheet",
}

HARMONY_VISUAL_WIDGETS = {
    "LoadingProgress",
    "Progress",
    "Image",
    "Button",
    "TextInput",
    "TextArea",
    "Select",
    "Tabs",
    "TabContent",
    "AlertDialog",
    "CustomDialogController",
    "SymbolGlyph",
    "Menu",
    "MenuItem",
    "NavigationBar",
    "Search",
    "Checkbox",
    "Radio",
    "Toggle",
    "Slider",
}

# Only the component that owns a visual role may wrap that platform widget.
# Other Qh* files are product components and must compose from the owning
# primitive instead of creating a second visual language.
HARMONY_OWNER_WIDGETS = {
    "components/QhPrimitives.ets": {
        "Button", "TextInput", "TextArea", "Select", "Checkbox", "Radio",
        "Toggle", "Slider", "Progress", "Tabs", "TabContent", "Search",
    },
    "components/QhSpinner.ets": {"LoadingProgress"},
    "components/QhIcon.ets": {"Image"},
    "components/QhCaretDocument.ets": {"TextArea"},
}

LEXEMES = re.compile(
    r'//[^\n]*|/\*[\s\S]*?\*/|"""[\s\S]*?"""|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|`(?:\\.|[^`\\])*`'
)
IMPORT = re.compile(
    r'^\s*import\s+(androidx\.compose\.material3\.([A-Za-z0-9_]+))(?:\s+as\s+([A-Za-z0-9_]+))?\s*$',
    re.MULTILINE,
)
DEFAULT_BASELINE = Path("design/parity/native-visual-baseline.json")


def clean_code(text):
    return LEXEMES.sub(lambda match: "\n" * match.group(0).count("\n") or " ", text)


def relative(root, path):
    return path.relative_to(root).as_posix()


def android_usage(root):
    usage = {}
    base = root / "app/src/main/java/com/qinghui/tasks"
    if not base.is_dir():
        return usage
    for path in base.rglob("*.kt"):
        if "design" in path.relative_to(base).parts:
            continue
        text = path.read_text(encoding="utf-8")
        local_names = set()
        for full, symbol, alias in IMPORT.findall(text):
            if symbol in ANDROID_MATERIAL:
                local_names.add(alias or symbol)
        code = clean_code(re.sub(r"^\s*import\s+.*$", "", text, flags=re.MULTILINE))
        found = {}
        for name in local_names:
            count = len(re.findall(
                r'(?<![\w.])' + re.escape(name) + r'\s*(?:<[^>]*>)?\s*\(',
                code,
            ))
            if count:
                found[name] = count
        for symbol in ANDROID_MATERIAL:
            count = len(re.findall(
                r'\bandroidx\s*\.\s*compose\s*\.\s*material3\s*\.\s*' + re.escape(symbol) + r'\s*\(',
                code,
            ))
            if count:
                found[symbol] = found.get(symbol, 0) + count
        if found:
            usage[relative(root, path)] = dict(sorted(found.items()))
    return usage


def harmony_usage(root):
    usage = {}
    base = root / "harmony/entry/src/main/ets"
    if not base.is_dir():
        return usage
    for path in base.rglob("*.ets"):
        local_path = path.relative_to(base).as_posix()
        owners = HARMONY_OWNER_WIDGETS.get(local_path, set())
        code = clean_code(path.read_text(encoding="utf-8"))
        found = {}
        for symbol in HARMONY_VISUAL_WIDGETS:
            if symbol in owners:
                continue
            count = len(re.findall(r'\b' + re.escape(symbol) + r'\s*\(', code))
            if count:
                found[symbol] = count
        if found:
            usage[relative(root, path)] = dict(sorted(found.items()))
    return usage


def hard_rule_errors(root):
    errors = []
    spinner = root / "harmony/entry/src/main/ets/components/QhSpinner.ets"
    harmony_root = root / "harmony/entry/src/main/ets"
    for path in harmony_root.rglob("*.ets"):
        if path == spinner:
            continue
        if re.search(r'\bLoadingProgress\s*\(', clean_code(path.read_text(encoding="utf-8"))):
            errors.append(f"{relative(root, path)}：只允许 QhSpinner 实现可见进度环，页面/组件不得直接使用 LoadingProgress")
    progress_owner = harmony_root / "components/QhPrimitives.ets"
    for path in harmony_root.rglob("*.ets"):
        if path == progress_owner:
            continue
        if re.search(r'\bProgress\s*\(', clean_code(path.read_text(encoding="utf-8"))):
            errors.append(f"{relative(root, path)}：只允许 QhProgress 使用原生 Progress")

    visual_color = re.compile(r"""\.\s*(?:backgroundColor|fontColor|borderColor)\s*\(\s*['"]#[0-9a-fA-F]{6,8}['"]""")
    for prefix in ("pages", "components"):
        for path in (harmony_root / prefix).rglob("*.ets"):
            code = LEXEMES.sub(
                lambda match: " " if match.group(0).startswith(("//", "/*")) else match.group(0),
                path.read_text(encoding="utf-8"),
            )
            if visual_color.search(code):
                errors.append(f"{relative(root, path)}：界面前景、背景和描边直接用十六进制颜色，请使用 Qh 主题角色")

    owner = root / "app/src/main/java/com/qinghui/tasks/design/QhProgress.kt"
    android_root = root / "app/src/main/java/com/qinghui/tasks"
    for path in android_root.rglob("*.kt"):
        if path == owner:
            continue
        code = clean_code(path.read_text(encoding="utf-8"))
        if re.search(r'androidx\.compose\.material3\.(CircularProgressIndicator|LinearProgressIndicator)\s*\(', code):
            errors.append(f"{relative(root, path)}：只允许 QhProgress/QhSpinner 使用 Material 默认进度环")
    return errors


def current_usage(root):
    return {
        "android": android_usage(root),
        "harmony": harmony_usage(root),
    }


def baseline_errors(current, baseline):
    errors = []
    for platform in ("android", "harmony"):
        allowed = baseline.get(platform, {})
        for path, symbols in sorted(current.get(platform, {}).items()):
            for symbol, count in sorted(symbols.items()):
                before = allowed.get(path, {}).get(symbol, 0)
                if count > before:
                    errors.append(
                        f"{platform} {path}: {symbol} 当前 {count} 次，基线 {before} 次；"
                        "新增原生可视控件必须改用 Qh* 公共组件"
                    )
    return errors


def write_baseline(path, current):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(
            {
                "note": "存量冻结基线。新增或增加原生可视控件时构建失败；迁移到 Qh* 后删除对应项。",
                "version": 1,
                **current,
            },
            ensure_ascii=False,
            indent=2,
        ) + "\n",
        encoding="utf-8",
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--baseline", type=Path, default=DEFAULT_BASELINE)
    parser.add_argument("--write-baseline", action="store_true")
    args = parser.parse_args()
    root = args.root.resolve()
    baseline_path = args.baseline if args.baseline.is_absolute() else root / args.baseline
    current = current_usage(root)
    if args.write_baseline:
        write_baseline(baseline_path, current)
        return 0
    errors = hard_rule_errors(root)
    if not baseline_path.is_file():
        errors.append(f"缺少原生可视控件基线：{relative(root, baseline_path)}")
    else:
        baseline = json.loads(baseline_path.read_text(encoding="utf-8"))
        errors.extend(baseline_errors(current, baseline))
    if errors:
        print("\n".join(errors), file=__import__("sys").stderr)
        return 1
    print("Qh visual ownership: native widget usage is within the frozen baseline")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
