#!/usr/bin/env python3
"""Exercise day paging and touch actual search segment edges on the independent 390vp device."""
from datetime import date, timedelta
import importlib.util
import os
from pathlib import Path
import re


def device_api():
    if not os.environ.get('QH_HDC_TARGET'):
        raise SystemExit('Set QH_HDC_TARGET to the independent test device.')
    spec = importlib.util.spec_from_file_location('device', Path(__file__).with_name('capture-m4b-evidence.py'))
    device = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(device)
    return device


def bounds(attributes):
    return tuple(map(int, re.findall(r'-?\d+', attributes['bounds'])))


def labels(attributes):
    return [attributes.get(k, '') for k in ('key', 'id', 'description', 'text', 'originalText', 'accessibilityText')]


def attributes(device):
    return [node['attributes'] for node in device.all_nodes(device.dump_layout()) if 'attributes' in node]


def find(rows, label, clickable=False):
    for row in rows:
        if label in labels(row) and (not clickable or row.get('clickable') == 'true'):
            return row
    raise AssertionError(f'Missing visible control {label}')


def day_title(device):
    for row in attributes(device):
        for label in labels(row):
            match = re.fullmatch(r'(\d+)月(\d+)日 星期.', label)
            if match:
                return tuple(map(int, match.groups()))
    raise AssertionError('The day timeline has no visible date title.')


def day_paging(device):
    device.click_label('main-tab-calendar')
    device.click_label('qh-calendar-menu')
    device.click_label('qh-calendar-menu-display')
    device.click_label('qh-calendar-menu-day')
    year = int(device.hdc('shell', 'date', '+%Y').stdout.strip())
    initial = date(year, *day_title(device))
    pid = device.hdc('shell', 'pidof', 'com.qinghui.tasks').stdout.strip()
    assert pid, 'Calendar must be in the running application.'
    for start, end, delta in [(890, 260, 1), (260, 890, 0), (560, 630, 0)]:
        device.hdc('shell', 'uitest', 'uiInput', 'swipe', start, 1130, end, 1130, 800)
        device.wait(0.35)
        current = day_title(device)
        expected = initial + timedelta(days=delta)
        assert current == (expected.month, expected.day), (initial, delta, current)
        assert device.hdc('shell', 'pidof', 'com.qinghui.tasks').stdout.strip() == pid
    print(f'Day {initial}: next day, previous day, short drag; same process.', flush=True)


def search_hit_targets(device):
    device.click_label('main-tab-tasks')
    if not any('qh-inline-search-input' in labels(row) for row in attributes(device)):
        device.click_label('qh-task-search')
    rows = attributes(device)
    lhs = bounds(find(rows, '当前范围', clickable=True))
    rhs = bounds(find(rows, '全部清单', clickable=True))
    assert abs((lhs[2] - lhs[0]) - (rhs[2] - rhs[0])) <= 2 and abs(lhs[2] - rhs[0]) <= 2, (lhs, rhs)
    assert lhs[1] == rhs[1] and lhs[3] == rhs[3]
    field = bounds(find(rows, 'qh-inline-search-input'))
    assert lhs[1] >= field[3] and rhs[2] - lhs[0] >= (field[2] - field[0]) * 0.95, (field, lhs, rhs)
    for x, label in [(lhs[2] - 3, '当前范围'), (rhs[0] + 3, '全部清单')]:
        device.click_point(x, (lhs[1] + lhs[3]) // 2)
        selected = find(attributes(device), label, clickable=True)
        assert selected['selected'] == 'true', (label, selected)
    print(f'Search hit targets {lhs}, {rhs}: both sides of the seam select their segment.', flush=True)
    device.click_label('qh-task-search')


def settings_cards(device):
    device.click_label('main-tab-profile')
    for page, first_item in [('外观', '显示模式'), ('底栏页面', '至少保留一个页面，可调整显示顺序'),
                             ('月视图显示', '月视图任务'), ('已完成任务', '展开')]:
        device.click_label(page)
        rows = attributes(device)
        title_bottom = bounds(find(rows, page))[3]
        first_item_top = bounds(find(rows, first_item))[1]
        gap = first_item_top - title_bottom
        assert 0 <= gap <= 250, (page, title_bottom, first_item_top)
        print(f'{page}: first setting starts {gap}px below title text.', flush=True)
        device.key_back()


if __name__ == '__main__':
    device = device_api()
    day_paging(device)
    search_hit_targets(device)
    settings_cards(device)
