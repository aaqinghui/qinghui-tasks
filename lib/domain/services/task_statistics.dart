// Pure statistics over one immutable local snapshot. Only ordinary tasks have
// trustworthy completion instants. Schedule progress uses the effective end
// day, and drill-downs reuse the exact same rows as the counters.
import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';

/// A local calendar window with an exclusive upper bound.
class StatisticsPeriod {
  const StatisticsPeriod(this.start, this.next, {this.month = false});
  final DateTime start, next;
  final bool month;
  factory StatisticsPeriod.at(DateTime anchor, {bool month = false}) {
    final day = dateOnly(anchor);
    if (month) {
      return StatisticsPeriod(
        DateTime(day.year, day.month),
        DateTime(day.year, day.month + 1),
        month: true,
      );
    }
    final start = addCalendarDays(day, 1 - day.weekday);
    return StatisticsPeriod(start, addCalendarDays(start, 7));
  }
  bool contains(DateTime? d) =>
      d != null && !d.isBefore(start) && d.isBefore(next);
  DateTime get last => addCalendarDays(next, -1);
  Iterable<StatisticsPeriod> get buckets sync* {
    for (var day = start; day.isBefore(next);) {
      final end = addCalendarDays(day, month ? 8 - day.weekday : 1);
      final upper = end.isAfter(next) ? next : end;
      yield StatisticsPeriod(day, upper);
      day = upper;
    }
  }
}

/// A schedule or activity series. A key always uses the original occurrence.
enum StatMetric {
  scheduled('全部安排'),
  done('已完成'),
  overdue('本期安排中已过期'),
  upcoming('今天及以后待办'),
  created('新建任务'),
  finished('完成的普通任务'),
  repeated('本期安排中已完成的重复日程'),
  unknownCreated('创建时间未知'),
  unknownFinished('完成时间未知'),
  follow('待跟进'),
  deadlines('下周到期'),
  unknownReview('创建时间未知的跟进项');

  const StatMetric(this.label);
  final String label;
}

/// Exact drill-down membership and counts, computed beside the projection.
class StatisticsBucket {
  StatisticsBucket(this.period);
  final StatisticsPeriod period;
  final scheduled = <Task>[];
  final finished = <Task>[];
  final counts = <StatMetric, int>{};
}

/// A view of the rows available for one filter and time sample.
class TaskStatistics {
  TaskStatistics._(this.period, this.now);
  final StatisticsPeriod period;
  final DateTime now;
  final sources = <String, Task>{};
  final byProject = <String, List<Task>>{};
  final byCategory = <String, List<Task>>{};
  final projectDone = <String, int>{}, categoryDone = <String, int>{};
  final review = <String, Map<StatMetric, List<Task>>>{};
  final buckets = <StatisticsBucket>[];
  bool complete = true;
  bool activityComplete = true;
  DateTime? nextRefresh;
  final _rows = {for (final m in StatMetric.values) m: <Task>[]};
  List<Task> operator [](StatMetric m) => _rows[m]!;
  int? get percent => !complete || this[StatMetric.scheduled].isEmpty
      ? null
      : (this[StatMetric.done].length * 100 / this[StatMetric.scheduled].length)
            .round();
  bool get isEmpty => _rows.values.every((list) => list.isEmpty);
  static DateTime? dayOf(Task t) {
    final start = t.dueDate ?? t.endDate;
    if (start == null) return null;
    final end = t.endDate;
    return dateOnly(end == null || end.isBefore(start) ? start : end);
  }

  static int byDay(Task a, Task b) {
    final c = (dayOf(a) ?? DateTime(9999)).compareTo(
      dayOf(b) ?? DateTime(9999),
    );
    return c == 0 ? byKey(a, b) : c;
  }

  static int byKey(Task a, Task b) {
    final c = a.id.compareTo(b.id);
    return c == 0
        ? (a.occurrenceDate ?? '').compareTo(b.occurrenceDate ?? '')
        : c;
  }

  bool _known(DateTime? value) {
    if (value == null || value.millisecondsSinceEpoch <= 0) return false;
    if (!value.isAfter(now)) return true;
    if (nextRefresh == null || value.isBefore(nextRefresh!)) {
      nextRefresh = value;
    }
    return false;
  }

