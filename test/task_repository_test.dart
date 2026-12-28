import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:qinghui_tasks/domain/services/task_definition.dart';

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

  test('native completion targets one repeating occurrence only', () {
    final task = repository.createTask(
      TaskDraft(
        title: '每日站会',
        dueDate: DateTime(2026, 12, 19),
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    final definitionKey = taskOccurrenceKey(
      task.copyWith(occurrenceDate: '2026-12-19', updatedAt: task.updatedAt),
    );

    final result = repository.applyNativeCommand(
      commandId: 'occurrence-command-1',
      type: 'complete',
      taskId: task.id,
      occurrenceDate: '2026-12-19',
      definitionKey: definitionKey,
      expectedVersion: task.version,
      issuedAt: 100,
    );
    final updated = repository.findById(task.id)!;
    expect(result.status, 'applied');
    expect(updated.status, TaskStatus.open);
    expect(updated.completedOccurrences, {'2026-12-19'});
    expect(updated.occurrenceRevisions, {'2026-12-19': 1});
    expect(updated.version, 2);

    final replay = repository.applyNativeCommand(
      commandId: 'occurrence-command-1',
      type: 'complete',
      taskId: task.id,
      occurrenceDate: '2026-12-19',
      definitionKey: definitionKey,
      expectedVersion: task.version,
      issuedAt: 100,
    );
    expect(replay.status, 'applied');
    expect(replay.version, 2);

    final duplicate = repository.applyNativeCommand(
      commandId: 'occurrence-command-2',
      type: 'complete',
      taskId: task.id,
      occurrenceDate: '2026-12-19',
      definitionKey: definitionKey,
      expectedVersion: updated.version,
      issuedAt: 101,
    );
    expect(duplicate.status, 'stale');
    expect(repository.findById(task.id)!.version, 2);

    final restored = repository.setOccurrenceCompleted(
      task.id,
      '2026-12-19',
      false,
    );
    expect(restored.completedOccurrences, isEmpty);
    expect(restored.occurrenceRevisions, {'2026-12-19': 2});
    final oldAfterRestore = repository.applyNativeCommand(
      commandId: 'occurrence-command-restored',
      type: 'complete',
      taskId: task.id,
      occurrenceDate: '2026-12-19',
      definitionKey: definitionKey,
      expectedVersion: restored.version,
      issuedAt: 102,
    );
    expect(oldAfterRestore.status, 'stale');
    expect(repository.findById(task.id)!.completedOccurrences, isEmpty);

    final freshGuard = taskOccurrenceKey(
      restored.copyWith(
        occurrenceDate: '2026-12-19',
        updatedAt: restored.updatedAt,
      ),
    );
    final invalid = repository.applyNativeCommand(
      commandId: 'occurrence-command-3',
      type: 'complete',
      taskId: task.id,
      occurrenceDate: 'not-a-date',
      definitionKey: freshGuard,
      expectedVersion: restored.version,
      issuedAt: 103,
    );
    expect(invalid.status, 'rejected');

    final completedAgain = repository.applyNativeCommand(
      commandId: 'occurrence-command-4',
      type: 'complete',
      taskId: task.id,
      occurrenceDate: '2026-12-19',
      definitionKey: freshGuard,
      expectedVersion: restored.version,
      issuedAt: 104,
    );
    expect(completedAgain.status, 'applied');

    final nextOccurrence = repository.applyNativeCommand(
      commandId: 'occurrence-command-5',
      type: 'complete',
      taskId: task.id,
      occurrenceDate: '2026-12-20',
      definitionKey: definitionKey,
      expectedVersion: task.version,
      issuedAt: 105,
    );
    expect(nextOccurrence.status, 'applied');
    expect(repository.findById(task.id)!.completedOccurrences, {
      '2026-12-19',
      '2026-12-20',
    });

    final legacy = repository.applyNativeCommand(
      commandId: 'occurrence-command-6',
      type: 'complete',
      taskId: task.id,
      expectedVersion: repository.findById(task.id)!.version,
      issuedAt: 106,
    );
    expect(legacy.status, 'rejected');
    expect(repository.findById(task.id)!.status, TaskStatus.open);
  });

  test(
    'widget completes a reopened day without reopening its closed parent',
    () {
      final day = DateTime(2026, 12, 19);
      final original = repository.createTask(
        TaskDraft(title: '浇水', dueDate: day, repeatKind: TaskRepeatKind.daily),
      );
      repository.setCompleted(original.id, true);
      final current = repository.setOccurrenceCompleted(
        original.id,
        '2026-12-19',
        false,
      );
      expect(RecurrenceProjector.occurrenceAt(current, day)!.isOpen, isTrue);
      final receipt = repository.applyNativeCommand(
        commandId: 'widget-reopened-day',
        type: 'complete',
        taskId: current.id,
        expectedVersion: current.version,
        issuedAt: 32,
        occurrenceDate: '2026-12-19',
        definitionKey: taskOccurrenceKeyFor(current, '2026-12-19'),
      );
      expect(receipt.status, 'applied');
      final stored = repository.findById(original.id)!;
      expect(RecurrenceProjector.occurrenceAt(stored, day)!.completed, isTrue);
      expect(stored.completed, isTrue);
    },
  );

  test('planner occurrence guard matches the persisted series definition', () {
    final task = repository.createTask(
      TaskDraft(
        title: '跨日重复规则',
        dueDate: DateTime(2026, 12, 19),
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    final projected = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 12, 19),
      end: DateTime(2026, 12, 20),
    ).singleWhere((item) => item.occurrenceDate == '2026-12-20');

    final result = repository.applyNativeCommand(
      commandId: 'projected-occurrence-1',
      type: 'complete',
      taskId: projected.id,
      occurrenceDate: projected.occurrenceDate,
      definitionKey: taskOccurrenceKey(projected),
      expectedVersion: projected.version,
      issuedAt: 200,
    );

    expect(result.status, 'applied');
    expect(repository.findById(task.id)!.completedOccurrences, {'2026-12-20'});
    expect(repository.findById(task.id)!.status, TaskStatus.open);
  });

  test('reminder echo keeps stable ids and the occurrence guard', () {
    final task = repository.createTask(
      TaskDraft(
        title: '提醒同步回显',
        dueDate: DateTime(2026, 12, 19),
        reminders: const [
          TaskReminder(id: 'stable-reminder-id', minuteOfDay: 9 * 60),
        ],
      ),
    );
    final before = taskOccurrenceKeyFor(task, '');
    repository.applyRemotePage([
      {
        'entityType': 'task',
        'entityId': task.id,
        'entityVersion': 2,
        'entity': {
          'id': task.id,
          'title': task.title,
          'projectId': 'inbox',
          'categoryId': 'life',
          'status': 'open',
          'priority': 'none',
          'pinned': false,
          'dueDate': '2026-12-19',
          'timezone': 'Asia/Shanghai',
          'reminderTimes': ['09:00'],
          'version': 2,
          'updatedAt': '2026-12-19T01:00:00Z',
        },
      },
    ], 1);

    final echoed = repository.findById(task.id)!;
    expect(echoed.reminders.single.id, 'stable-reminder-id');
    expect(taskOccurrenceKeyFor(echoed, ''), before);
  });

  test('instance override bumps only that occurrence guard', () {
    final task = repository.createTask(
      TaskDraft(
        title: '实例覆盖守卫',
        dueDate: DateTime(2026, 12, 19),
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    final oldGuard = taskOccurrenceKeyFor(task, '2026-12-20');
    final otherGuard = taskOccurrenceKeyFor(task, '2026-12-21');

    final changed = repository.setOccurrenceOverride(
      task.id,
      '2026-12-20',
      const {'title': '仅今天修改'},
    );
    final newGuard = taskOccurrenceKeyFor(changed, '2026-12-20');
    expect(changed.occurrenceRevisions['2026-12-20'], 1);
    expect(newGuard, isNot(oldGuard));
    expect(taskOccurrenceKeyFor(changed, '2026-12-21'), otherGuard);
    final oldCommand = repository.applyNativeCommand(
      commandId: 'override-old-guard',
      type: 'complete',
      taskId: task.id,
      occurrenceDate: '2026-12-20',
      definitionKey: oldGuard,
      expectedVersion: task.version,
      issuedAt: 300,
    );
    expect(oldCommand.status, 'stale');
  });

  test('completing one occurrence bumps its guard exactly once', () {
    final task = repository.createTask(
      TaskDraft(
        title: '实例完成守卫',
        dueDate: DateTime(2026, 12, 19),
        repeatKind: TaskRepeatKind.daily,
      ),
    );

    final completed = repository.setOccurrenceCompleted(
      task.id,
      '2026-12-20',
      true,
    );
    final repeated = repository.setOccurrenceCompleted(
      task.id,
      '2026-12-20',
      true,
    );

    expect(completed.occurrenceRevisions['2026-12-20'], 1);
    expect(repeated.occurrenceRevisions['2026-12-20'], 1);
    expect(
      taskOccurrenceKeyFor(repeated, '2026-12-20'),
      taskOccurrenceKeyFor(completed, '2026-12-20'),
    );
  });

  test('reorders active tasks with stable gaps and outbox mutations', () {
    final first = repository.createTask(const TaskDraft(title: '第一'));
    final second = repository.createTask(const TaskDraft(title: '第二'));
    final third = repository.createTask(const TaskDraft(title: '第三'));
    final before = repository.pendingMutations().length;

    repository.reorderTasks([third.id, first.id, second.id]);

    final ordered = repository.listActive().map((item) => item.title).toList();
    expect(ordered, ['第三', '第一', '第二']);
    expect(
      repository.findById(third.id)!.sortOrder <
          repository.findById(first.id)!.sortOrder,
      isTrue,
    );
    expect(repository.pendingMutations().length, greaterThan(before));
  });

  test('moves one task relative to a visible target with sparse ordering', () {
    final first = repository.createTask(const TaskDraft(title: '第一'));
    final second = repository.createTask(const TaskDraft(title: '第二'));
    final third = repository.createTask(const TaskDraft(title: '第三'));
    repository.reorderTasks([first.id, second.id, third.id]);

    final beforeMove = repository.pendingMutations().length;
    repository.moveTaskRelative(third.id, first.id, before: true);

    expect(repository.listActive().map((task) => task.id).take(3), [
      third.id,
      first.id,
      second.id,
    ]);
    expect(repository.pendingMutations().length, beforeMove + 1);

    repository.moveTaskRelative(first.id, second.id, before: false);
    expect(repository.listActive().map((task) => task.id).take(3), [
      third.id,
      second.id,
      first.id,
    ]);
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

  test(
    'updates project metadata through outbox and keeps archived tasks editable',
    () {
      final project = repository.createProject(name: '旧清单');
      final task = repository.createTask(
        TaskDraft(title: '归档中的任务', projectId: project.id),
      );
      final createdMutation = repository.pendingProjectMutations().single;

      final updated = repository.updateProject(
        id: project.id,
        name: '新清单',
        color: '#E67E22',
        archived: true,
      );

      expect(updated.name, '新清单');
      expect(updated.color, '#E67E22');
      expect(updated.archived, isTrue);
      expect(
        repository.listProjects().map((item) => item.id),
        isNot(contains(project.id)),
      );
      expect(
        repository
            .listProjects(includeArchived: true)
            .singleWhere((item) => item.id == project.id)
            .archived,
        isTrue,
      );
      final mutations = repository.pendingProjectMutations();
      expect(mutations, hasLength(2));
      expect(mutations.last['operation'], 'update');
      expect(mutations.last['base_version'], 1);
      final payload =
          jsonDecode(mutations.last['payload'] as String)
              as Map<String, dynamic>;
      expect(payload['name'], '新清单');
      expect(payload['color'], '#E67E22');
      expect(payload['archived'], true);

      final versionWhilePending =
          database.raw.select('SELECT dirty FROM projects WHERE id = ?', [
                project.id,
              ]).single['dirty']
              as int;
      expect(versionWhilePending, 1);
      repository.markProjectMutationsDone([
        createdMutation['mutation_id'] as String,
      ]);
      final stillDirty =
          database.raw.select('SELECT dirty FROM projects WHERE id = ?', [
                project.id,
              ]).single['dirty']
              as int;
      expect(stillDirty, 1);
      repository.markProjectMutationsDone([
        mutations.last['mutation_id'] as String,
      ]);
      final clean =
          database.raw.select('SELECT dirty FROM projects WHERE id = ?', [
                project.id,
              ]).single['dirty']
              as int;
      expect(clean, 0);

      final edited = repository.saveTask(
        task.copyWith(title: '归档后仍可编辑', updatedAt: DateTime.now()),
      );
      expect(edited.title, '归档后仍可编辑');
      expect(
        () => repository.createTask(
          TaskDraft(title: '不能新建', projectId: project.id),
        ),
        throwsA(isA<TaskValidationException>()),
      );
      expect(
        () => repository.updateProject(id: 'inbox', name: '不允许'),
        throwsA(isA<TaskValidationException>()),
      );

      final conflicted = repository.createProject(name: '冲突清单');
      final conflictMutation = repository.pendingProjectMutations().last;
      repository.markProjectMutationConflict(
        conflictMutation['mutation_id'] as String,
        {
          'id': conflicted.id,
          'name': '服务端冲突清单',
          'color': '#4D6EF5',
          'archived': false,
          'version': 1,
        },
      );
      expect(
        () => repository.updateProject(id: conflicted.id, name: '冲突后改名'),
        throwsA(isA<TaskValidationException>()),
      );
      repository.resolveConflictWithServer(
        repository
            .listConflicts()
            .firstWhere((conflict) => conflict.entityId == conflicted.id)
            .id,
      );
      final afterResolve = repository.updateProject(
        id: conflicted.id,
        name: '解决后改名',
      );
      expect(afterResolve.name, '解决后改名');

      repository.applyRemotePage([
        {
          'entityType': 'project',
          'entityId': project.id,
          'entity': {
            'id': project.id,
            'name': '远端恢复',
            'color': '#27AE60',
            'archived': false,
            'version': 4,
            'modifiedAt': 1790000000123,
          },
        },
      ], 4);
      final remote = repository
          .listProjects(includeArchived: true)
          .singleWhere((item) => item.id == project.id);
      expect(remote.name, '远端恢复');
      expect(remote.color, '#27AE60');
      expect(remote.archived, isFalse);
      expect(
        database.raw.select(
          'SELECT version, updated_at FROM projects WHERE id = ?',
          [project.id],
        ).single['updated_at'],
        1790000000123,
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
    expect(repository.pendingMutations(), isEmpty);
    expect(repository.listConflicts(), hasLength(1));
    expect(repository.listConflicts().single.entityId, local.id);
    expect(repository.readSyncState().lastRevision, 8);
  });

  test(
    'resolves conflicts by keeping local or applying the server snapshot',
    () {
      final local = repository.createTask(const TaskDraft(title: '本地版本'));
      repository.saveTask(
        local.copyWith(title: '本地第二版', updatedAt: DateTime.now()),
      );
      final pending = repository.pendingMutations();
      final serverSnapshot = {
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
      };
      for (final mutation in pending) {
        repository.markMutationConflict(
          mutation['mutation_id'] as String,
          serverSnapshot,
        );
      }
      expect(repository.listConflicts(), hasLength(1));
      final conflict = repository.listConflicts().first;
      repository.resolveConflictKeepingLocal(conflict.id);
      expect(repository.findById(local.id)!.title, '本地第二版');
      expect(repository.findById(local.id)!.version, 5);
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

  test('refuses to bind one local database to a different sync workspace', () {
    repository.createTask(const TaskDraft(title: '账号 A 的本地任务'));
    repository.configureSync(
      serverUrl: 'https://a.example.com',
      workspaceId: 'workspace-a',
    );
    expect(repository.pendingMutations().single['workspace_id'], 'workspace-a');
    expect(
      () => repository.configureSync(
        serverUrl: 'https://b.example.com',
        workspaceId: 'workspace-b',
      ),
      throwsA(isA<SyncDataSpaceMismatchException>()),
    );
    expect(repository.readSyncState().workspaceId, 'workspace-a');
    expect(repository.pendingMutations().single['workspace_id'], 'workspace-a');
  });

  test('preserves unknown repeat settings and instance overrides on edit', () {
    repository.applyRemotePage([
      {
        'entityType': 'task',
        'entityId': 'repeat-extra',
        'entityVersion': 3,
        'entity': {
          'id': 'repeat-extra',
          'title': '农历生日',
          'projectId': 'inbox',
          'status': 'open',
          'dueDate': '2026-12-20',
          'timezone': 'Asia/Shanghai',
          'version': 3,
          'repeat': {
            'enabled': true,
            'type': 'yearly_lunar',
            'endCount': 20,
            'excludeDates': ['2027-03-01'],
            'instances': {
              '2026-12-20': {'title': '改成农历生日提醒', 'deadlineDate': '2026-12-25'},
            },
          },
        },
      },
    ], 1);

    repository.setOccurrenceCompleted('repeat-extra', '2026-12-20', true);
    final payload =
        jsonDecode(repository.pendingMutations().single['payload'] as String)
            as Map<String, dynamic>;
    final repeat = payload['repeat'] as Map<String, dynamic>;
    expect(repeat['type'], 'yearly_lunar');
    expect(repeat['endCount'], 20);
    expect(repeat['excludeDates'], ['2027-03-01']);
    final instance =
        (repeat['instances'] as Map)['2026-12-20'] as Map<String, dynamic>;
    expect(instance['title'], '改成农历生日提醒');
    expect(instance['deadlineDate'], '2026-12-25');
    expect(instance['completed'], isTrue);
  });

  test('rejects an old completion action after the task was reopened', () {
    final task = repository.createTask(const TaskDraft(title: '重新打开'));
    repository.setCompleted(task.id, true);
    repository.setCompleted(task.id, false);

    final result = repository.applyNativeCommand(
      commandId: 'old-notification-command',
      type: 'complete',
      taskId: task.id,
      expectedVersion: task.version,
      issuedAt: 100,
    );

    expect(result.status, 'stale');
    expect(repository.findById(task.id)!.status, TaskStatus.open);
    expect(repository.findById(task.id)!.version, 3);
  });

  test(
    'organizer documents use outbox, remote cursor and local precedence',
    () {
      final saved = repository.saveOrganizerDocument(
        kind: 'dayPlan',
        id: '2026-12-20',
        data: const {
          'items': [
            {'taskId': 'task-1'},
          ],
        },
      );
      expect(saved.version, 1);
      expect(saved.dirty, isTrue);
      expect(repository.pendingOrganizerMutations(), hasLength(1));

      final mutationId =
          repository.pendingOrganizerMutations().single['mutation_id']
              as String;
      repository.markOrganizerMutationsDone([mutationId]);
      expect(
        repository.findOrganizerDocument('dayPlan', '2026-12-20')!.dirty,
        isFalse,
      );

      repository.applyRemoteOrganizerPage([
        {
          'revision': 7,
          'entity': {
            'kind': 'listTemplate',
            'id': 'template-remote',
            'version': 3,
            'modifiedAt': 1000,
            'data': {'name': '远程模板', 'items': []},
          },
        },
      ], 7);
      expect(repository.readSyncState().organizerCursor, 7);
      final remote = repository.findOrganizerDocument(
        'listTemplate',
        'template-remote',
      )!;
      expect(remote.version, 3);
      expect(remote.dirty, isFalse);

      repository.saveOrganizerDocument(
        kind: 'dayPlan',
        id: '2026-12-20',
        data: const {
          'items': [
            {'taskId': 'local-task'},
          ],
        },
      );
      repository.applyRemoteOrganizerPage([
        {
          'revision': 8,
          'entity': {
            'kind': 'dayPlan',
            'id': '2026-12-20',
            'version': 9,
            'modifiedAt': 2000,
            'data': {
              'items': [
                {'taskId': 'remote-task'},
              ],
            },
          },
        },
      ], 8);
      final kept = repository.findOrganizerDocument('dayPlan', '2026-12-20')!;
      expect(kept.version, 2);
      expect((kept.data['items'] as List).single['taskId'], 'local-task');
    },
  );

  test('organizer conflict resolution replaces all pending mutations', () {
    repository.saveOrganizerDocument(
      kind: 'dayPlan',
      id: '2026-12-21',
      data: const {
        'items': [
          {'taskId': 'first'},
        ],
      },
    );
    repository.saveOrganizerDocument(
      kind: 'dayPlan',
      id: '2026-12-21',
      data: const {
        'items': [
          {'taskId': 'second'},
        ],
      },
    );
    final pending = repository.pendingOrganizerMutations();
    expect(pending, hasLength(2));
    final serverEntity = {
      'kind': 'dayPlan',
      'id': '2026-12-21',
      'version': 5,
      'modifiedAt': 3000,
      'data': {
        'items': [
          {'taskId': 'server'},
        ],
      },
    };
    for (final mutation in pending) {
      repository.markOrganizerConflict(
        mutation['mutation_id'] as String,
        serverEntity,
      );
    }
    expect(repository.listConflicts(), hasLength(1));

    repository.resolveConflictKeepingLocal(repository.listConflicts().first.id);
    final next = repository.pendingOrganizerMutations();
    expect(next, hasLength(1));
    expect(next.single['base_version'], 5);
    final kept = repository.findOrganizerDocument('dayPlan', '2026-12-21')!;
    expect(kept.version, 6);
    expect((kept.data['items'] as List).single['taskId'], 'second');

    repository.markOrganizerConflict(
      next.single['mutation_id'] as String,
      serverEntity,
    );
    repository.resolveConflictWithServer(repository.listConflicts().single.id);
    expect(repository.pendingOrganizerMutations(), isEmpty);
    final server = repository.findOrganizerDocument('dayPlan', '2026-12-21')!;
    expect(server.version, 5);
    expect((server.data['items'] as List).single['taskId'], 'server');
  });
}
