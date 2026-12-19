// Builds versioned read-only snapshots for native today/week/quick-add widgets.
// Snapshots carry the data-space identity and writer generation so native hosts
// can reject stale surfaces without opening the task database.
import 'dart:convert';

import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';
import 'task_definition.dart';

class WidgetSnapshot {
  const WidgetSnapshot({
    required this.generatedAt,
    required this.expiresAt,
    required this.utcOffsetMinutes,
    required this.dateLabel,
    required this.summaryLabel,
    required this.isUpcoming,
    required this.totalCount,
    required this.tasks,
    required this.weekDays,
    required this.dataSpaceId,
    required this.writerGeneration,
  });

  static const schemaVersion = 2;
  static const maxTodayTasks = 32;
  static const maxWeekTasks = 4;

  final int generatedAt;
  final int expiresAt;
  final int utcOffsetMinutes;
  final String dateLabel;
  final String summaryLabel;
  final bool isUpcoming;
  final int totalCount;
  final List<WidgetTaskSnapshot> tasks;
  final List<WidgetWeekDaySnapshot> weekDays;
  final String dataSpaceId;
  final int writerGeneration;

  Map<String, Object?> toJson() => {
    'version': schemaVersion,
    'generatedAt': generatedAt,
    'expiresAt': expiresAt,
    'utcOffsetMinutes': utcOffsetMinutes,
    'dateLabel': dateLabel,
    'summaryLabel': summaryLabel,
    'isUpcoming': isUpcoming,
    'totalCount': totalCount,
    'tasks': tasks.map((task) => task.toJson()).toList(growable: false),
    'weekDays': weekDays.map((day) => day.toJson()).toList(growable: false),
    'dataSpaceId': dataSpaceId,
    'writerGeneration': writerGeneration,
  };

  String encode() => jsonEncode(toJson());
}

class WidgetWeekDaySnapshot {
  const WidgetWeekDaySnapshot({
    required this.isoDate,
    required this.dayLabel,
    required this.dateLabel,
    required this.totalCount,
    required this.tasks,
  });

  final String isoDate;
  final String dayLabel;
  final String dateLabel;
  final int totalCount;
  final List<WidgetTaskSnapshot> tasks;

  Map<String, Object> toJson() => {
    'isoDate': isoDate,
    'dayLabel': dayLabel,
    'dateLabel': dateLabel,
    'totalCount': totalCount,
    'tasks': tasks.map((task) => task.toJson()).toList(growable: false),
  };
}

class WidgetTaskSnapshot {
  const WidgetTaskSnapshot({
    required this.taskId,
    required this.title,
    required this.version,
    required this.completed,
    required this.timeLabel,
    this.occurrenceDate,
    this.overlapping = false,
    required this.definitionKey,
  });

  final String taskId;
  final String? occurrenceDate;
  final String title;
  final int version;
  final bool completed;
  final String timeLabel;
  final bool overlapping;
  final String definitionKey;

  Map<String, Object?> toJson() => {
    'taskId': taskId,
    if (occurrenceDate != null) 'occurrenceDate': occurrenceDate,
    'definitionKey': definitionKey,
    'title': title,
    'version': version,
    'completed': completed,
    'timeLabel': timeLabel,
    'overlapping': overlapping,
  };
}

abstract final class WidgetSnapshotPlanner {
  static const _weekdayShort = ['一', '二', '三', '四', '五', '六', '日'];
  static const _weekdayFull = ['一', '二', '三', '四', '五', '六', '日'];

