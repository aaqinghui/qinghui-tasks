// Pure task filtering shared by views, saved filters and agent queries.
// Date windows operate on effective occurrences. Unbounded views keep one
// row per series and do not expand recurring schedules.
import '../models/organizer.dart';
import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';
import 'task_day_logic.dart';

abstract final class TaskFilterProjector {
  static List<Task> project(
    Iterable<Task> tasks,
    TaskFilterCriteria criteria, {
    required DateTime today,
    Map<String, String> tagNames = const {},
    Map<String, String>? tagProjects,
    bool includeCancelled = false,
  }) {
    final day = dateOnly(today);
    // An exception can change the list, tags, priority or category. Testing
    // these on the parent first would discard a matching occurrence.
    final candidates = switch (criteria.dateScope) {
      TaskFilterDateScope.all => tasks,
      TaskFilterDateScope.noDate => tasks.where(
        (t) => t.dueDate == null && t.endDate == null,
      ),
      TaskFilterDateScope.today => RecurrenceProjector.projectRange(
        tasks,
        start: day,
        end: day,
        maxPerTask: 500,
      ),
      TaskFilterDateScope.next7Days => upcoming(tasks, day),
      TaskFilterDateScope.overdue => _overdue(tasks, day),
    };
    return [
      for (final task in candidates)
        if (_includeTask(task, criteria, includeCancelled) &&
            _matchesFields(
              task,
              criteria,
              tagNames: tagNames,
              tagProjects: tagProjects,
            ))
          task,
    ];
  }

  /// Inclusive last local date of the seven-day window starting today.
  static DateTime upcomingEnd(DateTime today) =>
      addCalendarDays(dateOnly(today), 6);

  /// Upcoming includes starts from today through the next six local dates.
  /// Each caller controls whether completed or cancelled rows are visible.
  static List<Task> upcoming(Iterable<Task> tasks, DateTime today) =>
      RecurrenceProjector.projectRange(
        tasks,
        start: today,
        end: upcomingEnd(today),
        maxPerTask: 64,
        occurrencesStartInRange: true,
      );

  static Iterable<Task> _overdue(Iterable<Task> tasks, DateTime today) sync* {
    // Only expansion needs a lookback limit. A dated one-off remains overdue
    // until closed, even if it started before the recurrence scan window.
    final start = addCalendarDays(today, -TaskDayLogic.overdueLookbackDays);
    final end = addCalendarDays(today, -1);
    for (final task in tasks) {
      if (!task.repeats) {
        if (TaskDayLogic.isOverdue(task, today)) yield task;
        continue;
      }
      // Saved filters list all matches. The Today page groups by series.
      for (final occurrence in RecurrenceProjector.projectRange(
        [task],
        start: start,
        end: end,
        maxPerTask: TaskDayLogic.overdueMaxInstances,
      )) {
        if (TaskDayLogic.isOverdue(occurrence, today)) yield occurrence;
      }
    }
  }

  static bool _matchesFields(
    Task task,
    TaskFilterCriteria criteria, {
    required Map<String, String> tagNames,
    required Map<String, String>? tagProjects,
  }) {
    if (criteria.projectId != TaskFilterCriteria.all &&
        task.projectId != criteria.projectId) {
      return false;
    }
    if (criteria.categoryId != TaskFilterCriteria.all &&
        task.categoryId != criteria.categoryId) {
      return false;
    }
    if (criteria.priority != TaskFilterCriteria.all &&
        task.priority.wireValue != criteria.priority) {
      return false;
    }
    if (criteria.tagId != TaskFilterCriteria.all) {
      // The projected instance, not the series, owns a legacy label.
      if (tagProjects != null &&
          tagProjects[criteria.tagId] != task.projectId) {
        return false;
      }
      final tagName = tagNames[criteria.tagId];
      final hasTag =
          task.labels.contains(criteria.tagId) ||
          (tagName != null &&
              task.labels.any(
                (label) => label.toLowerCase() == tagName.toLowerCase(),
              ));
      if (!hasTag) return false;
    }
    return true;
  }

  static bool _includeTask(
    Task task,
    TaskFilterCriteria criteria,
    bool includeCancelled,
  ) {
    if (task.deleted ||
        task.purged ||
        (!includeCancelled && task.status == TaskStatus.cancelled)) {
      return false;
    }
    if (task.completed && !criteria.includeCompleted) return false;
    return true;
  }
}
