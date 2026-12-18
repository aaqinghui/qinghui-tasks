import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

void main() {
  test('monthly recurrence clamps to the last day without drifting', () {
    final task = Task(
      id: 'monthly',
      title: '月末结算',
      dueDate: DateTime(2026, 1, 31),
      repeatKind: TaskRepeatKind.monthly,
      repeatInterval: 1,
      repeatUntil: DateTime(2026, 5),
      completedOccurrences: const {'2026-02-28'},
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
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
      '2026-04-30',
    ]);
    expect(occurrences[1].completed, isTrue);
    expect(occurrences[2].completed, isFalse);
  });

  test('weekly interval and until boundary stay deterministic', () {
    final task = Task(
      id: 'weekly',
      title: '每周回顾',
      dueDate: DateTime(2026, 12, 7),
      repeatKind: TaskRepeatKind.weekly,
      repeatInterval: 2,
      repeatUntil: DateTime(2027, 1, 4),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    final occurrences = RecurrenceProjector.projectRange(
      [task],
      start: DateTime(2026, 12, 1),
      end: DateTime(2027, 2, 1),
    );
    expect(occurrences.map((item) => item.occurrenceDate), [
      '2026-12-07',
      '2026-12-21',
      '2027-01-04',
    ]);
  });
}
