import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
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

  test('backup import cannot silently overwrite a newer server task', () {
    final sourceDatabase = QhDatabase.inMemory();
    addTearDown(sourceDatabase.close);
    final sourceRepository = TaskRepository(sourceDatabase);
    final imported = sourceRepository.createTask(
      const TaskDraft(title: '旧备份任务'),
    );
    final backup = BackupService(sourceRepository).exportJson();

    BackupService(repository).importJson(backup);
    expect(repository.pendingMutations(), hasLength(1));

    repository.applyRemotePage(
      [
        {
          'entityType': 'task',
          'entityId': imported.id,
          'operation': 'upsert',
          'entity': {
            'id': imported.id,
            'title': '服务器新标题',
            'projectId': 'inbox',
            'categoryId': 'life',
            'status': 'open',
            'priority': 'none',
            'timezone': 'Asia/Shanghai',
            'version': 9,
            'updatedBy': 'other-device',
            'createdAt': '2026-12-01T00:00:00Z',
            'updatedAt': '2026-12-19T01:00:00Z',
          },
        },
      ],
      10,
      deviceId: 'this-device',
    );

    expect(repository.findById(imported.id)!.title, '旧备份任务');
    expect(repository.pendingMutations(), isEmpty);
    expect(repository.listConflicts(), hasLength(1));
    expect(repository.listConflicts().single.entityId, imported.id);

    repository.resolveConflictKeepingLocal(
      repository.listConflicts().single.id,
    );
    final pending = repository.pendingMutations().single;
    expect(pending['operation'], 'upsert');
    expect(pending['base_version'], 9);
    expect(repository.findById(imported.id)!.title, '旧备份任务');
  });

  test('one conflict quarantines every pending edit for the entity', () {
    final task = repository.createTask(const TaskDraft(title: '原始'));
    repository.saveTask(
      task.copyWith(title: '本地第二版', updatedAt: DateTime.now()),
    );
    repository.saveTask(
      repository
          .findById(task.id)!
          .copyWith(title: '本地第三版', updatedAt: DateTime.now()),
    );
    expect(repository.pendingMutations(), hasLength(3));

    final first = repository.pendingMutations().first;
    repository.markMutationConflict(first['mutation_id'] as String, {
      'id': task.id,
      'title': '服务器版本',
      'projectId': 'inbox',
      'status': 'open',
      'version': 5,
      'deletedAt': null,
      'purgedAt': null,
    });

    expect(repository.pendingMutations(), isEmpty);
    expect(repository.listConflicts(), hasLength(1));
    final states = database.raw.select(
      'SELECT state FROM sync_outbox WHERE entity_id = ?',
      [task.id],
    );
    expect(states.map((row) => row['state']), everyElement('conflict'));

    repository.resolveConflictKeepingLocal(
      repository.listConflicts().single.id,
    );
    final pending = repository.pendingMutations();
    expect(pending, hasLength(1));
    expect(pending.single['base_version'], 5);
    expect(repository.findById(task.id)!.title, '本地第三版');
  });

  test('own echo acknowledges pending steps without losing newer edits', () {
    repository.applyRemotePage(
      [
        {
          'entityType': 'task',
          'entityId': 'echo-task',
          'operation': 'upsert',
          'entity': {
            'id': 'echo-task',
            'title': '服务器第五版',
            'projectId': 'inbox',
            'status': 'open',
            'version': 5,
            'updatedBy': 'other-device',
            'updatedAt': '2026-12-19T00:00:00Z',
          },
        },
      ],
      5,
      deviceId: 'this-device',
    );
    final base = repository.findById('echo-task')!;
    repository.saveTask(
      base.copyWith(title: '本地第六版', updatedAt: DateTime.now()),
    );
    repository.saveTask(
      repository
          .findById('echo-task')!
          .copyWith(title: '本地第七版', updatedAt: DateTime.now()),
    );
    expect(repository.pendingMutations(), hasLength(2));

    repository.applyRemotePage(
      [
        {
          'entityType': 'task',
          'entityId': 'echo-task',
          'operation': 'upsert',
          'entity': {
            'id': 'echo-task',
            'title': '本地第六版',
            'projectId': 'inbox',
            'status': 'open',
            'version': 6,
            'updatedBy': 'this-device',
            'updatedAt': '2026-12-19T00:01:00Z',
          },
        },
      ],
      6,
      deviceId: 'this-device',
    );

    expect(repository.findById('echo-task')!.title, '本地第七版');
    expect(repository.pendingMutations(), hasLength(1));
    expect(repository.pendingMutations().single['base_version'], 6);

    repository.applyRemotePage(
      [
        {
          'entityType': 'task',
          'entityId': 'echo-task',
          'operation': 'upsert',
          'entity': {
            'id': 'echo-task',
            'title': '本地第七版',
            'projectId': 'inbox',
            'status': 'open',
            'version': 7,
            'updatedBy': 'this-device',
            'updatedAt': '2026-12-19T00:02:00Z',
          },
        },
      ],
      7,
      deviceId: 'this-device',
    );
    expect(repository.pendingMutations(), isEmpty);
    expect(repository.findById('echo-task')!.version, 7);
    expect(repository.findById('echo-task')!.dirty, isFalse);
  });

  test('push echoes replace stale local state after an acknowledgement', () {
    final task = repository.createTask(const TaskDraft(title: '丢失回执'));
    repository.markMutationsDone(
      repository.pendingMutations().map((row) => row['mutation_id'] as String),
    );
    repository.applyPushEchoes([
      {
        'id': task.id,
        'title': '服务器最终版本',
        'projectId': 'inbox',
        'status': 'open',
        'version': 8,
        'updatedAt': '2026-12-19T03:00:00Z',
      },
    ]);

    final applied = repository.findById(task.id)!;
    expect(applied.title, '服务器最终版本');
    expect(applied.version, 8);
    expect(applied.dirty, isFalse);
    expect(repository.pendingMutations(), isEmpty);
  });

  test('task sync payload uses kanbanColumnId and full tag replacement', () {
    final task = repository.createTask(
      const TaskDraft(
        title: '协议字段',
        kanbanColumnId: 'doing',
        labels: ['工作', '重要'],
      ),
    );
    final payload =
        jsonDecode(repository.pendingMutations().single['payload'] as String)
            as Map<String, dynamic>;
    expect(payload['kanbanColumnId'], 'doing');
    expect(payload['tagIds'], isEmpty);
    expect(payload['tagNames'], ['工作', '重要']);

    repository.applyRemotePage([
      {
        'entityType': 'task',
        'entityId': 'remote-fields',
        'operation': 'upsert',
        'entity': {
          'id': 'remote-fields',
          'title': '远端字段',
          'projectId': 'inbox',
          'status': 'open',
          'kanbanColumnId': 'review',
          'tagIds': [],
          'tagNames': ['同步'],
          'version': 2,
          'updatedAt': '2026-12-19T00:00:00Z',
        },
      },
    ], 2);
    var remote = repository.findById('remote-fields')!;
    expect(remote.kanbanColumnId, 'review');
    expect(remote.labels, ['同步']);

    repository.applyRemotePage([
      {
        'entityType': 'task',
        'entityId': 'remote-fields',
        'operation': 'upsert',
        'entity': {
          'id': 'remote-fields',
          'title': '远端字段',
          'projectId': 'inbox',
          'status': 'cancelled',
          'completed': false,
          'kanbanColumnId': 'review',
          'tagNames': [],
          'version': 3,
          'updatedAt': '2026-12-19T00:01:00Z',
        },
      },
    ], 3);
    remote = repository.findById('remote-fields')!;
    expect(remote.status, TaskStatus.cancelled);
    expect(remote.kanbanColumnId, isEmpty);
    expect(remote.labels, isEmpty);
    expect(repository.findById(task.id)!.kanbanColumnId, 'doing');
  });

  test('delete conflict keeps a delete mutation and restore uses restore', () {
    final deleted = repository.createTask(const TaskDraft(title: '本地保留删除'));
    repository.moveToTrash(deleted.id);
    repository.markMutationConflict(
      repository.pendingMutations().last['mutation_id'] as String,
      {
        'id': deleted.id,
        'title': '服务器仍活动',
        'projectId': 'inbox',
        'status': 'open',
        'version': 5,
        'deletedAt': null,
        'purgedAt': null,
      },
    );
    repository.resolveConflictKeepingLocal(
      repository.listConflicts().single.id,
    );
    final deleteMutation = repository.pendingMutations().single;
    expect(deleteMutation['operation'], 'delete');
    expect(deleteMutation['base_version'], 5);
    expect(
      (jsonDecode(deleteMutation['payload'] as String) as Map).containsKey(
        'purgedAt',
      ),
      isFalse,
    );

    final active = repository.createTask(const TaskDraft(title: '本地保留活动'));
    repository.applyRemotePage(
      [
        {
          'entityType': 'task',
          'entityId': active.id,
          'operation': 'delete',
          'entity': {
            'id': active.id,
            'title': '服务器已删除',
            'projectId': 'inbox',
            'status': 'open',
            'version': 5,
            'updatedBy': 'other-device',
            'deletedAt': '2026-12-19T00:00:00Z',
          },
        },
      ],
      6,
      deviceId: 'this-device',
    );
    final activeConflict = repository.listConflicts().singleWhere(
      (conflict) => conflict.entityId == active.id,
    );
    repository.resolveConflictKeepingLocal(activeConflict.id);
    final restoreMutation = repository
        .pendingMutations()
        .where((row) => row['entity_id'] == active.id)
        .single;
    expect(restoreMutation['operation'], 'restore');
    expect(restoreMutation['base_version'], 5);
  });

  test('undoing a purge clears purgedAt as a soft-delete change', () {
    final task = repository.createTask(const TaskDraft(title: '撤销永久删除'));
    repository.moveToTrash(task.id);
    final purged = repository.purgeTasksFromTrash([task.id]);
    expect(purged, hasLength(1));
    final purgeMutation = repository.pendingMutations().last;
    expect(
      (jsonDecode(purgeMutation['payload'] as String) as Map).containsKey(
        'purgedAt',
      ),
      isTrue,
    );

    repository.restorePurgedTasks(purged);
    final restored = repository.findById(task.id)!;
    expect(restored.deleted, isTrue);
    expect(restored.purged, isFalse);
    final undoMutation = repository.pendingMutations().last;
    expect(undoMutation['operation'], 'delete');
    expect(
      (jsonDecode(undoMutation['payload'] as String) as Map).containsKey(
        'purgedAt',
      ),
      isFalse,
    );

    repository.restorePurgedTasks(purged);
    expect(repository.pendingMutations(), hasLength(4));
  });

  test(
    'backup import preserves existing project archive, order and folder',
    () {
      final sourceDatabase = QhDatabase.inMemory();
      addTearDown(sourceDatabase.close);
      final source = TaskRepository(sourceDatabase);
      final sourceFolder = source.saveProjectFolder(name: '来源文件夹');
      final sourceProject = source.createProject(
        name: '来源清单',
        folderId: sourceFolder.id,
      );
      source.createTask(TaskDraft(title: '来源任务', projectId: sourceProject.id));
      final backup = BackupService(source).exportJson();

      final localFolder = repository.saveProjectFolder(name: '本地文件夹');
      repository.ensureProjectMetadata(
        id: sourceProject.id,
        name: '已归档清单',
        color: '#123456',
        sortOrder: 42,
        archived: true,
        folderId: localFolder.id,
      );
      BackupService(repository).importJson(backup);

      final project = repository
          .listProjects(includeArchived: true)
          .singleWhere((item) => item.id == sourceProject.id);
      expect(project.archived, isTrue);
      expect(project.sortOrder, 42);
      expect(project.folderId, localFolder.id);
      expect(project.name, '已归档清单');
    },
  );

  test('remote metadata preserves dirty folder edits and the upload queue', () {
    final local = repository.saveProjectFolder(name: '本地新建');
    expect(repository.pendingMutations(), isEmpty);
    expect(repository.pendingProjectMutations(), isEmpty);
    expect(repository.pendingOrganizerMutations(), isEmpty);
    expect(repository.pendingMetadataMutations(), isEmpty);

    repository.applyRemoteMetadata({
      'folders': [
        {
          'id': local.id,
          'name': '远端同名文件夹',
          'icon': '📁',
          'parentId': '',
          'sort': 5,
          'collapsed': false,
          'version': 2,
          'modifiedAt': DateTime.now().millisecondsSinceEpoch + 100000,
        },
      ],
    });
    final merged = repository.findProjectFolder(local.id)!;
    expect(merged.name, '本地新建');
    expect(merged.dirty, isTrue);
    expect(repository.pendingFolderMutations(), hasLength(1));
  });

  test(
    'keeping local content after a delete conflict survives restore echo',
    () {
      final task = repository.createTask(
        const TaskDraft(title: 'initial', note: 'old note'),
      );
      repository.markMutationsDone(
        repository.pendingMutations().map(
          (row) => row['mutation_id'] as String,
        ),
      );
      repository.applyRemotePage(
        [
          {
            'entityType': 'task',
            'entityId': task.id,
            'operation': 'upsert',
            'entity': {
              'id': task.id,
              'title': 'initial',
              'note': 'old note',
              'projectId': 'inbox',
              'categoryId': 'life',
              'status': 'open',
              'priority': 'none',
              'timezone': 'Asia/Shanghai',
              'version': 5,
              'createdAt': '2026-12-19T00:00:00Z',
              'updatedAt': '2026-12-19T00:00:00Z',
            },
          },
        ],
        5,
        deviceId: 'other-device',
      );
      repository.saveTask(
        repository
            .findById(task.id)!
            .copyWith(title: 'newer local title', note: 'important local note'),
      );
      repository.applyRemotePage(
        [
          {
            'entityType': 'task',
            'entityId': task.id,
            'operation': 'delete',
            'entity': {
              'id': task.id,
              'title': 'initial',
              'projectId': 'inbox',
              'categoryId': 'life',
              'status': 'open',
              'version': 6,
              'deletedAt': '2026-12-19T01:00:00Z',
              'updatedAt': '2026-12-19T01:00:00Z',
            },
          },
        ],
        6,
        deviceId: 'other-device',
      );
      repository.resolveConflictKeepingLocal(
        repository.listConflicts().single.id,
      );
      final restore = repository.pendingMutations().single;
      expect(restore['operation'], 'restore');
      expect(restore['base_version'], 6);

      repository.acknowledgeTaskPush(
        sent: [restore],
        entities: [
          {
            'id': task.id,
            'title': 'initial',
            'note': 'old note',
            'projectId': 'inbox',
            'categoryId': 'life',
            'status': 'open',
            'priority': 'none',
            'timezone': 'Asia/Shanghai',
            'version': 7,
            'createdAt': '2026-12-19T00:00:00Z',
            'updatedAt': '2026-12-19T01:01:00Z',
            'deletedAt': null,
            'purgedAt': null,
            'checklistItems': const <Object?>[],
            'reminderTimes': const <Object?>[],
            'tagIds': const <Object?>[],
            'tagNames': const <Object?>[],
          },
        ],
      );

      final kept = repository.findById(task.id)!;
      expect(kept.title, 'newer local title');
      expect(kept.note, 'important local note');
      final followUp = repository.pendingMutations().single;
      expect(followUp['operation'], 'upsert');
      expect(followUp['base_version'], 7);
      final payload =
          jsonDecode(followUp['payload'] as String) as Map<String, dynamic>;
      expect(payload['title'], 'newer local title');
      expect(payload['note'], 'important local note');
    },
  );

  test('push acknowledgement keeps an edit queued while the request flew', () {
    final task = repository.createTask(const TaskDraft(title: '第一版'));
    final first = repository.pendingMutations().single;
    repository.saveTask(repository.findById(task.id)!.copyWith(title: '第二版'));
    final second = repository.pendingMutations().last;

    repository.acknowledgeTaskPush(
      sent: [first],
      entities: [
        {
          'id': task.id,
          'title': '第一版',
          'projectId': 'inbox',
          'categoryId': 'life',
          'status': 'open',
          'version': 1,
          'updatedAt': '2026-12-19T00:00:00Z',
        },
      ],
    );
    expect(repository.findById(task.id)!.title, '第二版');
    expect(
      repository.pendingMutations().single['mutation_id'],
      second['mutation_id'],
    );

    repository.acknowledgeTaskPush(
      sent: [second],
      entities: [
        {
          'id': task.id,
          'title': '第二版',
          'projectId': 'inbox',
          'categoryId': 'life',
          'status': 'open',
          'version': 2,
          'updatedAt': '2026-12-19T00:01:00Z',
        },
      ],
    );
    final applied = repository.findById(task.id)!;
    expect(applied.title, '第二版');
    expect(applied.version, 2);
    expect(applied.dirty, isFalse);
    expect(repository.pendingMutations(), isEmpty);
  });

  test('legacy minimal delete records keep local content and relations', () {
    final task = repository.createTask(
      const TaskDraft(
        title: '保留附件信息',
        note: '备注不能丢',
        labels: ['工作'],
        checklistItems: [
          TaskChecklistItem(id: 'c1', title: '检查项', sortOrder: 0),
        ],
        reminders: [TaskReminder(id: 'r1', minuteOfDay: 9 * 60)],
      ),
    );
    repository.markMutationsDone(
      repository.pendingMutations().map((row) => row['mutation_id'] as String),
    );
    repository.applyRemotePage(
      [
        {
          'entityType': 'task',
          'entityId': task.id,
          'operation': 'delete',
          'entity': {
            'id': task.id,
            'version': 4,
            'deletedAt': '2026-12-19T03:00:00Z',
          },
        },
      ],
      8,
      deviceId: 'other-device',
    );
    final deleted = repository.findById(task.id)!;
    expect(deleted.deleted, isTrue);
    expect(deleted.version, 4);
    expect(deleted.note, '备注不能丢');
    expect(deleted.labels, ['工作']);
    expect(deleted.checklistItems.single.title, '检查项');
    expect(deleted.reminders.single.minuteOfDay, 9 * 60);
  });

  test('restoring a pulled tombstone uses the restore protocol operation', () {
    final source = repository.createTask(const TaskDraft(title: '远端删除后恢复'));
    repository.markMutationsDone(
      repository.pendingMutations().map((row) => row['mutation_id'] as String),
    );
    repository.applyRemotePage(
      [
        {
          'entityType': 'task',
          'entityId': source.id,
          'operation': 'delete',
          'entity': {
            'id': source.id,
            'title': '远端删除后恢复',
            'projectId': 'inbox',
            'status': 'open',
            'version': 4,
            'updatedBy': 'other-device',
            'deletedAt': '2026-12-19T03:00:00Z',
          },
        },
      ],
      9,
      deviceId: 'other-device',
    );
    expect(repository.pendingMutations(), isEmpty);
    expect(repository.findById(source.id)!.deleted, isTrue);

    repository.restoreFromTrash(source.id);
    final restore = repository.pendingMutations().single;
    expect(restore['operation'], 'restore');
    expect(restore['base_version'], 4);
  });

  test('permanent rejection drops only the rejected mutation', () {
    final bad = repository.createTask(const TaskDraft(title: '坏任务'));
    final good = repository.createTask(const TaskDraft(title: '好任务'));
    final badMutation = repository.pendingMutations().singleWhere(
      (row) => row['entity_id'] == bad.id,
    );
    repository.rejectTaskMutation(badMutation['mutation_id'] as String);
    final pending = repository.pendingMutations();
    expect(pending.single['entity_id'], good.id);
    expect(repository.findById(bad.id)!.dirty, isFalse);
  });
}
