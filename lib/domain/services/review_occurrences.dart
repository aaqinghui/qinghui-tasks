// A review needs overlap, end-day ownership and independent deadline windows.
// Use the same rule matcher, instance deletion and projection as the calendar.
// Count-limited series scan their prefix once for all sparse exceptions.
part of 'recurrence.dart';

/// Enumerates original keys once; a clipped scan is never reported as empty.
abstract final class ReviewOccurrences {
  static ({List<Task> items, bool complete}) collect(
    Task source, {
    required DateTime start,
    required DateTime next,
    required bool includeDeadlines,
    bool includeBase = true,
    bool Function(Map<String, dynamic> override)? acceptsOverride,
  }) {
    const missing = (items: <Task>[], complete: false);
    final base = source.dueDate;
    if (base == null || source.hasUnsupportedRule) return missing;
    if (source.repeatKind == TaskRepeatKind.yearlyLunar &&
        !source.repeatConfig.containsKey('lunarMonth')) {
      return missing;
    }
    final anchor = dateOnly(base);
    final series = source.copyWith(
      definitionBaseKey: taskDefinitionKey(source),
    );
    final until = RecurrenceProjector._repeatLastDate(series);
    final count = RecurrenceProjector._endCount(series);
    final interval = math.max(1, series.repeatInterval);
    final excluded = RecurrenceProjector._excludedDates(series);
    final overrides = RecurrenceProjector._instanceMap(series);
    final span = math.max(
      0,
      calendarDayDifference(anchor, series.endDate ?? anchor),
    );
    final deadlineEnd = addCalendarDays(next, 7);
    final offset = series.deadlineDate == null
        ? null
        : calendarDayDifference(anchor, series.deadlineDate!);
    final lower = addCalendarDays(start, -span);
    final dates = <DateTime>{};
    bool valid(DateTime d) =>
        !d.isBefore(anchor) && (until == null || !d.isAfter(until));
    bool deadlineIn(DateTime? d) =>
        includeDeadlines &&
        d != null &&
        !d.isBefore(start) &&
        d.isBefore(deadlineEnd);
    DateTime? countedStart, countedStop;
    if (series.isOpen && includeBase) {
      // Clip first: a long span entirely outside the period costs zero days.
      final from = lower.isBefore(anchor) ? anchor : lower;
      final stop = until != null && until.isBefore(next)
          ? addCalendarDays(until, 1)
          : next;
      if (count != null) {
        // The prefix scan below already bounds the work and stops on the
        // last generated occurrence, even if that instance spans years.
        if (from.isBefore(stop)) {
          countedStart = from;
          countedStop = stop;
        }
      } else {
        if (calendarDayDifference(from, stop) >
            RecurrenceProjector._repeatMaxScannedDays) {
          return missing;
        }
        for (var d = from; d.isBefore(stop); d = addCalendarDays(d, 1)) {
          dates.add(d);
        }
      }
      if (includeDeadlines && offset != null) {
        for (
          var d = start;
          d.isBefore(deadlineEnd);
          d = addCalendarDays(d, 1)
        ) {
          final original = addCalendarDays(d, -offset);
          if (valid(original)) dates.add(original);
        }
      }
    }
    // A distant original date can move into either window. Avoid evaluating
    // thousands of unrelated historical completions of a closed series.
    for (final key in {
      ...overrides.keys,
      if (!series.isOpen && includeBase) ...series.completedOccurrences,
    }) {
      final state = overrides[key];
      if (!includeBase &&
          (state == null || acceptsOverride?.call(state) != true)) {
        continue;
      }
      final original = parseIsoDate(key);
      if (original == null) return missing;
      if (!valid(original)) continue;
      if (RecurrenceProjector._instanceDeleted(state)) continue;
      final day = RecurrenceProjector._instanceDate(state, original);
      if (day == null) return missing;
      final end = state?.containsKey('endDate') == true
          ? parseIsoDate(state!['endDate'] as String?) ?? day
          : addCalendarDays(day, span);
      final deadline = state?.containsKey('deadlineDate') == true
          ? parseIsoDate(state!['deadlineDate'] as String?)
          : offset == null
          ? null
          : addCalendarDays(day, offset);
      if (deadlineIn(deadline) ||
          day.isBefore(next) &&
              (!end.isBefore(start) || !day.isBefore(start))) {
        dates.add(original);
      }
    }
    if (dates.isEmpty && countedStop == null) {
      return (items: <Task>[], complete: true);
    }
    final out = <Task>[];
    final ordered = dates.toList()..sort();
    final limit =
        countedStop != null &&
            (ordered.isEmpty || countedStop.isAfter(ordered.last))
        ? addCalendarDays(countedStop, -1)
        : ordered.last;
    var generated = 0, scanned = 0;
    Iterable<DateTime> prefix() sync* {
      for (var d = anchor; !d.isAfter(limit); d = addCalendarDays(d, 1)) {
        yield d;
      }
    }

    for (final original in count == null ? ordered : prefix()) {
      if (++scanned > RecurrenceProjector._repeatCountMaxScannedDays) {
        return missing;
      }
      final key = isoDate(original);
      final state = overrides[key];
      if (excluded.contains(key) ||
          RecurrenceProjector._instanceDeleted(state) ||
          !RecurrenceProjector._matchesRepeatDate(
            series,
            anchor,
            original,
            interval,
          )) {
        continue;
      }
      generated++;
      if (dates.contains(original) ||
          (countedStart != null &&
              !original.isBefore(countedStart) &&
              original.isBefore(countedStop!))) {
        final effective = RecurrenceProjector._instanceDate(state, original);
        if (effective == null) return missing;
        final item = RecurrenceProjector._projectOccurrence(
          series,
          anchor,
          effective,
          key,
          state: state,
        );
        final openException = series.completed
            ? (state?['completed'] == false)
            : (state?['kanbanStatus'] is String);
        final explicitDone =
            state?['completed'] == true ||
            series.completedOccurrences.contains(key);
        if (item.status != TaskStatus.cancelled &&
            (series.isOpen ||
                (item.completed ? explicitDone : openException))) {
          out.add(item.copyWith(completedAt: null));
        }
      }
      if (count != null && generated >= count) break;
    }
    return (items: out, complete: true);
  }
}
