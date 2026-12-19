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

    expect(plan, hasLength(2));
    final reminder = plan.singleWhere((entry) => entry.id.contains(':future:'));
    final scheduled = plan.singleWhere(
      (entry) => entry.id.contains(':scheduled:'),
    );
    expect(
      reminder.triggerAtUtcMs,
      DateTime(2026, 12, 20, 14, 30).toUtc().millisecondsSinceEpoch,
    );
    expect(
      scheduled.triggerAtUtcMs,
      DateTime(2026, 12, 20, 15).toUtc().millisecondsSinceEpoch,
    );
    expect(reminder.taskVersion, 1);
    expect(reminder.occurrenceDate, '2026-12-20');
    expect(reminder.definitionKey, isNotEmpty);
    expect(reminder.toJson()['occurrenceDate'], '2026-12-20');
  });

  test('schedule time alone still produces a reminder', () {
    final now = DateTime(2026, 12, 20, 10);
    final task = Task(
      id: 'schedule-only',
      title: '三点开会',
      dueDate: DateTime(2026, 12, 20),
      dueTimeMinutes: 15 * 60,
      createdAt: now,
      updatedAt: now,
    );

    final plan = ReminderPlanner.upcoming(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );
    final states = ReminderPlanner.taskStates(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );

    expect(plan, hasLength(1));
    expect(
      plan.single.triggerAtUtcMs,
      DateTime(2026, 12, 20, 15).toUtc().millisecondsSinceEpoch,
    );
    expect(states, hasLength(1));
  });

  test('end-only task anchors the reminder to its end date and time', () {
    final now = DateTime(2026, 12, 20, 10);
    final task = Task(
      id: 'end-only',
      title: '跨日交付',
      dueDate: DateTime(2026, 12, 20),
      endDate: DateTime(2026, 12, 21),
      endTimeMinutes: 18 * 60,
      createdAt: now,
      updatedAt: now,
    );

    final plan = ReminderPlanner.upcoming(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );

    expect(plan, hasLength(1));
    expect(
      plan.single.triggerAtUtcMs,
      DateTime(2026, 12, 21, 18).toUtc().millisecondsSinceEpoch,
    );
  });

  test('merges and deduplicates schedule and additional reminder times', () {
    final now = DateTime(2026, 12, 20, 8);
    final task = Task(
      id: 'dedupe',
      title: '去重提醒',
      dueDate: DateTime(2026, 12, 20),
      dueTimeMinutes: 15 * 60,
      reminders: [
        const TaskReminder(id: 'same', minuteOfDay: 15 * 60),
        for (var index = 0; index < 40; index++)
          TaskReminder(id: 'r$index', minuteOfDay: 9 * 60 + index),
      ],
      createdAt: now,
      updatedAt: now,
    );

    final plan = ReminderPlanner.upcoming(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );

    expect(plan, hasLength(32));
    expect(plan.map((entry) => entry.triggerAtUtcMs).toSet(), hasLength(32));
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

  test('keeps distinct reminder ids when instances move onto the same day', () {
    final now = DateTime(2026, 12, 19);
    final task = Task(
      id: 'moved-series',
      title: '重复提醒',
      dueDate: DateTime(2026, 12, 19),
      reminders: const [TaskReminder(id: 'morning', minuteOfDay: 9 * 60)],
      repeatKind: TaskRepeatKind.daily,
      repeatUntil: DateTime(2026, 12, 22),
      repeatConfig: const {
        'instances': {
          '2026-12-20': {'date': '2026-12-21'},
        },
      },
      createdAt: now,
      updatedAt: now,
    );
    final expectedTrigger = DateTime(
      2026,
      12,
      21,
      9,
    ).toUtc().millisecondsSinceEpoch;

    final plan = ReminderPlanner.upcoming(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    );
    final sameDay = plan
        .where((entry) => entry.triggerAtUtcMs == expectedTrigger)
        .toList();

    expect(sameDay, hasLength(2));
    expect(sameDay.map((entry) => entry.id).toSet(), hasLength(2));
    expect(sameDay.map((entry) => entry.occurrenceDate).toSet(), {
      '2026-12-20',
      '2026-12-21',
    });
  });

  test('hides task details on lock screen until the user opts in', () {
    final now = DateTime(2026, 12, 20, 10);
    final task = Task(
      id: 'private-task',
      title: '私人任务标题',
      note: '私人备注内容',
      dueDate: DateTime(2026, 12, 20),
      dueTimeMinutes: 15 * 60,
      createdAt: now,
      updatedAt: now,
    );
    final hidden = ReminderPlanner.upcoming(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
    ).single;
    expect(hidden.title, isNot(contains('私人任务标题')));
    expect(hidden.body, isNot(contains('私人备注')));
    expect(hidden.body, isNot(contains('私人任务标题')));

    final revealed = ReminderPlanner.upcoming(
      [task],
      now: now,
      dataSpaceId: 'space-1',
      writerGeneration: 1,
      revealDetails: true,
    ).single;
    expect(revealed.title, '私人任务标题');
    expect(revealed.body, '私人备注内容');
  });
}
