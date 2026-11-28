#!/usr/bin/env python3
"""Exercise Appearance v2 on the dedicated API 26 device after seeding synthetic fixtures."""

import argparse
import importlib.util
import json
import os
import re
import shlex
import subprocess
import time
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
OUTPUT = SCRIPTS.parent / 'build/appearance-v2/device'
LAYOUT_PATH = '/data/local/tmp/qh_appearance_v2_verify.json'


def load_driver():
    spec = importlib.util.spec_from_file_location('task_device_driver', SCRIPTS / 'verify-task-flow.py')
    if spec is None or spec.loader is None:
        raise RuntimeError('missing task device driver')
    driver = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(driver)

    def run_with_timeout(args, check=True):
        try:
            result = subprocess.run(args, text=True, capture_output=True, timeout=26)
        except subprocess.TimeoutExpired as error:
            raise RuntimeError(f'设备命令 26 秒无响应: {shlex.join(map(str, args))}') from error
        if check and result.returncode != 0:
            raise RuntimeError(f'设备命令失败: {shlex.join(map(str, args))}\n{result.stderr}')
        return result

    driver.run = run_with_timeout
    driver.EVIDENCE = OUTPUT
    return driver


class AppearanceDevice:
    def __init__(self, driver):
        self.driver = driver

    def restart(self):
        self.driver.hdc('shell', 'aa', 'force-stop', 'com.qinghui.tasks', check=False)
        started = self.driver.hdc('shell', 'aa', 'start', '-a', 'EntryAbility', '-b', 'com.qinghui.tasks')
        assert 'start ability successfully' in started.stdout, started.stdout.strip()
        time.sleep(1.1)

    def tree(self):
        output = self.driver.hdc(
            'shell',
            f'rm -f {LAYOUT_PATH}; result=$(uitest dumpLayout -p {LAYOUT_PATH} 2>&1); '
            f'if [ -s {LAYOUT_PATH} ]; then cat {LAYOUT_PATH}; else printf "%s" "$result"; fi',
        ).stdout
        try:
            return json.loads(output)
        except ValueError as error:
            raise RuntimeError(f'ArkUI 布局导出没有 JSON 正文: {output[:160]}') from error

    def nodes(self):
        return list(self.driver.all_nodes(self.tree()))

    @staticmethod
    def bounds(node):
        return [int(value) for value in re.findall(r'-?\d+', node['attributes']['bounds'])]

    def lookup(self, label, nodes=None):
        for node in self.nodes() if nodes is None else nodes:
            attrs = node['attributes']
            text = self.driver.node_label(node).removeprefix('✓').strip()
            if label in (text, attrs.get('key'), attrs.get('description')):
                x1, y1, x2, y2 = self.bounds(node)
                if x2 - x1 > 3 and y2 - y1 > 3:
                    return node
        return None

    def wait(self, label, timeout=7):
        until = time.monotonic() + timeout
        while time.monotonic() < until:
            node = self.lookup(label)
            if node:
                return node
            time.sleep(0.25)
        raise AssertionError(f'未找到 {label}')

    def tap(self, label):
        self.driver.click_node(self.wait(label))

    def input(self, command, *args):
        return self.driver.hdc('shell', 'uitest', 'uiInput', command, *args)

    def swipe_up(self, x=380):
        self.input('swipe', x, 2060, x, 755, 950)
        time.sleep(0.65)

    def scroll_to(self, label, x=430):
        for _ in range(7):
            node = self.lookup(label)
            if node is not None:
                return node
            self.swipe_up(x)
        raise AssertionError(f'滚动后未找到 {label}')

    def back(self):
        self.input('keyEvent', 'Back')
        time.sleep(0.6)

    def open_drawer(self):
        clickable = self.lookup('打开清单导航')
        if clickable is not None:
            self.driver.click_node(clickable)
        else:
            self.input('click', 78, 200)
        self.wait('清辉清单')

    def open_settings(self):
        self.open_drawer()
        self.driver.click_node(self.scroll_to('设置', x=460))
        self.wait('外观')

    def open_appearance(self):
        self.tap('外观')
        self.wait('草稿预览')

    def matrix_boxes(self, stacked=False):
        nodes = self.nodes()
        labels = ['立即处理', '安排时间'] if stacked else ['立即处理', '安排时间', '尽快清理', '稍后再看']
        return [self.bounds(self.lookup(label, nodes) or self.wait(label)) for label in labels]

    def capture(self, name):
        self.driver.capture(name)
        (OUTPUT / f'{name}-layout.json').write_text(json.dumps(self.tree(), ensure_ascii=False),
                                                         encoding='utf-8')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--keep-app', action='store_true', help='use the already-open app for the first check')
    parser.add_argument('phase', choices=['calm', 'cards', 'compact', 'inspect'])
    args = parser.parse_args()
    target = os.environ.get('QH_HDC_TARGET', '')
    if target in ('', '127.0.0.1:5555', '127.0.0.1:15556'):
        parser.error('请设置 QH_HDC_TARGET 为本轮独立的无窗口测试设备')
    OUTPUT.mkdir(parents=True, exist_ok=True)
    driver = load_driver()
    device = AppearanceDevice(driver)
    result = {'phase': args.phase, 'target': target, 'checks': {}}
    checks = result['checks']
    try:
        if args.phase == 'inspect':
            for node in device.nodes():
                label = driver.node_label(node)
                attrs = node['attributes']
                if label or attrs.get('key') or attrs.get('clickable') == 'true':
                    print(label, attrs.get('type'), attrs.get('bounds'), attrs.get('key'), attrs.get('focused'))
            return
        if args.phase == 'calm':
            if not args.keep_app:
                device.restart()
            device.wait('整理本周项目计划')
            device.capture('today-calm')
            device.tap('整理本周项目计划')
            checks['editorSave'] = device.bounds(device.wait('保存任务'))
            checks['checklist'] = device.bounds(device.wait('待办'))
            checks['schedule'] = device.bounds(device.wait('安排与提醒'))
            assert checks['editorSave'][1] > checks['schedule'][1] > checks['checklist'][1]
            device.capture('editor-calm')
            device.back()
            device.tap('矩阵')
            checks['matrix'] = device.matrix_boxes()
            assert checks['matrix'][1][0] > checks['matrix'][0][0]
            device.capture('matrix-calm')
            device.tap('日历')
            device.tap('qh-calendar-menu')
            checks['menu'] = device.bounds(device.wait('qh-calendar-menu-display'))
            device.tap('qh-calendar-menu-display')
            device.wait('qh-calendar-menu-back')
            device.back()
            device.wait('qh-calendar-menu-display')
            device.back()
            checks['subMenuBack'] = device.lookup('qh-calendar-menu-display') is None
            trigger = device.wait('qh-calendar-menu')
            checks['menuFocusReturned'] = trigger['attributes'].get('focused') == 'true'
            assert checks['subMenuBack'] and checks['menuFocusReturned']
            device.capture('calendar-calm')
        elif args.phase == 'cards':
            device.tap('矩阵')
            checks['matrix'] = device.matrix_boxes()
            device.capture('matrix-calm-flat-cards')
            device.open_drawer()
            driver.click_node(device.scroll_to('产品发布'))
            device.tap('看板')
            device.wait('移动列')
            device.capture('board-calm-flat-cards')
            device.tap('日历')
            device.tap('qh-calendar-menu')
            device.tap('qh-calendar-menu-display')
            device.tap('qh-calendar-menu-year')
            checks['months'] = [device.bounds(device.wait(f'{month}月')) for month in [1, 2, 3, 4]]
            assert checks['months'][0][1] == checks['months'][2][1] < checks['months'][3][1]
            device.capture('year-calm-flat-cards')
        elif args.phase == 'compact':
            if not args.keep_app:
                device.restart()
                device.tap('矩阵')
                checks['matrixBeforeApply'] = device.matrix_boxes()
                device.open_settings()
                device.open_appearance()
                device.tap('紧凑布局')
                device.capture('appearance-compact-draft')
                device.tap('应用')
                device.wait('外观')
                device.back()
            checks['retainedMatrix'] = device.matrix_boxes(stacked=True)
            assert checks['retainedMatrix'][0][0] == checks['retainedMatrix'][1][0]
            device.tap('任务')
            device.tap('整理本周项目计划')
            checks['editorSave'] = device.bounds(device.wait('保存任务'))
            checks['checklist'] = device.bounds(device.wait('待办'))
            checks['schedule'] = device.bounds(device.wait('安排与提醒'))
            assert checks['editorSave'][1] < checks['schedule'][1] < checks['checklist'][1]
            device.capture('editor-compact')
            device.back()
            device.tap('矩阵')
            checks['matrix'] = device.matrix_boxes(stacked=True)
            assert checks['matrix'][0][0] == checks['matrix'][1][0] and checks['matrix'][0][1] < checks['matrix'][1][1]
            device.capture('matrix-compact')
            checks['lastQuadrantReachable'] = device.bounds(device.scroll_to('稍后再看'))
            device.tap('日历')
            device.tap('qh-calendar-menu')
            checks['menu'] = device.bounds(device.wait('qh-calendar-menu-display'))
            device.capture('calendar-compact-menu')
            device.tap('qh-calendar-menu-display')
            device.wait('qh-calendar-menu-back')
            device.back()
            device.wait('qh-calendar-menu-display')
            device.back()
            checks['subMenuBack'] = device.lookup('qh-calendar-menu-display') is None
            checks['menuFocusReturned'] = device.wait('qh-calendar-menu')['attributes'].get('focused') == 'true'
            assert checks['subMenuBack'] and checks['menuFocusReturned']
    except (AssertionError, RuntimeError, KeyError, ValueError) as error:
        result['failure'] = str(error)
        raise
    finally:
        if args.phase != 'inspect':
            (OUTPUT / f'{args.phase}.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n',
                                                       encoding='utf-8')
            print(json.dumps(result, ensure_ascii=False), flush=True)


if __name__ == '__main__':
    main()
