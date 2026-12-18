import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';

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
  }) {
    final start = weekStartFor(weekStart);
    final end = addCalendarDays(start, 6);
    final nextStart = addCalendarDays(start, 7);
    final nextEnd = addCalendarDays(nextStart, 6);
    final active = tasks
        .where(
          (task) =>
              task.status != TaskStatus.cancelled &&
              !task.deleted &&
              !task.purged,
        )
        .toList(growable: false);
    final weekOccurrences = RecurrenceProjector.projectRange(
      active,
      start: start,
      end: end,
    );
    final nextOccurrences = RecurrenceProjector.projectRange(
      active,
      start: nextStart,
      end: nextEnd,
    );

    final completedByKey = <String, WeeklyReviewItem>{};
    for (final task in active) {
      final completedAt = task.completedAt;
      if (!task.completed ||
          completedAt == null ||
          completedAt.isBefore(start) ||
          !completedAt.isBefore(nextStart)) {
        continue;
      }
      final local = completedAt.toLocal();
      final key = _entryKey(task);
      completedByKey[key] = WeeklyReviewItem(
        task: task,
        detail: '完成于 ${local.month}月${local.day}日',
      );
    }
    for (final occurrence in weekOccurrences) {
      if (!occurrence.completed || occurrence.occurrenceDate == null) continue;
      final key = _entryKey(occurrence);
      completedByKey.putIfAbsent(
        key,
        () => WeeklyReviewItem(task: occurrence, detail: '已完成'),
      );
    }

    final unfinishedByKey = <String, WeeklyReviewItem>{};
    for (final occurrence in weekOccurrences) {
      if (!_unfinished(occurrence, nextStart)) continue;
      final detail = _unfinishedDetail(occurrence, nextStart);
      unfinishedByKey[_entryKey(occurrence)] = WeeklyReviewItem(
        task: occurrence,
        detail: detail,
      );
    }
    for (final task in active) {
      final deadline = task.deadlineDate == null
          ? null
          : dateOnly(task.deadlineDate!);
      if (deadline == null ||
          deadline.isBefore(start) ||
          deadline.isAfter(end)) {
        continue;
      }
      if (!_unfinished(task, nextStart)) continue;
      final key = _entryKey(task);
      unfinishedByKey.putIfAbsent(
        key,
        () => WeeklyReviewItem(
          task: task,
          detail: _unfinishedDetail(task, nextStart),
        ),
      );
    }

    final nextByKey = <String, WeeklyReviewItem>{};
    for (final task in active) {
      final deadline = task.deadlineDate == null
          ? null
          : dateOnly(task.deadlineDate!);
      if (deadline == null ||
          deadline.isBefore(nextStart) ||
          deadline.isAfter(nextEnd) ||
          !_unfinished(task, nextStart)) {
        continue;
      }
      nextByKey[_entryKey(task)] = WeeklyReviewItem(
        task: task,
        detail: '截止 ${_shortDate(deadline)}',
      );
    }
    for (final occurrence in nextOccurrences) {
      final deadline = occurrence.deadlineDate == null
          ? null
          : dateOnly(occurrence.deadlineDate!);
      if (deadline == null ||
          deadline.isBefore(nextStart) ||
          deadline.isAfter(nextEnd) ||
          !_unfinished(occurrence, nextStart)) {
        continue;
      }
      nextByKey.putIfAbsent(
        _entryKey(occurrence),
        () => WeeklyReviewItem(
          task: occurrence,
          detail: '截止 ${_shortDate(deadline)}',
        ),
      );
    }

    final completedByProject = <String, List<WeeklyReviewItem>>{};
    for (final item in completedByKey.values) {
      (completedByProject[item.task.projectId] ??= []).add(item);
    }
    final unfinishedByProject = <String, List<WeeklyReviewItem>>{};
    for (final item in unfinishedByKey.values) {
      (unfinishedByProject[item.task.projectId] ??= []).add(item);
    }
    final nextByProject = <String, List<WeeklyReviewItem>>{};
    for (final item in nextByKey.values) {
      (nextByProject[item.task.projectId] ??= []).add(item);
    }
    final projectIds =
        {
          ...completedByProject.keys,
          ...unfinishedByProject.keys,
          ...nextByProject.keys,
        }..removeWhere(
          (id) =>
              (completedByProject[id] ?? const []).isEmpty &&
              (unfinishedByProject[id] ?? const []).isEmpty &&
              (nextByProject[id] ?? const []).isEmpty,
        );

    int compareItems(WeeklyReviewItem left, WeeklyReviewItem right) {
      final leftDate =
          left.task.deadlineDate ?? left.task.dueDate ?? DateTime(9999);
      final rightDate =
          right.task.deadlineDate ?? right.task.dueDate ?? DateTime(9999);
      final date = leftDate.compareTo(rightDate);
      if (date != 0) return date;
      return left.task.title.compareTo(right.task.title);
    }

    final groups = projectIds
        .map((projectId) {
          final completed = [...?completedByProject[projectId]]
            ..sort((left, right) {
              final leftTime = left.task.completedAt ?? DateTime(0);
              final rightTime = right.task.completedAt ?? DateTime(0);
              return rightTime.compareTo(leftTime);
            });
          final unfinished = [...?unfinishedByProject[projectId]]
            ..sort(compareItems);
          final next = [...?nextByProject[projectId]]..sort(compareItems);
          return WeeklyReviewGroup(
            projectId: projectId,
            completed: completed,
            unfinished: unfinished,
            nextDeadlines: next,
          );
        })
        .where((group) => !group.isEmpty)
        .toList(growable: false);

    return WeeklyReviewPlan(weekStart: start, weekEnd: end, groups: groups);
  }

  static bool _unfinished(Task task, DateTime cutoff) {
    if (!task.completed) return true;
    final completedAt = task.completedAt;
    return completedAt != null && !completedAt.isBefore(cutoff);
  }

  static String _unfinishedDetail(Task task, DateTime cutoff) {
    if (task.completed && task.completedAt != null) {
      if (!task.completedAt!.isBefore(cutoff)) {
        final local = task.completedAt!.toLocal();
        return '随后完成于 ${local.month}月${local.day}日';
      }
    }
    if (task.deadlineDate != null) {
      return '截止 ${_shortDate(dateOnly(task.deadlineDate!))}';
    }
    return '';
  }

  static String _entryKey(Task task) {
    return '${task.id}:${task.occurrenceDate ?? ''}';
  }

  static String _shortDate(DateTime date) {
    return '${date.month}月${date.day}日';
  }
}
