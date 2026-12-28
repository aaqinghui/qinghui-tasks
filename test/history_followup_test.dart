// Regression cases from review of 49c62426. Exercise histories that cross
// installation, retention, identity and conflict boundaries via real SQLite.
// Source time and receiving time intentionally differ.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/history_bundle.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  late DateTime now;
  late QhDatabase x, y;
  late TaskRepository a, b;
  const target = 'fixture';
  setUp(() {
    now = DateTime.utc(2026, 1, 5);
    x = QhDatabase.inMemory();
    y = QhDatabase.inMemory();
    a = TaskRepository(x, clock: () => now);
    b = TaskRepository(y, clock: () => now);
  });
  tearDown(() {
    x.close();
    y.close();
  });
  for (final change in [(0, 7, 8), (30, 90, 31)]) {
    test(
      '03 prior upload follows explicit policy ${change.$1} to ${change.$2} on a new device',
      () {
        a.allowHistoryPolicy(target, true);
        b.allowHistoryPolicy(target, true);
        a.setHistoryRetention(change.$1);
        final t = a.createTask(const TaskDraft(title: '行程', note: '原文'));
        a.saveTask(t.copyWith(note: '更新'));
        final old = a.historyBundle(includeText: true, target: target);
        now = now.add(const Duration(days: 1));
        a.setHistoryRetention(change.$2);
        final newer = a.historyBundle(target: target);
        now = now.add(Duration(days: change.$3 - 1));
        BackupService(b).importJson(BackupService(a).exportJson());
        b.commitHistoryPage(
          target,
          true,
          8,
          HistoryBundle(events: newer.events, texts: old.texts),
          [],
        );
        final version = b
            .activities(taskId: t.id, kinds: {'note'}, includeText: true)
            .single;
        expect(version.before, change.$2 == 7 ? isNull : '原文');
        expect(version.expired, change.$2 == 7);
      },
    );
  }
  test(
    '04 new edits on v1 inherited instances and checklist remain recoverable without synthetic creation',
    () {
      final t = a.createTask(
        TaskDraft(
          title: '旧系列',
          note: '原稿',
          dueDate: DateTime(2026, 1, 5),
          repeatKind: TaskRepeatKind.daily,
          checklistItems: const [TaskChecklistItem(id: 'q', title: '原名')],
        ),
      );
      BackupService(b).importJson(BackupService(a).exportJson());
      b.setOccurrenceOverride(t.id, '2026-01-06', {'note': '改写'});
      final event = b.activities(kinds: {'note'}).single;
      b.undoHistory(event.operation);
      b.saveTask(
        b
            .findById(t.id)!
            .copyWith(
              checklistItems: const [TaskChecklistItem(id: 'q', title: '新名称')],
            ),
      );
      final step = b.activities(kinds: {'itemTitle'}).single;
      expect(
        b.restoreHistory(b.previewHistory(step.id)).checklistItems.single.title,
        '原名',
      );
      expect(b.activities(kinds: {'create'}), isEmpty);
    },
  );
  test('05 local HTTP selection precedes a delayed server history page', () {
    a.configureSync(
      serverUrl: 'https://fixture.invalid',
      workspaceId: 'personal',
    );
    final t = a.createTask(const TaskDraft(title: '共同', note: '共同原稿'));
    BackupService(
      b,
    ).importJson(BackupService(a).exportJson(includeHistory: true));
    x.raw.execute("UPDATE sync_outbox SET state='done'");
    a.saveTask(t.copyWith(note: '本地'));
    b.saveTask(b.findById(t.id)!.copyWith(note: '服务端'));
    final remote = b.activities(kinds: {'note'}).single;
    a.markMutationConflict(
      a.pendingMutations().single['mutation_id'] as String,
      {
        'id': t.id,
        'version': 2,
        'note': '服务端',
        'title': '共同',
        'projectId': 'inbox',
        'categoryId': 'life',
      },
    );
    a.resolveConflictKeepingLocal(a.listConflicts().single.id);
    a.commitHistoryPage(
      jsonEncode(['https://fixture.invalid', 'personal']),
      true,
      3,
      b.historyBundle(includeText: true),
      [],
      confirmedVersions: {remote.id: 2},
    );
    expect(a.activities(eventId: remote.id).single.data['superseded'], isTrue);
    expect(
      a.historyBundle().events.where((e) => e['kind'] == 'note'),
      hasLength(1),
    );
    expect(a.activities(kinds: {'create'}).single.data['superseded'], isNull);
  });
  test(
    '07 pending purge invalidates a frozen transfer even if immediately undone',
    () {
      final t = a.createTask(const TaskDraft(title: '删除'));
      a.moveToTrash(t.id);
      final fence = a.historyFence();
      final rows = a.purgeTasksFromTrash([t.id]);
      expect(a.validHistoryFence(fence), isFalse);
      a.restorePurgedTasks(rows);
      expect(a.validHistoryFence(fence), isFalse);
      expect(a.activities(taskId: t.id), isNotEmpty);
    },
  );
  test('08 stale permanent text cannot be deferred after purge', () {
    a.setHistoryRetention(0);
    final t = a.createTask(const TaskDraft(title: '删除', note: '敏感原文'));
    a.saveTask(t.copyWith(note: '其他'));
    final old = a.historyBundle(includeText: true);
    a.purgeFromTrash(t.id);
    for (final r in [a, b]) {
      r.mergeHistory(
        HistoryBundle(
          redactions: [
            {'kind': 'task', 'target': t.id},
          ],
        ),
      );
      r.mergeHistory(HistoryBundle(events: old.events));
      r.mergeHistory(HistoryBundle(texts: old.texts));
    }
    for (final db in [x, y]) {
      expect(db.raw.select('SELECT * FROM history_deferred_text'), isEmpty);
      expect(db.raw.select('SELECT * FROM task_history_blobs'), isEmpty);
    }
  });
  test('14 later reopen does not prove a concurrent all-clear', () {
    final t = a.createTask(const TaskDraft(title: '甲'));
    BackupService(
      b,
    ).importJson(BackupService(a).exportJson(includeHistory: true));
    b.createTask(const TaskDraft(title: '同时新增'));
    a.setCompleted(t.id, true);
    a.setCompleted(t.id, false);
    b.mergeHistory(a.historyBundle());
    expect(
      b.activities(kinds: {'projectComplete'}).single.data['disputed'],
      isTrue,
    );
  });
  test(
    '15 addition and a separate checkbox gesture cannot both claim initial completion',
    () {
      final t = a.createTask(const TaskDraft(title: '出门'));
      final stamp = now;
      now = now.add(const Duration(days: 1));
      a.withHistoryContext(
        () => a.saveTask(
          t.copyWith(
            checklistItems: const [
              TaskChecklistItem(id: 's', title: '关灯', completed: true),
            ],
          ),
        ),
        checkedAt: {'s': stamp},
      );
      expect(a.activities(kinds: {'itemAdd'}).single.data['to'], isFalse);
      expect(
        a.activities(kinds: {'itemComplete'}).single.occurred.toUtc(),
        stamp,
      );
    },
  );
  test(
    '19 undo abandoned refers to the actual board operation, not an earlier completion',
    () {
      final t = a.createTask(const TaskDraft(title: '看板'));
      a.setCompleted(t.id, true);
      a.setCompleted(t.id, false);
      final moved = a.moveTaskToColumn(t.id, 'abandoned', projectId: 'inbox');
      final action = a.activities(kinds: {'cancel'}).single.operation;
      a.restoreTaskBoardMove(
        t.id,
        projectId: 'inbox',
        expectedStatus: moved.status,
        expectedKanbanColumnId: moved.kanbanColumnId,
        status: TaskStatus.open,
        kanbanColumnId: '',
        completedAt: null,
      );
      expect(a.activities(kinds: {'reopen'}).first.data['undoOf'], action);
    },
  );
  test('20 pending HTTP query never scans all done mutations per event', () {
    final plan = x.raw.select(
      """EXPLAIN QUERY PLAN SELECT e.id FROM task_history_events e
       WHERE NOT EXISTS (SELECT 1 FROM sync_outbox o WHERE o.entity_id=e.task_id AND o.state!='done')""",
    );
    expect(
      jsonEncode(plan.map((r) => r['detail']).toList()),
      isNot(contains('SCAN o')),
    );
  });
}