  static WidgetSnapshot build(
    Iterable<Task> tasks, {
    required DateTime now,
    required String dataSpaceId,
    required int writerGeneration,
  }) {
    final today = dateOnly(now);
    final tomorrow = addCalendarDays(today, 1);
    final upcomingEnd = addCalendarDays(today, 7);
    final weekDates = [
      for (var offset = 0; offset < 5; offset++) addCalendarDays(today, offset),
    ];
    final todayOccurrences = <Task>[];
    final overdueBySeries = <String, Task>{};
    final upcomingBySeries = <String, Task>{};
    final weekOccurrences = [
      for (var offset = 0; offset < 5; offset++) <Task>[],
    ];

    for (final task in tasks) {
      if (!task.isOpen || task.dueDate == null) continue;
      if (task.repeats && _supportsExpansion(task.repeatKind)) {
        final span = _spanDays(task);
        final current = RecurrenceProjector.projectRange(
          [task],
          start: addCalendarDays(today, -span),
          end: today,
          maxPerTask: 5000,
        ).where((item) => _coversDate(item, today)).toList(growable: false);
        if (current.isNotEmpty) todayOccurrences.add(_latestByDue(current));

        final overdue = _latestOverdue(task, today);
        if (overdue != null) overdueBySeries[task.id] = overdue;

        final upcoming = RecurrenceProjector.projectRange(
          [task],
          start: tomorrow,
          end: upcomingEnd,
          maxPerTask: 5000,
        );
        if (upcoming.isNotEmpty) upcomingBySeries[task.id] = upcoming.first;

        for (var index = 0; index < weekDates.length; index++) {
          final date = weekDates[index];
          final projected = RecurrenceProjector.projectRange(
            [task],
            start: addCalendarDays(date, -span),
            end: date,
            maxPerTask: 5000,
          ).where((item) => _coversDate(item, date)).toList(growable: false);
          if (projected.isNotEmpty) {
            weekOccurrences[index].add(_latestByDue(projected));
          }
        }
        continue;
      }

      final due = dateOnly(task.dueDate!);
      if (_coversDate(task, today)) todayOccurrences.add(task);
      if (_endDate(task, due).isBefore(today)) {
        final previous = overdueBySeries[task.id];
        if (previous == null || due.isAfter(dateOnly(previous.dueDate!))) {
          overdueBySeries[task.id] = task;
        }
      }
      if (!due.isBefore(tomorrow) && !due.isAfter(upcomingEnd)) {
        upcomingBySeries[task.id] = task;
      }
      for (var index = 0; index < weekDates.length; index++) {
        if (_coversDate(task, weekDates[index])) {
          weekOccurrences[index].add(task);
        }
      }
    }

    final current = _dedupeAndSort([
      ...todayOccurrences,
      ...overdueBySeries.values,
    ]);
    final upcoming = current.isNotEmpty
        ? const <Task>[]
        : _dedupeAndSort(upcomingBySeries.values);
    final selected = current.isNotEmpty ? current : upcoming;
    final isUpcoming = current.isEmpty && upcoming.isNotEmpty;
    final summaryLabel = isUpcoming
        ? '接下来 ${upcoming.length} 项安排'
        : selected.isEmpty
        ? '今天没有待办'
        : '${current.length} 项待办';
    final nextMidnight = DateTime(today.year, today.month, today.day + 1);

    return WidgetSnapshot(
      generatedAt: now.toUtc().millisecondsSinceEpoch,
      expiresAt: nextMidnight.toUtc().millisecondsSinceEpoch,
      utcOffsetMinutes: now.timeZoneOffset.inMinutes,
      dateLabel:
          '${today.month}月${today.day}日 星期${_weekdayFull[today.weekday - 1]}',
      summaryLabel: summaryLabel,
      isUpcoming: isUpcoming,
      totalCount: selected.length,
      dataSpaceId: dataSpaceId,
      writerGeneration: writerGeneration,
      tasks: selected
          .take(WidgetSnapshot.maxTodayTasks)
          .map((task) => _taskSnapshot(task, today))
          .toList(growable: false),
      weekDays: [
        for (var offset = 0; offset < 5; offset++)
          _weekDay(
            today: today,
            date: addCalendarDays(today, offset),
            offset: offset,
            open: weekOccurrences[offset],
          ),
      ],
    );
  }

  static Task? _latestOverdue(Task task, DateTime today) {
    var candidates = RecurrenceProjector.projectRange(
      [task],
      start: addCalendarDays(today, -60),
      end: addCalendarDays(today, -1),
      maxPerTask: 5000,
    ).where((item) => _endDate(item, dateOnly(item.dueDate!)).isBefore(today));
    var values = candidates.toList(growable: false);
    if (values.isEmpty) {
      candidates =
          RecurrenceProjector.projectRange(
            [task],
            start: addCalendarDays(today, -400),
            end: addCalendarDays(today, -61),
            maxPerTask: 5000,
          ).where(
            (item) => _endDate(item, dateOnly(item.dueDate!)).isBefore(today),
          );
      values = candidates.toList(growable: false);
    }
    return values.isEmpty ? null : _latestByDue(values);
  }

  static Task _latestByDue(List<Task> tasks) {
    tasks.sort((left, right) {
      final date = dateOnly(left.dueDate!).compareTo(dateOnly(right.dueDate!));
      if (date != 0) return date;
      return (left.dueTimeMinutes ?? 1440).compareTo(
        right.dueTimeMinutes ?? 1440,
      );
    });
    return tasks.last;
  }

