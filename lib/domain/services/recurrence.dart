// Pure recurrence projection used by task lists, calendar, matrix and reminders.
// Windows are scanned from the series anchor for count limits, while unlimited
// rules may start at the window edge. Date/time rules mirror behavior-vectors.json
// and the Android TaskRecurrence implementation.
import 'dart:math' as math;

import '../models/task.dart';
import 'generated/qh_control_policy.dart';
import 'local_date.dart';
import 'lunar_calendar.dart';
import 'task_definition.dart';

part 'review_occurrences.dart';

/// Projects repeating series into concrete occurrences for a date window.
abstract final class RecurrenceProjector {
  static const _repeatMaxScannedDays = QhControlPolicy.repeatMaxScannedDays;
  static const _repeatCountMaxScannedDays =
      QhControlPolicy.repeatCountMaxScannedDays;

  static List<Task> projectRange(
    Iterable<Task> tasks, {
    required DateTime start,
    required DateTime end,
    int maxPerTask = 100000,
    DateTime? matrixNextAfter,
    bool occurrencesStartInRange = false,
    bool originalWindow = false,
  }) {
    final rangeStart = dateOnly(start);
    final rangeEnd = dateOnly(end);
    if (rangeEnd.isBefore(rangeStart)) return const [];
    final matrixCutoff = matrixNextAfter == null
        ? null
        : dateOnly(matrixNextAfter);
    final result = <Task>[];
    for (final task in tasks) {
      if (!task.repeats) {
        if (task.occurrenceDate != null) {
          result.add(task);
          continue;
        }
        final rawStart = task.dueDate ?? task.endDate;
        final start = rawStart == null ? null : dateOnly(rawStart);
        if (start == null) continue;
        if (occurrencesStartInRange && start.isBefore(rangeStart)) continue;
        final rawEnd = task.endDate == null ? start : dateOnly(task.endDate!);
        final end = rawEnd.isBefore(start) ? start : rawEnd;
        if (!end.isBefore(rangeStart) && !start.isAfter(rangeEnd)) {
          result.add(task);
        }
        continue;
      }
      final anchor = task.dueDate == null ? null : dateOnly(task.dueDate!);
      if (anchor == null || !_supportsProjection(task.repeatKind)) continue;
      result.addAll(
        _projectTaskRange(
          task,
          anchor,
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          maxInstances: maxPerTask,
          matrixNextAfter: matrixCutoff,
          occurrencesStartInRange: occurrencesStartInRange,
          originalWindow: originalWindow,
        ),
      );
    }
    return result;
  }