  /// Uses the supplied clock once, including for the week cutoff and overdue state.
  static TaskStatistics build(
    Iterable<Task> tasks, {
    required StatisticsPeriod period,
    required DateTime now,
    String? projectId,
    String? categoryId,
  }) {
    final r = TaskStatistics._(period, now.toLocal());
    final today = dateOnly(now);
    final past = !period.next.isAfter(today);
    final following = StatisticsPeriod(
      period.next,
      addCalendarDays(period.next, 7),
    );
    final seen = <(String, String?)>{};
    bool matches(Task t) =>
        (projectId == null || t.projectId == projectId) &&
        (categoryId == null || t.categoryId == categoryId);
    void activity(
      Task t,
      DateTime? instant,
      StatMetric metric,
      StatMetric unknown,
    ) {
      if (!r._known(instant)) {
        r[unknown].add(t);
      } else if (period.contains(instant)) {
        r[metric].add(t);
      }
    }

    void add(Task t) {
      if (!matches(t) ||
          t.status == TaskStatus.cancelled ||
          !seen.add((t.id, t.occurrenceDate))) {
        return;
      }
      final day = dayOf(t);
      if (day != null && period.contains(day)) {
        r[StatMetric.scheduled].add(t);
        r[t.completed
                ? StatMetric.done
                : day.isBefore(today)
                ? StatMetric.overdue
                : StatMetric.upcoming]
            .add(t);
        if (t.completed && t.occurrenceDate != null) {
          r[StatMetric.repeated].add(t);
        }
      }
      if (period.month) return;
      final overlaps =
          day != null &&
          !day.isBefore(period.start) &&
          (t.dueDate ?? day).isBefore(period.next);
      final follow = overlaps || period.contains(t.deadlineDate);
      final due = following.contains(t.deadlineDate);
      if (!follow && !due) return;
      if (t.completed &&
          !(past &&
              t.occurrenceDate == null &&
              r._known(t.completedAt) &&
              !t.completedAt!.isBefore(period.next))) {
        return;
      }
      if (past) {
        if (!r._known(t.createdAt)) {
          r[StatMetric.unknownReview].add(t);
          return;
        }
        if (!t.createdAt.isBefore(period.next)) return;
      }
      if (follow) r[StatMetric.follow].add(t);
      if (due) r[StatMetric.deadlines].add(t);
    }

    for (final task in tasks) {
      if (task.deleted || task.purged) continue;
      r.sources[task.id] = task;
      if (task.status != TaskStatus.cancelled && matches(task)) {
        activity(
          task,
          task.createdAt,
          StatMetric.created,
          StatMetric.unknownCreated,
        );
      }
      bool acceptsOverride(Map<String, dynamic> row) =>
          (projectId == null ||
              (row['projectId'] ?? task.projectId) == projectId) &&
          (categoryId == null ||
              (row['categoryId'] ?? task.categoryId) == categoryId);
      final baseMatches = matches(task);
      final instances = task.repeatConfig['instances'];
      if (!baseMatches &&
          !(instances is Map &&
              instances.values.whereType<Map<String, dynamic>>().any(
                acceptsOverride,
              ))) {
        continue;
      }
      if (task.hasUnsupportedRule) {
        r.complete = false;
        if (task.completed && !task.repeats && baseMatches) {
          r.activityComplete = false;
        }
        continue;
      }
      if (!task.repeats) {
        if (task.completed && matches(task)) {
          activity(
            task,
            task.completedAt,
            StatMetric.finished,
            StatMetric.unknownFinished,
          );
        }
        add(task);
        continue;
      }
      try {
        final result = ReviewOccurrences.collect(
          task,
          start: period.start,
          next: period.next,
          includeDeadlines: !period.month,
          includeBase: baseMatches,
          acceptsOverride: acceptsOverride,
        );
        if (!result.complete) r.complete = false;
        for (final occurrence in result.items) {
          add(occurrence);
        }
      } on TypeError {
        // Untrusted legacy override shapes may predate typed rule validation.
        r.complete = false;
      } on FormatException {
        r.complete = false;
      }
    }
    for (final m in StatMetric.values) {
      if (!r.complete &&
          !(r.activityComplete &&
              (m == StatMetric.finished || m == StatMetric.unknownFinished)) &&
          m != StatMetric.created &&
          m != StatMetric.unknownCreated) {
        r._rows[m] = const [];
        continue;
      }
      final rows = r[m];
      rows.sort((a, b) {
        final c = switch (m) {
          StatMetric.created => b.createdAt.compareTo(a.createdAt),
          StatMetric.finished => b.completedAt!.compareTo(a.completedAt!),
          StatMetric.deadlines => a.deadlineDate!.compareTo(b.deadlineDate!),
          StatMetric.follow => _earliest(a).compareTo(_earliest(b)),
          _ => byDay(a, b),
        };
        return c != 0 ? c : byKey(a, b);
      });
      r._rows[m] = List.unmodifiable(rows);
    }
    r._index(today);
    return r;
  }

  // The calendar has at most 31 dates. One pass over each sorted series
  // supplies the bar, its accessible label and exactly the same detail rows.
  void _index(DateTime today) {
    final days = <DateTime, StatisticsBucket>{};
    for (final span in period.buckets) {
      final bucket = StatisticsBucket(span);
      buckets.add(bucket);
      for (
        var d = span.start;
        d.isBefore(span.next);
        d = addCalendarDays(d, 1)
      ) {
        days[d] = bucket;
      }
    }
    for (final t in this[StatMetric.scheduled]) {
      final day = dayOf(t)!;
      final bucket = days[day]!;
      bucket.scheduled.add(t);
      final status = t.completed
          ? StatMetric.done
          : day.isBefore(today)
          ? StatMetric.overdue
          : StatMetric.upcoming;
      bucket.counts[status] = (bucket.counts[status] ?? 0) + 1;
      (byProject[t.projectId] ??= []).add(t);
      (byCategory[t.categoryId] ??= []).add(t);
      projectDone[t.projectId] =
          (projectDone[t.projectId] ?? 0) + (t.completed ? 1 : 0);
      categoryDone[t.categoryId] =
          (categoryDone[t.categoryId] ?? 0) + (t.completed ? 1 : 0);
    }
    for (final t in this[StatMetric.finished]) {
      final bucket = days[dateOnly(t.completedAt!)]!;
      bucket.finished.add(t);
      bucket.counts[StatMetric.finished] = bucket.finished.length;
    }
    if (!period.month) {
      for (final metric in [
        StatMetric.finished,
        StatMetric.repeated,
        StatMetric.follow,
        StatMetric.deadlines,
      ]) {
        for (final t in this[metric]) {
          ((review[t.projectId] ??= {})[metric] ??= []).add(t);
        }
      }
    }
  }

  static DateTime _earliest(Task t) {
    final start = t.dueDate ?? t.endDate;
    final end = t.deadlineDate;
    if (start == null) return end!;
    return end == null || start.isBefore(end) ? start : end;
  }
}
