#!/usr/bin/env python3
"""Validate deep search result return using the actual Harmony drawer and task page."""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import re
import time

PREFIX = 'qh-search-return-qa-'
QUERY = 'QhReturnProbe'
PROJECT_ID = PREFIX + 'collection'
PROJECT = QUERY + ' Collection'
TAG_ID = PREFIX + 'tag'
TAG = QUERY + ' Tag'
INPUT = 'qh-inline-search-input'
VIEWPORT = 'task-search-results-viewport'
TASK_COUNT = 36


def save(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def sql(forms, device, out, mark, statements, expected):
    source = out / (mark + '.sql')
    source.write_text('.bail on\n' + '\n'.join(statements) + '\n', encoding='utf-8')
    remote = '/data/local/tmp/qh-search-return-qa.sql'
    device.driver.hdc('file', 'send', str(source), remote)
    result = device.driver.hdc('shell', f'cat {remote} | sqlite3 {forms.DB}', check=False)
    (out / (mark + '-sql-proof.txt')).write_text(result.stdout + result.stderr, encoding='utf-8')

    def clean(text):
        return [line for line in text.splitlines() if line.strip() and not line.lstrip().startswith('cost:')]

    assert result.returncode == 0 and not clean(result.stderr) and clean(result.stdout) == expected, (
        result.stdout + result.stderr
    )


def seed(forms, device, out):
    timestamp = 1795737600000
    statements = ['BEGIN IMMEDIATE;',
                  f"INSERT OR IGNORE INTO projects(id,name,updated_at) VALUES('{PROJECT_ID}','{PROJECT}',{timestamp});",
                  f"INSERT OR IGNORE INTO tags(id,name,project_id,updated_at) VALUES('{TAG_ID}','{TAG}','{PROJECT_ID}',{timestamp});"]
    for index in range(TASK_COUNT):
        task_id = f'{PREFIX}{index:02}'
        assert task_id.startswith(PREFIX)
        title = f'{QUERY} Task {index:02}'
        tags = json.dumps([TAG_ID]) if index == 0 else '[]'
        statements.append(f"""
INSERT INTO tasks (id,title,project_id,tag_ids_json,updated_at,dirty)
 VALUES('{task_id}','{title}','{PROJECT_ID}','{tags}',{timestamp-index},0)
 ON CONFLICT(id) DO UPDATE SET title=excluded.title, project_id=excluded.project_id,
 tag_ids_json=excluded.tag_ids_json, updated_at=excluded.updated_at,
 completed=0, dirty=0, deleted=0;""")
    statements.extend(['COMMIT;',
                       f"SELECT count(*) FROM tasks WHERE project_id='{PROJECT_ID}' AND id LIKE '{PREFIX}%' AND deleted=0;",
                       f"SELECT id FROM tags WHERE id='{TAG_ID}' AND project_id='{PROJECT_ID}';"])
    sql(forms, device, out, 'search-return-fixture', statements, [str(TASK_COUNT), TAG_ID])


def walk(forms, device, out):
    w = forms.Walk(device, out)
    observations = {}

    def field_text():
        field = w.find(w.cached_rows, (INPUT,))
        return w.labels(field) if field else []

    def open_search():
        w.tap('qh-task-search')
        w.tap('全部清单')
        w.tap(INPUT)
        if any(row.get('id') == 'Paf.Permission.button_confirm' for row in w.refresh()):
            w.tap('Paf.Permission.button_confirm')
            w.wait(INPUT)
            w.tap(INPUT)
        w.device.input('text', QUERY)
        for _ in range(4):
            w.refresh()
            if QUERY in field_text():
                break
            time.sleep(.2)
        else:
            raise AssertionError('search did not report the typed query')
        if any('inputmethod' in child.get('attributes', {}).get('bundleName', '')
               for child in w.tree.get('children', [])):
            w.back()
            w.wait(INPUT)
            w.refresh()
            assert QUERY in field_text(), 'IME back must preserve the query before geometry snapshots'

    def target_row(label, interactive=False):
        rows = w.refresh()
        bounds = w.find(rows, (VIEWPORT,))
        assert bounds, 'current build has no search result viewport'
        viewport = w.box(bounds)
        prefix = bounds['hierarchy'] + ','
        candidates = [row for row in rows if row.get('hierarchy', '').startswith(prefix)]
        if interactive:
            candidates = [row for row in candidates if row.get('clickable') == 'true']
        if interactive:
            found = next((
                row for row in candidates
                if any(value == label or value.startswith(label + ', ') for value in w.labels(row))
            ), None)
        else:
            found = w.find(candidates, (label,))
        if found:
            box = w.box(found)
            if viewport[1] <= box[1] < box[3] <= viewport[3]:
                return found, [box[0], box[1] - viewport[1], box[2], box[3] - viewport[1]]
        return None, None

    def scroll_to_result(label, interactive=False):
        for _ in range(20):
            found, relative = target_row(label, interactive)
            if found:
                return found, relative
            rect = w.box(w.wait(VIEWPORT))
            x = (rect[0] + rect[2]) // 2
            height = rect[3] - rect[1]
            w.device.input('swipe', x, rect[1] + int(height * .84), x, rect[1] + int(height * .25), 550)
        raise AssertionError(f'cannot reach deep search result: {label}')

    def record(mark, label, locate=False, interactive=False):
        found, location = (
            scroll_to_result(label, interactive) if locate else target_row(label, interactive)
        )
        assert found and QUERY in field_text(), f'{mark}: {label} or its query left the viewport'
        save(out / (mark + '.json'), w.tree)
        observations[mark] = {'query': QUERY, 'row': label, 'relativeBounds': location}
        save(out / 'observations.json', observations)
        return found, location

    def select_result(label, step):
        item, position = record('before-' + step, label, locate=True, interactive=True)
        w.press(item)
        w.wait('qh-task-back-to-search')
        w.checkpoint('destination-' + step, PROJECT)
        return position

    def assert_return(label, position, mark):
        w.wait(INPUT)
        _, actual = record(mark, label, interactive=True)
        assert abs(actual[1] - position[1]) <= 24, (mark, position, actual)

    try:
        w.drawer('今天')
        open_search()
        old = select_result(PROJECT, 'list')
        w.tap('qh-task-back-to-search')
        assert_return(PROJECT, old, 'return-list-position')

        old = select_result('#' + TAG, 'tag')
        w.tap('qh-task-back-to-search')
        assert_return('#' + TAG, old, 'return-tag-position')

        # A task write triggers the normal repository reload while the tag target expires.
        select_result('#' + TAG, 'expired-tag')
        sql(forms, device, out, 'expire-tag', [
            f"DELETE FROM tags WHERE id='{TAG_ID}' AND project_id='{PROJECT_ID}';",
            f"SELECT count(*) FROM tags WHERE id='{TAG_ID}';",
        ], ['0'])
        task_title = w.wait(f'{QUERY} Task 00')
        x1, y1, _x2, y2 = w.box(task_title)
        w.point(x1 - 100, (y1 + y2) // 2)
        for _ in range(20):
            time.sleep(.25)
            w.refresh()
            if QUERY in field_text() and w.find(w.cached_rows, ('qh-inline-search-overlay',)):
                break
        else:
            raise AssertionError('expired target did not complete the return to search')
        assert QUERY in field_text(), 'expired target must return to the same query'
        for _ in range(4):
            w.refresh()
            if not w.find(w.cached_rows, ('#' + TAG,)):
                break
            time.sleep(.2)
        else:
            raise AssertionError('retained search still lists the expired tag after the source reload')
        w.checkpoint('expired-tag-returned-to-search', INPUT)

        w.tap('qh-task-search')
        w.refresh()
        w.absent(INPUT)
        open_search()
        w.wait(f'{QUERY} Task 01')
        _, first = record('new-search-starts-at-top', f'{QUERY} Task 01')
        assert first[1] < 150, first
    except Exception:
        save(out / 'last-tree.json', w.tree)
        raise
    return observations


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--target', required=True)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--harmony-root', type=Path, default=Path(__file__).resolve().parents[2])
    args = parser.parse_args()
    if not re.fullmatch(r'127\.0\.0\.1:[0-9]+', args.target):
        parser.error('only a dedicated loopback emulator is allowed')
    os.environ['QH_HDC_TARGET'] = args.target
    args.out.mkdir(parents=True, exist_ok=False)
    source = args.harmony_root / 'harmony/scripts/verify-action-forms.py'
    spec = importlib.util.spec_from_file_location('forms', source)
    forms = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(forms)
    tools = forms.load_tools()
    device = tools.AppearanceDevice(tools.load_driver())
    try:
        targets = device.driver.run([device.driver.HDC, 'list', 'targets']).stdout.splitlines()
        assert args.target in [line.strip() for line in targets], 'dedicated target is not connected'
        installed = device.driver.hdc('shell', 'bm', 'dump', '-n', 'com.qinghui.tasks').stdout
        (args.out / 'installed-build.txt').write_text(installed, encoding='utf-8')
        device.restart()
        seed(forms, device, args.out)
        device.restart()
        observations = walk(forms, device, args.out)
    except Exception as error:
        save(args.out / 'failure.json', {'target': args.target, 'error': str(error)})
        raise
    save(args.out / 'result.json', {'target': args.target, 'passed': True, 'observations': observations})


if __name__ == '__main__':
    main()
