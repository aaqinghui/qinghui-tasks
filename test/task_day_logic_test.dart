import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/task_day_logic.dart';

void main() {
  final today = DateTime(2026, 12, 19);
  final created = DateTime(2026, 1, 1);

  Task task({
    required String id,
    DateTime? dueDate,
    DateTime? endDate,
    TaskRepeatKind repeatKind = TaskRepeatKind.none,
    String? occurrenceDate,
  }) {
    return Task(
      id: id,
      title: id,
      dueDate: dueDate,
      endDate: endDate,
      repeatKind: repeatKind,
      repeatUntil: repeatKind == TaskRepeatKind.none
          ? null
          : addCalendarDays(today, 30),
      occurrenceDate: occurrenceDate,
      createdAt: created,
      updatedAt: created,
    );
  }

  test('old overdue task survives when a recent overdue task also exists', () {
    final tasks = [
      task(id: 'old', dueDate: addCalendarDays(today, -90)),
      task(id: 'yesterday', dueDate: addCalendarDays(today, -1)),
    ];
    final overdue = TaskDayLogic.overdueOccurrences(tasks, today);
    expect(overdue.map((item) => item.id), ['old', 'yesterday']);
  });

  test('spanning task is overdue only after its end date', () {
    final spanning = task(
      id: 'spanning',
      dueDate: addCalendarDays(today, -1),
      endDate: addCalendarDays(today, 1),
    );
    final ended = task(
      id: 'ended',
      dueDate: addCalendarDays(today, -3),
      endDate: addCalendarDays(today, -1),
    );
    expect(TaskDayLogic.isOverdue(spanning, today), isFalse);
    expect(TaskDayLogic.isOverdue(ended, today), isTrue);
    expect(
      TaskDayLogic.overdueOccurrences([
        spanning,
        ended,
      ], today).map((item) => item.id),
      ['ended'],
    );
  });

  test('end-date-only task can be overdue', () {
    final endOnly = task(id: 'end-only', endDate: addCalendarDays(today, -2));
    expect(TaskDayLogic.isOverdue(endOnly, today), isTrue);
    expect(TaskDayLogic.overdueOccurrences([endOnly], today), hasLength(1));
  });

  test('sparse repeating series falls back to the 400-day window', () {
    final yearly = task(
      id: 'yearly',
      dueDate: DateTime(2025, 1, 10),
      repeatKind: TaskRepeatKind.yearly,
    );
    final overdue = TaskDayLogic.overdueOccurrences([yearly], today);
    expect(overdue, hasLength(1));
    expect(isoDate(overdue.single.dueDate!), '2026-01-10');
  });

  test('repeating series keeps the latest overdue instance', () {
    final daily = task(
      id: 'daily',
      dueDate: addCalendarDays(today, -100),
      repeatKind: TaskRepeatKind.daily,
    );
    final overdue = TaskDayLogic.overdueOccurrences([daily], today);
    expect(overdue, hasLength(1));
    expect(
      isoDate(overdue.single.dueDate!),
      isoDate(addCalendarDays(today, -1)),
    );
  });
}
