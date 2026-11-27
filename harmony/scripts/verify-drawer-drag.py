#!/usr/bin/env python3
"""Check the production drawer while a finger is still touching the task home."""
import importlib.util
import os
import re
import subprocess
import time
from pathlib import Path


def load_device():
    if not os.environ.get('QH_HDC_TARGET'):
        raise SystemExit('Specify the independent test device in QH_HDC_TARGET.')
    path = Path(__file__).with_name('capture-m4b-evidence.py')
    spec = importlib.util.spec_from_file_location('device', path)
    device = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(device)
    return device


def bounds(device, key, layout=None):
    for node in device.all_nodes(layout if layout is not None else device.dump_layout()):
        attr = node.get('attributes', {})
        if attr.get('key') == key or attr.get('id') == key:
            return tuple(map(int, re.findall(r'-?\d+', attr['bounds'])))
    raise AssertionError(f'{key} is not visible')


def joined_edge(device):
    layout = device.dump_layout()
    panel_end = bounds(device, 'drawer-panel', layout)[2]
    page_start = bounds(device, 'drawer-destination', layout)[0]
    assert abs(panel_end - page_start) <= 2, (panel_end, page_start)
    return page_start


def main():
    device = load_device()
    device.click_label('main-tab-tasks')
    left, top, right, bottom = bounds(device, 'drawer-destination')
    assert left == 0, 'Start from the task home with its drawer closed.'
    y = (top + bottom) // 2
    start, end = right // 4, right // 2
    args = [device.HDC, '-t', device.TARGET, 'shell', 'uinput', '-T', '-m', str(start), str(y), str(end), str(y)]
    with subprocess.Popen(args + ['-k', '5500', '260'], stdout=subprocess.DEVNULL) as finger:
        time.sleep(1.0)
        held = joined_edge(device)
        assert finger.poll() is None, 'The touch ended before the intermediate assertion.'
        expected = end - start
        assert abs(held - expected) < right * 0.05, f'held {held}px, expected {expected}px'
        assert finger.wait(timeout=9) == 0
    time.sleep(0.45)
    assert device.find_label('历史记录'), 'Release must settle the drawer open.'
    opened = bounds(device, 'drawer-destination')[0]
    with subprocess.Popen(args + ['-k', '5500', '260'], stdout=subprocess.DEVNULL) as finger:
        time.sleep(1.0)
        closing = joined_edge(device)
        assert finger.poll() is None, 'The drawer must move before releasing a closing drag.'
        assert abs(opened - closing - expected) < right * 0.05, (opened, closing, expected)
        assert finger.wait(timeout=9) == 0
    time.sleep(0.5)
    assert bounds(device, 'drawer-destination')[0] == 0, 'A right swipe from inside the panel must close it.'
    print(f'Finger travel {expected}px. Opening held at {held}px; closing held at {closing}px from {opened}px. Both releases settled.')


if __name__ == '__main__':
    main()
