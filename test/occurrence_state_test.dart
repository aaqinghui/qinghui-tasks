import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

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

  test('completed series can move one occurrence back to todo', () {
    final task = repository.createTask(
      TaskDraft(
        title: '每日站会',
        dueDate: DateTime(2026, 12, 19),
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repository.setCompleted(task.id, true);

    final saved = repository.moveOccurrenceToColumn(task.id, '2026-12-19', '');
    final occurrence = RecurrenceProjector.occurrenceAt(
      saved,
      DateTime(2026, 12, 19),
    )!;

    expect(occurrence.completed, isFalse);
    expect(occurrence.status, TaskStatus.open);
    expect(repository.findById(task.id)!.completed, isTrue);
  });

  test('sync echo instance completion can be cleared locally', () {
    final task = repository.createTask(
      TaskDraft(
        title: '同步回显实例',
        dueDate: DateTime(2026, 12, 20),
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repository.markMutationsDone(
      repository.pendingMutations().map((row) => row['mutation_id'] as String),
    );
    repository.applyRemotePage([
      {
        'entityType': 'task',
        'entityId': task.id,
        'operation': 'upsert',
        'entity': {
          'id': task.id,
          'title': '同步回显实例',
          'projectId': 'inbox',
          'categoryId': 'life',
          'status': 'open',
          'dueDate': '2026-12-20',
          'version': 2,
          'updatedAt': '2026-12-19T00:00:00Z',
          'repeat': {
            'enabled': true,
            'type': 'daily',
            'interval': 1,
            'instances': {
              '2026-12-20': {'completed': true},
            },
          },
        },
      },
    ], 2);
    expect(repository.findById(task.id)!.completedOccurrences, {'2026-12-20'});

    final reopened = repository.setOccurrenceCompleted(
      task.id,
      '2026-12-20',
      false,
    );
    expect(reopened.completedOccurrences, isEmpty);
    final instances = reopened.repeatConfig['instances'];
    expect(instances is Map && instances.containsKey('2026-12-20'), isFalse);
    final occurrence = RecurrenceProjector.occurrenceAt(
      reopened,
      DateTime(2026, 12, 20),
    )!;
    expect(occurrence.completed, isFalse);
  });
  test('restoring occurrence board move removes inherited column override', () {
    final today = DateTime(2026, 12, 19);
    final task = repository.createTask(
      TaskDraft(
        title: '循环任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        kanbanColumnId: 'doing',
      ),
    );
    final date = '2026-12-19';
    repository.moveOccurrenceToColumn(task.id, date, 'completed');
    expect(repository.findById(task.id)!.completedOccurrences, contains(date));
    repository.moveOccurrenceToColumn(task.id, date, 'short_term');
    final occurrence = RecurrenceProjector.occurrenceAt(
      repository.findById(task.id)!,
      today,
    )!;
    expect(occurrence.kanbanColumnId, 'short_term');

    final restored = repository.restoreOccurrenceBoardMove(
      task.id,
      date,
      overrideFields: const {},
      inCompletionTable: false,
    );
    final rawInstances = restored.repeatConfig['instances'];
    final instance = rawInstances is Map ? rawInstances[date] : null;
    expect(instance is Map && instance.containsKey('kanbanStatus'), isFalse);
    final moved = repository.saveTask(
      restored.copyWith(kanbanColumnId: 'long_term'),
    );
    final inherited = RecurrenceProjector.occurrenceAt(moved, today)!;
    expect(inherited.kanbanColumnId, 'long_term');
    expect(inherited.completed, isFalse);
  });
}
