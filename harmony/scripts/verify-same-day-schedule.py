#!/usr/bin/env python3
"""Capture same-day schedule linkage through the real Harmony task editor."""
import argparse
from datetime import date
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import time

HERE = Path(__file__).resolve().parent
FIXTURE = json.loads((HERE / 'same-day-schedule-fixture.json').read_text(encoding='utf-8'))


def load_forms(root):
    path = root / 'harmony/scripts/verify-action-forms.py'
    spec = importlib.util.spec_from_file_location('qh_action_forms', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def seed(forms, device, out):
    task = FIXTURE['task']
    project = FIXTURE['project']

    def sql_string(value):
        return "'" + value.replace("'", "''") + "'"

    now = int(time.time() * 1000)
    task_values = ', '.join(sql_string(value) for value in (
        task['id'], task['title'], project['id'], task['startDate'], task['startTime'], task['endDate'], task['endTime']
    ))
    script = out / 'fixture.sql'
    script.write_text(f""".bail on
BEGIN IMMEDIATE;
INSERT OR IGNORE INTO projects(id,name,updated_at)
 VALUES({sql_string(project['id'])},{sql_string(project['name'])},{now});
INSERT INTO tasks(id,title,project_id,schedule_date,schedule_time,end_date,end_time,updated_at,dirty)
 VALUES({task_values},{now},0)
 ON CONFLICT(id) DO UPDATE SET title=excluded.title, project_id=excluded.project_id,
 schedule_date=excluded.schedule_date, schedule_time=excluded.schedule_time, end_date=excluded.end_date,
 end_time=excluded.end_time, updated_at=excluded.updated_at, dirty=0, deleted=0, completed=0;
COMMIT;
""", encoding='utf-8')
    remote = '/data/local/tmp/qh-parity-same-day.sql'
    device.driver.hdc('file', 'send', script, remote)
    result = device.driver.hdc('shell', f'cat {remote} | sqlite3 {forms.DB}')
    merged = result.stdout + result.stderr
    assert 'error' not in merged.lower(), merged
    verify = ('SELECT (SELECT COUNT(*) FROM projects WHERE id=' + sql_string(project['id']) +
              '), (SELECT COUNT(*) FROM tasks WHERE id=' + sql_string(task['id']) + ');')
    checked = device.driver.hdc('shell', f'sqlite3 -readonly {forms.DB} "{verify}"')
    assert '1|1' in checked.stdout.splitlines(), checked.stdout + checked.stderr


def run(w):
    task = FIXTURE['task']
    original = task['startDate']
    earlier = FIXTURE['earlier']
    observations = {}

    def record(phase, result, marker):
        w.checkpoint(phase, marker)
        observations[phase] = {'value': result, 'artifact': phase + '.json'}

    def clickable_with_text(rows, label, value):
        labels = [row for row in rows if label in w.labels(row)]
        values = [row for row in rows if value in w.labels(row)]
        for candidate in rows:
            prefix = candidate.get('hierarchy', '')
            if not prefix or candidate.get('clickable') != 'true':
                continue
            inside = prefix + ','
            if any(row.get('hierarchy', '').startswith(inside) for row in labels) and any(
                    row.get('hierarchy', '').startswith(inside) for row in values):
                return candidate
        return None

    def assert_range(expected):
        rows = w.refresh()
        raw = date.fromisoformat(expected)
        day = '一二三四五六日'[raw.weekday()]
        display = f'{raw.month}月{raw.day}日, 周{day}'
        start = w.find(rows, ('日期，' + expected,)) or clickable_with_text(rows, '日期', display)
        end = w.find(rows, ('结束日期，' + expected,)) or clickable_with_text(rows, '结束日期', expected)
        clock = task['startTime'] + ' - ' + task['endTime']
        assert start and end and w.find(rows, (clock,)), f'range rows must coexist for {expected}'
        marker = '结束日期，' + expected if w.find(rows, ('结束日期，' + expected,)) else '结束日期'
        return start, end, marker

    def assert_picker_selection(rows, expected):
        name = f'date-picker-day-{expected}'
        cell = w.find(rows, (name,))
        if cell is not None:
            assert cell.get('selected') in (True, 'true'), f'date picker did not select {expected}'
        else:
            assert w.find(rows, (expected,)), f'previous date picker did not display {expected}'

    w.drawer(FIXTURE['project']['name'])
    w.tap(task['title'])
    trigger = 'editor-schedule-trigger'
    w.tap(trigger)
    start, _, marker = assert_range(original)
    record('source', f'{original}..{original}', marker)
    w.press(start)
    w.wait('完成')
    record('firstFrame', '开始日期选择器', '开始日期')

    day = date.fromisoformat(earlier)
    w.tap(f'date-picker-day-{earlier}', f'{day.year}年{day.month}月{day.day}日', str(day.day))
    assert_picker_selection(w.refresh(), earlier)
    w.tap('完成')
    _, end, marker = assert_range(earlier)
    record('applied', f'{earlier}..{earlier}', marker)
    w.absent('开始日期')

    w.press(end)
    w.checkpoint('end-picker-open', '取消')
    cancel = w.wait('取消')
    prefix = cancel['hierarchy'].rsplit(',', 3)[0] + ','
    picker = [row for row in w.cached_rows if row.get('hierarchy', '').startswith(prefix)]
    assert_picker_selection(picker, earlier)
    assert w.find(picker, ('完成',)), 'end-date child is not the active picker'
    w.back()
    record('endPickerBack', '只关闭结束日期选择器', assert_range(earlier)[2])
    w.absent('取消')
    w.back()
    record('editorBack', '返回任务编辑', trigger)
    w.absent('时间段')
    w.tap(trigger)
    record('returned', f'取消后重新打开仍为{original}..{original}', assert_range(original)[2])
    return observations


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--harmony-root', type=Path, default=HERE.parents[1])
    parser.add_argument('--target', required=True, help='Exclusive independent emulator from hdc list targets')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--commit', required=True, help='Commit used to build the installed HAP')
    parser.add_argument('--hap', type=Path, required=True, help='Exact signed HAP installed on the target')
    args = parser.parse_args()
    if not re.fullmatch(r'127\.0\.0\.1:[0-9]+', args.target):
        parser.error('target must be an independent localhost emulator')
    if not re.fullmatch(r'[0-9a-f]{7,40}', args.commit):
        parser.error('commit must be a Git revision')
    digest = hashlib.sha256(args.hap.read_bytes()).hexdigest()
    args.out.mkdir(parents=True, exist_ok=False)
    os.environ['QH_HDC_TARGET'] = args.target
    forms = load_forms(args.harmony_root.resolve())
    helper = forms.load_tools()
    device = helper.AppearanceDevice(helper.load_driver())
    w = forms.Walk(device, args.out)
    try:
        targets = device.driver.run([device.driver.HDC, 'list', 'targets']).stdout.splitlines()
        assert args.target in [line.strip() for line in targets], 'selected target is not connected'
        metadata = device.driver.hdc('shell', 'bm', 'dump', '-n', 'com.qinghui.tasks').stdout
        bundle, _ = json.JSONDecoder().raw_decode(metadata[metadata.index('{'):])
        app = bundle if bundle.get('versionName') else bundle.get('applicationInfo', bundle)
        assert app.get('versionName') and app.get('versionCode'), 'installed build metadata is unavailable'
        device.restart()
        seed(forms, device, args.out)
        device.restart()
        observations = run(w)
    except Exception as error:
        (args.out / 'failure.json').write_text(json.dumps({
            'target': args.target, 'error': str(error), 'checkpoints': w.steps,
            'lastTree': w.tree
        }, ensure_ascii=False, indent=2), encoding='utf-8')
        raise
    report = {
        'scene': 'date', 'platform': 'harmony', 'commit': args.commit,
        'build': f"{app['versionName']} ({app['versionCode']}) HAP SHA-256 {digest}",
        'device': args.target, 'fixture': FIXTURE['fixture'],
        'layoutViewport': list(w.viewport(w.cached_rows)), 'observations': observations,
    }
    (args.out / 'report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    print(args.out / 'report.json')


if __name__ == '__main__':
    main()
