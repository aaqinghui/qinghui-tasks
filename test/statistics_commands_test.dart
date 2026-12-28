// Schedule edits and instance forms must revalidate in the SQLite transaction.
// Tests use the public repository facade and compare the outbound queue.
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:qinghui_tasks/domain/services/task_statistics.dart';

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  final start = DateTime(2026, 12, 21), next = DateTime(2026, 12, 28);
  const original = '2026-12-22';
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
  });
  Task repeat() => repo.createTask(
    TaskDraft(title: '排期', dueDate: start, repeatKind: TaskRepeatKind.daily),
  );
  tearDown(() => db.close());
  test('deleting the whole series observes completion of another instance', () {
    final row = repo.createTask(
      TaskDraft(
        title: '不要删除',
        dueDate: start,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repo.setOccurrenceCompleted(row.id, '2026-12-23', true);
    final pending = repo.pendingMutations().length;
    expect(
      () => repo.trashReviewedTask(row, original: '2026-12-22'),
      throwsA(isA<TaskValidationException>()),
    );
    expect(
      () => repo.trashReviewedTask(row),
      throwsA(isA<TaskValidationException>()),
    );
    final live = repo.findById(row.id)!;
    expect(live.deleted, isFalse);
    expect(live.completedOccurrences, {'2026-12-23'});
    expect(repo.pendingMutations(), hasLength(pending));
  });

  test(
    'an S3 conflict arriving while the editor is open blocks all writes',
    () {
      final task = repo.createTask(TaskDraft(title: '待仲裁', dueDate: start));
      final n = repo.pendingMutations().length;
      repo.writeS3State('synthetic', {}, [
        {
          'local': null,
          'others': [
            {'kind': 'task', 'id': task.id},
          ],
        },
      ]);
      expect(
        () => repo.saveReviewedTask(task, task.copyWith(title: '不能覆盖')),
        throwsA(isA<TaskValidationException>()),
      );
      expect(
        () => repo.rescheduleReview(task, null, next),
        throwsA(isA<TaskValidationException>()),
      );
      expect(repo.pendingMutations(), hasLength(n));
      expect(repo.findById(task.id)!.title, task.title);
    },
  );
  test('deleted instance category blocks an in-flight change and undo', () {
    final series = repeat();
    final category = repo.createCategory(name: '稍后删除');
    final opened = repo.setOccurrenceOverride(series.id, original, {
      'categoryId': category.id,
    });
    final change = repo.rescheduleReview(opened, original, next)!;
    final live = repo.findById(series.id)!;
    db.raw.execute('UPDATE categories SET deleted_at=1 WHERE id=?', [
      category.id,
    ]);
    expect(
      () => repo.saveReviewedOccurrence(live, original, {'note': '不应写入'}),
      throwsA(isA<TaskValidationException>()),
    );
    expect(
      () => repo.undoReview(change),
      throwsA(isA<TaskValidationException>()),
    );
  });
  test(
    'late unrelated note survives a title save and a conflicting title is rejected',
    () {
      final opened = repo.createTask(const TaskDraft(title: '原名', note: '旧备注'));
      repo.saveTask(opened.copyWith(note: '并发备注'));
      repo.saveReviewedTask(opened, opened.copyWith(title: '新标题'));
      expect(repo.findById(opened.id)!.note, '并发备注');
      expect(
        () => repo.saveReviewedTask(opened, opened.copyWith(title: '冲突标题')),
        throwsA(isA<Exception>()),
      );
      expect(repo.findById(opened.id)!.title, '新标题');
    },
  );
  test(
    'new review labels commit with the row and both outboxes rollback on failure',
    () {
      final opened = repo.createTask(const TaskDraft(title: '标签测试'));
      final before = repo.pendingOrganizerMutations().length;
      final count = repo.pendingMutations().length;
      final draft = opened.copyWith(labels: ['待办标签']);
      db.raw.execute(
        "CREATE TRIGGER reject_task BEFORE UPDATE ON tasks BEGIN SELECT RAISE(ABORT,'injected'); END",
      );
      expect(
        () => repo.saveReviewedTask(opened, draft),
        throwsA(isA<Exception>()),
      );
      expect(repo.listTags(), isEmpty);
      expect(repo.pendingOrganizerMutations(), hasLength(before));
      expect(repo.pendingMutations(), hasLength(count));
      db.raw.execute('DROP TRIGGER reject_task');
      repo.saveReviewedTask(opened, draft);
      expect(repo.listTags().single.name, '待办标签');
      expect(repo.pendingOrganizerMutations(), hasLength(before + 1));
    },
  );
  test('回顾编辑保留并发到达的标签 ID，等待元数据时不新建同名标签', () {
    const id = '91e25d4b-c40e-4b84-bab2-08a090654323';
    final opened = repo.createTask(TaskDraft(title: '回顾', dueDate: start));
    repo.saveTask(opened.copyWith(labels: [id]));
    final before = repo.pendingOrganizerMutations().length;
    repo.saveReviewedTask(opened, opened.copyWith(title: '回顾更新'));
    final saved = repo.findById(opened.id)!;
    expect(saved.title, '回顾更新');
    expect(saved.labels, [id]);
    expect(repo.listTags(), isEmpty);
    expect(repo.pendingOrganizerMutations(), hasLength(before));
  });
  test('the effective day is the no-op, not the original instance key', () {
    final t = repeat();
    final old = repo.setOccurrenceOverride(t.id, original, {
      'date': '2026-12-24',
    });
    final before = repo.pendingMutations().length;
    expect(
      repo.rescheduleReview(old, original, DateTime(2026, 12, 24)),
      isNull,
    );
    expect(repo.pendingMutations(), hasLength(before));
    final token = repo.rescheduleReview(old, original, DateTime(2026, 12, 22))!;
    expect(
      RecurrenceProjector.occurrenceAt(
        repo.findById(t.id)!,
        DateTime(2026, 12, 22),
      )!.dueDate,
      DateTime(2026, 12, 22),
    );
    expect(repo.undoReview(token), isTrue);
    expect(
      RecurrenceProjector.occurrenceAt(
        repo.findById(t.id)!,
        DateTime(2026, 12, 22),
      )!.dueDate,
      DateTime(2026, 12, 24),
    );
  });
  test('deadline change blocks undo, harmless later notes survive', () {
    final t = repo.createTask(
      TaskDraft(title: '跨日', dueDate: start, endDate: DateTime(2026, 12, 23)),
    );
    final first = repo.rescheduleReview(t, null, next)!;
    final moved = repo.findById(t.id)!;
    expect(moved.endDate, DateTime(2026, 12, 30));
    repo.saveTask(moved.copyWith(note: '保留这一版'));
    expect(repo.undoReview(first), isTrue);
    final restored = repo.findById(t.id)!;
    expect(restored.note, '保留这一版');
    expect(restored.dueDate, start);
    final second = repo.rescheduleReview(restored, null, next)!;
    repo.saveTask(repo.findById(t.id)!.copyWith(deadlineDate: start));
    expect(
      () => repo.undoReview(second),
      throwsA(isA<TaskValidationException>()),
    );
    expect(repo.findById(t.id)!.dueDate, next);
  });
  test('archive of instance or parent prevents writing from an open sheet', () {
    final task = repeat();
    final p = repo.createProject(name: '归档测试');
    final selected = repo.setOccurrenceOverride(task.id, original, {
      'projectId': p.id,
    });
    repo.updateProject(id: p.id, archived: true);
    final n = repo.pendingMutations().length;
    expect(
      () => repo.rescheduleReview(selected, original, next),
      throwsA(isA<TaskValidationException>()),
    );
    expect(
      () => repo.saveReviewedOccurrence(selected, original, {'title': '不可写'}),
      throwsA(isA<TaskValidationException>()),
    );
    expect(repo.pendingMutations(), hasLength(n));
    repo.updateProject(id: p.id, archived: false);
    expect(repo.rescheduleReview(selected, original, next), isNotNull);
  });
  test('one form save creates one mutation or rolls the whole edit back', () {
    final task = repeat();
    final n = repo.pendingMutations().length;
    db.raw.execute(
      "CREATE TRIGGER test_failure BEFORE INSERT ON sync_outbox BEGIN SELECT RAISE(ABORT, 'failed'); END",
    );
    expect(
      () => repo.saveReviewedOccurrence(task, original, {
        'title': '测试',
      }, completed: true),
      throwsA(isA<Exception>()),
    );
    expect(repo.findById(task.id)!.completedOccurrences, isEmpty);
    expect(repo.findById(task.id)!.repeatConfig, task.repeatConfig);
    expect(repo.pendingMutations(), hasLength(n));
    db.raw.execute('DROP TRIGGER test_failure');
    repo.saveReviewedOccurrence(task, original, {
      'title': '测试',
    }, completed: true);
    expect(repo.pendingMutations(), hasLength(n + 1));
    final item = RecurrenceProjector.occurrenceAt(
      repo.findById(task.id)!,
      DateTime(2026, 12, 22),
    )!;
    expect(item.completed, isTrue);
    expect(item.title, '测试');
  });
  test(
    'F09 explicit cleared deadline stays cleared through reschedule and undo',
    () {
      final t = repeat();
      final originalTask = repo.saveTask(
        t.copyWith(
          deadlineDate: next,
          repeatConfig: const {
            'instances': {
              original: {'deadlineDate': null},
            },
          },
        ),
      );
      final token = repo.rescheduleReview(
        originalTask,
        original,
        DateTime(2026, 12, 24),
      )!;
      Task current() => RecurrenceProjector.occurrenceAt(
        repo.findById(t.id)!,
        DateTime(2026, 12, 22),
      )!;
      expect(current().deadlineDate, isNull);
      expect(repo.undoReview(token), isTrue);
      expect(current().deadlineDate, isNull);
      expect(current().dueDate, DateTime(2026, 12, 22));
    },
  );
  test(
    'corrupt persisted rule is incomplete and remains byte-for-byte intact',
    () {
      final r = repo.setOccurrenceOverride(repeat().id, original, {
        'title': '例外',
      });
      db.raw.execute(
        'UPDATE task_repeat_configs SET config_json=? WHERE task_id=?',
        ['{invalid', r.id],
      );
      final live = repo.findById(r.id)!;
      expect(live.hasUnsupportedRule, isTrue);
      expect(
        TaskStatistics.build(
          [live],
          period: StatisticsPeriod.at(start),
          now: next,
        ).complete,
        isFalse,
      );
      expect(
        () => repo.saveTask(live),
        throwsA(isA<TaskValidationException>()),
      );
      expect(
        db.raw
            .select('SELECT config_json FROM task_repeat_configs')
            .single['config_json'],
        '{invalid',
      );
    },
  );
}
