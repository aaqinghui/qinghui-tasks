import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

Task _task({
  required DateTime dueDate,
  required TaskRepeatKind repeatKind,
  DateTime? endDate,
  int repeatInterval = 1,
  DateTime? repeatUntil,
  Map<String, dynamic> repeatConfig = const {},
  Set<String> completedOccurrences = const {},
}) {
  return Task(
    id: 'task',
    title: '测试任务',
    dueDate: dueDate,
    endDate: endDate,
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
  test(
    'old daily anchor still projects into today, upcoming and month window',
    () {
      final task = _task(
        dueDate: DateTime(2026, 1, 1),
        repeatKind: TaskRepeatKind.daily,
      );
      final today = DateTime(2026, 12, 19);

      final todayOccurrences = RecurrenceProjector.projectRange(
        [task],
        start: today,
        end: today,
        maxPerTask: 64,
      );
      expect(todayOccurrences.map((item) => item.occurrenceDate), [
        '2026-12-19',
      ]);

      final upcoming = RecurrenceProjector.projectRange(
        [task],
        start: addCalendarDays(today, 1),
        end: addCalendarDays(today, 7),
        maxPerTask: 64,
      );
      expect(upcoming, hasLength(7));
      expect(upcoming.first.occurrenceDate, '2026-12-20');
      expect(upcoming.last.occurrenceDate, '2026-12-26');

      final month = RecurrenceProjector.projectRange(
        [task],
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 31),
        maxPerTask: 1000,
      );
      expect(month, hasLength(31));
    },
  );

  test('long daily series beyond 5000 occurrences keeps current windows', () {
    final task = _task(
      dueDate: DateTime(2000, 1, 1),
      repeatKind: TaskRepeatKind.daily,
    );
    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 12, 19),
      end: DateTime(2026, 12, 25),
      maxPerTask: 64,
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-12-19',
      '2026-12-20',
      '2026-12-21',
      '2026-12-22',
      '2026-12-23',
      '2026-12-24',
      '2026-12-25',
    ]);
  });

  test('weekly weekDays selects configured weekdays', () {
    final task = _task(
      dueDate: DateTime(2026, 11, 16),
      repeatKind: TaskRepeatKind.weekly,
      repeatConfig: const {
        'weekDays': [1, 3, 5],
      },
    );
    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 11, 16),
      end: DateTime(2026, 11, 22),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-11-16',
      '2026-11-18',
      '2026-11-20',
    ]);
  });

  test('monthly monthDays clamps to short months with count limit', () {
    final task = _task(
      dueDate: DateTime(2026, 1, 31),
      repeatKind: TaskRepeatKind.monthly,
      repeatConfig: const {
        'monthDays': [31],
        'endType': 'count',
        'endCount': 3,
      },
    );
    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 1, 1),
      end: DateTime(2026, 6, 30),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-01-31',
      '2026-02-28',
      '2026-03-31',
    ]);
  });

  test('yearly leap-day rule only matches leap years', () {
    final task = _task(
      dueDate: DateTime(2024, 2, 29),
      repeatKind: TaskRepeatKind.yearly,
      repeatConfig: const {
        'months': [2],
        'monthDays': [29],
        'endType': 'never',
      },
    );
    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2024, 1, 1),
      end: DateTime(2028, 12, 31),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2024-02-29',
      '2028-02-29',
    ]);
  });

  test('moved instance from outside the queried range is included', () {
    final task = _task(
      dueDate: DateTime(2026, 11, 2),
      repeatKind: TaskRepeatKind.weekly,
      repeatConfig: const {
        'weekDays': [1],
        'instances': {
          '2026-11-02': {'date': '2026-11-20', 'title': '已调整'},
        },
      },
    );
    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 11, 20),
      end: DateTime(2026, 11, 20),
    );
    expect(occurrences, hasLength(1));
    expect(occurrences.single.occurrenceDate, '2026-11-02');
    expect(occurrences.single.dueDate, DateTime(2026, 11, 20));
    expect(occurrences.single.title, '已调整');
  });

  test('occurrenceAt honors rules, exclusions, count and overrides', () {
    final task = _task(
      dueDate: DateTime(2026, 11, 16),
      repeatKind: TaskRepeatKind.weekly,
      repeatConfig: const {
        'weekDays': [1, 3, 5],
        'excludeDates': ['2026-11-20'],
        'instances': {
          '2026-11-18': {'date': '2026-11-21', 'title': '改期'},
        },
      },
    );
    expect(
      RecurrenceProjector.occurrenceAt(task, DateTime(2026, 11, 19)),
      isNull,
    );
    expect(
      RecurrenceProjector.occurrenceAt(task, DateTime(2026, 11, 20)),
      isNull,
    );
    final moved = RecurrenceProjector.occurrenceAt(
      task,
      DateTime(2026, 11, 18),
    );
    expect(moved, isNotNull);
    expect(moved!.occurrenceDate, '2026-11-18');
    expect(moved.dueDate, DateTime(2026, 11, 21));
    expect(moved.title, '改期');

    final counted = _task(
      dueDate: DateTime(2026, 12, 1),
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: const {'endType': 'count', 'endCount': 2},
    );
    expect(
      RecurrenceProjector.occurrenceAt(counted, DateTime(2026, 12, 2)),
      isNotNull,
    );
    expect(
      RecurrenceProjector.occurrenceAt(counted, DateTime(2026, 12, 3)),
      isNull,
    );
  });
}
