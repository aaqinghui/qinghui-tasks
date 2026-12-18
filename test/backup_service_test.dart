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
    final task = sourceRepository.createTask(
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
    final deleted = sourceRepository.createTask(
      const TaskDraft(title: '回收站任务'),
    );
    sourceRepository.moveToTrash(deleted.id);

    final encoded = BackupService(sourceRepository).exportJson();
    expect(encoded, isNot(contains('secret')));
    expect(encoded, isNot(contains('password')));
    final result = BackupService(targetRepository).importJson(encoded);

    expect(result.imported, 2);
    expect(result.skipped, 0);
    final restored = targetRepository.findById(task.id)!;
    expect(restored.title, '备份往返');
    expect(restored.projectId, project.id);
    expect(restored.priority, TaskPriority.high);
    expect(restored.dueTimeMinutes, 15 * 60);
    expect(restored.labels, ['备份', '重要']);
    expect(restored.checklistItems.single.completed, isFalse);
    expect(restored.reminders.single.minuteOfDay, 14 * 60 + 30);
    expect(targetRepository.findById(deleted.id)!.deleted, isTrue);
    expect(targetRepository.pendingMutations(), hasLength(2));

    final duplicate = BackupService(targetRepository).importJson(encoded);
    expect(duplicate.imported, 0);
    expect(duplicate.skipped, 2);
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
}
