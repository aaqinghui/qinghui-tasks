import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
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

  test('recurring occurrence moved to todo clears inherited column', () {
    final today = DateTime(2026, 12, 19);
    final task = repository.createTask(
      TaskDraft(
        title: '进行中的循环任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        kanbanColumnId: 'doing',
      ),
    );
    final date = isoDate(today);

    final moved = repository.moveOccurrenceToColumn(task.id, date, '');
    final occurrence = RecurrenceProjector.occurrenceAt(moved, today)!;
    expect(occurrence.kanbanColumnId, '');
    expect(occurrence.status, TaskStatus.open);
    final instance = (moved.repeatConfig['instances'] as Map)[date] as Map;
    expect(instance['kanbanStatus'], '');

    final restored = repository.restoreOccurrenceBoardMove(
      task.id,
      date,
      overrideFields: const {},
      inCompletionTable: false,
    );
    expect(
      RecurrenceProjector.occurrenceAt(restored, today)!.kanbanColumnId,
      'doing',
    );
  });

  test('abandoned series occurrence can move back to todo', () {
    final today = DateTime(2026, 12, 19);
    final series = repository.createTask(
      TaskDraft(
        title: '放弃的循环任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repository.moveTaskToColumn(
      series.id,
      'abandoned',
      projectId: series.projectId,
    );
    final date = isoDate(today);

    final moved = repository.moveOccurrenceToColumn(series.id, date, '');
    final occurrence = RecurrenceProjector.occurrenceAt(moved, today)!;
    expect(occurrence.status, TaskStatus.open);
    expect(occurrence.kanbanColumnId, '');
    expect(moved.status, TaskStatus.cancelled);

    final restored = repository.restoreOccurrenceBoardMove(
      series.id,
      date,
      overrideFields: const {},
      inCompletionTable: false,
    );
    expect(
      RecurrenceProjector.occurrenceAt(restored, today)!.status,
      TaskStatus.cancelled,
    );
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

  test('root board move reads fresh fields and undo guards later moves', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(
      TaskDraft(title: '旧标题', kanbanColumnId: 'short_term'),
    );
    repository.saveTask(task.copyWith(title: '同步后的标题'));
    final mutationsBefore = repository.pendingMutations().length;

    final moved = repository.moveTaskToColumn(
      task.id,
      'doing',
      projectId: task.projectId,
    );
    expect(moved.title, '同步后的标题');
    expect(moved.kanbanColumnId, 'doing');
    expect(repository.pendingMutations().length, mutationsBefore + 1);

    final noop = repository.moveTaskToColumn(
      task.id,
      'doing',
      projectId: task.projectId,
    );
    expect(noop.version, moved.version);
    expect(repository.pendingMutations().length, mutationsBefore + 1);

    final restored = repository.restoreTaskBoardMove(
      task.id,
      projectId: moved.projectId,
      expectedStatus: moved.status,
      expectedKanbanColumnId: moved.kanbanColumnId,
      status: TaskStatus.open,
      completedAt: null,
      kanbanColumnId: 'short_term',
    );
    expect(restored.kanbanColumnId, 'short_term');
    expect(restored.title, '同步后的标题');

    final completed = repository.moveTaskToColumn(
      task.id,
      'completed',
      projectId: task.projectId,
    );
    expect(completed.status, TaskStatus.completed);
    expect(completed.completedAt, isNotNull);
    expect(completed.kanbanColumnId, '');
    repository.moveTaskToColumn(task.id, 'doing', projectId: task.projectId);
    expect(
      () => repository.restoreTaskBoardMove(
        task.id,
        projectId: completed.projectId,
        expectedStatus: completed.status,
        expectedKanbanColumnId: completed.kanbanColumnId,
        status: TaskStatus.open,
        completedAt: null,
        kanbanColumnId: 'short_term',
      ),
      throwsA(isA<TaskValidationException>()),
    );
    expect(repository.findById(task.id)!.kanbanColumnId, 'doing');
  });

  test(
    'occurrence board move is one transaction and rolls back on failure',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final date = isoDate(today);
      final series = repository.createTask(
        TaskDraft(
          title: '原子实例看板',
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      final mutationsBefore = repository.pendingMutations().length;
      final moved = repository.moveOccurrenceToColumn(
        series.id,
        date,
        'completed',
      );
      expect(repository.pendingMutations().length, mutationsBefore + 1);
      final instance = (moved.repeatConfig['instances'] as Map)[date] as Map;
      expect(instance['kanbanStatus'], 'completed');
      expect(moved.completedOccurrences, {date});

      final before = repository.findById(series.id)!;
      final beforeMutations = repository.pendingMutations().length;
      database.raw.execute('''
      CREATE TRIGGER fail_board_outbox BEFORE INSERT ON sync_outbox
      WHEN NEW.entity_id = '${series.id}'
      BEGIN
        SELECT RAISE(ABORT, 'outbox unavailable');
      END
    ''');
      expect(
        () => repository.moveOccurrenceToColumn(series.id, date, 'short_term'),
        throwsA(anything),
      );
      final stored = repository.findById(series.id)!;
      expect(stored.repeatConfig, equals(before.repeatConfig));
      expect(stored.completedOccurrences, equals(before.completedOccurrences));
      expect(repository.pendingMutations().length, beforeMutations);
    },
  );

  test('deleted series refuses board moves and occurrence restore', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final date = isoDate(today);
    final series = repository.createTask(
      TaskDraft(
        title: '删除后看板',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repository.moveToTrash(series.id);
    final mutationsBefore = repository.pendingMutations().length;
    expect(
      () => repository.moveTaskToColumn(
        series.id,
        'doing',
        projectId: series.projectId,
      ),
      throwsA(
        isA<TaskValidationException>().having(
          (error) => error.message,
          'message',
          '任务已不可用',
        ),
      ),
    );
    expect(
      () => repository.moveOccurrenceToColumn(series.id, date, 'doing'),
      throwsA(isA<TaskValidationException>()),
    );
    expect(
      () => repository.restoreOccurrenceBoardMove(
        series.id,
        date,
        overrideFields: const {},
        inCompletionTable: false,
      ),
      throwsA(isA<TaskValidationException>()),
    );
    expect(repository.pendingMutations().length, mutationsBefore);
  });

  test('abandoned series projects cancelled occurrences until cleared', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final tomorrow = dateOnly(DateTime(today.year, today.month, today.day + 1));
    final series = repository.createTask(
      TaskDraft(
        title: '放弃系列',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: tomorrow,
      ),
    );
    final abandoned = repository.moveTaskToColumn(
      series.id,
      'abandoned',
      projectId: series.projectId,
    );
    expect(abandoned.status, TaskStatus.cancelled);
    final projected = RecurrenceProjector.projectRange(
      [abandoned],
      start: today,
      end: tomorrow,
    );
    expect(projected, hasLength(2));
    expect(
      projected.every((task) => task.status == TaskStatus.cancelled),
      isTrue,
    );

    repository.setOccurrenceOverride(series.id, isoDate(today), {
      'kanbanStatus': '',
    });
    final reopened = repository.findById(series.id)!;
    expect(
      RecurrenceProjector.occurrenceAt(reopened, today)?.status,
      TaskStatus.open,
    );
    expect(
      RecurrenceProjector.occurrenceAt(reopened, tomorrow)?.status,
      TaskStatus.cancelled,
    );
  });

  test('root board move rejects stale project and removed columns', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(const TaskDraft(title: '过期看板'));
    final mutationsBefore = repository.pendingMutations().length;
    expect(
      () => repository.moveTaskToColumn(
        task.id,
        'doing',
        projectId: 'another-project',
      ),
      throwsA(
        isA<TaskValidationException>().having(
          (error) => error.message,
          'message',
          '任务已移出清单',
        ),
      ),
    );
    expect(
      () => repository.moveTaskToColumn(
        task.id,
        'removed-column',
        projectId: task.projectId,
      ),
      throwsA(
        isA<TaskValidationException>().having(
          (error) => error.message,
          'message',
          '看板列已不可用',
        ),
      ),
    );
    expect(repository.pendingMutations().length, mutationsBefore);
  });
}
