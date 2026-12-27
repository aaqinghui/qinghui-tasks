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

  test('closed series exposes only the reopened occurrences in the matrix', () {
    final original = addCalendarDays(today, -1);
    final task = _task(
      dueDate: original,
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: {
        'instances': {
          isoDate(original): {
            'date': isoDate(today),
            'completed': false,
            'priority': 'high',
          },
          isoDate(addCalendarDays(today, 4)): {'completed': false},
        },
      },
    ).copyWith(status: TaskStatus.completed);
    final displayed = matrixDisplayTask(task, today);
    expect(displayed?.occurrenceDate, isoDate(original));
    expect(displayed?.dueDate, today);
    expect(displayed?.priority, TaskPriority.high);
    expect(matrixDisplayTask(task.copyWith(deletedAt: today), today), isNull);
    final next = task.copyWith(
      repeatConfig: {
        'instances': {
          isoDate(original): {'completed': true},
          isoDate(addCalendarDays(today, 4)): {'completed': false},
        },
      },
    );
    expect(matrixDisplayTask(next, today)?.dueDate, addCalendarDays(today, 4));
    expect(matrixDisplayTask(task.copyWith(repeatConfig: {}), today), isNull);
  });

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
  test('matrix comparator uses dueDate fallback and endTime fallback', () {
    Task dated({
      required String id,
      DateTime? dueDate,
      DateTime? endDate,
      int? dueTimeMinutes,
      int? endTimeMinutes,
      bool pinned = false,
      String? parentId,
    }) {
      return Task(
        id: id,
        title: id,
        dueDate: dueDate,
        endDate: endDate,
        dueTimeMinutes: dueTimeMinutes,
        endTimeMinutes: endTimeMinutes,
        pinned: pinned,
        parentId: parentId,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
    }

    final laterDue = dated(id: 'later', dueDate: DateTime(2026, 12, 25));
    final earlierEnd = dated(
      id: 'end',
      endDate: DateTime(2026, 12, 20),
      endTimeMinutes: 9 * 60,
    );
    expect(compareMatrixTasks(earlierEnd, laterDue), lessThan(0));

    final evening = dated(
      id: 'evening',
      endDate: DateTime(2026, 12, 20),
      endTimeMinutes: 18 * 60,
    );
    expect(compareMatrixTasks(earlierEnd, evening), lessThan(0));

    final undated = dated(id: 'undated');
    expect(compareMatrixTasks(undated, earlierEnd), lessThan(0));

    final pinned = dated(
      id: 'pinned',
      dueDate: DateTime(2026, 12, 25),
      pinned: true,
    );
    expect(compareMatrixTasks(pinned, earlierEnd), lessThan(0));

    final root = dated(
      id: 'root',
      dueDate: DateTime(2026, 12, 21),
      pinned: true,
    );
    final child = dated(
      id: 'child',
      dueDate: DateTime(2026, 12, 26),
      parentId: 'root',
    );
    final roots = {'root': root};
    expect(
      compareMatrixTasks(child, laterDue, roots: roots),
      lessThan(0),
      reason: 'children sort with their root schedule',
    );
    final early = dated(id: 'early', dueDate: DateTime(2026, 12, 20));
    expect(
      compareMatrixTasks(child, early, roots: roots),
      greaterThan(0),
      reason: 'a pinned parent does not pin its child row',
    );
  });
}
