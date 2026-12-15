#!/usr/bin/env python3
"""Check that registered UI scenes point to real callers and shared hosts stay single-owner."""
import argparse
import json
import re
import sys
from functools import lru_cache
from pathlib import Path

from check_ui_actions import locations, tokens, verify_actions
from generate_ui_interactions import verify as verify_interaction_rules
from ui_journeys import load as load_journeys

PLATFORMS = {'android': 'app/src', 'harmony': 'harmony/entry/src/main/ets'}
# Keep strings intact: URLs and widget paths may contain comment punctuation.
LEXEMES = re.compile(r'''"""[\s\S]*?"""|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`|//[^\n]*|/\*[\s\S]*?\*/''')


@lru_cache(maxsize=None)
def code(path):
    text = LEXEMES.sub(lambda m: ' ' if m[0].startswith(('//', '/*')) else m[0], path.read_text())
    return re.sub(r'\b(?:fun\s+(?:<[^>]+>\s*)?(?:\w+\.)?|struct\s+)\w+\s*(?:\(|\{)', ' ', text)


def calls(source, symbol):
    return re.findall(r'\b' + re.escape(symbol) + r'\s*(?:<[^<>\n]+>\s*)?[({]', source)


def invokes(source, symbol):
    return bool(calls(source, symbol))


# A picker or confirm owns its mask. Look only at the preceding sibling's modifiers.
DUPLICATE_MASK = re.compile(
    r'\.backgroundColor\(\s*(?:qhColors\([^)]*\)\.scrim|qhScrimColor\([^)]*\))\s*\)'
    r'(?:\s*\.\w+\((?:[^(){}]|\([^()]*\)|\{[^{}]*\})*\))*\s*'
    r'Qh(?:DatePickerDialog|TimePickerDialog|Dialog|ContentDialog)\s*\(')



def unbound_content_builders(source):
    # A bare @Builder on a custom component is called with the receiver of the host.
    declared = set(re.findall(r'@Builder\s+(?:private\s+)?(\w+)\s*\(', source))
    passed = re.findall(r'\b(?:panel|body):\s*this\.(\w+)\s*(?=[,}])', source)
    return sorted(declared.intersection(passed))


def native_window_usage(source, qualified_symbol):
    namespace, _, name = qualified_symbol.rpartition('.')
    namespace = r'\s*\.\s*'.join(map(re.escape, namespace.split('.')))
    if re.search(r'\b' + namespace + r'\s*\.\s*' + re.escape(name) + r'\b', source):
        return True
    # Explicit imports and aliases take precedence over a star import.
    has_star = re.search(r'(?m)^\s*import\s+' + namespace + r'\s*\.\s*\*', source)
    explicit = re.search(r'(?m)^\s*import\s+[^\n;]+(?:\.\s*|\s+as\s+)' + re.escape(name) + r'\s*$', source)
    return has_star is not None and explicit is None and invokes(source, name)


def verify_android_native_windows(base, sources, owners):
    executable = {path.relative_to(base).as_posix():
                  LEXEMES.sub(lambda match: ' ' + '\n' * match[0].count('\n'), path.read_text())
                  for path in sources}
    errors = []
    for symbol, allowed in owners.items():
        actual = {path for path, source in executable.items() if native_window_usage(source, symbol)}
        if actual != set(allowed):
            errors.append(f'{symbol} 原生窗口接线不同，预期 {allowed}，实际 {sorted(actual)}')
    return errors


