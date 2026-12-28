import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  late DateTime now;
  setUp(() {
    now = DateTime.utc(2026, 12, 27, 2);
    db = QhDatabase.inMemory();
    repo = TaskRepository(db, clock: () => now);
  });
  tearDown(() => db.close());
  test('undo has an explicit history link, manual rescheduling does not', () {
    final t = repo.createTask(
      TaskDraft(title: '旅行', dueDate: DateTime(2026, 12, 27)),
    );
    final targets = [(id: t.id, occurrenceDate: null)];
    final moved = repo.rescheduleTasksWithUndo(targets, DateTime(2026, 12, 28));
    final first = repo.activities(taskId: t.id).first;
    expect(repo.undoTaskOrganization(moved.undo), 1);
    expect(repo.activities(taskId: t.id).first.data['undoOf'], first.operation);
    repo.rescheduleTasks(targets, DateTime(2026, 12, 28));
    expect(repo.activities(taskId: t.id).first.data['undoOf'], isNull);
  });
  test(
    'same-time keyset pagination never splits an edit or duplicates a group',
    () {
      var task = repo.createTask(const TaskDraft(title: '起点'));
      for (int i = 0; i < 61; i++) {
        task = repo.saveTask(task.copyWith(title: '第$i次', note: '正文$i'));
      }
      final first = repo.activities(taskId: task.id);
      expect(first, hasLength(60));
      repo.saveTask(task.copyWith(note: '晚到'));
      final second = repo.activities(taskId: task.id, cursor: first.last);
      final last = repo.activities(taskId: task.id, cursor: second.last);
      expect(
        [...first, ...second, ...last].map((e) => e.id).toSet(),
        hasLength(123),
      );
      expect(last.last.kind, 'create');
    },
  );
  test(
    'finishing the final open task creates a milestone, moving one away does not',
    () {
      final project = repo.createProject(name: '出行');
      final t = repo.createTask(TaskDraft(title: '路线', projectId: project.id));
      final other = repo.createTask(
        TaskDraft(title: '住宿', projectId: project.id),
      );
      repo.setCompleted(t.id, true);
      repo.saveTask(other.copyWith(projectId: 'inbox'));
      expect(
        repo.activities(projectId: project.id, kinds: {'projectComplete'}),
        isEmpty,
      );
      repo.setCompleted(t.id, false);
      repo.setCompleted(t.id, true);
      expect(
        repo.activities(projectId: project.id, kinds: {'projectComplete'}),
        hasLength(1),
      );
      repo.setCompleted(t.id, false);
      expect(
        repo.activities(projectId: project.id, kinds: {'projectReopen'}),
        hasLength(1),
      );
      expect(
        repo.activities(projectId: project.id, kinds: {'project'}).single.id,
        repo.activities(projectId: 'inbox', kinds: {'project'}).single.id,
      );
    },
  );
  List<Map<String, dynamic>> events(String id) => db.raw
      .select(
        'SELECT body FROM task_history_events WHERE task_id=? ORDER BY rowid',
        [id],
      )
      .map((r) => jsonDecode(r['body'] as String) as Map<String, dynamic>)
      .toList();

  test(
    'manual edits retain completing, reopening and text in separate stores',
    () {
      final task = repo.createTask(const TaskDraft(title: '市集', note: '待找回文字'));
      repo.saveTask(task.copyWith(title: '冬日市集', note: ''));
      repo.setCompleted(task.id, true);
      now = now.add(const Duration(minutes: 2));
      repo.setCompleted(task.id, false);
      final log = events(task.id);
      expect(log.map((e) => e['kind']), [
        'create',
        'title',
        'note',
        'complete',
        'reopen',
      ]);
      expect(log.first['source'], 'manual');
      expect(log[1]['operationId'], log[2]['operationId']);
      expect(jsonEncode(log), isNot(contains('待找回文字')));
      expect(repo.findById(task.id)!.completedAt, isNull);
      expect(
        log[3]['occurredAtUtc'],
        now.subtract(const Duration(minutes: 2)).millisecondsSinceEpoch,
      );
    },
  );
  test('assistant replay and no-op do not produce another creation', () {
    Map<String, dynamic> call() => repo.executeAgentOperation(
      operationId: 'op-create',
      toolName: 'createTask',
      arguments: const {},
      action: () {
        final task = repo.createTask(const TaskDraft(title: '助手'));
        return {'id': task.id};
      },
    );
    final id = call()['id'] as String;
    expect(call()['id'], id);
    repo.saveTask(repo.findById(id)!);
    expect(events(id).single['source'], 'assistant');
  });
  test('completion of a recurring instance retains its original identity', () {
    final task = repo.createTask(
      TaskDraft(
        title: '练习',
        dueDate: DateTime(2026, 12, 27),
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repo.setOccurrenceCompleted(task.id, '2026-12-27', true);
    repo.setOccurrenceCompleted(task.id, '2026-12-27', false);
    final log = events(task.id);
    expect(log.map((e) => e['kind']), ['create', 'complete', 'reopen']);
    expect(log.last['originalDate'], '2026-12-27');
  });
  test('a history failure rolls back task, child rows and outbox', () {
    db.raw.execute(
      "CREATE TRIGGER fail_history BEFORE INSERT ON task_history_events BEGIN SELECT RAISE(ABORT,'fail'); END",
    );
    expect(
      () => repo.createTask(const TaskDraft(title: '撤回')),
      throwsA(anything),
    );
    expect(repo.listActive(), isEmpty);
    expect(repo.pendingMutations(), isEmpty);
  });
}
