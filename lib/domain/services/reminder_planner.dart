import '../../platform/native_surfaces.dart';
import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';
import 'task_definition.dart';

abstract final class ReminderPlanner {
  static List<ReminderTaskState> taskStates(
    Iterable<Task> tasks, {
    required DateTime now,
    required String dataSpaceId,
    required int writerGeneration,
  }) {
    final today = dateOnly(now);
    final projected = RecurrenceProjector.projectRange(
      tasks,
      start: addCalendarDays(today, -1),
      end: addCalendarDays(today, 60),
    );
    return projected
        .where(
          (task) =>
              task.isOpen && task.dueDate != null && task.reminders.isNotEmpty,
        )
        .map(
          (task) => ReminderTaskState(
            taskId: task.id,
            occurrenceDate: task.occurrenceDate,
            definitionKey: taskOccurrenceKey(task),
            dataSpaceId: dataSpaceId,
            writerGeneration: writerGeneration,
          ),
        )
        .toList(growable: false);
  }

  static List<ReminderEntry> upcoming(
    Iterable<Task> tasks, {
    required DateTime now,
    required String dataSpaceId,
    required int writerGeneration,
    int limit = 64,
  }) {
    final today = dateOnly(now);
    final projected = RecurrenceProjector.projectRange(
      tasks,
      start: today,
      end: addCalendarDays(today, 60),
    );
    final entries = <ReminderEntry>[];
    for (final task in projected) {
      if (!task.isOpen || task.dueDate == null || task.reminders.isEmpty) {
        continue;
      }
      final date = task.dueDate!;
      for (final reminder in task.reminders) {
        final localTrigger = DateTime(
          date.year,
          date.month,
          date.day,
          reminder.minuteOfDay ~/ 60,
          reminder.minuteOfDay % 60,
        );
        if (!localTrigger.isAfter(now)) continue;
        final occurrenceKey = task.occurrenceDate ?? 'series';
        entries.add(
          ReminderEntry(
            id:
                '${task.id}:$occurrenceKey:${reminder.id}:'
                '${date.millisecondsSinceEpoch}',
            taskId: task.id,
            taskVersion: task.version,
            triggerAtUtcMs: localTrigger.toUtc().millisecondsSinceEpoch,
            title: task.title,
            body: task.note.isEmpty ? '点击完成或稍后提醒' : task.note,
            dataSpaceId: dataSpaceId,
            writerGeneration: writerGeneration,
            occurrenceDate: task.occurrenceDate,
            definitionKey: taskOccurrenceKey(task),
          ),
        );
      }
    }
    entries.sort(
      (left, right) => left.triggerAtUtcMs.compareTo(right.triggerAtUtcMs),
    );
    return entries.take(limit).toList(growable: false);
  }
}
