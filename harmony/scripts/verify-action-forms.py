#!/usr/bin/env python3
"""Verify production form routes on an explicitly selected, isolated Harmony device."""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import re
import sys
import time

SCRIPTS = Path(__file__).resolve().parent
DB = '/data/app/el2/100/database/com.qinghui.tasks/entry/rdb/qinghui_tasks.db'
PROJECT = '验收动作清单'
TASK = '验收排期任务'
TRASH = '验收已失效清单任务'
COMPLETED = '验收已完成任务'
TEMPLATE = '验收动作模板'


LIST_FIXTURES = (
    ('qh-list-qa-project-a', '清单切换验收 A', 'qh-list-qa-task-a', '清单 A 唯一待办'),
    ('qh-list-qa-project-b', '清单切换验收 B', 'qh-list-qa-task-b', '清单 B 唯一待办'),
)


def load_tools():
    spec = importlib.util.spec_from_file_location('appearance_verifier', SCRIPTS / 'verify-appearance-device.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def seed(device, out):
    # The reserved ids are local fixtures. All other rows remain as they were.
    now = int(time.time() * 1000)
    data = json.dumps({'name': TEMPLATE, 'items': [{'key': 'first', 'title': TASK}]}, ensure_ascii=False)
    sql = f""".bail on
BEGIN IMMEDIATE;
INSERT OR IGNORE INTO projects(id,name,updated_at) VALUES('qh-form-qa-project','{PROJECT}',{now});
INSERT OR IGNORE INTO tasks(id,title,note,project_id,updated_at,dirty)
 VALUES('qh-form-qa-task','{TASK}','验收任务描述','qh-form-qa-project',{now},0);
INSERT OR IGNORE INTO tasks(id,title,project_id,updated_at,completed,completed_at,dirty)
 VALUES('qh-form-qa-completed','{COMPLETED}','qh-form-qa-project',{now},1,{now},0);
INSERT OR IGNORE INTO tasks(id,title,project_id,updated_at,deleted,deleted_at,dirty)
 VALUES('qh-form-qa-trash','{TRASH}','qh-form-qa-missing-project',{now},1,{now},0);
INSERT OR IGNORE INTO organizer_entities
 (kind,id,data_json,version,modified_at,mutation_id,flight_json,remote_json,error_text)
 VALUES('listTemplate','qh-form-qa-template','{data}',1,{now},'','','','');
COMMIT;
"""
    local = out / 'synthetic-fixture.sql'
    local.write_text(sql)
    remote = '/data/local/tmp/qh-action-forms-fixture.sql'
    device.driver.hdc('file', 'send', str(local), remote)
    result = device.driver.hdc('shell', f'cat {remote} | sqlite3 {DB}')
    if 'error' in (result.stdout + result.stderr).lower():
        raise AssertionError(result.stdout + result.stderr)
    count = device.driver.hdc('shell', f'''sqlite3 {DB} "SELECT count(*) FROM tasks WHERE id LIKE 'qh-form-qa-%';"''')
    if '3' not in count.stdout.splitlines():
        raise AssertionError('synthetic fixture is missing')


def seed_list_isolation(device, out):
    now = int(time.time() * 1000)
    statements = ['.bail on', 'BEGIN IMMEDIATE;']
    expected = []
    for project_id, project, task_id, task in LIST_FIXTURES:
        statements.append(f"""
INSERT INTO projects(id,name,archived,updated_at) VALUES('{project_id}','{project}',0,{now})
 ON CONFLICT(id) DO UPDATE SET name=excluded.name, archived=0, updated_at=excluded.updated_at;
INSERT INTO tasks(id,title,project_id,schedule_date,updated_at,dirty)
 VALUES('{task_id}','{task}','{project_id}','',{now},0)
 ON CONFLICT(id) DO UPDATE SET title=excluded.title, project_id=excluded.project_id,
 schedule_date='', schedule_time='', end_date='', end_time='', repeat_json='',
 completed=0, deleted=0, updated_at=excluded.updated_at, dirty=0;
""")
        expected.append(f'{project_id}|{project}|{task_id}|{task}||0|0')
    statements.extend([
        'COMMIT;',
        'SELECT p.id,p.name,t.id,t.title,t.schedule_date,t.completed,t.deleted FROM projects p'
        " JOIN tasks t ON t.project_id=p.id WHERE p.id IN ('qh-list-qa-project-a','qh-list-qa-project-b')"
        ' ORDER BY p.id,t.id;'
    ])
    local = out / 'list-isolation-fixture.sql'
    local.write_text('\n'.join(statements) + '\n', encoding='utf-8')
    remote = '/data/local/tmp/qh-list-isolation-fixture.sql'
    device.driver.hdc('file', 'send', str(local), remote)
    result = device.driver.hdc('shell', f'cat {remote} | sqlite3 {DB}', check=False)
    (out / 'list-isolation-sql-proof.txt').write_text(result.stdout + result.stderr, encoding='utf-8')
    def sqlite_rows(stream):
        return [line for line in stream.splitlines() if line.strip() and not line.lstrip().startswith('cost:')]

    assert result.returncode == 0 and not sqlite_rows(result.stderr) and sqlite_rows(result.stdout) == expected, (
        result.stdout + result.stderr
    )


class Walk:
    def __init__(self, device, out):
        self.device = device
        self.out = out
        self.steps = []
        self.tree = {}
        self.cached_rows = []

    def refresh(self):
        self.tree = self.device.tree()
        nodes = list(self.device.driver.all_nodes(self.tree))
        self.cached_rows = [n['attributes'] for n in nodes if 'attributes' in n and n['attributes'].get('visible') != 'false']
        return self.cached_rows

    def labels(self, node):
        return [node.get(k, '') for k in ('id', 'key', 'text', 'originalText', 'description', 'hint', 'accessibilityText')]

    def box(self, node):
        return tuple(map(int, re.findall(r'-?\d+', node['bounds'])))

    def find(self, rows, names):
        for name in names:
            for row in rows:
                if name in self.labels(row):
                    x1, y1, x2, y2 = self.box(row)
                    if x2 > x1 and y2 > y1:
                        return row
        return None

    def wait(self, *names):
        if found := self.find(self.cached_rows, names):
            return found
        for _ in range(3):
            found = self.find(self.refresh(), names)
            if found:
                return found
            time.sleep(.25)
        raise AssertionError('missing visible control: ' + ' / '.join(names))

    def checkpoint(self, mark, *names):
        self.wait(*names)
        (self.out / (mark + '.json')).write_text(json.dumps(self.tree, ensure_ascii=False))
        self.steps.append(mark)

    def dialog(self, mark, *names, confirmation=False):
        anchor = self.wait(*names)
        rows = self.cached_rows
        panels = [n for n in rows if 'qh-dialog-panel' in self.labels(n)]
        width, height = self.viewport(rows)
        if not panels and confirmation:
            hierarchy = anchor.get('hierarchy', '')
            for row in rows:
                parent = row.get('hierarchy', '')
                if (not parent or not hierarchy.startswith(parent + ',') or row.get('type') != 'Column'
                        or row.get('backgroundColor') in ('', '#00000000', None)):
                    continue
                x1, y1, x2, y2 = self.box(row)
                if 0 < x1 < x2 < width and 0 < y1 < y2 < height:
                    if abs(x1 - (width - x2)) <= max(5, width * .03):
                        panels.append(row)
        if len(panels) != 1:
            raise AssertionError(f'{mark}: expected 1 centered panel; found {len(panels)}')
        x1, _, x2, _ = self.box(panels[0])
        if x1 < 1 or x2 >= width or abs(x1 - (width - x2)) > max(5, width * .03):
            raise AssertionError(f'{mark}: panel {self.box(panels[0])} does not center in width {width}')
        (self.out / (mark + '.json')).write_text(json.dumps(self.tree, ensure_ascii=False))
        self.steps.append(mark)

    def absent(self, label):
        rows = [node['attributes'] for node in self.device.driver.all_nodes(self.tree) if 'attributes' in node]
        if self.find(rows, (label,)):
            raise AssertionError('control still present after return: ' + label)

    def point(self, x, y):
        self.cached_rows = []
        self.device.input('click', int(x), int(y))
        time.sleep(.35)

    def press(self, row, long=False):
        x1, y1, x2, y2 = self.box(row)
        self.cached_rows = []
        self.device.input('longClick' if long else 'click', (x1 + x2)//2, (y1 + y2)//2)
        time.sleep(.35)

    def tap(self, *names):
        self.press(self.wait(*names))

    def viewport(self, rows):
        _, _, width, height = self.box(self.tree['attributes'])
        return width, height

    def scroll_to(self, name, drawer=False):
        for _ in range(6):
            rows = self.refresh()
            if found := self.find(rows, (name,)):
                return found
            w, h = self.viewport(rows)
            x = int(w * (.30 if drawer else .48))
            self.device.input('swipe', x, int(h * .72), x, int(h * .38), 700)
            time.sleep(.4)
        raise AssertionError('not reachable: ' + name)

    def back(self):
        self.cached_rows = []
        self.device.back()

    def drawer(self, dest):
        self.tap('main-tab-tasks')
        rows = self.refresh()
        button = self.find(rows, ('打开清单导航',))
        if button:
            self.press(button)
        else:
            search = self.wait('qh-task-search')
            _, y1, _, y2 = self.box(search)
            self.point((y2 - y1) * .55, (y1 + y2)//2)
        self.press(self.scroll_to(dest, drawer=True))

    def adjacent(self, title, label):
        rows = self.refresh()
        anchor = self.find(rows, (title,))
        if not anchor:
            raise AssertionError('missing data row: ' + title)
        ax, ay, bx, by = self.box(anchor)
        y = (ay + by) / 2
        options = [n for n in rows if label in self.labels(n)]
        if not options:
            raise AssertionError('missing row action: ' + label)
        self.press(min(options, key=lambda n: abs(sum(self.box(n)[1::2]) / 2 - y)))


def settings(w):
    w.tap('main-tab-profile')
    w.tap('settings-home-true-sync', '同步与备份')
    w.dialog('sync-parent', '同步与备份', '保存并同步')
    w.tap('配置清辉服务器', '管理清辉服务器')
    w.dialog('sync-account', '清辉服务器')
    w.back()
    w.checkpoint('account-return', 'S3 兼容存储（可选）')
    w.press(w.scroll_to('S3 兼容存储'))
    w.dialog('sync-s3', 'S3 兼容存储同步')
    w.back()
    w.checkpoint('s3-return', '保存并同步')
    w.back()
    w.tap('settings-home-true-account')
    w.dialog('profile-account', '清辉服务器')
    w.back()
    w.checkpoint('account-source', 'settings-home-true-appearance')
    w.absent('qh-dialog-panel')
    w.tap('settings-home-true-appearance')
    w.press(w.scroll_to('页面与控件'))
    w.checkpoint('appearance-in-place', '外观')
    w.tap('预览草稿')
    w.checkpoint('appearance-preview', '草稿预览')
    w.back()
    w.checkpoint('appearance-return', '外观')
    w.back()
    w.drawer('设置')
    w.tap('settings-home-false-sync')
    w.dialog('drawer-settings-sync', '保存并同步')
    w.back()
    w.checkpoint('drawer-settings-return', 'settings-home-false-sync')
    w.absent('qh-dialog-panel')


def management(w):
    w.drawer('管理')
    w.tap('新建')
    w.dialog('manage-new', '新建清单')
    w.tap('取消')
    w.checkpoint('manage-create-cancel', '管理')
    w.absent('qh-dialog-panel')
    w.scroll_to(PROJECT)
    w.adjacent(PROJECT, '编辑')
    w.dialog('manage-edit', '编辑清单')
    w.tap('取消')
    w.checkpoint('manage-edit-cancel', '管理')
    w.absent('qh-dialog-panel')
    w.tap('标签')
    w.tap('新建')
    w.dialog('manage-tag', '新建标签')
    w.tap('取消')
    w.checkpoint('tag-return', '管理')


def search(w):
    w.tap('main-tab-tasks')
    w.tap('qh-task-search')
    w.checkpoint('search-source', 'qh-inline-search-input')
    for name in ('当前范围', '全部清单'):
        w.tap(name)
        rows = w.refresh()
        controls = [row for row in rows if row.get('clickable') == 'true']
        left = w.find(controls, ('当前范围',))
        right = w.find(controls, ('全部清单',))
        if not left or not right:
            # Accessibility grouping can put the label on a child of the target.
            left = w.find(rows, ('当前范围',))
            right = w.find(rows, ('全部清单',))
        if not left or not right:
            raise AssertionError('scope switching left the source page')
        if abs((w.box(left)[2]-w.box(left)[0]) - (w.box(right)[2]-w.box(right)[0])) > 3:
            raise AssertionError('search scopes have different hit widths')
    w.checkpoint('search-return-same-page', 'qh-inline-search-input')


def open_quick(w):
    rows = w.refresh()
    if fab := w.find(rows, ('新建任务',)):
        w.press(fab)
    else:
        bar = w.wait('main-tab-tasks')
        _, tab_top, _, tab_bottom = w.box(bar)
        width, _ = w.viewport(rows)
        size = tab_bottom - tab_top
        w.point(width - .65 * size, tab_top - .95 * size)


def schedule(w):
    w.drawer(PROJECT)
    w.tap(TASK)
    w.checkpoint('editor-open', TASK)
    w.tap('editor-schedule-trigger', '日期与时间')
    w.checkpoint('editor-schedule', '时间段')
    w.tap('时间段')
    w.back()
    w.checkpoint('editor-schedule-return', TASK)
    w.back()
    open_quick(w)
    w.checkpoint('quick-input', '准备做什么？')
    w.tap('quick-schedule-trigger', '设置日期和时间', '日期时间')
    w.checkpoint('quick-schedule', '时间段')
    w.back()
    w.checkpoint('quick-schedule-return', '准备做什么？')
    w.back()


def planning(w):
    w.drawer(PROJECT)
    w.tap('qh-task-menu')
    w.tap('保存为模板')
    w.dialog('save-template', '模板名称')
    w.tap('取消')
    w.tap('qh-task-menu')
    w.tap('清单模板')
    w.checkpoint('templates', TEMPLATE)
    w.adjacent(TEMPLATE, '套用')
    w.checkpoint('template-apply', '新清单名称')
    w.tap('取消')
    w.checkpoint('template-apply-return', TEMPLATE)
    w.back()
    w.tap('看板')
    w.tap('移到…')
    w.dialog('board-move', '取消')
    w.tap('取消')
    w.checkpoint('board-return', '看板')


def history(w):
    w.drawer('最近删除')
    w.scroll_to(TRASH)
    w.adjacent(TRASH, '恢复')
    w.checkpoint('trash-target', '选择恢复到的清单')
    w.tap('取消')
    w.checkpoint('trash-return', TRASH)
    w.absent('选择恢复到的清单')
    w.back()
    w.drawer('已完成')
    node = w.scroll_to(COMPLETED)
    w.press(node, long=True)
    w.checkpoint('archive-long', '编辑任务')
    w.tap('删除任务')
    w.checkpoint('archive-delete-confirm', '取消')
    w.tap('取消')
    w.checkpoint('archive-delete-cancel', COMPLETED)


def scrim(w, mark, panel, text, returns_to=None):
    def trace(event, detail):
        with (w.out / 'overlay-trace.jsonl').open('a') as f:
            pid = w.device.driver.hdc('shell', 'pidof', 'com.qinghui.tasks', check=False).stdout.strip()
            f.write(json.dumps({'time': time.time(), 'case': mark, 'event': event, 'pid': pid,
                                'detail': detail}, ensure_ascii=False) + '\n')
    trace('waiting', panel)
    marker = w.wait(text)
    candidates = [row for row in w.cached_rows if panel in w.labels(row)
                  and marker['hierarchy'].startswith(row['hierarchy'] + ',')]
    if not candidates:
        raise AssertionError('no active sheet contains ' + text)
    node = candidates[-1]
    x1, top, x2, _ = w.box(node)
    app = next(c['attributes'] for c in w.tree['children'] if c['attributes'].get('bundleName') == 'com.qinghui.tasks')
    app_top = w.box(app)[1]
    if top <= app_top + 4:
        raise AssertionError('sheet has no visible vertical scrim to probe')
    xy = [(x1 + x2)//2, (top + app_top)//2]
    trace('before-scrim', {'point': xy, 'panel': w.box(node), 'window': w.box(app)})
    (w.out / (mark + '-before.json')).write_text(json.dumps(w.tree, ensure_ascii=False))
    w.point(*xy)
    try:
        w.checkpoint(mark, returns_to or text)
        if returns_to:
            w.absent(text)
        else:
            w.wait(panel)
    finally:
        trace('after-scrim', text)


def overlays(w):
    w.drawer(PROJECT)
    w.tap('qh-task-menu')
    w.tap('qh-task-menu-filter', '筛选')
    scrim(w, 'task-filter-scrim', 'qh-sheet-panel', '筛选任务')
    w.back()
    w.checkpoint('task-filter-back', 'qh-task-menu')
    w.absent('qh-sheet-panel')
    w.tap('qh-task-menu')
    w.tap('qh-task-menu-sort', '排序方式')
    w.checkpoint('sort-five-choices', '手动排序')
    rows = [node['attributes'] for node in w.device.driver.all_nodes(w.tree) if 'attributes' in node]
    for label in ('日期', '优先级', '创建时间', '标题', '手动排序'):
        if not w.find(rows, (label,)):
            raise AssertionError('missing sort choice: ' + label)
    w.back()
    w.tap(TASK)
    w.tap('editor-schedule-trigger')
    scrim(w, 'schedule-scrim', 'qh-sheet-panel', '时间段')
    w.tap('时间段')
    w.tap('结束日期')
    w.checkpoint('nested-date-open', '完成')
    w.back()
    w.checkpoint('date-back-keeps-schedule', '时间段')
    w.absent('不设日期')
    w.tap('日期')
    w.back()
    w.checkpoint('schedule-back-to-editor', 'editor-schedule-trigger')
    w.back()
    w.tap('main-tab-matrix')
    w.tap('qh-matrix-filter')
    scrim(w, 'matrix-filter-scrim', 'qh-sheet-panel', '应用')
    w.back()
    w.checkpoint('matrix-filter-back', 'qh-matrix-filter')
    w.absent('qh-sheet-panel')
    w.tap('main-tab-calendar')
    w.tap('qh-calendar-menu')
    w.tap('qh-calendar-menu-filter', '筛选')
    scrim(w, 'calendar-filter-scrim', 'qh-sheet-panel', '应用')
    w.back()
    w.checkpoint('calendar-filter-back', 'qh-calendar-menu')
    w.absent('qh-sheet-panel')


def month_roundtrip(w, source):
    first = None
    for delta in (1, -1):
        target = w.wait('schedule-month-pager')
        labels = [node['attributes'].get('text', '') for node in w.device.driver.all_nodes(w.tree)]
        heading = next(text for text in labels if re.fullmatch(r'\d{4}年\d{1,2}月', text))
        year, month = map(int, re.findall(r'\d+', heading))
        if first is None:
            first = heading
        index = year * 12 + month - 1 + delta
        expected = f'{index // 12}年{index % 12 + 1}月'
        x1, y1, x2, y2 = w.box(target)
        left, right = int(x1 + (x2-x1)*.18), int(x1 + (x2-x1)*.82)
        start, end = (right, left) if delta == 1 else (left, right)
        w.cached_rows = []
        w.device.input('swipe', start, (y1+y2)//2, end, (y1+y2)//2, 750)
        w.checkpoint(source + ('-next-month' if delta == 1 else '-previous-month'), expected)
    w.wait(first)
    pager = w.box(w.wait('schedule-month-pager'))
    cell = next(row for row in w.cached_rows if '15' in w.labels(row) and w.box(row)[0] >= pager[0]
                and w.box(row)[1] >= pager[1] and w.box(row)[2] <= pager[2] and w.box(row)[3] <= pager[3])
    w.press(cell)


def quick_scrim(w):
    before = w.device.driver.hdc('shell', 'pidof', 'com.qinghui.tasks').stdout.strip()
    w.drawer(PROJECT)
    open_quick(w)
    w.tap('quick-schedule-trigger')
    scrim(w, 'quick-top-schedule-held', 'qh-sheet-panel', '时间段')
    w.tap('重复')
    scrim(w, 'quick-repeat-scrim-dismisses', 'qh-sheet-panel', '频率', returns_to='时间段')
    w.back()
    w.checkpoint('quick-top-schedule-return', 'quick-schedule-trigger')
    w.absent('时间段')
    w.tap('quick-tool-checklist')
    scrim(w, 'checklist-scrim-keeps-draft', 'qh-sheet-panel', '添加待办')
    w.back()
    scrim(w, 'quick-empty-scrim-dismisses', 'qh-sheet-panel', '添加任务', returns_to='qh-task-menu')
    w.press(w.wait(TASK), long=True)
    scrim(w, 'quick-actions-scrim-dismisses', 'qh-sheet-panel', '编辑任务', returns_to='qh-task-menu')
    after = w.device.driver.hdc('shell', 'pidof', 'com.qinghui.tasks').stdout.strip()
    if not before or before != after:
        raise AssertionError(f'process changed: {before} -> {after}')


def schedule_reopen(w):
    pid = w.device.driver.hdc('shell', 'pidof', 'com.qinghui.tasks').stdout.strip()
    def faults():
        result = w.device.driver.hdc('shell', 'ls', '/data/log/faultlog/faultlogger')
        return {line.strip() for line in result.stdout.splitlines() if 'com.qinghui.tasks' in line}
    before = faults()
    w.drawer(PROJECT)
    for source, trigger in [('editor', 'editor-schedule-trigger'), ('quick', 'quick-schedule-trigger')]:
        if source == 'editor':
            w.tap(TASK)
        else:
            open_quick(w)
        w.tap(trigger)
        scrim(w, source + '-schedule-held', 'qh-sheet-panel', '时间段')
        month_roundtrip(w, source)
        w.tap('时间段')
        w.tap('结束日期')
        w.checkpoint(source + '-nested-date', '完成')
        w.back()
        w.checkpoint(source + '-back-one-layer', '时间段')
        w.absent('不设日期')
        w.back()
        w.checkpoint(source + '-source-restored', trigger)
        w.absent('时间段')
        w.tap(trigger)
        w.checkpoint(source + '-immediate-reopen', '时间段')
        w.back()
        w.checkpoint(source + '-reopen-dismissed', trigger)
        w.absent('时间段')
        w.tap('detail-note-input' if source == 'editor' else '准备做什么？')
        w.checkpoint(source + '-focused-input', trigger)
        for _ in range(3):
            w.back()
            if not w.find(w.refresh(), (trigger,)):
                break
        else:
            raise AssertionError(source + ' did not close after IME/reader return')
        current = w.device.driver.hdc('shell', 'pidof', 'com.qinghui.tasks').stdout.strip()
        if not pid or pid != current:
            raise AssertionError(f'{source}: application process changed: {pid} -> {current}')
    new_faults = sorted(faults() - before)
    (w.out / 'schedule-runtime.json').write_text(json.dumps({'pid': pid, 'newFaults': new_faults}, indent=2))
    if new_faults:
        raise AssertionError('new process faults: ' + ', '.join(new_faults))


def draft_handoff(w):
    title = 'QhDraftHandoff'
    w.drawer(PROJECT)
    open_quick(w)
    w.tap('quick-add-title', '准备做什么？')
    w.device.input('text', title)
    w.tap('quick-add-more', '更多属性')
    w.tap('quick-add-more-details', '详细设置')
    w.checkpoint('quick-draft-transferred', 'task-detail-panel')
    for _ in range(2):
        w.back()
        rows = w.refresh()
        if w.find(rows, ('放弃未保存的修改？',)):
            break
        if not w.find(rows, ('task-detail-panel',)):
            raise AssertionError('the handed-off draft was dismissed without confirmation')
    w.dialog('quick-draft-discard-confirmation', '放弃未保存的修改？', confirmation=True)
    w.tap('继续编辑')
    w.checkpoint('quick-draft-retained', title)
    w.back()
    w.tap('放弃修改')
    w.checkpoint('quick-draft-discarded', TASK)
    w.absent('task-detail-panel')


def checklist_panel(w):
    footer = w.wait('添加待办')
    panels = [row for row in w.cached_rows if 'qh-sheet-panel' in w.labels(row)
              and footer['hierarchy'].startswith(row.get('hierarchy', '') + ',')]
    assert len(panels) == 1, 'checklist footer must belong to one sheet'
    return panels[0]


def checklist_transaction(w, quick=False):
    route = 'quick' if quick else 'editor'
    item = 'QhQuickChecklistFixture' if quick else 'QhChecklistFixture'
    trigger = 'quick-tool-checklist' if quick else 'editor-tool-checklist'
    w.drawer(PROJECT)
    if quick:
        open_quick(w)
    else:
        w.tap(TASK)
    w.tap(trigger, '待办')
    w.checkpoint(f'checklist-{route}-open', '添加待办')
    panel_bounds = w.box(checklist_panel(w))
    _, viewport_height = w.viewport(w.cached_rows)
    assert panel_bounds[3] > viewport_height * .88 and panel_bounds[3] - panel_bounds[1] < viewport_height * .65, (
        'empty checklist must stay compact at bottom', panel_bounds, viewport_height
    )
    w.tap('添加待办')
    # Type without tapping the new row to catch regressions in automatic focus.
    w.device.input('text', item)
    rows = w.refresh()
    assert any(row.get('type') == 'TextInput' and row.get('id', '').startswith('checklist-entry-')
               and item in w.labels(row) for row in rows), 'new checklist input did not accept typing'
    w.checkpoint(f'checklist-{route}-auto-input', item)
    done = w.find(rows, ('完成待办编辑',))
    if not done:
        panel = checklist_panel(w)
        inner = [row for row in rows if row.get('hierarchy', '').startswith(panel['hierarchy'] + ',')]
        title = w.find(inner, ('待办',))
        assert title, 'checklist heading is not visible'
        heading_row = title['hierarchy'].rsplit(',', 1)[0]
        controls = [row for row in inner if row.get('clickable') == 'true'
                    and row['hierarchy'].rsplit(',', 1)[0] == heading_row and w.box(row)[0] >= w.box(title)[2]]
        assert len(controls) == 2, 'checklist heading must expose close and apply'
        done = max(controls, key=lambda row: w.box(row)[0])
    w.press(done)
    w.refresh()
    w.absent('添加待办')
    if not quick:
        w.checkpoint('checklist-editor-applied', item)
    w.tap(trigger, '待办')
    w.checkpoint(f'checklist-{route}-reopen-preserves-item', item)
    if quick:
        w.back()
        w.checkpoint('checklist-returned-to-quick', 'quick-add-title')
    else:
        w.tap('清空')
        w.back()
        w.checkpoint('checklist-editor-returned', item)
    w.absent('添加待办')


def list_isolation(w):
    first, second = LIST_FIXTURES
    failures = []
    # Enter a different page before A so the first ordinary list starts fresh.
    w.drawer('今天')
    w.checkpoint('list-isolation-source', '今天')
    for mark, current, other in (
        ('a-first', first, second), ('b', second, first), ('a-return', first, second),
    ):
        heading, task, stale = current[1], current[3], other[3]
        w.drawer(heading)
        w.wait(heading)
        rows = w.refresh()
        viewport = w.find(rows, ('qh-task-list-viewport',))
        prefix = viewport['hierarchy'] + ',' if viewport else ''
        body = [row for row in rows if prefix and row.get('hierarchy', '').startswith(prefix)]
        search = w.find(rows, ('qh-task-search',))
        toolbar = search['hierarchy'].rsplit(',', 1)[0] + ',' if search else ''
        header = [row for row in rows if toolbar and row.get('hierarchy', '').startswith(toolbar)]
        artifact = f'list-isolation-{mark}'
        (w.out / (artifact + '.json')).write_text(json.dumps(w.tree, ensure_ascii=False), encoding='utf-8')
        checks = {
            'title': bool(w.find(header, (heading,))),
            'laterGroup': bool(w.find(body, ('稍后',))),
            'currentTask': bool(w.find(body, (task,))),
            'otherTaskAbsent': not w.find(body, (stale,)),
        }
        if all(checks.values()):
            w.steps.append(artifact)
        else:
            failures.append(f'{artifact}: {checks}')
    assert not failures, '; '.join(failures)


def context_filter_overflow(w):
    """Run with the isolated app set to dark appearance for visual evidence."""
    records = {}

    def open_filter(source):
        if source == 'matrix':
            w.tap('qh-matrix-filter')
        else:
            w.tap('qh-calendar-menu')
            w.tap('qh-calendar-menu-filter', '筛选')

    def capture(mark):
        remote = f'/data/local/tmp/qh-{mark}.jpeg'
        w.device.driver.hdc('shell', 'snapshot_display', '-f', remote)
        w.device.driver.hdc('file', 'recv', remote, str(w.out / (mark + '.jpeg')))

    def visible_footer(source):
        panel = w.wait('qh-sheet-panel')
        bounds = w.box(panel)
        footer = {}
        for label in ('应用', '清除筛选'):
            action = w.wait(label)
            target = w.box(action)
            assert action['hierarchy'].startswith(panel['hierarchy'] + ','), (source, label)
            assert (bounds[0] <= target[0] < target[2] <= bounds[2] and
                    bounds[1] <= target[1] < target[3] <= bounds[3]), (source, label, bounds, target)
            footer[label] = target
        return {'panel': bounds, 'footer': footer}

    for source, trigger in (('matrix', 'qh-matrix-filter'), ('calendar', 'qh-calendar-menu')):
        w.tap('main-tab-' + source)
        open_filter(source)
        records[source] = visible_footer(source)
        mark = source + '-filter-footer-visible'
        w.checkpoint(mark, '应用')
        capture(mark)
        w.press(w.scroll_to(PROJECT))
        w.tap('应用')
        assert not w.find(w.refresh(), ('qh-sheet-panel',)), 'apply did not close its form'
        mark = source + '-filter-return'
        w.checkpoint(mark, trigger)
        capture(mark)
        open_filter(source)
        w.tap('清除筛选')
        w.tap('应用')
    (w.out / 'filter-footer-bounds.json').write_text(json.dumps(records, ensure_ascii=False, indent=2) + '\n',
                                                    encoding='utf-8')


CASES = {'settings': settings, 'management': management, 'search': search, 'schedule': schedule, 'planning': planning, 'history': history, 'overlays': overlays, 'schedule-reopen': schedule_reopen, 'draft-handoff': draft_handoff}
OPTIONAL_CASES = {
    'checklist-editor-input': checklist_transaction,
    'checklist-quick-input': lambda w: checklist_transaction(w, quick=True),
    'quick-scrim': quick_scrim,
    'list-isolation': list_isolation,
    'context-filter-overflow': context_filter_overflow,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--target', required=True, help='Dedicated acceptance target from hdc list targets')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--cases', nargs='+', choices=[*CASES, *OPTIONAL_CASES], default=list(CASES),
                        help='Use dark app appearance before running context-filter-overflow for screenshots')
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    os.environ['QH_HDC_TARGET'] = args.target
    helper = load_tools()
    device = helper.AppearanceDevice(helper.load_driver())
    targets = device.driver.run([device.driver.HDC, 'list', 'targets']).stdout.splitlines()
    if args.target not in [target.strip() for target in targets]:
        raise SystemExit('验收设备未连接: ' + args.target)
    metadata = device.driver.hdc('shell', 'bm', 'dump', '-n', 'com.qinghui.tasks').stdout
    bundle, _ = json.JSONDecoder().raw_decode(metadata[metadata.index('{'):])
    app = bundle if bundle.get('versionName') else bundle.get('applicationInfo', bundle)
    if not app.get('versionName') or not app.get('versionCode'):
        raise AssertionError('bm dump did not identify the installed release')
    (args.out / 'device.json').write_text(json.dumps({
        'target': args.target, 'versionName': app['versionName'], 'versionCode': app['versionCode']
    }, indent=2))
    device.restart()
    if any(case != 'list-isolation' for case in args.cases):
        seed(device, args.out)
    if 'list-isolation' in args.cases:
        seed_list_isolation(device, args.out)
    report_path = args.out / 'results.json'
    results = json.loads(report_path.read_text()) if report_path.is_file() else {}
    for name in args.cases:
        device.restart()
        w = Walk(device, args.out)
        previous = results.get(name, {})
        prior_issues = list(previous.get('priorIssues', []))
        if previous.get('error'):
            prior_issues.append(previous['error'])
        try:
            {**CASES, **OPTIONAL_CASES}[name](w)
            results[name] = {'passed': True, 'checkpoints': w.steps}
        except Exception as error:
            results[name] = {'passed': False, 'checkpoints': w.steps, 'error': str(error)}
            (args.out / (name + '-last.json')).write_text(json.dumps(w.tree, ensure_ascii=False))
        if prior_issues:
            results[name]['priorIssues'] = prior_issues
        print(name, results[name], flush=True)
        report_path.write_text(json.dumps(results, indent=2, ensure_ascii=False))
    return int(any(not value['passed'] for value in results.values()))


if __name__ == '__main__':
    sys.exit(main())
