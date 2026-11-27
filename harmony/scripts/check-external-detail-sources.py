#!/usr/bin/env python3
"""Compare two captured ArkUI product routes at the same viewport and font size."""
import argparse
import json
from pathlib import Path


def ancestors(node, parents=()):
    current = (*parents, node)
    yield current
    for child in node.get('children', []):
        yield from ancestors(child, current)


def fields(path, source_key):
    roots = json.loads(path.read_text(encoding='utf-8'))
    paths = [branch for root in (roots if isinstance(roots, list) else [roots]) for branch in ancestors(root)]
    if not any(b[-1]['attributes'].get('key') == source_key for b in paths):
        raise ValueError(f'{path.name} 缺少来源页面 {source_key}')
    labels = [b for b in paths if b[-1]['attributes'].get('text') == '外部日历 · 只读']
    if len(labels) != 1:
        raise ValueError(f'{path.name} 找到 {len(labels)} 个只读详情')
    for node in reversed(labels[0]):
        if node['attributes'].get('type') != 'Column':
            continue
        texts = [(a['text'], a['bounds']) for b in ancestors(node) if (a := b[-1]['attributes']).get('text')]
        if any(text == '关闭' for text, _ in texts):
            if not any(text.startswith('来源：') for text, _ in texts):
                raise ValueError(f'{path.name} 缺少来源字段')
            return node['attributes']['bounds'], texts
    raise ValueError(f'{path.name} 未找到含关闭动作的详情卡片')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('month', type=Path, help='月历展开区点开日程后的控件树')
    parser.add_argument('search', type=Path, help='在同一设备和字号，从日历搜索点开同一日程后的控件树')
    args = parser.parse_args()
    month = fields(args.month, 'month-day-panel')
    search = fields(args.search, 'qh-inline-search-input')
    if month != search:
        raise SystemExit('两个来源的详情卡片、文案、动作或位置不同')
    print(f'两条真实入口的只读详情相同，卡片 {month[0]}，{len(month[1])} 个可见文字及动作的位置一致。')


if __name__ == '__main__':
    main()
