import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  late QhDatabase database;
  late TaskRepository repository;

  setUp(() {
    database = QhDatabase.inMemory();
    repository = TaskRepository(database);
  });

  tearDown(() {
    database.close();
  });

  test('seeds inbox and shared categories', () {
    expect(repository.listProjects().map((project) => project.id), ['inbox']);
    expect(repository.listCategories().map((category) => category.name), [
      '工作',
      '学习',
      '生活',
    ]);
  });

  test('create writes task and durable mutation in one transaction', () {
    final task = repository.createTask(
      const TaskDraft(title: '整理本周项目计划', categoryId: 'life'),
    );

    expect(repository.listActive().single.id, task.id);
    expect(task.version, 1);
    final pending = repository.pendingMutations();
    expect(pending, hasLength(1));
    expect(pending.single['entity_id'], task.id);
    expect(pending.single['base_version'], 0);
  });

  test('rolls task back when outbox insertion fails', () {
    database.raw.execute('''
      CREATE TRIGGER fail_outbox BEFORE INSERT ON sync_outbox
      BEGIN
        SELECT RAISE(ABORT, 'outbox unavailable');
      END
    ''');

    expect(
      () => repository.createTask(const TaskDraft(title: '不能半提交')),
      throwsA(anything),
    );
    expect(repository.listActive(), isEmpty);
  });

  test('complete and undo produce new versions and mutations', () {
    final created = repository.createTask(const TaskDraft(title: '回复设计评审'));

    final completed = repository.setCompleted(created.id, true);
    expect(completed.status, TaskStatus.completed);
    expect(completed.completedAt, isNotNull);
    expect(completed.version, 2);

    final reopened = repository.setCompleted(created.id, false);
    expect(reopened.status, TaskStatus.open);
    expect(reopened.completedAt, isNull);
    expect(reopened.version, 3);
    expect(repository.pendingMutations(), hasLength(3));
  });

  test('trash restore and purge keep task data recoverable', () {
    final created = repository.createTask(const TaskDraft(title: '稍后删除'));
    final deleted = repository.moveToTrash(created.id);
    expect(deleted.deletedAt, isNotNull);
    expect(repository.listActive(), isEmpty);
    expect(repository.listTrash().single.id, created.id);

    final restored = repository.restoreFromTrash(created.id);
    expect(restored.deletedAt, isNull);
    expect(repository.listActive().single.id, created.id);

    repository.purgeFromTrash(created.id);
    expect(repository.listTrash(), isEmpty);
    expect(repository.findById(created.id), isNotNull);
    expect(repository.findById(created.id)!.purged, isTrue);
  });

  test('persists tasks and child entities across database reopen', () {
    final directory = Directory.systemTemp.createTempSync('qinghui_db_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = p.join(directory.path, 'tasks.db');

    final first = QhDatabase.open(path);
    final firstRepository = TaskRepository(first);
    final saved = firstRepository.createTask(
      const TaskDraft(
        title: '持久化任务',
        labels: ['项目A', '重要'],
        checklistItems: [TaskChecklistItem(id: 'check-1', title: '步骤一')],
        reminders: [TaskReminder(id: 'rem-1', minuteOfDay: 540)],
      ),
    );
    first.close();

    final second = QhDatabase.open(path);
    addTearDown(second.close);
    final reopened = TaskRepository(second).findById(saved.id)!;
    expect(reopened.title, '持久化任务');
    expect(reopened.labels, ['重要', '项目A']);
    expect(reopened.checklistItems.single.title, '步骤一');
    expect(reopened.reminders.single.minuteOfDay, 540);
    expect(second.integrityCheck(), 'ok');
  });

  test('native completion is receipted and replayed only once', () {
    final task = repository.createTask(const TaskDraft(title: '从通知完成'));

    final first = repository.applyNativeCommand(
      commandId: 'command-0001',
      type: 'complete',
      taskId: task.id,
      expectedVersion: task.version,
      issuedAt: 100,
    );
    final replay = repository.applyNativeCommand(
      commandId: 'command-0001',
      type: 'complete',
      taskId: task.id,
      expectedVersion: task.version,
      issuedAt: 100,
    );

    expect(first.status, 'applied');
    expect(first.version, 2);
    expect(replay.version, 2);
    expect(repository.findById(task.id)!.version, 2);
    expect(repository.pendingMutations(), hasLength(2));
    expect(
      () => repository.applyNativeCommand(
        commandId: 'command-0001',
        type: 'snooze',
        taskId: task.id,
        expectedVersion: task.version,
        issuedAt: 100,
      ),
      throwsA(isA<NativeCommandConflictException>()),
    );
  });
}
