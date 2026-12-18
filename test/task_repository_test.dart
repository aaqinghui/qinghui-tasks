import 'dart:convert';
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
    expect(
      repository.pendingMutations().map((mutation) => mutation['operation']),
      ['upsert', 'delete', 'restore', 'delete'],
    );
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

  test(
    'creates projects locally without emitting an unsupported task mutation',
    () {
      repository.createProject(name: '个人项目');

      expect(repository.listProjects().map((item) => item.name), [
        '收集箱',
        '个人项目',
      ]);
      expect(repository.pendingMutations(), isEmpty);
      expect(repository.pendingProjectMutations(), hasLength(1));
      expect(
        () => repository.createProject(name: '个人项目'),
        throwsA(isA<TaskValidationException>()),
      );
    },
  );

  test('applies remote task pages without creating outbox mutations', () {
    repository.applyRemotePage([
      {
        'revision': 5,
        'entityType': 'task',
        'entityId': 'remote-1',
        'entityVersion': 2,
        'entity': {
          'id': 'remote-1',
          'title': '从服务端拉取',
          'note': '离线同步',
          'projectId': 'inbox',
          'categoryId': 'work',
          'status': 'open',
          'priority': 'medium',
          'pinned': false,
          'dueDate': '2026-12-20',
          'dueTime': '15:00',
          'timezone': 'Asia/Shanghai',
          'sortOrder': 0,
          'createdAt': '2026-12-19T00:00:00Z',
          'updatedAt': '2026-12-19T01:00:00Z',
          'version': 2,
          'checklistItems': [
            {
              'id': 'check-remote',
              'title': '远程步骤',
              'completed': false,
              'sortOrder': 0,
            },
          ],
          'reminderTimes': ['14:30'],
          'tagNames': ['同步'],
        },
      },
    ], 5);

    final task = repository.findById('remote-1')!;
    final state = repository.readSyncState();
    expect(task.title, '从服务端拉取');
    expect(task.dirty, isFalse);
    expect(task.version, 2);
    expect(task.dueTimeMinutes, 15 * 60);
    expect(task.checklistItems.single.title, '远程步骤');
    expect(task.reminders.single.minuteOfDay, 14 * 60 + 30);
    expect(task.labels, ['同步']);
    expect(repository.pendingMutations(), isEmpty);
    expect(state.lastRevision, 5);
  });

  test('keeps pending local edits when a remote page contains the same id', () {
    final local = repository.createTask(
      const TaskDraft(title: '本地新修改'),
      id: 'shared-task',
    );

    repository.applyRemotePage([
      {
        'revision': 8,
        'entityType': 'task',
        'entityId': local.id,
        'entityVersion': 4,
        'entity': {
          'id': local.id,
          'title': '服务端旧值',
          'projectId': 'inbox',
          'status': 'open',
          'version': 4,
        },
      },
    ], 8);

    expect(repository.findById(local.id)!.title, '本地新修改');
    expect(repository.pendingMutations(), hasLength(1));
    expect(repository.readSyncState().lastRevision, 8);
  });

  test(
    'resolves conflicts by keeping local or applying the server snapshot',
    () {
      final local = repository.createTask(const TaskDraft(title: '本地版本'));
      final mutationId =
          repository.pendingMutations().single['mutation_id'] as String;
      repository.markMutationConflict(mutationId, {
        'id': local.id,
        'title': '服务端版本',
        'projectId': 'inbox',
        'categoryId': 'life',
        'status': 'open',
        'priority': 'none',
        'pinned': false,
        'timezone': 'Asia/Shanghai',
        'version': 4,
        'updatedAt': '2026-12-19T02:00:00Z',
      });
      final conflict = repository.listConflicts().single;
      repository.resolveConflictKeepingLocal(conflict.id);
      expect(repository.findById(local.id)!.title, '本地版本');
      expect(repository.pendingMutations().single['base_version'], 4);
      expect(repository.listConflicts(), isEmpty);

      final nextMutation =
          repository.pendingMutations().single['mutation_id'] as String;
      repository.markMutationConflict(nextMutation, {
        'id': local.id,
        'title': '服务端最终版本',
        'projectId': 'inbox',
        'categoryId': 'life',
        'status': 'open',
        'priority': 'none',
        'pinned': false,
        'timezone': 'Asia/Shanghai',
        'version': 5,
        'updatedAt': '2026-12-19T03:00:00Z',
      });
      final second = repository.listConflicts().single;
      repository.resolveConflictWithServer(second.id);
      expect(repository.findById(local.id)!.title, '服务端最终版本');
      expect(repository.findById(local.id)!.dirty, isFalse);
      expect(repository.listConflicts(), isEmpty);
    },
  );

  test('completes one repeating occurrence without closing the series', () {
    final task = repository.createTask(
      TaskDraft(
        title: '每天整理',
        dueDate: DateTime(2026, 12, 20),
        repeatKind: TaskRepeatKind.daily,
      ),
    );

    final updated = repository.setOccurrenceCompleted(
      task.id,
      '2026-12-21',
      true,
    );

    expect(updated.status, TaskStatus.open);
    expect(updated.completedOccurrences, {'2026-12-21'});
    expect(updated.version, 2);
    final payload =
        jsonDecode(repository.pendingMutations().last['payload'] as String)
            as Map<String, dynamic>;
    expect((payload['repeat'] as Map)['type'], 'daily');
    expect(((payload['repeat'] as Map)['instances'] as Map)['2026-12-21'], {
      'completed': true,
    });
  });
}
