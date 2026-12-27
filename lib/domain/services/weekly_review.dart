import '../models/task.dart';
import 'local_date.dart';
import 'task_statistics.dart';

class WeeklyReviewItem {
  const WeeklyReviewItem({required this.task, this.detail = ''});

  final Task task;
  final String detail;
}

class WeeklyReviewGroup {
  const WeeklyReviewGroup({
    required this.projectId,
    required this.completed,
    required this.unfinished,
    required this.nextDeadlines,
  });

  final String projectId;
  final List<WeeklyReviewItem> completed;
  final List<WeeklyReviewItem> unfinished;
  final List<WeeklyReviewItem> nextDeadlines;

  bool get isEmpty =>
      completed.isEmpty && unfinished.isEmpty && nextDeadlines.isEmpty;
}

class WeeklyReviewPlan {
  const WeeklyReviewPlan({
    required this.weekStart,
    required this.weekEnd,
    required this.groups,
  });

  final DateTime weekStart;
  final DateTime weekEnd;
  final List<WeeklyReviewGroup> groups;

  bool get isEmpty => groups.isEmpty;
}

abstract final class WeeklyReviewProjector {
  static DateTime weekStartFor(DateTime date) {
    final normalized = dateOnly(date);
    return addCalendarDays(normalized, -(normalized.weekday - 1));
  }

  static WeeklyReviewPlan build(
    Iterable<Task> tasks, {
    required DateTime weekStart,
    DateTime? now,
  }) {
    return fromStatistics(
      TaskStatistics.build(
        tasks,
        period: StatisticsPeriod.at(weekStart),
        now: now ?? DateTime.now(),
      ),
    );
  }

  static WeeklyReviewPlan fromStatistics(TaskStatistics data) {
    final groups = <String, WeeklyReviewGroup>{};
    WeeklyReviewGroup group(Task t) => groups.putIfAbsent(
      t.projectId,
      () => WeeklyReviewGroup(
        projectId: t.projectId,
        completed: [],
        unfinished: [],
        nextDeadlines: [],
      ),
    );
    for (final t in data[StatMetric.finished]) {
      group(t).completed.add(
        WeeklyReviewItem(
          task: t,
          detail: '完成于 ${_shortDate(t.completedAt!.toLocal())}',
        ),
      );
    }
    for (final t in data[StatMetric.repeated]) {
      group(t).completed.add(WeeklyReviewItem(task: t, detail: '已完成'));
    }
    for (final t in data[StatMetric.follow]) {
      group(t).unfinished.add(
        WeeklyReviewItem(
          task: t,
          detail: t.completed
              ? '随后完成于 ${_shortDate(t.completedAt!.toLocal())}'
              : t.deadlineDate == null
              ? ''
              : '截止 ${_shortDate(t.deadlineDate!)}',
        ),
      );
    }
    for (final t in data[StatMetric.deadlines]) {
      group(t).nextDeadlines.add(
        WeeklyReviewItem(task: t, detail: '截止 ${_shortDate(t.deadlineDate!)}'),
      );
    }
    return WeeklyReviewPlan(
      weekStart: data.period.start,
      weekEnd: data.period.last,
      groups: groups.values.toList(growable: false),
    );
  }

  static String _shortDate(DateTime date) {
    return '${date.month}月${date.day}日';
  }
}
