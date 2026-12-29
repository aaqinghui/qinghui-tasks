import 'dart:convert';
import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/task_sync_payload.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  test(
    'v5 personal profile is understood independently of task file versions',
    () {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final service = BackupService(TaskRepository(db));
      final data = jsonDecode(service.exportJson()) as Map;
      data['version'] = 5;
      data['profile'] = {'nickname': '小满'};
      expect(() => service.decode(jsonEncode(data)), returnsNormally);
      expect(BackupService.version, 1);
      final names = NicknameRepository(TaskRepository(db));
      names.edit('自己的昵称');
      final old = service.exportJson();
      expect(old, isNot(contains('自己的昵称')));
      for (final history in [true, false]) {
        final raw = service.exportJson(
          includeNickname: true,
          includeHistory: history,
        );
        expect(jsonDecode(raw)['version'], 5);
        expect(service.decode(raw).nickname, '自己的昵称');
      }
      service.importJson(jsonEncode(data));
      expect(names.value, '自己的昵称');
      service.importJson(jsonEncode(data), restoreNickname: true);
      expect(names.value, '小满');
      service.importJson(old, restoreNickname: true);
      expect(names.value, '小满');
      names.edit('');
      expect(
        service.decode(service.exportJson(includeNickname: true)).nickname,
        '',
      );
      data['profile'] = {'nickname': 1};
      expect(
        () => service.decode(jsonEncode(data)),
        throwsA(isA<BackupException>()),
      );
    },
  );
  test('Markdown source survives sync serialization and backup restore', () {
    final source = QhDatabase.inMemory();
    final target = QhDatabase.inMemory();
    addTearDown(source.close);
    addTearDown(target.close);
    final repository = TaskRepository(source);
    final restored = TaskRepository(target);
    const raw = '    code\r\n\r\n**原文**  \n\n{{checklist}}\n';
    final task = repository.createTask(
      const TaskDraft(
        title: '旅行',
        note: raw,
        checklistItems: [
          TaskChecklistItem(id: 'train', title: '订票', completed: true),
        ],
      ),
    );
    expect(taskSyncPayload(task, tags: const [])['note'], raw);
    BackupService(restored).importJson(BackupService(repository).exportJson());
    final copy = restored.listActive().single;
    expect(copy.note, raw);
    expect(copy.checklistItems.single.completed, isTrue);
  });

  test('exports and imports the personal backup without credentials', () {
    final source = QhDatabase.inMemory();
    final target = QhDatabase.inMemory();
    addTearDown(source.close);
    addTearDown(target.close);
    final sourceRepository = TaskRepository(source);
    final targetRepository = TaskRepository(target);
    final project = sourceRepository.createProject(name: '个人项目');
    final created = sourceRepository.createTask(
      TaskDraft(
        title: '备份往返',
        projectId: project.id,
        categoryId: 'study',
        priority: TaskPriority.high,
        dueDate: DateTime(2026, 12, 20),
        dueTimeMinutes: 15 * 60,
        labels: const ['备份', '重要'],
        checklistItems: const [TaskChecklistItem(id: 'step-1', title: '核对数据')],
        reminders: const [TaskReminder(id: 'rem-1', minuteOfDay: 14 * 60 + 30)],
      ),
    );
    final task = sourceRepository.saveTask(
      created.copyWith(
        deadlineDate: DateTime(2026, 12, 22),
        updatedAt: DateTime.now(),
      ),
    );
    sourceRepository.saveBackupExtras({
      'taskFilters': [
        {'id': 'filter-1', 'name': '重要工作'},
      ],
      'organizer': [
        {
          'kind': 'listTemplate',
          'id': 'tpl-1',
          'data': {'name': '周报模板'},
        },
      ],
    });
    final deleted = sourceRepository.createTask(
      const TaskDraft(title: '回收站任务'),
    );
    sourceRepository.moveToTrash(deleted.id);
    final purged = sourceRepository.createTask(
      const TaskDraft(title: '已彻底清除任务'),
    );
    sourceRepository.moveToTrash(purged.id);
    sourceRepository.purgeFromTrash(purged.id);

    final encoded = BackupService(sourceRepository).exportJson();
    expect(encoded, isNot(contains('secret')));
    expect(encoded, isNot(contains('password')));
    final result = BackupService(targetRepository).importJson(encoded);

    expect(result.imported, 3);
    expect(result.skipped, 0);
    final restored = targetRepository.findById(task.id)!;
    expect(restored.title, '备份往返');
    expect(restored.projectId, project.id);
    expect(restored.priority, TaskPriority.high);
    expect(restored.dueTimeMinutes, 15 * 60);
    expect(restored.deadlineDate, DateTime(2026, 12, 22));
    expect(restored.labels, ['备份', '重要']);
    expect(restored.checklistItems.single.completed, isFalse);
    expect(restored.reminders.single.minuteOfDay, 14 * 60 + 30);
    expect(targetRepository.findById(deleted.id)!.deleted, isTrue);
    expect(targetRepository.findById(purged.id)!.purged, isTrue);
    expect(targetRepository.pendingMutations(), hasLength(1));
    expect(
      targetRepository.pendingMutations().map(
        (mutation) => mutation['entity_id'],
      ),
      [task.id],
    );
    expect(targetRepository.pendingProjectMutations(), hasLength(1));
    expect(targetRepository.listSavedFilters().single.name, '重要工作');
    final extras = targetRepository.readBackupExtras();
    expect((extras['organizer'] as List).single['id'], 'tpl-1');

    final duplicate = BackupService(targetRepository).importJson(encoded);
    expect(duplicate.imported, 0);
    expect(duplicate.skipped, 3);
  });

  test('rejects unrelated or unsupported files', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final service = BackupService(TaskRepository(database));

    expect(
      () => service.decode('{"format":"other","version":1,"tasks":[]}'),
      throwsA(isA<BackupException>()),
    );
    expect(
      () => service.decode(
        jsonEncode({
          'format': BackupService.format,
          'version': 99,
          'tasks': [],
        }),
      ),
      throwsA(isA<BackupException>()),
    );
  });

  test('rejects calendar dates that roll over instead of normalizing them', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final service = BackupService(TaskRepository(database));
    final invalid = jsonEncode({
      'format': BackupService.format,
      'version': 1,
      'tasks': [
        {
          'id': 'bad-date',
          'title': '非法日期',
          'dueDate': '2026-02-30',
          'endDate': '2026-02-31',
        },
      ],
    });
    expect(() => service.decode(invalid), throwsA(isA<BackupException>()));
    expect(
      () => service.decode(
        jsonEncode({
          'format': BackupService.format,
          'version': 1,
          'tasks': [
            {
              'id': 'bad-repeat',
              'title': '非法重复日期',
              'repeatJson': jsonEncode({'until': '2026-04-31'}),
            },
          ],
        }),
      ),
      throwsA(isA<BackupException>()),
    );
  });

  test('maps Android backup tag ids to their readable names', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final service = BackupService(TaskRepository(database));
    final decoded = service.decode(
      jsonEncode({
        'format': BackupService.format,
        'version': 1,
        'tasks': [
          {
            'id': 'legacy-tag-task',
            'title': '旧标签任务',
            'projectId': 'inbox',
            'tagIdsJson': jsonEncode(['tag_week', '普通标签']),
          },
        ],
        'projects': [
          {
            'id': 'inbox',
            'name': '收集箱',
            'tags': [
              {'id': 'tag_week', 'name': '本周', 'color': '#123456'},
            ],
          },
        ],
      }),
    );
    expect(decoded.tasks.single.labels, ['本周', '普通标签']);
    expect(decoded.metadata.tags.single.name, '本周');
  });

  test('keeps parent links and enqueues them in the imported mutation', () {
    final source = QhDatabase.inMemory();
    final target = QhDatabase.inMemory();
    addTearDown(source.close);
    addTearDown(target.close);
    final sourceRepository = TaskRepository(source);
    final parent = sourceRepository.createTask(const TaskDraft(title: '父任务'));
    final child = sourceRepository.createTask(const TaskDraft(title: '子任务'));
    sourceRepository.saveTask(
      child.copyWith(parentId: parent.id, updatedAt: DateTime.now()),
    );

    final encoded = BackupService(sourceRepository).exportJson();
    final targetRepository = TaskRepository(target);
    BackupService(targetRepository).importJson(encoded);

    expect(targetRepository.findById(child.id)!.parentId, parent.id);
    final mutation = targetRepository.pendingMutations().firstWhere(
      (item) => item['entity_id'] == child.id,
    );
    final payload =
        jsonDecode(mutation['payload'] as String) as Map<String, dynamic>;
    expect(payload['parentId'], parent.id);
  });

  test('rolls back every backup section when task validation fails', () {
    final source = QhDatabase.inMemory();
    final target = QhDatabase.inMemory();
    addTearDown(source.close);
    addTearDown(target.close);
    final sourceRepository = TaskRepository(source);
    final first = sourceRepository.createTask(const TaskDraft(title: '甲'));
    final second = sourceRepository.createTask(const TaskDraft(title: '乙'));
    final encoded =
        jsonDecode(BackupService(sourceRepository).exportJson())
            as Map<String, dynamic>;
    final tasks = encoded['tasks'] as List<dynamic>;
    for (final task in tasks.cast<Map<String, dynamic>>()) {
      if (task['id'] == first.id) task['parentId'] = second.id;
      if (task['id'] == second.id) task['parentId'] = first.id;
    }
    encoded['taskFilters'] = [
      {'id': 'should-rollback', 'name': '不应残留'},
    ];

    final targetRepository = TaskRepository(target);
    final existing = targetRepository.createTask(
      const TaskDraft(title: '保留任务'),
    );
    expect(
      () => BackupService(targetRepository).importJson(jsonEncode(encoded)),
      throwsA(anything),
    );

    expect(targetRepository.listAllForBackup().map((item) => item.id), [
      existing.id,
    ]);
    expect(targetRepository.readBackupExtras(), isEmpty);
    expect(targetRepository.listConflicts(), isEmpty);
    expect(targetRepository.pendingMutations(), hasLength(1));
  });

  test(
    'round-trips organizer documents through unified and legacy backup fields',
    () {
      final source = QhDatabase.inMemory();
      final target = QhDatabase.inMemory();
      addTearDown(source.close);
      addTearDown(target.close);
      final sourceRepository = TaskRepository(source);
      final targetRepository = TaskRepository(target);
      sourceRepository.saveOrganizerDocument(
        kind: 'dayPlan',
        id: '2026-12-20',
        data: const {
          'items': [
            {'taskId': 'task-1'},
          ],
        },
      );
      sourceRepository.saveOrganizerDocument(
        kind: 'listTemplate',
        id: 'template-1',
        data: const {
          'name': '周报模板',
          'items': [
            {'key': 'a', 'title': '整理本周进展'},
          ],
        },
      );
      sourceRepository.saveOrganizerDocument(
        kind: 'boardColumns',
        id: 'project-1',
        data: const {
          'columns': [
            {'id': 'waiting', 'name': '等回复', 'sort': 10},
          ],
        },
      );

      final encoded = BackupService(sourceRepository).exportJson();
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;
      expect(decoded['organizer'], isA<List>());
      expect((decoded['dayPlans'] as List).single['id'], '2026-12-20');
      expect(BackupService(targetRepository).importJson(encoded).imported, 0);

      final plan = targetRepository.findOrganizerDocument(
        'dayPlan',
        '2026-12-20',
      );
      expect(plan?.data['items'], [
        {'taskId': 'task-1'},
      ]);
      expect(
        targetRepository
            .findOrganizerDocument('listTemplate', 'template-1')
            ?.data['name'],
        '周报模板',
      );
      expect(
        (targetRepository
                    .findOrganizerDocument('boardColumns', 'project-1')
                    ?.data['columns']
                as List)
            .single['name'],
        '等回复',
      );
      expect(targetRepository.pendingOrganizerMutations(), hasLength(3));
      BackupService(targetRepository).importJson(encoded);
      expect(targetRepository.pendingOrganizerMutations(), hasLength(3));
    },
  );
}
