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
        final rawStart = task.dueDate ?? task.endDate;
        final start = rawStart == null ? null : dateOnly(rawStart);
        if (start == null) continue;
        final rawEnd = task.endDate == null ? start : dateOnly(task.endDate!);
        final end = rawEnd.isBefore(start) ? start : rawEnd;
        if (!end.isBefore(rangeStart) && !start.isAfter(rangeEnd)) {
          result.add(task);
        }
        continue;
      }
      final anchor = task.dueDate == null ? null : dateOnly(task.dueDate!);
      if (anchor == null) continue;
      if (!_supportsProjection(task.repeatKind)) {
        final rawEnd = task.endDate == null ? anchor : dateOnly(task.endDate!);
        final end = rawEnd.isBefore(anchor) ? anchor : rawEnd;
        if (!end.isBefore(rangeStart) && !anchor.isAfter(rangeEnd)) {
          result.add(task);
        }
        continue;
      }
      final until = _repeatLastDate(task);
      final last = until != null && until.isBefore(rangeEnd) ? until : rangeEnd;
      if (anchor.isAfter(last)) continue;
      final interval = math.max(1, task.repeatInterval);
      final dates = _occurrenceDates(
        task,
        anchor,
        interval,
        until: until,
        rangeEnd: last,
        maxOccurrences: maxPerTask,
      );
      final excluded = _excludedDates(task);
      final endCount = _endCount(task);
      var generatedCount = 0;
      for (final occurrence in dates) {
        final key = isoDate(occurrence);
        if (excluded.contains(key)) continue;
        final state = _instanceState(task, key);
        if (_instanceDeleted(state)) continue;
        generatedCount++;
        if (endCount != null && generatedCount > endCount) break;
        final effective = _instanceDate(state, occurrence);
        if (effective == null) continue;
        final projected = _projectOccurrence(
          task,
          anchor,
          effective,
          key,
          state: state,
        );
        final projectedEnd = projected.endDate == null
            ? effective
            : dateOnly(projected.endDate!);
        final spanEnd = projectedEnd.isBefore(effective)
            ? effective
            : projectedEnd;
        if (spanEnd.isBefore(rangeStart) || effective.isAfter(rangeEnd)) {
          continue;
        }
        result.add(projected);
      }
    }
    return result;
  }

  static DateTime nextOccurrenceAfter(Task task, DateTime reference) {
    final anchor = task.dueDate == null ? null : dateOnly(task.dueDate!);
    if (anchor == null || !task.repeats) return reference;
    if (!_supportsProjection(task.repeatKind)) return reference;
    final interval = math.max(1, task.repeatInterval);
    final until = _repeatLastDate(task);
    final rangeEnd = DateTime(2100, 12, 31);
    final last = until != null && until.isBefore(rangeEnd) ? until : rangeEnd;
    if (anchor.isAfter(last)) return reference;
    final excluded = _excludedDates(task);
    final endCount = _endCount(task);
    final dates = _occurrenceDates(
      task,
      anchor,
      interval,
      until: until,
      rangeEnd: last,
      maxOccurrences: 5000,
    );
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
    String key, {
    Map<String, dynamic>? state,
  }) {
    final override = state ?? const <String, dynamic>{};
    final completed =
        override['completed'] == true ||
        task.completed ||
        task.completedOccurrences.contains(key);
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
        ? parseIsoDate(override['endDate'] as String?)
        : defaultEnd;
    final deadlineDate = override.containsKey('deadlineDate')
        ? parseIsoDate(override['deadlineDate'] as String?)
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
      reminders: reminders,
      kanbanColumnId: kanban == 'abandoned' || kanban == 'completed'
          ? ''
          : kanban ?? task.kanbanColumnId,
      status: kanban == 'abandoned'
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

  static Map<String, dynamic>? _instanceState(Task task, String key) {
    final instances = task.repeatConfig['instances'];
    if (instances is! Map) return null;
    final raw = instances[key];
    return raw is Map ? Map<String, dynamic>.from(raw) : null;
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

  static List<DateTime> _occurrenceDates(
    Task task,
    DateTime anchor,
    int interval, {
    required DateTime? until,
    required DateTime rangeEnd,
    required int maxOccurrences,
  }) {
    return switch (task.repeatKind) {
      TaskRepeatKind.yearlyLunar => _lunarOccurrenceDates(
        task,
        anchor,
        interval,
        until: until,
        rangeEnd: rangeEnd,
        maxOccurrences: maxOccurrences,
      ),
      TaskRepeatKind.custom => _customOccurrenceDates(
        task,
        anchor,
        rangeEnd,
        maxOccurrences,
      ),
      TaskRepeatKind.ebbinghaus => _ebbinghausOccurrenceDates(
        task,
        anchor,
        rangeEnd,
        maxOccurrences,
      ),
      _ => _solarOccurrenceDates(
        anchor,
        task.repeatKind,
        interval,
        rangeEnd,
        maxOccurrences,
      ),
    };
  }

  static List<DateTime> _customOccurrenceDates(
    Task task,
    DateTime anchor,
    DateTime last,
    int limit,
  ) {
    final config = task.repeatConfig;
    final weekdays = _intList(
      config['weekDays'],
    ).where((day) => day >= 0 && day <= 6).toSet();
    final monthDays = _intList(
      config['monthDays'],
    ).where((day) => day >= 1 && day <= 31).toSet();
    final months = _intList(
      config['months'],
    ).where((month) => month >= 1 && month <= 12).toSet();
    final result = <DateTime>[];
    var cursor = anchor;
    var scanned = 0;
    while (!cursor.isAfter(last) && result.length < limit && scanned < 100000) {
      final weekday = cursor.weekday % 7;
      final matchesWeekday = weekdays.isEmpty || weekdays.contains(weekday);
      final matchesMonth = months.isEmpty || months.contains(cursor.month);
      final matchesDay = monthDays.isEmpty || monthDays.contains(cursor.day);
      if (matchesWeekday && matchesMonth && matchesDay) {
        result.add(cursor);
      }
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
      scanned++;
    }
    return result;
  }

  static List<DateTime> _ebbinghausOccurrenceDates(
    Task task,
    DateTime anchor,
    DateTime last,
    int limit,
  ) {
    final config = task.repeatConfig;
    final configured = _intList(
      config['ebbinghausPattern'],
    ).where((day) => day >= 0).toSet();
    final pattern =
        configured.isEmpty ? const [1, 2, 4, 7, 15] : configured.toList()
          ..sort();
    final interval = config['interval'] is int
        ? math.max(1, config['interval'] as int)
        : 15;
    final maxPattern = pattern.isEmpty ? 0 : pattern.last;
    final offsets = <int>{0, ...pattern};
    for (var day = maxPattern + interval; day <= 100000; day += interval) {
      offsets.add(day);
      if (day > last.difference(anchor).inDays) break;
    }
    final sorted = offsets.toList()..sort();
    final result = <DateTime>[];
    for (final offset in sorted) {
      if (result.length >= limit) break;
      final date = DateTime(anchor.year, anchor.month, anchor.day + offset);
      if (date.isAfter(last)) break;
      result.add(date);
    }
    return result;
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
    return kind != TaskRepeatKind.none;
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
