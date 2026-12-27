import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/weekly_review.dart';

void main() {
  test('closing a whole series does not invent seven achievements', () {
    final week = DateTime(2026, 12, 21);
    final plan = WeeklyReviewProjector.build([
      Task(
        id: 'x',
        title: '已关闭',
        dueDate: week,
        repeatKind: TaskRepeatKind.daily,
        status: TaskStatus.completed,
        completedAt: week,
        createdAt: week,
        updatedAt: week,
        completedOccurrences: const {'2026-12-21'},
        repeatConfig: const {
          'instances': {
            '2026-12-23': {'completed': false},
          },
        },
      ),
    ], weekStart: week);
    expect(plan.groups.single.completed.map((i) => i.task.occurrenceDate), [
      '2026-12-21',
    ]);
    expect(
      plan.groups.single.unfinished.single.task.occurrenceDate,
      '2026-12-23',
    );
  });
  test('an explicit board reopen under an abandoned series stays visible', () {
    final week = DateTime(2026, 12, 21);
    final plan = WeeklyReviewProjector.build([
      Task(
        id: 'x',
        title: '放弃后恢复',
        dueDate: week,
        repeatKind: TaskRepeatKind.daily,
        status: TaskStatus.cancelled,
        createdAt: week,
        updatedAt: week,
        repeatConfig: const {
          'instances': {
            '2026-12-24': {'kanbanStatus': ''},
          },
        },
      ),
    ], weekStart: week);
    expect(plan.groups, isNotEmpty);
    expect(
      plan.groups.single.unfinished.single.task.occurrenceDate,
      '2026-12-24',
    );
  });
  test('a later-created task does not appear as an earlier week carryover', () {
    final day = DateTime(2026, 12, 18), created = DateTime(2026, 12, 22);
    final plan = WeeklyReviewProjector.build([
      Task(
        id: 'later',
        title: '补录',
        dueDate: day,
        createdAt: created,
        updatedAt: created,
      ),
    ], weekStart: day);
    expect(plan.groups, isEmpty);
  });

  test('groups weekly completed, overdue and next-week deadline tasks', () {
    final weekStart = DateTime(2026, 12, 14);
    final completed = Task(
      id: 'done',
      title: '本周完成',
      projectId: 'project-a',
      status: TaskStatus.completed,
      completedAt: DateTime(2026, 12, 16, 10),
      dueDate: DateTime(2026, 12, 16),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final unfinished = Task(
      id: 'open',
      title: '本周遗留',
      projectId: 'project-a',
      dueDate: DateTime(2026, 12, 15),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final next = Task(
      id: 'next',
      title: '下周截止',
      projectId: 'project-b',
      deadlineDate: DateTime(2026, 12, 23),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    final plan = WeeklyReviewProjector.build([
      completed,
      unfinished,
      next,
    ], weekStart: weekStart);
    expect(plan.weekStart, DateTime(2026, 12, 14));
    expect(plan.weekEnd, DateTime(2026, 12, 20));
    expect(plan.groups.map((group) => group.projectId), [
      'project-a',
      'project-b',
    ]);
    expect(plan.groups.first.completed.single.task.id, 'done');
    expect(plan.groups.first.completed.single.detail, '完成于 12月16日');
    expect(plan.groups.first.unfinished.single.task.id, 'open');
    expect(plan.groups.last.nextDeadlines.single.task.id, 'next');
    expect(plan.groups.last.nextDeadlines.single.detail, '截止 12月23日');
  });

  test('projects repeating occurrences into the review week', () {
    final weekStart = DateTime(2026, 12, 14);
    final recurring = Task(
      id: 'daily',
      title: '每日整理',
      dueDate: DateTime(2026, 12, 14),
      repeatKind: TaskRepeatKind.daily,
      completedOccurrences: const {'2026-12-15'},
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    final plan = WeeklyReviewProjector.build([recurring], weekStart: weekStart);
    final group = plan.groups.single;
    expect(group.completed.map((item) => item.task.occurrenceDate), [
      '2026-12-15',
    ]);
    expect(group.unfinished, hasLength(6));
    expect(
      group.unfinished.map((item) => item.task.occurrenceDate),
      isNot(contains('2026-12-15')),
    );
  });

  test('marks a task completed after the week cutoff as unfinished', () {
    final task = Task(
      id: 'late',
      title: '随后完成',
      status: TaskStatus.completed,
      dueDate: DateTime(2026, 12, 18),
      completedAt: DateTime(2026, 12, 22),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final plan = WeeklyReviewProjector.build([
      task,
    ], weekStart: DateTime(2026, 12, 14));
    expect(plan.groups.single.completed, isEmpty);
    expect(plan.groups.single.unfinished.single.detail, '随后完成于 12月22日');
  });
}
