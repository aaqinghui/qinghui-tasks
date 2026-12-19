import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';

Task _task({
  required DateTime dueDate,
  required TaskRepeatKind repeatKind,
  int repeatInterval = 1,
  DateTime? repeatUntil,
  Map<String, dynamic> repeatConfig = const {},
  Set<String> completedOccurrences = const {},
}) {
  return Task(
    id: 'matrix-task',
    title: '矩阵任务',
    dueDate: dueDate,
    repeatKind: repeatKind,
    repeatInterval: repeatInterval,
    repeatUntil: repeatUntil,
    repeatConfig: repeatConfig,
    completedOccurrences: completedOccurrences,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}

void main() {
  final today = DateTime(2026, 12, 19);

  test(
    'completed latest occurrence does not resurrect a skipped older one',
    () {
      final task = _task(
        dueDate: addCalendarDays(today, -1),
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: today,
        completedOccurrences: {isoDate(today)},
      );
      expect(matrixDisplayTask(task, today), isNull);
    },
  );

  test('completed latest occurrence advances to the next future instance', () {
    final task = _task(
      dueDate: addCalendarDays(today, -1),
      repeatKind: TaskRepeatKind.daily,
      repeatUntil: addCalendarDays(today, 2),
      completedOccurrences: {isoDate(today)},
    );
    final projected = matrixDisplayTask(task, today);
    expect(projected, isNotNull);
    expect(projected!.occurrenceDate, isoDate(addCalendarDays(today, 1)));
    expect(projected.dueDate, addCalendarDays(today, 1));
  });

  test('abandoned latest occurrence does not resurrect an older open one', () {
    final task = _task(
      dueDate: addCalendarDays(today, -2),
      repeatKind: TaskRepeatKind.daily,
      repeatUntil: today,
      repeatConfig: {
        'instances': {
          isoDate(today): {'kanbanStatus': 'abandoned'},
        },
      },
    );
    expect(matrixDisplayTask(task, today), isNull);
  });

  test('finds next occurrence fifteen years in the future', () {
    final task = _task(
      dueDate: today,
      repeatKind: TaskRepeatKind.yearly,
      repeatInterval: 15,
      repeatUntil: DateTime(2080, 12, 31),
      completedOccurrences: {isoDate(today)},
    );
    final projected = matrixDisplayTask(task, today);
    expect(projected, isNotNull);
    expect(projected!.dueDate, DateTime(2041, 12, 19));
  });

  test('very old daily series still appears in the matrix', () {
    final task = _task(
      dueDate: DateTime(2000, 1, 1),
      repeatKind: TaskRepeatKind.daily,
      completedOccurrences: {isoDate(addCalendarDays(today, -1))},
    );
    final projected = matrixDisplayTask(task, today);
    expect(projected, isNotNull);
    expect(projected!.dueDate, today);
  });
}
