import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  late DateTime now;
  late Task t;
  setUp(() {
    now = DateTime.utc(2026, 12, 27);
    db = QhDatabase.inMemory();
    repo = TaskRepository(db, clock: () => now);
    t = repo.createTask(
      const TaskDraft(
        title: '行程',
        note: '原稿 👨‍👧\n\n保留空格  ',
        checklistItems: [
          TaskChecklistItem(id: 'one', title: '同名'),
          TaskChecklistItem(id: 'two', title: '同名'),
        ],
      ),
    );
  });
  tearDown(() => db.close());
  test('no irreversible purge is sent before the undo window closes', () {
    repo.moveToTrash(t.id);
    final rows = repo.purgeTasksFromTrash([t.id]);
    expect(
      repo.deliverableMutations().where((m) => m['entity_id'] == t.id),
      isEmpty,
    );
    repo.restorePurgedTasks(rows);
    expect(
      repo.deliverableMutations().where((m) => m['entity_id'] == t.id),
      isNotEmpty,
    );
    expect(
      repo.deliverableMutations().any(
        (r) => r['payload'].toString().contains('purgedAt'),
      ),
      isFalse,
    );
  });
  test('a final purge cannot be undone by a delayed callback', () {
    repo.moveToTrash(t.id);
    final rows = repo.purgeTasksFromTrash([t.id]);
    now = now.add(const Duration(minutes: 1));
    repo.cleanHistory();
    repo.restorePurgedTasks(rows);
    expect(repo.findById(t.id)!.purged, isTrue);
  });
  TaskActivity event(String kind) =>
      repo.activities(taskId: t.id, kinds: {kind}, includeText: true).first;
  test('a time-stamped checkbox and a title are saved as one action', () {
    final at = now.subtract(const Duration(minutes: 10));
    repo.withHistoryContext(
      () => repo.saveTask(
        t.copyWith(
          title: '下一站',
          checklistItems: [
            t.checklistItems.first,
            t.checklistItems.last.copyWith(completed: true),
          ],
        ),
      ),
      checkedAt: {'two': at},
    );
    final checked = event('itemComplete');
    expect(checked.itemId, 'two');
    expect(checked.occurred.toUtc(), at);
    expect(checked.committed.toUtc(), now);
    expect(checked.operation, event('title').operation);
  });
  test(
    'preview restores text only and leaves later completion and changes intact',
    () {
      final edit = repo.saveTask(t.copyWith(note: ''));
      final preview = repo.previewHistory(event('note').id);
      expect(preview.current, '');
      expect(preview.target, t.note);
      repo.saveTask(edit.copyWith(title: '航班'));
      final done = repo.setCompleted(t.id, true);
      final saved = repo.restoreHistory(preview);
      expect(saved.note, t.note);
      expect(saved.title, '航班');
      expect(saved.completedAt, done.completedAt);
      final latest = repo.activities(taskId: t.id, includeText: true).first;
      expect(latest.data['restoreFrom'], preview.event.id);
      expect(repo.undoHistory(latest.operation).note, '');
    },
  );
  test(
    'a stale preview after ABA edits and a conflicting group undo fail atomically',
    () {
      final saved = repo.saveTask(t.copyWith(title: '新行程', note: '改'));
      final e = event('note');
      final preview = repo.previewHistory(e.id);
      repo.saveTask(
        repo.saveTask(saved.copyWith(note: '再次')).copyWith(note: '改'),
      );
      expect(
        () => repo.restoreHistory(preview),
        throwsA(isA<TaskValidationException>()),
      );
      expect(
        () => repo.undoHistory(e.operation),
        throwsA(isA<TaskValidationException>()),
      );
      expect(repo.findById(t.id)!.title, '新行程');
    },
  );
  test(
    'expiry gates both preview and confirm; extending retention cannot revive text',
    () {
      repo.saveTask(t.copyWith(note: '新版'));
      final preview = repo.previewHistory(event('note').id);
      now = now.add(const Duration(days: 30));
      expect(event('note').before, isNull);
      expect(
        () => repo.restoreHistory(preview),
        throwsA(isA<TaskValidationException>()),
      );
      repo.setHistoryRetention(90);
      expect(event('note').expired, isTrue);
      expect(db.raw.select('SELECT * FROM task_history_blobs'), isEmpty);
    },
  );
  test(
    'only original instance changes and replaced series cannot be targeted',
    () {
      t = repo.createTask(
        TaskDraft(
          title: '朗读',
          note: '章节一',
          dueDate: DateTime(2026, 12, 27),
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      repo.setOccurrenceOverride(t.id, '2026-12-28', {'note': '章节二'});
      final edit = event('note');
      repo.restoreHistory(repo.previewHistory(edit.id));
      expect(repo.findById(t.id)!.note, '章节一');
      expect(event('note').originalDate, '2026-12-28');
      repo.saveTask(
        repo.findById(t.id)!.copyWith(repeatKind: TaskRepeatKind.weekly),
      );
      expect(
        () => repo.previewHistory(edit.id),
        throwsA(isA<TaskValidationException>()),
      );
    },
  );
  test('no history remains after final purge, a temporary undo keeps it', () {
    repo.moveToTrash(t.id);
    final rows = repo.purgeTasksFromTrash([t.id]);
    expect(repo.activities(taskId: t.id), isEmpty);
    repo.restorePurgedTasks(rows);
    expect(event('create').after, '行程');
    repo.purgeTasksFromTrash([t.id]);
    now = now.add(const Duration(minutes: 2));
    repo.cleanHistory();
    expect(
      db.raw.select('SELECT * FROM task_history_events WHERE task_id=?', [
        t.id,
      ]),
      isEmpty,
    );
  });
}
