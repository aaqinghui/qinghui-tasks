import 'dart:math' as math;

import '../models/task.dart';
import 'local_date.dart';
import 'lunar_calendar.dart';
import 'task_definition.dart';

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
      final dates = task.repeatKind == TaskRepeatKind.yearlyLunar
          ? _lunarOccurrenceDates(
              task,
              anchor,
              interval,
              until: until,
              rangeEnd: last,
              maxOccurrences: maxPerTask,
            )
          : _solarOccurrenceDates(
              anchor,
              task.repeatKind,
              interval,
              last,
              maxPerTask,
            );
      final excluded = _excludedDates(task);
      final endCount = _endCount(task);
      var generatedCount = 0;
      for (final occurrence in dates) {
        final key = isoDate(occurrence);
        if (excluded.contains(key)) continue;
        generatedCount++;
        if (endCount != null && generatedCount > endCount) break;
        if (occurrence.isBefore(rangeStart)) continue;
        result.add(_projectOccurrence(task, anchor, occurrence, key));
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
    final rangeEnd = DateTime(2100, 12, 31);
    final last = until != null && until.isBefore(rangeEnd) ? until : rangeEnd;
    if (anchor.isAfter(last)) return reference;
    final excluded = _excludedDates(task);
    final endCount = _endCount(task);
    final dates = task.repeatKind == TaskRepeatKind.yearlyLunar
        ? _lunarOccurrenceDates(
            task,
            anchor,
            interval,
            until: until,
            rangeEnd: last,
            maxOccurrences: 5000,
          )
        : _solarOccurrenceDates(anchor, task.repeatKind, interval, last, 5000);
    var generatedCount = 0;
    for (final occurrence in dates) {
      if (excluded.contains(isoDate(occurrence))) continue;
      generatedCount++;
      if (endCount != null && generatedCount > endCount) return reference;
      if (occurrence.isAfter(reference)) return occurrence;
    }
    return reference;
  }

  static Task _projectOccurrence(
    Task task,
    DateTime anchor,
    DateTime occurrence,
    String key,
  ) {
    final completed = task.completed || task.completedOccurrences.contains(key);
    final originalEnd = task.endDate == null ? null : dateOnly(task.endDate!);
    final endOffsetDays = originalEnd == null
        ? 0
        : _calendarDayDifference(anchor, originalEnd);
    final originalDeadline = task.deadlineDate == null
        ? null
        : dateOnly(task.deadlineDate!);
    final deadlineOffsetDays = originalDeadline == null
        ? 0
        : _calendarDayDifference(anchor, originalDeadline);
    return task.copyWith(
      dueDate: occurrence,
      endDate: originalEnd == null
          ? null
          : DateTime(
              occurrence.year,
              occurrence.month,
              occurrence.day + endOffsetDays,
            ),
      deadlineDate: originalDeadline == null
          ? null
          : DateTime(
              occurrence.year,
              occurrence.month,
              occurrence.day + deadlineOffsetDays,
            ),
      status: completed ? TaskStatus.completed : TaskStatus.open,
      completedAt: completed ? task.completedAt : null,
      occurrenceDate: key,
      definitionBaseKey: task.definitionBaseKey ?? taskDefinitionKey(task),
      updatedAt: task.updatedAt,
    );
  }

  static List<DateTime> _solarOccurrenceDates(
    DateTime anchor,
    TaskRepeatKind kind,
    int interval,
    DateTime last,
    int limit,
  ) {
    final dates = <DateTime>[];
    for (var index = 0; index < limit; index++) {
      final occurrence = _occurrenceAt(anchor, kind, interval, index);
      if (occurrence.isAfter(last)) break;
      dates.add(occurrence);
    }
    return dates;
  }

  static List<DateTime> _lunarOccurrenceDates(
    Task task,
    DateTime anchor,
    int interval, {
    required DateTime? until,
    required DateTime rangeEnd,
    required int maxOccurrences,
  }) {
    final anchorLunar = LunarCalendar.fromSolar(anchor);
    if (anchorLunar == null) return const [];
    final rawMonth = task.repeatConfig['lunarMonth'];
    final rawDay = task.repeatConfig['lunarDay'];
    final rawLeap = task.repeatConfig['lunarLeap'];
    final lunarMonth = rawMonth is int && rawMonth >= 1 && rawMonth <= 12
        ? rawMonth
        : anchorLunar.month;
    final lunarDay = rawDay is int && rawDay >= 1 && rawDay <= 30
        ? rawDay
        : anchorLunar.day;
    final lunarLeap = rawLeap is bool ? rawLeap : anchorLunar.isLeapMonth;
    return LunarCalendar.lunarRepeatDates(
      anchor: anchor,
      lunarMonth: lunarMonth,
      lunarDay: lunarDay,
      lunarLeap: lunarLeap,
      interval: interval,
      until: until,
      rangeStart: anchor,
      rangeEnd: rangeEnd,
      maxOccurrences: maxOccurrences,
    );
  }

  static Set<String> _excludedDates(Task task) {
    final raw = task.repeatConfig['excludeDates'];
    if (raw is! List) return const {};
    return raw.whereType<String>().toSet();
  }

  static int? _endCount(Task task) {
    if (task.repeatConfig['endType'] != 'count') return null;
    final raw = task.repeatConfig['endCount'];
    return raw is int && raw > 0 ? raw : null;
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
      TaskRepeatKind.yearly ||
      TaskRepeatKind.yearlyLunar => true,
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
