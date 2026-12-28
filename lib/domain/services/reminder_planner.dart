// Pure reminder scheduling over projected task occurrences.
// Merges schedule time and explicit reminder times, caps the per-task plan,
// and hides lock-screen details unless the user explicitly opts in.
import '../../platform/native_surfaces.dart';
import '../models/task.dart';
import 'generated/qh_control_policy.dart';
import 'local_date.dart';
import 'recurrence.dart';
import 'task_definition.dart';

/// Plans future reminders and keeps open task states for native reconciliation.
abstract final class ReminderPlanner {
  static const maxRemindersPerTask = QhControlPolicy.reminderMaxPerTask;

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
              task.isOpen &&
              _reminderDate(task) != null &&
              _hasReminderConfiguration(task),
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
    bool revealDetails = false,
  }) {
    final today = dateOnly(now);
    final projected = RecurrenceProjector.projectRange(
      tasks,
      start: today,
      end: addCalendarDays(today, 60),
    );
    final entries = <ReminderEntry>[];
    for (final task in projected) {
      if (!task.isOpen) continue;
      final date = _reminderDate(task);
      if (date == null) continue;
      final times = _normalizedReminderTimes(task);
      for (var slot = 0; slot < times.length; slot++) {
        final reminder = times[slot];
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
                '${task.id}:$occurrenceKey:$slot:${reminder.id}:'
                '${date.millisecondsSinceEpoch}',
            taskId: task.id,
            taskVersion: task.version,
            triggerAtUtcMs: localTrigger.toUtc().millisecondsSinceEpoch,
            // Lock-screen content defaults to the minimum detail; users opt in
            // explicitly before task titles and notes reach the system surface.
            title: revealDetails ? task.title : '清辉清单',
            body: revealDetails
                ? (task.note.isEmpty ? '点击完成或稍后提醒' : task.note)
                : '你有任务提醒待处理',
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

  static bool _hasReminderConfiguration(Task task) {
    if (!task.scheduleReminderEnabled) return task.reminders.isNotEmpty;
    if (task.dueTimeMinutes != null ||
        task.endTimeMinutes != null ||
        task.reminders.isNotEmpty) {
      return true;
    }
    final instances = task.repeatConfig['instances'];
    if (instances is! Map) return false;
    for (final state in instances.values) {
      if (state is! Map) continue;
      if (state['time'] is String &&
          (state['time'] as String).trim().isNotEmpty) {
        return true;
      }
      if (state['endTime'] is String &&
          (state['endTime'] as String).trim().isNotEmpty) {
        return true;
      }
      if (state['reminderTimes'] is List &&
          (state['reminderTimes'] as List).isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  static DateTime? _reminderDate(Task task) {
    final scheduleDate = task.dueDate ?? task.endDate;
    if (scheduleDate == null) return null;
    if (task.dueTimeMinutes == null && task.endTimeMinutes != null) {
      return dateOnly(task.endDate ?? scheduleDate);
    }
    return dateOnly(scheduleDate);
  }

  static List<_ReminderTime> _normalizedReminderTimes(Task task) {
    final result = <_ReminderTime>[];
    final seen = <int>{};
    void add(int? minuteOfDay, String id) {
      if (minuteOfDay == null ||
          minuteOfDay < 0 ||
          minuteOfDay >= 1440 ||
          result.length >= maxRemindersPerTask ||
          !seen.add(minuteOfDay)) {
        return;
      }
      result.add(_ReminderTime(id: id, minuteOfDay: minuteOfDay));
    }

    final scheduleTime = task.dueTimeMinutes ?? task.endTimeMinutes;
    if (task.scheduleReminderEnabled) {
      add(
        scheduleTime,
        task.dueTimeMinutes != null ? 'scheduled' : 'endScheduled',
      );
    }
    for (final reminder in task.reminders) {
      add(reminder.minuteOfDay, reminder.id);
    }
    return result;
  }
}

class _ReminderTime {
  const _ReminderTime({required this.id, required this.minuteOfDay});

  final String id;
  final int minuteOfDay;
}