  static List<Task> _projectTaskRange(
    Task task,
    DateTime anchor, {
    required DateTime rangeStart,
    required DateTime rangeEnd,
    required int maxInstances,
    DateTime? matrixNextAfter,
    required bool occurrencesStartInRange,
    required bool originalWindow,
  }) {
    final until = _repeatLastDate(task);
    final last = until != null && until.isBefore(rangeEnd) ? until : rangeEnd;
    final endCount = _endCount(task);
    final interval = math.max(1, task.repeatInterval);
    final excluded = _excludedDates(task);
    final instances = _instanceMap(task);
    // Count-limited series must count from the series start. Other series can
    // begin scanning at the window start so old anchors never consume the cap.
    final scansFromSeriesStart = endCount != null;
    final rawSeriesEnd = task.endDate == null
        ? anchor
        : dateOnly(task.endDate!);
    final spanDays = rawSeriesEnd.isBefore(anchor)
        ? 0
        : _calendarDayDifference(anchor, rawSeriesEnd);
    var cursor = scansFromSeriesStart || !anchor.isBefore(rangeStart)
        ? anchor
        : occurrencesStartInRange
        ? rangeStart
        : addCalendarDays(rangeStart, -spanDays);
    if (cursor.isBefore(anchor)) cursor = anchor;
    final maxScannedDays = scansFromSeriesStart || matrixNextAfter != null
        ? _repeatCountMaxScannedDays
        : _repeatMaxScannedDays;
    var scannedDays = 0;
    var generatedCount = 0;
    final results = <Task>[];
    final scannedOriginalDates = <String>{};

    while (!cursor.isAfter(last) &&
        scannedDays < maxScannedDays &&
        results.length < maxInstances) {
      final original = isoDate(cursor);
      scannedOriginalDates.add(original);
      if (!excluded.contains(original) &&
          _matchesRepeatDate(task, anchor, cursor, interval)) {
        final state = instances[original];
        if (!_instanceDeleted(state)) {
          generatedCount++;
          if (endCount == null || generatedCount <= endCount) {
            final effective = _instanceDate(state, cursor);
            if (effective != null) {
              final projected = _projectOccurrence(
                task,
                anchor,
                effective,
                original,
                state: state,
              );
              final projectedEnd = projected.endDate == null
                  ? effective
                  : dateOnly(projected.endDate!);
              final spanEnd = projectedEnd.isBefore(effective)
                  ? effective
                  : projectedEnd;
              final overlaps = occurrencesStartInRange
                  ? !effective.isBefore(rangeStart) &&
                        !effective.isAfter(rangeEnd)
                  : !spanEnd.isBefore(rangeStart) &&
                        !effective.isAfter(rangeEnd);
              // Whole-series export selects original slots before applying
              // reschedules; ordinary views still select the effective date.
              if (originalWindow ? !cursor.isBefore(rangeStart) : overlaps) {
                results.add(projected);
                if (matrixNextAfter != null &&
                    cursor.isAfter(matrixNextAfter) &&
                    effective.isAfter(matrixNextAfter) &&
                    !effective.isAfter(cursor) &&
                    projected.isOpen) {
                  break;
                }
              }
            }
          }
          if (endCount != null && generatedCount >= endCount) break;
        }
      }
      cursor = addCalendarDays(cursor, 1);
      scannedDays++;
    }

    // An edited instance may move into the queried range from an original
    // date outside the scanned window. Check sparse overrides separately.
    for (final entry in instances.entries) {
      if (results.length >= maxInstances) break;
      final originalKey = entry.key;
      if (originalWindow || scannedOriginalDates.contains(originalKey)) {
        continue;
      }
      final original = parseIsoDate(originalKey);
      if (original == null) continue;
      if (original.isBefore(anchor) ||
          (until != null && original.isAfter(until))) {
        continue;
      }
      if (excluded.contains(originalKey) ||
          !_matchesRepeatDate(task, anchor, original, interval)) {
        continue;
      }
      final state = entry.value;
      if (_instanceDeleted(state)) continue;
      if (endCount != null &&
          !_isWithinRepeatCount(
            task,
            anchor,
            original,
            interval,
            excluded,
            instances,
            endCount,
          )) {
        continue;
      }
      final effective = _instanceDate(state, original);
      if (effective == null) continue;
      final projected = _projectOccurrence(
        task,
        anchor,
        effective,
        originalKey,
        state: state,
      );
      final projectedEnd = projected.endDate == null
          ? effective
          : dateOnly(projected.endDate!);
      final spanEnd = projectedEnd.isBefore(effective)
          ? effective
          : projectedEnd;
      if (occurrencesStartInRange
          ? effective.isBefore(rangeStart) || effective.isAfter(rangeEnd)
          : spanEnd.isBefore(rangeStart) || effective.isAfter(rangeEnd)) {
        continue;
      }
      results.add(projected);
    }
    return results;
  }

  static DateTime nextOccurrenceAfter(Task task, DateTime reference) {
    if (!task.repeats ||
        task.dueDate == null ||
        !_supportsProjection(task.repeatKind)) {
      return reference;
    }
    final normalized = dateOnly(reference);
    final next = projectRange(
      [task],
      start: addCalendarDays(normalized, 1),
      end: DateTime(2100, 12, 31),
      maxPerTask: 1,
    ).firstOrNull;
    if (next == null || next.dueDate == null) return reference;
    final date = dateOnly(next.dueDate!);
    return date.isAfter(normalized) ? date : reference;
  }

  static Task? occurrenceAt(Task task, DateTime originalDate) {
    if (!task.repeats || !_supportsProjection(task.repeatKind)) return null;
    final anchor = task.dueDate == null ? null : dateOnly(task.dueDate!);
    if (anchor == null) return null;
    final target = dateOnly(originalDate);
    if (target.isBefore(anchor)) return null;
    final until = _repeatLastDate(task);
    if (until != null && target.isAfter(until)) return null;
    final key = isoDate(target);
    final interval = math.max(1, task.repeatInterval);
    final excluded = _excludedDates(task);
    if (excluded.contains(key) ||
        !_matchesRepeatDate(task, anchor, target, interval)) {
      return null;
    }
    final instances = _instanceMap(task);
    final state = instances[key];
    if (_instanceDeleted(state)) return null;
    final endCount = _endCount(task);
    if (endCount != null &&
        !_isWithinRepeatCount(
          task,
          anchor,
          target,
          interval,
          excluded,
          instances,
          endCount,
        )) {
      return null;
    }
    final effective = _instanceDate(state, target);
    if (effective == null) return null;
    return _projectOccurrence(task, anchor, effective, key, state: state);
  }

