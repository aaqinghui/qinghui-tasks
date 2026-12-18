import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/day_plan.dart';

void main() {
  test('resolves ordinary and recurring day plan items in saved order', () {
    final ordinary = Task(
      id: 'ordinary',
      title: '普通任务',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final recurring = Task(
      id: 'recurring',
      title: '重复任务',
      dueDate: DateTime(2026, 12, 18),
      repeatKind: TaskRepeatKind.daily,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final tasks = resolveDayPlanTasks(
      items: const [
        DayPlanItem(taskId: 'recurring', occurrenceDate: '2026-12-20'),
        DayPlanItem(taskId: 'ordinary'),
      ],
      tasks: [ordinary, recurring],
      date: DateTime(2026, 12, 20),
    );

    expect(tasks.map((task) => task.id), ['recurring', 'ordinary']);
    expect(tasks.first.occurrenceDate, '2026-12-20');
    expect(tasks.first.dueDate, DateTime(2026, 12, 20));
  });

  test('skips completed recurring occurrences and missing tasks', () {
    final recurring = Task(
      id: 'recurring',
      title: '重复任务',
      dueDate: DateTime(2026, 12, 18),
      repeatKind: TaskRepeatKind.daily,
      completedOccurrences: const {'2026-12-20'},
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final tasks = resolveDayPlanTasks(
      items: const [
        DayPlanItem(taskId: 'missing'),
        DayPlanItem(taskId: 'recurring', occurrenceDate: '2026-12-20'),
      ],
      tasks: [recurring],
      date: DateTime(2026, 12, 20),
    );
    expect(tasks, isEmpty);
  });
}
