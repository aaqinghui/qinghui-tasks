import 'dart:math' as math;

import '../models/task.dart';
import 'local_date.dart';

abstract final class RecurrenceProjector {
  static List<Task> projectRange(
    Iterable<Task> tasks, {
    required DateTime start,
    required DateTime end,
    int maxPerTask = 100000,
  }) {
    final rangeStart = dateOnly(start);
    final rangeEnd = dateOnly(end);
    if (rangeEnd.isBefore(rangeStart)) return const [];
    final result = <Task>[];
    for (final task in tasks) {
      if (!task.repeats) {
        if (task.occurrenceDate != null) {
          result.add(task);
          continue;
        }
        final due = task.dueDate == null ? null : dateOnly(task.dueDate!);
        if (due != null &&
            !due.isBefore(rangeStart) &&
            !due.isAfter(rangeEnd)) {
          result.add(task);
        }
        continue;
      }
      final anchor = task.dueDate == null ? null : dateOnly(task.dueDate!);
      if (anchor == null) continue;
      if (!_supportsProjection(task.repeatKind)) {
        if (!anchor.isBefore(rangeStart) && !anchor.isAfter(rangeEnd)) {
          result.add(task);
        }
        continue;
      }
      final until = task.repeatUntil == null
          ? null
          : dateOnly(task.repeatUntil!);
      final last = until != null && until.isBefore(rangeEnd) ? until : rangeEnd;
      if (anchor.isAfter(last)) continue;
      final interval = math.max(1, task.repeatInterval);
      for (var index = 0; index < maxPerTask; index++) {
        final occurrence = _occurrenceAt(
          anchor,
          task.repeatKind,
          interval,
          index,
        );
        if (occurrence.isAfter(last)) break;
        if (occurrence.isBefore(rangeStart)) continue;
        final key = isoDate(occurrence);
        final completed =
            task.completed || task.completedOccurrences.contains(key);
        final originalEnd = task.endDate == null
            ? null
            : dateOnly(task.endDate!);
        final endOffsetDays = originalEnd == null
            ? 0
            : _calendarDayDifference(anchor, originalEnd);
        result.add(
          task.copyWith(
            dueDate: occurrence,
            endDate: originalEnd == null
                ? null
                : DateTime(
                    occurrence.year,
                    occurrence.month,
                    occurrence.day + endOffsetDays,
                  ),
            status: completed ? TaskStatus.completed : TaskStatus.open,
            completedAt: completed ? task.completedAt : null,
            occurrenceDate: key,
            updatedAt: task.updatedAt,
          ),
        );
        if (occurrence == last) break;
      }
    }
    return result;
  }

  static DateTime nextOccurrenceAfter(Task task, DateTime reference) {
    final anchor = task.dueDate == null ? null : dateOnly(task.dueDate!);
    if (anchor == null || !task.repeats) return reference;
    if (!_supportsProjection(task.repeatKind)) return reference;
    final interval = math.max(1, task.repeatInterval);
    final until = task.repeatUntil == null ? null : dateOnly(task.repeatUntil!);
    for (var index = 0; index < 5000; index++) {
      final occurrence = _occurrenceAt(
        anchor,
        task.repeatKind,
        interval,
        index,
      );
      if (occurrence.isAfter(reference)) {
        if (until != null && occurrence.isAfter(until)) return reference;
        return occurrence;
      }
    }
    return reference;
  }

  static DateTime _occurrenceAt(
    DateTime anchor,
    TaskRepeatKind kind,
    int interval,
    int index,
  ) {
    final step = interval * index;
    return switch (kind) {
      TaskRepeatKind.daily => DateTime(
        anchor.year,
        anchor.month,
        anchor.day + step,
      ),
      TaskRepeatKind.weekly => DateTime(
        anchor.year,
        anchor.month,
        anchor.day + step * 7,
      ),
      TaskRepeatKind.monthly => _addMonths(anchor, step),
      TaskRepeatKind.yearly => _addMonths(anchor, step * 12),
      TaskRepeatKind.none ||
      TaskRepeatKind.yearlyLunar ||
      TaskRepeatKind.custom ||
      TaskRepeatKind.ebbinghaus => anchor,
    };
  }

  static bool _supportsProjection(TaskRepeatKind kind) {
    return switch (kind) {
      TaskRepeatKind.daily ||
      TaskRepeatKind.weekly ||
      TaskRepeatKind.monthly ||
      TaskRepeatKind.yearly => true,
      _ => false,
    };
  }

  static DateTime _addMonths(DateTime anchor, int months) {
    final monthStart = DateTime(anchor.year, anchor.month + months);
    final lastDay = DateTime(monthStart.year, monthStart.month + 1, 0).day;
    return DateTime(
      monthStart.year,
      monthStart.month,
      math.min(anchor.day, lastDay),
    );
  }

  static int _calendarDayDifference(DateTime start, DateTime end) {
    return DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  }
}