def verify(root, platform, catalog, contract):
    errors = []
    base = root / PLATFORMS[platform]
    scenes = contract['scenes']
    if set(scenes) != set(catalog['scenes']):
        errors.append(f"外观场景与交互登记不同：{sorted(set(scenes) ^ set(catalog['scenes']))}")
    all_entries = {**scenes, **contract['additional']}
    for name, entry in all_entries.items():
        if entry['presentation'] not in contract['presentations']:
            errors.append(f'{name} 缺少呈现方式')
        relative, symbol = entry[platform]
        path = base / relative
        if not path.is_file():
            errors.append(f'{name} 缺少 {relative}')
            continue
        if path.suffix in ('.xml', '.json'):
            found = f'"{symbol}"' in path.read_text()
        else:
            found = invokes(code(path), symbol)
        if not found:
            errors.append(f'{name} 的 {relative} 没有调用 {symbol}')

    for scene, bindings in contract.get('appearanceBindings', {}).items():
        if scene not in scenes:
            errors.append(f'外观接线引用了未登记场景 {scene}')
            continue
        for relative, marker in bindings.get(platform, ()):
            path = base / relative
            if not path.is_file() or not locations(tokens(code(path)), marker):
                errors.append(f'{scene} 的 {relative} 缺少生产外观接线：{marker}')

    if platform == 'harmony':
        pages = {f.name for f in (base / 'pages').glob('*.ets')}
        page_owners = contract['harmonyPageOwners']
        if pages != set(page_owners):
            errors.append(f'生产页或 Gallery 尚未归类：{sorted(pages ^ set(page_owners))}')
        routes = code(base / 'pages/Index.ets').split('pageMap(name: string, param: Object)', 1)[-1]
        destinations = set(re.findall(r"\bname\s*===\s*'([A-Za-z0-9]+)'", routes))
        registered = contract['nativeDestinations']
        if destinations != set(registered):
            errors.append(f'导航栈与登记的目的地不同：{sorted(destinations ^ set(registered))}')
        for item in [*page_owners.values(), *registered.values()]:
            if item not in all_entries:
                errors.append(f'页面或目的地指向未知场景 {item}')

    suffix = '*.ets' if platform == 'harmony' else '*.kt'
    production = base if platform == 'harmony' else base / 'main'
    sources = list(production.rglob(suffix))
    if platform == 'android' and contract.get('androidNativeWindowOwners'):
        errors.extend(verify_android_native_windows(base, sources, contract['androidNativeWindowOwners']))
    for symbol, allowed in contract['owners'][platform].items():
        actual = {p.relative_to(base).as_posix() for p in sources if invokes(code(p), symbol)}
        if symbol in contract.get('singleInstances', {}).get(platform, []):
            total = sum(len(calls(code(base / path), symbol)) for path in actual)
            if total != 1:
                errors.append(f'{symbol} 需要一个呈现点，实际 {total}')
        if actual != set(allowed):
            errors.append(f'{symbol} 宿主接线不同，预期 {allowed}，实际 {sorted(actual)}')
    if platform == 'harmony':
        ui_sources = [p for p in sources if p.parent.name in ('components', 'pages')]
        for token, allowed in contract.get('harmonyOverlayTokens', {}).items():
            actual = {p.relative_to(base).as_posix() for p in ui_sources
                      if re.search(r'\.' + re.escape(token) + r'\b', code(p))}
            if actual != set(allowed):
                errors.append(f'{token} 遮罩只能由 {allowed} 绘制，实际 {sorted(actual)}')
        for path in ui_sources:
            unsafe_builders = unbound_content_builders(code(path))
            if unsafe_builders:
                errors.append(f'{path.relative_to(base)} 的内容插槽需要在调用方绑定 {unsafe_builders}')
            if DUPLICATE_MASK.search(code(path)):
                errors.append(f'{path.relative_to(base)} 在公共弹窗前重复绘制遮罩')
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('platform', choices=PLATFORMS)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1], help='platform worktree')
    parser.add_argument('--design-root', type=Path, help='shared contract worktree (default: --root)')
    args = parser.parse_args()
    design = (args.design_root or args.root) / 'design'
    catalog = json.loads((design / 'layout-v2.json').read_text())
    contract = json.loads((design / 'parity/presentations.json').read_text())
    errors = verify(args.root, args.platform, catalog, contract)
    actions = json.loads((design / 'parity/actions.json').read_text())
    errors.extend(verify_actions(args.root, args.platform, contract, actions))
    try:
        load_journeys(design)
        errors.extend(verify_interaction_rules(args.platform, args.root, design))
    except (KeyError, ValueError, OSError) as error:
        errors.append(str(error))
    if errors:
        print('\n'.join(errors), file=sys.stderr)
        return 1
    ownership = len(contract['owners'][args.platform])
    if args.platform == 'android':
        ownership += len(contract.get('androidNativeWindowOwners', {}))
    print(f"{args.platform}: {len(contract['scenes'])} scenes, {len(contract['additional'])} additional entries, "
          f"{ownership} ownership rules and {len(actions['actions'])} product actions verified in source")
    return 0


if __name__ == '__main__':
    sys.exit(main())
