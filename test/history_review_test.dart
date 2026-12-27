// Regression cases for the activity review. Only temporary repositories and
// synthetic fixtures are used. The clocks intentionally cross day boundaries.
// External transports are covered by their own HTTP and S3 suites.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/history_bundle.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  late QhDatabase da, db;
  late TaskRepository a, b;
  late DateTime now;
  const target = 'http-A';
  setUp(() {
    now = DateTime.utc(2026, 1, 1);
    da = QhDatabase.inMemory();
    db = QhDatabase.inMemory();
    a = TaskRepository(da, clock: () => now);
    b = TaskRepository(db, clock: () => now);
  });
  tearDown(() {
    da.close();
    db.close();
  });
  test(
    '07 revocation followed by reauthorization still invalidates staged requests',
    () {
      a.allowHistoryText(target, true);
      final original = a.historyFence();
      a.allowHistoryText(target, false);
      a.allowHistoryText(target, true);
      expect(a.validHistoryFence(original), isFalse);
      a.createTask(const TaskDraft(title: '到期'));
      final deadline = a.historyFence();
      now = now
          .add(const Duration(days: 30))
          .subtract(const Duration(milliseconds: 1));
      expect(a.validHistoryFence(deadline), isTrue);
      now = now.add(const Duration(milliseconds: 1));
      expect(a.validHistoryFence(deadline), isFalse);
    },
  );
  test(
    '09 S3 garbage journal survives close until acknowledged in the right store',
    () {
      final dir = Directory.systemTemp.createTempSync('qh-activity-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/timeline.db';
      var db = QhDatabase.open(path);
      TaskRepository(db).trackHistoryBlocks('A', 'writer', ['old-key']);
      db.close();
      db = QhDatabase.open(path);
      addTearDown(db.close);
      final r = TaskRepository(db);
      r.confirmHistoryBlock('B', 'writer', 'old-key');
      expect(r.pendingHistoryBlocks('A', 'writer'), ['old-key']);
      r.confirmHistoryBlock('A', 'writer', 'old-key');
      expect(r.historyGcPending, isFalse);
    },
  );
  for (final keepLocal in [true, false]) {
    test(
      '05 HTTP choice keeps only selected facts active (local $keepLocal)',
      () {
        a.configureSync(
          serverUrl: 'https://fixture.invalid',
          workspaceId: 'personal',
        );
        final base = a.createTask(const TaskDraft(title: '共同', note: '共同旧文'));
        BackupService(
          b,
        ).importJson(BackupService(a).exportJson(includeHistory: true));
        da.raw.execute("UPDATE sync_outbox SET state='done'");
        a.saveTask(base.copyWith(note: '本机正文'));
        final local = a.activities(taskId: base.id, kinds: {'note'}).single;
        b.saveTask(b.findById(base.id)!.copyWith(note: '另一端正文'));
        final incoming = b.historyBundle(includeText: true);
        final remote = b.activities(taskId: base.id, kinds: {'note'}).single;
        a.markMutationConflict(
          a.pendingMutations().single['mutation_id'] as String,
          {
            'id': base.id,
            'title': '共同',
            'note': '另一端正文',
            'projectId': 'inbox',
            'categoryId': 'life',
            'status': 'open',
            'priority': 'none',
            'version': 2,
            'updatedAt': '2026-01-01T00:00:00Z',
          },
        );
        a.commitHistoryPage(
          jsonEncode(['https://fixture.invalid', 'personal']),
          true,
          8,
          incoming,
          [],
          confirmedVersions: {remote.id: 2},
        );
        final decision = a.listConflicts().single.id;
        if (keepLocal) {
          a.resolveConflictKeepingLocal(decision);
        } else {
          a.resolveConflictWithServer(decision);
        }
        a.mergeHistory(incoming);
        final selected = keepLocal ? local : remote;
        final rejected = keepLocal ? remote : local;
        expect(
          a.activities(eventId: rejected.id).single.data['superseded'],
          isTrue,
        );
        expect(
          a
              .historyBundle()
              .events
              .where((e) => e['kind'] == 'note')
              .single['eventId'],
          selected.id,
        );
        expect(
          () => a.previewHistory(rejected.id),
          throwsA(isA<TaskValidationException>()),
        );
        final restored = a.restoreHistory(a.previewHistory(selected.id));
        expect(restored.note, '共同旧文');
        expect(
          a
              .previewHistory(
                a.activities(taskId: base.id, kinds: {'note'}).first.id,
              )
              .current,
          '共同旧文',
        );
      },
    );
  }
  test(
    '04 deleted and re-added item with reused ID refuses a delayed title version',
    () {
      const row = TaskChecklistItem(id: 'step', title: '初始');
      final task = a.createTask(
        const TaskDraft(title: '事项', checklistItems: [row]),
      );
      var next = a.saveTask(
        task.copyWith(checklistItems: [row.copyWith(title: '改名')]),
      );
      final edit = a.activities(kinds: {'itemTitle'}).single.id;
      next = a.saveTask(next.copyWith(checklistItems: []));
      a.saveTask(next.copyWith(checklistItems: [row.copyWith(title: '新的同名项')]));
      final data = a.historyBundle(includeText: true);
      data.events.add(data.events.removeAt(1));
      BackupService(b).importJson(BackupService(a).exportJson());
      b.mergeHistory(data);
      expect(
        () => b.previewHistory(edit),
        throwsA(isA<TaskValidationException>()),
      );
    },
  );
  test('16 deferred notification uses issued time across midnight', () {
    final t = a.createTask(const TaskDraft(title: '睡前'));
    now = now.add(const Duration(hours: 21));
    final issued = now.millisecondsSinceEpoch;
    now = now.add(const Duration(days: 1));
    a.applyNativeCommand(
      commandId: 'cmd-1',
      type: 'complete',
      taskId: t.id,
      expectedVersion: t.version,
      issuedAt: issued,
    );
    final event = a.activities(taskId: t.id, kinds: {'complete'}).single;
    expect(event.occurred.millisecondsSinceEpoch, issued);
    expect(event.committed.toUtc(), now);
  });
  test(
    '19 only the dragged task moves, an interval edit preserves both intervals',
    () {
      final t = a.createTask(
        TaskDraft(
          title: '甲',
          dueDate: DateTime(2026, 1, 5),
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      a.saveTask(t.copyWith(repeatInterval: 2));
      final event = a.activities(taskId: t.id, kinds: {'repeat'}).single;
      expect(event.data['from'], isNot(event.data['to']));
      final x = a.createTask(const TaskDraft(title: 'X'));
      final y = a.createTask(const TaskDraft(title: 'Y'));
      final z = a.createTask(const TaskDraft(title: 'Z'));
      a.moveTaskRelativeWithUndo(z.id, x.id, before: true);
      expect(a.activities(taskId: y.id, kinds: {'sort'}), isEmpty);
    },
  );
  test(
    '02 history arriving ahead of entity survives cursor advance and reopen',
    () {
      final dir = Directory.systemTemp.createTempSync('activity-review-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final t = a.withHistoryContext(
        () => a.createTask(const TaskDraft(title: '甲', note: '早稿')),
        source: 'assistant',
      );
      a.saveTask(t.copyWith(note: '新稿'));
      final batch = a.historyBundle(includeText: true);
      final path = '${dir.path}/receiver.sqlite';
      var file = QhDatabase.open(path);
      var r = TaskRepository(file, clock: () => now);
      r.allowHistoryText(target, true);
      r.commitHistoryPage(target, true, 3, batch, []);
      expect(r.activities(), isEmpty);
      file.close();
      file = QhDatabase.open(path);
      addTearDown(file.close);
      r = TaskRepository(file, clock: () => now);
      BackupService(r).importJson(BackupService(a).exportJson());
      r.commitHistoryPage(target, true, 3, HistoryBundle(), []);
      final log = r.activities(taskId: t.id, includeText: true);
      expect(log.last.source, 'assistant');
      expect(log.first.before, '早稿');
      expect(r.historyCursor(target, true), 3);
    },
  );
  for (final term in [90, 0]) {
    test(
      '03 receiver default never shortens the source term $term or sends a deletion',
      () {
        a.setHistoryRetention(term);
        final task = a.createTask(const TaskDraft(title: '甲', note: '第一个版本'));
        a.saveTask(task.copyWith(note: '第二稿'));
        now = now.add(const Duration(days: 31));
        BackupService(b).importJson(
          BackupService(
            a,
          ).exportJson(includeHistory: true, includeHistoryText: true),
        );
        final shared = b.historyBundle(includeText: true);
        expect(shared.redactions, isEmpty);
        expect(
          b.activities(taskId: task.id, includeText: true).first.before,
          '第一个版本',
        );
        a.mergeHistory(shared);
        expect(
          a.activities(taskId: task.id, includeText: true).first.before,
          '第一个版本',
        );
      },
    );
  }
  test(
    '04 a late event from an earlier rule cannot target the same weekday',
    () {
      final task = a.createTask(
        TaskDraft(
          title: '朗读',
          dueDate: DateTime(2026, 1, 5),
          repeatKind: TaskRepeatKind.daily,
          note: '系列',
        ),
      );
      a.setOccurrenceOverride(task.id, '2026-01-12', {'note': '旧规则'});
      final id = a.activities(taskId: task.id, kinds: {'note'}).single.id;
      a.saveTask(
        a
            .findById(task.id)!
            .copyWith(repeatKind: TaskRepeatKind.weekly, repeatConfig: {}),
      );
      BackupService(b).importJson(BackupService(a).exportJson());
      final input = a.historyBundle(includeText: true);
      input.events.sort(
        (l, r) => (l['kind'] == 'note' ? 1 : 0).compareTo(
          r['kind'] == 'note' ? 1 : 0,
        ),
      );
      b.mergeHistory(input);
      expect(
        () => b.previewHistory(id),
        throwsA(isA<TaskValidationException>()),
      );
    },
  );
  test('05 S3 conflicts fence preview confirm and undo', () {
    final task = a.createTask(const TaskDraft(title: '稿一'));
    a.saveTask(task.copyWith(title: '稿二'));
    final edit = a.activities(taskId: task.id).first;
    final preview = a.previewHistory(edit.id);
    a.writeS3State('bucket', {}, [
      {
        'local': {'kind': 'task', 'id': task.id},
        'others': [
          {'kind': 'task', 'id': task.id},
        ],
      },
    ]);
    expect(
      () => a.previewHistory(edit.id),
      throwsA(isA<TaskValidationException>()),
    );
    expect(
      () => a.restoreHistory(preview),
      throwsA(isA<TaskValidationException>()),
    );
    expect(
      () => a.undoHistory(edit.operation),
      throwsA(isA<TaskValidationException>()),
    );
    expect(a.findById(task.id)!.title, '稿二');
  });
  test(
    '08 a remote purge takes precedence even while the local task is conflicted',
    () {
      final t = a.createTask(const TaskDraft(title: '草稿'));
      a.saveTask(t.copyWith(title: '更新'));
      a.mergeHistory(
        HistoryBundle(
          redactions: [
            {'kind': 'task', 'target': t.id},
          ],
        ),
      );
      expect(a.activities(taskId: t.id), isEmpty);
      expect(a.historyStorage.count, 0);
      expect(a.findById(t.id), isNotNull);
    },
  );
  test('13 inbox milestones survive a fresh and duplicate import', () {
    final task = a.createTask(const TaskDraft(title: '任务'));
    a.setCompleted(task.id, true);
    a.setCompleted(task.id, false);
    final file = BackupService(a).exportJson(includeHistory: true);
    BackupService(b).importJson(file);
    BackupService(b).importJson(file);
    expect(
      b.activities(
        projectId: 'inbox',
        kinds: {'projectComplete', 'projectReopen'},
      ),
      hasLength(2),
    );
  });
  test('14 concurrent insertion cannot leave an unqualified all-clear', () {
    final t = a.createTask(const TaskDraft(title: '甲'));
    BackupService(
      b,
    ).importJson(BackupService(a).exportJson(includeHistory: true));
    b.createTask(const TaskDraft(title: '乙'));
    a.setCompleted(t.id, true);
    b.mergeHistory(a.historyBundle());
    expect(
      b
          .activities(projectId: 'inbox', kinds: {'projectComplete'})
          .where((e) => e.data['disputed'] != true),
      isEmpty,
    );
  });
  test('20 milestone lookup avoids sorting an entire project', () {
    final plan = da.raw.select(
      """EXPLAIN QUERY PLAN SELECT kind FROM task_history_events
      WHERE project_after=? AND kind IN ('projectComplete','projectReopen') ORDER BY rowid DESC LIMIT 1""",
      ['inbox'],
    );
    expect(
      jsonEncode(plan.map((r) => r['detail']).toList()),
      isNot(contains('TEMP B-TREE')),
    );
  });
}
