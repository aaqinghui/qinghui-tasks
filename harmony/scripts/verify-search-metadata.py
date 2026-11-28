#!/usr/bin/env python3
"""Verify metadata-only task search using an isolated app and existing Walk helpers."""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import re
import time

HERE = Path(__file__).resolve().parent
FIXTURE = json.loads((HERE / 'search-fixture.json').read_text(encoding='utf-8'))
PREFIX = 'qh-search-meta-qa-'
EMPTY = '全部清单中没有匹配的任务、清单或标签。'


def save_json(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def sql_value(value):
    if isinstance(value, int):
        return str(value)
    return "'" + value.replace("'", "''") + "'"


def seed(forms, device, out, check_order):
    project, tag, task, column = (FIXTURE[key] for key in ('project', 'tag', 'task', 'boardColumn'))
    ordering = FIXTURE['ordering']
    ids = [project['id'], tag['id'], task['id'], column['id'], *[row['id'] for row in ordering['rows']]]
    assert all(identifier.startswith(PREFIX) for identifier in ids)
    now = int(time.time() * 1000)
    compact = lambda data: json.dumps(data, ensure_ascii=False, separators=(',', ':'))
    statements = ['.bail on', 'BEGIN IMMEDIATE;']

    def upsert(table, fields, values, key):
        encoded = ','.join(map(sql_value, values))
        updates = ','.join(f'{field}=excluded.{field}' for field in fields if field not in key)
        statements.append(f'INSERT INTO {table}({",".join(fields)}) VALUES({encoded}) '
                          f'ON CONFLICT({",".join(key)}) DO UPDATE SET {updates};')

    upsert('projects', ('id', 'name', 'archived', 'updated_at'), (project['id'], project['name'], 0, now), ('id',))
    upsert('tags', ('id', 'project_id', 'name', 'updated_at'), (tag['id'], project['id'], tag['name'], now), ('id',))
    upsert('organizer_entities',
           ('kind', 'id', 'data_json', 'version', 'modified_at', 'mutation_id', 'flight_json', 'remote_json', 'error_text'),
           ('boardColumns', project['id'], compact({'columns': [column]}), 1, now, '', '', '', ''),
           ('kind', 'id'))
    upsert('tasks',
           ('id', 'title', 'note', 'project_id', 'url', 'checklist_json', 'tag_ids_json', 'kanban_status',
            'schedule_date', 'completed', 'updated_at', 'dirty', 'deleted'),
           (task['id'], task['title'], '', project['id'], task['url'], compact(task['checklistItems']),
            compact([tag['id']]), column['id'], '', 0, now, 0, 0), ('id',))
    if check_order:
        for row in ordering['rows']:
            upsert('tasks',
                   ('id', 'title', 'note', 'project_id', 'schedule_date', 'completed', 'updated_at', 'dirty', 'deleted'),
                   (row['id'], row['title'], ordering['query'], project['id'], row['scheduleDate'],
                    int(row['completed']), row['updatedAt'], 0, 0), ('id',))

    statements.extend([
        'COMMIT;',
        'SELECT p.name,t.title,t.url,t.checklist_json,tag.name,t.kanban_status,o.data_json '
        'FROM tasks t JOIN projects p ON p.id=t.project_id '
        'JOIN tags tag ON tag.project_id=p.id AND tag.id=' + sql_value(tag['id']) + ' '
        "JOIN organizer_entities o ON o.id=p.id AND o.kind='boardColumns' "
        'WHERE t.id=' + sql_value(task['id']) + ' AND t.deleted=0;'
    ])
    local = out / 'synthetic-search-fixture.sql'
    local.write_text('\n'.join(statements) + '\n', encoding='utf-8')
    remote = '/data/local/tmp/qh-search-meta-qa-fixture.sql'
    device.driver.hdc('file', 'send', str(local), remote)
    result = device.driver.hdc('shell', f'cat {remote} | sqlite3 {forms.DB}', check=False)
    (out / 'sql-proof.txt').write_text(result.stdout + result.stderr, encoding='utf-8')

    def rows(stream):
        return [line for line in stream.splitlines() if line.strip() and not line.lstrip().startswith('cost:')]

    expected = '|'.join([project['name'], task['title'], task['url'], compact(task['checklistItems']),
                         tag['name'], column['id'], compact({'columns': [column]})])
    assert result.returncode == 0 and not rows(result.stderr) and rows(result.stdout) == [expected], (
        result.stdout + result.stderr
    )


def walk_queries(w, expectation, check_order):
    input_key = 'qh-inline-search-input'
    search_button = 'qh-task-search'
    title = FIXTURE['task']['title']
    w.tap('main-tab-tasks')

    def open_query(query):
        w.tap(search_button)
        w.tap('全部清单')
        w.tap(input_key)
        w.device.input('text', query)
        for _ in range(4):
            w.refresh()
            field = w.find(w.cached_rows, (input_key,))
            if field and query in w.labels(field):
                return
            time.sleep(.2)
        raise AssertionError(f'{query}: search field did not report the entered query')

    def bounds(row):
        return list(w.box(row)) if row else None

    observations = {}
    for field, query in FIXTURE['queries'].items():
        open_query(query)
        if expectation == 'hit':
            w.wait(title)
        else:
            w.wait('#' + FIXTURE['tag']['name'] if field == 'tag' else EMPTY)
        rows = w.refresh()
        node = w.find(rows, (title,))
        field_node = w.find(rows, (input_key,))
        snapshot = f'{field}-results.json'
        save_json(w.out / snapshot, w.tree)
        observations[field] = {
            'query': query, 'queryBounds': bounds(field_node), 'queryText': w.labels(field_node) if field_node else [],
            'taskTitle': title, 'taskBounds': bounds(node), 'taskText': w.labels(node) if node else [],
            'found': node is not None, 'artifact': snapshot
        }
        save_json(w.out / 'observations.json', observations)
        assert (node is not None) == (expectation == 'hit'), (field, observations[field])
        w.tap(search_button)
        w.refresh()
        w.absent(input_key)
    if check_order:
        ordering = FIXTURE['ordering']
        open_query(ordering['query'])
        for title in ordering['expectedTitles']:
            w.wait(title)
        rows = w.refresh()
        positions = [bounds(w.find(rows, (title,))) for title in ordering['expectedTitles']]
        save_json(w.out / 'ordering-results.json', w.tree)
        observations['ordering'] = {'query': ordering['query'], 'titles': ordering['expectedTitles'],
                                    'bounds': positions, 'artifact': 'ordering-results.json'}
        save_json(w.out / 'observations.json', observations)
        assert all(positions) and all(a[1] < b[1] for a, b in zip(positions, positions[1:])), positions
        w.tap(search_button)
    return observations


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--target', required=True, help='Exclusive local synthetic emulator')
    parser.add_argument('--expect', required=True, choices=('hit', 'miss'))
    parser.add_argument('--out', type=Path, required=True, help='New directory for actual device evidence')
    parser.add_argument('--harmony-root', type=Path, default=HERE.parents[1])
    parser.add_argument('--check-order', action='store_true')
    args = parser.parse_args()
    if not re.fullmatch(r'127\.0\.0\.1:[0-9]+', args.target):
        parser.error('only a dedicated loopback emulator is supported')
    if args.check_order and args.expect != 'hit':
        parser.error('--check-order requires --expect hit')
    os.environ['QH_HDC_TARGET'] = args.target
    args.out.mkdir(parents=True, exist_ok=False)
    source = args.harmony_root / 'harmony/scripts/verify-action-forms.py'
    spec = importlib.util.spec_from_file_location('qh_action_forms', source)
    forms = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(forms)
    helper = forms.load_tools()
    device = helper.AppearanceDevice(helper.load_driver())
    w = forms.Walk(device, args.out)
    try:
        targets = device.driver.run([device.driver.HDC, 'list', 'targets']).stdout.splitlines()
        assert args.target in [line.strip() for line in targets], 'target is not connected'
        metadata = device.driver.hdc('shell', 'bm', 'dump', '-n', 'com.qinghui.tasks').stdout
        (args.out / 'installed-build.txt').write_text(metadata, encoding='utf-8')
        device.restart()
        seed(forms, device, args.out, args.check_order)
        device.restart()
        observations = walk_queries(w, args.expect, args.check_order)
    except Exception as error:
        save_json(args.out / 'failure.json', {'target': args.target, 'error': str(error), 'lastTree': w.tree})
        raise
    save_json(args.out / 'result.json', {'target': args.target, 'fixture': FIXTURE['fixture'], 'expect': args.expect,
                                       'passed': True, 'observations': observations})


if __name__ == '__main__':
    main()