  static Task _projectOccurrence(
    Task task,
    DateTime anchor,
    DateTime occurrence,
    String key, {
    Map<String, dynamic>? state,
  }) {
    final override = state ?? const <String, dynamic>{};
    final overrideCompleted = override['completed'];
    final completed = overrideCompleted is bool
        ? overrideCompleted
        : task.completed || task.completedOccurrences.contains(key);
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
    final defaultEnd = originalEnd == null
        ? null
        : DateTime(
            occurrence.year,
            occurrence.month,
            occurrence.day + endOffsetDays,
          );
    final defaultDeadline = originalDeadline == null
        ? null
        : DateTime(
            occurrence.year,
            occurrence.month,
            occurrence.day + deadlineOffsetDays,
          );
    final endDate = override.containsKey('endDate')
        ? (override['endDate'] is String
              ? parseIsoDate(override['endDate'] as String)
              : null)
        : defaultEnd;
    final deadlineDate = override.containsKey('deadlineDate')
        ? (override['deadlineDate'] is String
              ? parseIsoDate(override['deadlineDate'] as String)
              : null)
        : defaultDeadline;
    final dueTime = override.containsKey('time')
        ? _parseMinutes(override['time'] as String?)
        : override.containsKey('dueTime')
        ? _parseMinutes(override['dueTime'] as String?)
        : task.dueTimeMinutes;
    final endTime = override.containsKey('endTime')
        ? _parseMinutes(override['endTime'] as String?)
        : task.endTimeMinutes;
    final reminders = override['reminderTimes'] is List
        ? [
            for (
              var index = 0;
              index < (override['reminderTimes'] as List).length;
              index++
            )
              if (_parseMinutes(
                    (override['reminderTimes'] as List)[index]?.toString(),
                  )
                  case final minutes?)
                TaskReminder(
                  id: '${task.id}:reminder:$index:${minutes ~/ 60}:${minutes % 60}',
                  minuteOfDay: minutes,
                  anchor: task.reminders.isEmpty
                      ? 'scheduled'
                      : task.reminders[index % task.reminders.length].anchor,
                ),
          ]
        : task.reminders;
    final labels = switch (override['tagIds'] ?? override['tagNames']) {
      final List values => values.whereType<String>().toList(growable: false),
      _ => task.labels,
    };
    final checklist = override['checklistItems'] is List
        ? [
            for (
              var index = 0;
              index < (override['checklistItems'] as List).length;
              index++
            )
              if ((override['checklistItems'] as List)[index]
                  case final Map item)
                TaskChecklistItem(
                  id: item['id'] as String? ?? '${task.id}:check:$index',
                  title: item['title'] as String? ?? '',
                  completed: item['completed'] == true,
                  sortOrder: item['sortOrder'] as int? ?? index,
                ),
          ]
        : task.checklistItems;
    final kanban = override['kanbanStatus'] is String
        ? override['kanbanStatus'] as String
        : null;
    final inheritedCancelled =
        kanban == null && task.status == TaskStatus.cancelled;
    return task.copyWith(
      dueDate: occurrence,
      title: override['title'] is String ? override['title'] as String : null,
      note: override['note'] is String ? override['note'] as String : null,
      url: override['url'] is String ? override['url'] as String : null,
      projectId: override['projectId'] is String
          ? override['projectId'] as String
          : null,
      categoryId: override['categoryId'] is String
          ? override['categoryId'] as String
          : null,
      priority: override['priority'] is String
          ? TaskPriority.fromWire(override['priority'] as String)
          : null,
      dueTimeMinutes: dueTime,
      endDate: endDate,
      endTimeMinutes: endTime,
      deadlineDate: deadlineDate,
      labels: labels,
      checklistItems: checklist,
      scheduleReminderEnabled:
          override['scheduleReminderEnabled'] as bool? ??
          task.scheduleReminderEnabled,
      reminders: reminders,
      kanbanColumnId: kanban == 'abandoned' || kanban == 'completed'
          ? ''
          : kanban ?? task.kanbanColumnId,
      status: kanban == 'abandoned' || inheritedCancelled
          ? TaskStatus.cancelled
          : completed
          ? TaskStatus.completed
          : TaskStatus.open,
      completedAt: completed ? task.completedAt : null,
      occurrenceDate: key,
      definitionBaseKey: task.definitionBaseKey ?? taskDefinitionKey(task),
      updatedAt: task.updatedAt,
    );
  }

