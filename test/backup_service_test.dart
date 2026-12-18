import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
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
    final extras = targetRepository.readBackupExtras();
    expect((extras['taskFilters'] as List).single['name'], '重要工作');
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
