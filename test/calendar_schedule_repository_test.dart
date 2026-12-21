import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

void main() {
  test('scheduling a task writes a timed interval and restores it on undo', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(
      TaskDraft(
        title: '排期任务',
        dueDate: DateTime(2026, 12, 20),
        dueTimeMinutes: 9 * 60,
        endDate: DateTime(2026, 12, 20),
        endTimeMinutes: 10 * 60,
      ),
    );

    final scheduled = repository.scheduleTaskInterval(
      taskId: task.id,
      start: DateTime(2026, 12, 20, 11, 30),
      durationMinutes: 45,
    )!;
    expect(scheduled.task.dueDate, DateTime(2026, 12, 20));
    expect(scheduled.task.dueTimeMinutes, 11 * 60 + 30);
    expect(scheduled.task.endDate, DateTime(2026, 12, 20));
    expect(scheduled.task.endTimeMinutes, 12 * 60 + 15);

    expect(repository.undoTaskSchedule([scheduled.undo]), 1);
    final restored = repository.findById(task.id)!;
    expect(restored.dueTimeMinutes, 9 * 60);
    expect(restored.endTimeMinutes, 10 * 60);
  });

  test('occurrence scheduling writes an override and undo removes it', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(
      TaskDraft(
        title: '每日站会',
        dueDate: DateTime(2026, 12, 20),
        dueTimeMinutes: 9 * 60,
        endTimeMinutes: 9 * 60 + 30,
        repeatKind: TaskRepeatKind.daily,
        repeatConfig: const {'enabled': true, 'type': 'daily', 'interval': 1},
      ),
    );

    final scheduled = repository.scheduleTaskInterval(
      taskId: task.id,
      occurrenceDate: '2026-12-20',
      start: DateTime(2026, 12, 20, 13),
      durationMinutes: 60,
    )!;
    final override =
        (scheduled.task.repeatConfig['instances'] as Map)['2026-12-20'] as Map;
    expect(override['date'], '2026-12-20');
    expect(override['time'], '13:00');
    expect(override['endDate'], '2026-12-20');
    expect(override['endTime'], '14:00');

    expect(repository.undoTaskSchedule([scheduled.undo]), 1);
    final restored = repository.findById(task.id)!;
    expect(
      (restored.repeatConfig['instances'] as Map?)?.isEmpty ?? true,
      isTrue,
    );
  });

  test(
    'occurrence scheduling undo restores an explicit null endDate override',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final task = repository.createTask(
        TaskDraft(
          title: '每日站会',
          dueDate: DateTime(2026, 12, 20),
          endDate: DateTime(2026, 12, 22),
          repeatKind: TaskRepeatKind.daily,
          repeatConfig: const {
            'enabled': true,
            'type': 'daily',
            'interval': 1,
            'instances': {
              '2026-12-20': {'endDate': null},
            },
          },
        ),
      );

      final scheduled = repository.scheduleTaskInterval(
        taskId: task.id,
        occurrenceDate: '2026-12-20',
        start: DateTime(2026, 12, 20, 13),
        durationMinutes: 60,
      )!;
      final override =
          (scheduled.task.repeatConfig['instances'] as Map)['2026-12-20']
              as Map;
      expect(override['endDate'], '2026-12-20');

      expect(repository.undoTaskSchedule([scheduled.undo]), 1);
      final restored = repository.findById(task.id)!;
      final restoredOverride =
          (restored.repeatConfig['instances'] as Map)['2026-12-20'] as Map;
      expect(restoredOverride, {'endDate': null});

      final cleared = repository.setOccurrenceOverride(
        task.id,
        '2026-12-20',
        const {'endDate': null},
      );
      expect(
        (cleared.repeatConfig['instances'] as Map?)?.containsKey(
              '2026-12-20',
            ) ??
            false,
        isFalse,
      );
    },
  );

  test(
    'cross-day scheduling keeps the duration and exposes a wall-time span',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final task = repository.createTask(
        TaskDraft(title: '跨日排期', dueDate: DateTime(2026, 12, 20)),
      );
      final scheduled = repository.scheduleTaskInterval(
        taskId: task.id,
        start: DateTime(2026, 12, 20, 23, 30),
        durationMinutes: 90,
      )!;
      expect(scheduled.task.dueDate, DateTime(2026, 12, 20));
      expect(scheduled.task.dueTimeMinutes, 23 * 60 + 30);
      expect(scheduled.task.endDate, DateTime(2026, 12, 21));
      expect(scheduled.task.endTimeMinutes, 60);
      expect(isoDate(scheduled.task.endDate!), '2026-12-21');
    },
  );
}