  static List<Task> _dedupeAndSort(Iterable<Task> tasks) {
    final seen = <String>{};
    final values = <Task>[];
    for (final task in tasks) {
      if (!seen.add(_occurrenceKey(task))) continue;
      values.add(task);
    }
    values.sort((left, right) {
      final leftDate = dateOnly(left.dueDate!);
      final rightDate = dateOnly(right.dueDate!);
      final date = leftDate.compareTo(rightDate);
      if (date != 0) return date;
      final time = (left.dueTimeMinutes ?? 1440).compareTo(
        right.dueTimeMinutes ?? 1440,
      );
      if (time != 0) return time;
      final title = left.title.compareTo(right.title);
      if (title != 0) return title;
      return _occurrenceKey(left).compareTo(_occurrenceKey(right));
    });
    return values;
  }

  static WidgetTaskSnapshot _taskSnapshot(Task task, DateTime today) {
    final due = dateOnly(task.dueDate!);
    final end = _endDate(task, due);
    final time = task.dueTimeMinutes == null
        ? ''
        : ' ${formatWallTime(task.dueTimeMinutes!)}';
    final String label;
    if (end.isBefore(today)) {
      label = '逾期 · ${due.month}月${due.day}日$time';
    } else if (due.isBefore(today)) {
      label = '进行中 · 至 ${end.month}月${end.day}日$time';
    } else if (due == today) {
      label = '今天$time';
    } else {
      label = '${due.month}月${due.day}日$time';
    }
    return WidgetTaskSnapshot(
      taskId: task.id,
      occurrenceDate: task.occurrenceDate,
      title: task.title,
      version: task.version,
      completed: false,
      timeLabel: label,
      definitionKey: taskOccurrenceKey(task),
    );
  }

  static WidgetWeekDaySnapshot _weekDay({
    required DateTime today,
    required DateTime date,
    required int offset,
    required Iterable<Task> open,
  }) {
    final matching = _dedupeAndSort(
      open.where((task) => _coversDate(task, date)),
    );
    final timed = matching
        .where((task) => _startsOn(task, date) && task.dueTimeMinutes != null)
        .toList(growable: false);
    final dayLabel = offset == 0 ? '今天' : '周${_weekdayShort[date.weekday - 1]}';
    final dateLabel = date.month == today.month
        ? '${date.day}'
        : '${date.month}/${date.day}';
    return WidgetWeekDaySnapshot(
      isoDate: isoDate(date),
      dayLabel: dayLabel,
      dateLabel: dateLabel,
      totalCount: matching.length,
      tasks: matching
          .take(WidgetSnapshot.maxWeekTasks)
          .map((task) {
            final showTime = _startsOn(task, date);
            return WidgetTaskSnapshot(
              taskId: task.id,
              occurrenceDate: task.occurrenceDate,
              title: task.title,
              version: task.version,
              completed: false,
              timeLabel: showTime && task.dueTimeMinutes != null
                  ? formatWallTime(task.dueTimeMinutes!)
                  : '全天',
              overlapping:
                  showTime &&
                  task.dueTimeMinutes != null &&
                  _overlaps(task, timed),
              definitionKey: taskOccurrenceKey(task),
            );
          })
          .toList(growable: false),
    );
  }

  static bool _coversDate(Task task, DateTime date) {
    final due = dateOnly(task.dueDate!);
    final end = _endDate(task, due);
    return !due.isAfter(date) && !end.isBefore(date);
  }

  static bool _startsOn(Task task, DateTime date) {
    return dateOnly(task.dueDate!) == date;
  }

  static DateTime _endDate(Task task, DateTime due) {
    if (task.endDate == null) return due;
    final end = dateOnly(task.endDate!);
    return end.isBefore(due) ? due : end;
  }

  static bool _supportsExpansion(TaskRepeatKind kind) {
    return switch (kind) {
      TaskRepeatKind.daily ||
      TaskRepeatKind.weekly ||
      TaskRepeatKind.monthly ||
      TaskRepeatKind.yearly ||
      TaskRepeatKind.yearlyLunar => true,
      _ => false,
    };
  }

  static int _spanDays(Task task) {
    final due = dateOnly(task.dueDate!);
    final end = _endDate(task, due);
    final days = DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(due.year, due.month, due.day)).inDays;
    return days.clamp(0, 400);
  }

  static String _occurrenceKey(Task task) {
    return '${task.id}:${task.occurrenceDate ?? 'single'}';
  }

  static bool _overlaps(Task task, List<Task> timed) {
    final start = task.dueTimeMinutes!;
    final end = _endMinutes(task, start);
    for (final other in timed) {
      if (_occurrenceKey(other) == _occurrenceKey(task)) continue;
      final otherStart = other.dueTimeMinutes!;
      final otherEnd = _endMinutes(other, otherStart);
      if (start < otherEnd && otherStart < end) return true;
    }
    return false;
  }

  static int _endMinutes(Task task, int start) {
    final end = task.endTimeMinutes;
    return end != null && end > start ? end : start + 30;
  }
}