  static Map<String, Map<String, dynamic>> _instanceMap(Task task) {
    final raw = task.repeatConfig['instances'];
    if (raw is! Map) return const {};
    final result = <String, Map<String, dynamic>>{};
    for (final entry in raw.entries) {
      if (entry.value is Map) {
        result[entry.key.toString()] = Map<String, dynamic>.from(
          entry.value as Map,
        );
      }
    }
    return result;
  }

  static bool _instanceDeleted(Map<String, dynamic>? state) {
    if (state == null) return false;
    if (state['deleted'] == true) return true;
    return state.containsKey('date') && state['date'] == null;
  }

  static DateTime? _instanceDate(
    Map<String, dynamic>? state,
    DateTime scheduled,
  ) {
    if (state == null || !state.containsKey('date')) return scheduled;
    final raw = state['date'];
    if (raw is! String || raw.isEmpty) return null;
    return parseIsoDate(raw);
  }

  static int? _parseMinutes(String? value) {
    if (value == null || value.isEmpty) return null;
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  static bool _isWithinRepeatCount(
    Task task,
    DateTime anchor,
    DateTime targetDate,
    int interval,
    Set<String> excluded,
    Map<String, Map<String, dynamic>> instances,
    int endCount,
  ) {
    var cursor = anchor;
    var generatedCount = 0;
    var scannedDays = 0;
    final target = isoDate(targetDate);
    while (!cursor.isAfter(targetDate) &&
        scannedDays < _repeatCountMaxScannedDays) {
      final date = isoDate(cursor);
      if (!excluded.contains(date) &&
          _matchesRepeatDate(task, anchor, cursor, interval)) {
        final state = instances[date];
        if (!_instanceDeleted(state)) {
          generatedCount++;
          if (date == target) return generatedCount <= endCount;
          if (generatedCount >= endCount) return false;
        }
      }
      cursor = addCalendarDays(cursor, 1);
      scannedDays++;
    }
    return false;
  }

  static bool _matchesRepeatDate(
    Task task,
    DateTime anchor,
    DateTime date,
    int interval,
  ) {
    final days = _calendarDayDifference(anchor, date);
    if (days < 0) return false;
    final config = task.repeatConfig;
    final weekday = date.weekday % 7;
    final weekDays = _intList(
      config['weekDays'],
    ).where((day) => day >= 0 && day <= 6).toSet();
    final monthDays = _intList(
      config['monthDays'],
    ).where((day) => day >= 1 && day <= 31).toList(growable: false);
    final months = _intList(
      config['months'],
    ).where((month) => month >= 1 && month <= 12).toSet();
    return switch (task.repeatKind) {
      TaskRepeatKind.none => false,
      TaskRepeatKind.daily => days % interval == 0,
      TaskRepeatKind.weekly =>
        (days ~/ 7) % interval == 0 &&
            (weekDays.isEmpty
                ? weekday == anchor.weekday % 7
                : weekDays.contains(weekday)),
      TaskRepeatKind.monthly => () {
        final monthsDiff =
            (date.year - anchor.year) * 12 + date.month - anchor.month;
        if (monthsDiff < 0 || monthsDiff % interval != 0) return false;
        if (config['monthlyRepeatMode'] == 'weekday') {
          return _matchesMonthlyWeekdayRule(date, config);
        }
        final daysInMonth = DateTime(date.year, date.month + 1, 0).day;
        if (monthDays.isNotEmpty) {
          return monthDays.any((day) => math.min(day, daysInMonth) == date.day);
        }
        return math.min(anchor.day, daysInMonth) == date.day;
      }(),
      TaskRepeatKind.yearly => () {
        final years = date.year - anchor.year;
        if (years < 0 || years % interval != 0) return false;
        if (months.isNotEmpty && monthDays.isNotEmpty) {
          return months.contains(date.month) && monthDays.contains(date.day);
        }
        return date.month == anchor.month && date.day == anchor.day;
      }(),
      TaskRepeatKind.yearlyLunar => _matchesLunarYearlyRule(
        task,
        anchor,
        date,
        interval,
      ),
      TaskRepeatKind.custom =>
        (weekDays.isEmpty || weekDays.contains(weekday)) &&
            (monthDays.isEmpty || monthDays.contains(date.day)) &&
            (months.isEmpty || months.contains(date.month)),
      TaskRepeatKind.ebbinghaus => () {
        final configured = _intList(
          config['ebbinghausPattern'],
        ).where((day) => day >= 0).toSet();
        final pattern =
            (configured.isEmpty
                  ? QhControlPolicy.repeatEbbinghausPattern
                  : configured.toList())
              ..sort();
        final maxPattern = pattern.isEmpty ? 0 : pattern.last;
        final step = config['interval'] is int
            ? math.max(1, config['interval'] as int)
            : QhControlPolicy.repeatEbbinghausIntervalDays;
        return days == 0 ||
            pattern.contains(days) ||
            (days > maxPattern && (days - maxPattern) % step == 0);
      }(),
    };
  }

  static bool _matchesMonthlyWeekdayRule(
    DateTime date,
    Map<String, dynamic> config,
  ) {
    final rules = <(int, int)>[];
    final raw = config['monthlyWeekRules'];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final order = item['order'];
        final weekday = item['weekday'];
        if (order is num && weekday is num) {
          rules.add((order.toInt(), weekday.toInt()));
        }
      }
    }
    if (rules.isEmpty &&
        config['monthlyWeekOrder'] is num &&
        config['monthlyWeekday'] is num) {
      rules.add((
        (config['monthlyWeekOrder'] as num).toInt(),
        (config['monthlyWeekday'] as num).toInt(),
      ));
    }
    return rules.any((rule) {
      final day = _monthlyWeekdayDate(date.year, date.month, rule.$1, rule.$2);
      return day == date.day;
    });
  }

  static int? _monthlyWeekdayDate(int year, int month, int order, int weekday) {
    if (weekday < 0 ||
        weekday > 6 ||
        (order != -1 && (order < 1 || order > 5))) {
      return null;
    }
    final daysInMonth = DateTime(year, month + 1, 0).day;
    if (order == -1) {
      final lastWeekday = DateTime(year, month, daysInMonth).weekday % 7;
      return daysInMonth - ((lastWeekday - weekday + 7) % 7);
    }
    final firstWeekday = DateTime(year, month, 1).weekday % 7;
    final offset = (weekday - firstWeekday + 7) % 7;
    final day = 1 + offset + (order - 1) * 7;
    return day <= daysInMonth ? day : null;
  }

  static bool _matchesLunarYearlyRule(
    Task task,
    DateTime anchor,
    DateTime date,
    int interval,
  ) {
    final anchorLunar = LunarCalendar.fromSolar(anchor);
    final candidate = LunarCalendar.fromSolar(date);
    if (anchorLunar == null || candidate == null) return false;
    final config = task.repeatConfig;
    final rawMonth = config['lunarMonth'];
    final rawDay = config['lunarDay'];
    final rawLeap = config['lunarLeap'];
    if (rawMonth is! int || rawDay is! int) return false;
    if (rawMonth < 1 || rawMonth > 12 || rawDay < 1 || rawDay > 30) {
      return false;
    }
    final month = rawMonth;
    final day = rawDay;
    final leap = rawLeap is bool ? rawLeap : anchorLunar.isLeapMonth;
    final yearDiff = candidate.year - anchorLunar.year;
    if (yearDiff < 0 || yearDiff % interval != 0) return false;
    if (candidate.month != month || candidate.day != day) return false;
    if (!leap) return !candidate.isLeapMonth;
    return LunarCalendar.hasLeapMonth(candidate.year, month)
        ? candidate.isLeapMonth
        : !candidate.isLeapMonth;
  }

  static List<int> _intList(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<num>()
        .map((value) => value.toInt())
        .toList(growable: false);
  }

  static DateTime? _repeatLastDate(Task task) {
    final fieldUntil = task.repeatUntil == null
        ? null
        : dateOnly(task.repeatUntil!);
    final config = task.repeatConfig;
    final configUntil = config['endType'] == 'date'
        ? parseIsoDate(config['endDate'] as String?)
        : null;
    if (fieldUntil == null) return configUntil;
    if (configUntil == null) return fieldUntil;
    return fieldUntil.isBefore(configUntil) ? fieldUntil : configUntil;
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

  static bool _supportsProjection(TaskRepeatKind kind) {
    return kind != TaskRepeatKind.none;
  }

  static int _calendarDayDifference(DateTime start, DateTime end) {
    return DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  }
}
