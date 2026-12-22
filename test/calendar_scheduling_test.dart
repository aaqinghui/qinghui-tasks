import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/calendar_scheduling.dart';

Task _task(
  String id, {
  DateTime? dueDate,
  int? dueTime,
  DateTime? endDate,
  int? endTime,
  String projectId = 'inbox',
  TaskStatus status = TaskStatus.open,
  TaskRepeatKind repeatKind = TaskRepeatKind.none,
  Map<String, dynamic> repeatConfig = const {},
}) {
  return Task(
    id: id,
    title: '任务 $id',
    projectId: projectId,
    status: status,
    dueDate: dueDate,
    dueTimeMinutes: dueTime,
    endDate: endDate,
    endTimeMinutes: endTime,
    repeatKind: repeatKind,
    repeatConfig: repeatConfig,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  test(
    'timed windows preserve wall-clock duration and default to 30 minutes',
    () {
      final timed = _task(
        'task-1',
        dueDate: DateTime(2026, 3, 8),
        dueTime: 1 * 60 + 30,
        endDate: DateTime(2026, 3, 8),
        endTime: 3 * 60,
      );
      final window = taskScheduleWindow(timed)!;
      expect(window.durationMinutes, 90);
      expect(window.label, '2026-03-08 01:30–03:00');

      final allDay = _task('task-2', dueDate: DateTime(2026, 3, 8));
      expect(taskScheduleWindow(allDay), isNull);
      expect(defaultCalendarScheduleMinutes(allDay), 30);
    },
  );

  test('multi-day schedule spans include the end date and time', () {
    final task = _task(
      'task-1',
      dueDate: DateTime(2026, 12, 20),
      dueTime: 23 * 60,
      endDate: DateTime(2026, 12, 21),
      endTime: 30,
    );
    final window = taskScheduleWindow(task)!;
    expect(window.durationMinutes, 90);
    expect(window.label, '2026-12-20 23:00–2026-12-21 00:30');
  });

  test('conflict search excludes target, completed and untimed tasks', () {
    final target = _task(
      'target',
      dueDate: DateTime(2026, 12, 20),
      dueTime: 10 * 60,
    );
    final overlap = _task(
      'overlap',
      dueDate: DateTime(2026, 12, 20),
      dueTime: 10 * 60 + 30,
      endTime: 11 * 60 + 30,
    );
    final touching = _task(
      'touching',
      dueDate: DateTime(2026, 12, 20),
      dueTime: 11 * 60,
      endTime: 12 * 60,
    );
    final completed = _task(
      'completed',
      dueDate: DateTime(2026, 12, 20),
      dueTime: 10 * 60,
      status: TaskStatus.completed,
    );
    final allDay = _task('all-day', dueDate: DateTime(2026, 12, 20));
    final proposed = proposedCalendarSchedule(
      DateTime.utc(2026, 12, 20, 10),
      durationMinutes: 60,
    );

    final conflicts = findCalendarScheduleConflicts(
      tasks: [target, overlap, touching, completed, allDay],
      target: target,
      proposed: proposed,
    );
    expect(conflicts.map((item) => item.task.id), ['overlap']);
  });

  test('repeating series conflicts use projected occurrences in the range', () {
    final target = _task(
      'target',
      dueDate: DateTime(2026, 12, 21),
      dueTime: 9 * 60,
    );
    final series = _task(
      'series',
      dueDate: DateTime(2026, 12, 20),
      dueTime: 9 * 60 + 30,
      endTime: 10 * 60 + 30,
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: const {'enabled': true, 'type': 'daily', 'interval': 1},
    );
    final proposed = proposedCalendarSchedule(
      DateTime.utc(2026, 12, 21, 9),
      durationMinutes: 60,
    );
    final conflicts = findCalendarScheduleConflicts(
      tasks: [target, series],
      target: target,
      proposed: proposed,
    );
    expect(conflicts, hasLength(1));
    expect(conflicts.single.task.id, 'series');
    expect(conflicts.single.window.start.day, 21);
  });

  test('unscheduled queue keeps active untimed tasks in active projects', () {
    final awaiting = _task('waiting', dueDate: DateTime(2026, 12, 20));
    final timed = _task(
      'timed',
      dueDate: DateTime(2026, 12, 20),
      dueTime: 9 * 60,
    );
    final archived = _task(
      'archived',
      dueDate: DateTime(2026, 12, 20),
      projectId: 'old',
    );
    final completed = _task(
      'completed',
      dueDate: DateTime(2026, 12, 20),
      status: TaskStatus.completed,
    );
    expect(
      unscheduledCalendarTasks(
        tasks: [awaiting, timed, archived, completed],
        activeProjectIds: const {'inbox'},
      ).map((task) => task.id),
      ['waiting'],
    );
  });

  test('timeline drops snap to quarter hours and stay inside the day', () {
    expect(
      snappedTimelineDropMinutes(
        localY: 0,
        hourHeight: 60,
        firstHour: 7,
        totalHours: 14,
      ),
      7 * 60,
    );
    expect(
      snappedTimelineDropMinutes(
        localY: 60 * 5 + 34,
        hourHeight: 60,
        firstHour: 7,
        totalHours: 14,
      ),
      12 * 60 + 30,
    );
    expect(
      snappedTimelineDropMinutes(
        localY: 100000,
        hourHeight: 60,
        firstHour: 0,
        totalHours: 24,
      ),
      23 * 60 + 45,
    );
  });
}
