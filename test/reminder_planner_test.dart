import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/reminder_planner.dart';

void main() {
  test('projects only open future reminders in timezone-neutral instants', () {
    final now = DateTime(2026, 12, 20, 10);
    final task = Task(
      id: 'task-1',
      title: '提交方案',
      dueDate: DateTime(2026, 12, 20),
      dueTimeMinutes: 15 * 60,
      createdAt: now,
      updatedAt: now,
      reminders: const [
        TaskReminder(id: 'past', minuteOfDay: 9 * 60),
        TaskReminder(id: 'future', minuteOfDay: 14 * 60 + 30),
      ],
      repeatKind: TaskRepeatKind.daily,
      repeatUntil: DateTime(2026, 12, 20),
    );
    final completed = task.copyWith(
      status: TaskStatus.completed,
      updatedAt: now,
    );

    final plan = ReminderPlanner.upcoming(
      [task, completed],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );

    expect(plan, hasLength(1));
    expect(plan.single.id, contains(':future:'));
    expect(
      plan.single.triggerAtUtcMs,
      DateTime(2026, 12, 20, 14, 30).toUtc().millisecondsSinceEpoch,
    );
    expect(plan.single.taskVersion, 1);
    expect(plan.single.occurrenceDate, '2026-12-20');
    expect(plan.single.definitionKey, isNotEmpty);
    expect(plan.single.toJson()['occurrenceDate'], '2026-12-20');
  });

  test('keeps open task state after a reminder has already fired', () {
    final now = DateTime(2026, 12, 20, 10);
    final task = Task(
      id: 'task-fired',
      title: '已经响过的提醒',
      dueDate: DateTime(2026, 12, 20),
      reminders: const [TaskReminder(id: 'past', minuteOfDay: 9 * 60)],
      createdAt: now,
      updatedAt: now,
    );

    final upcoming = ReminderPlanner.upcoming(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 2,
    );
    final states = ReminderPlanner.taskStates(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 2,
    );

    expect(upcoming, isEmpty);
    expect(states, hasLength(1));
    expect(states.single.key, 'task-fired|');
    expect(states.single.definitionKey, isNotEmpty);
    expect(states.single.dataSpaceId, 'space-1');
    expect(states.single.writerGeneration, 2);
  });
}
