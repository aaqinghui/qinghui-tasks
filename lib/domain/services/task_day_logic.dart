// Today-page overdue selection shared by UI and projections.
// Non-repeating tasks use their end date; repeating series scan a recent window
// first and fall back to a wider window so sparse yearly items still appear.
import '../models/task.dart';
import 'generated/qh_control_policy.dart';
import 'local_date.dart';
import 'recurrence.dart';

/// Computes overdue occurrences using the shared date and repeat semantics.
abstract final class TaskDayLogic {
  static const overdueRecentDays = QhControlPolicy.filterOverdueRecentDays;
  static const overdueRecentMaxInstances =
      QhControlPolicy.filterOverdueRecentMaxInstances;
  static const overdueLookbackDays = QhControlPolicy.filterOverdueLookbackDays;
  static const overdueMaxInstances = QhControlPolicy.filterOverdueMaxInstances;

  static bool isOverdue(Task task, DateTime today) {
    if (!task.isOpen) return false;
    final rawStart = task.dueDate ?? task.endDate;
    if (rawStart == null) return false;
    final start = dateOnly(rawStart);
    final rawEnd = task.endDate == null ? start : dateOnly(task.endDate!);
    final end = rawEnd.isBefore(start) ? start : rawEnd;
    return end.isBefore(dateOnly(today));
  }

  static List<Task> overdueOccurrences(Iterable<Task> tasks, DateTime today) {
    final normalizedToday = dateOnly(today);
    final rangeEnd = addCalendarDays(normalizedToday, -1);
    final candidates = <Task>[];
    for (final task in tasks) {
      if (!task.isOpen) continue;
      if (!task.repeats) {
        if (isOverdue(task, normalizedToday)) candidates.add(task);
        continue;
      }
      final recent = RecurrenceProjector.projectRange(
        [task],
        start: addCalendarDays(normalizedToday, -overdueRecentDays),
        end: rangeEnd,
        maxPerTask: overdueRecentMaxInstances,
      ).where((item) => isOverdue(item, normalizedToday)).toList();
      if (recent.isNotEmpty) {
        candidates.addAll(recent);
        continue;
      }
      final sparse = RecurrenceProjector.projectRange(
        [task],
        start: addCalendarDays(normalizedToday, -overdueLookbackDays),
        end: rangeEnd,
        maxPerTask: overdueMaxInstances,
      ).where((item) => isOverdue(item, normalizedToday));
      candidates.addAll(sparse);
    }

    final latestBySeries = <String, Task>{};
    for (final task in candidates) {
      final previous = latestBySeries[task.id];
      if (previous == null || _compareSchedule(task, previous) > 0) {
        latestBySeries[task.id] = task;
      }
    }
    final result = latestBySeries.values.toList(growable: false);
    result.sort((left, right) {
      final schedule = _compareSchedule(left, right);
      return schedule != 0 ? schedule : left.id.compareTo(right.id);
    });
    return result;
  }

  static int _compareSchedule(Task left, Task right) {
    final leftDate = dateOnly(left.dueDate ?? left.endDate ?? DateTime(1900));
    final rightDate = dateOnly(
      right.dueDate ?? right.endDate ?? DateTime(1900),
    );
    final date = leftDate.compareTo(rightDate);
    if (date != 0) return date;
    final leftTime = left.dueTimeMinutes ?? left.endTimeMinutes ?? 1440;
    final rightTime = right.dueTimeMinutes ?? right.endTimeMinutes ?? 1440;
    final time = leftTime.compareTo(rightTime);
    return time != 0 ? time : left.title.compareTo(right.title);
  }
}
