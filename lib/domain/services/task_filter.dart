// Pure task filtering shared by views, saved filters and agent queries.
// Applies date scope, completion visibility, label/project/category matches
// and archived-project exclusion consistently across pages.
import '../models/organizer.dart';
import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';

abstract final class TaskFilterProjector {
  static List<Task> project(
    Iterable<Task> tasks,
    TaskFilterCriteria criteria, {
    required DateTime today,
    Map<String, String> tagNames = const {},
    bool includeCancelled = false,
  }) {
    final normalizedToday = dateOnly(today);
    final result = <Task>[];
    for (final task in tasks) {
      if (!_matchesFields(task, criteria, tagNames: tagNames)) continue;
      final scope = criteria.dateScope;
      if (scope == TaskFilterDateScope.all) {
        if (_includeTask(task, criteria, includeCancelled)) result.add(task);
        continue;
      }
      if (scope == TaskFilterDateScope.noDate) {
        if (task.dueDate == null &&
            task.endDate == null &&
            _includeTask(task, criteria, includeCancelled)) {
          result.add(task);
        }
        continue;
      }
      final range = switch (scope) {
        TaskFilterDateScope.today => (normalizedToday, normalizedToday),
        TaskFilterDateScope.next7Days => (
          normalizedToday,
          addCalendarDays(normalizedToday, 6),
        ),
        TaskFilterDateScope.overdue => (
          addCalendarDays(normalizedToday, -400),
          addCalendarDays(normalizedToday, -1),
        ),
        TaskFilterDateScope.all ||
        TaskFilterDateScope.noDate => (normalizedToday, normalizedToday),
      };
      if (!task.repeats) {
        final start = task.dueDate ?? task.endDate;
        if (start == null || !_includeTask(task, criteria, includeCancelled)) {
          continue;
        }
        final first = dateOnly(start);
        final rawEnd = task.endDate == null ? first : dateOnly(task.endDate!);
        final last = rawEnd.isBefore(first) ? first : rawEnd;
        if (!last.isBefore(range.$1) && !first.isAfter(range.$2)) {
          result.add(task);
        }
        continue;
      }
      final projected = RecurrenceProjector.projectRange(
        [task],
        start: range.$1,
        end: range.$2,
        maxPerTask: 500,
      );
      for (final occurrence in projected) {
        if (!_includeTask(occurrence, criteria, includeCancelled)) continue;
        if (scope == TaskFilterDateScope.overdue) {
          final due = occurrence.dueDate ?? occurrence.endDate;
          final end = occurrence.endDate ?? due;
          if (due == null ||
              end == null ||
              !dateOnly(end).isBefore(normalizedToday)) {
            continue;
          }
        }
        result.add(occurrence);
      }
    }
    return result;
  }

  static bool _matchesFields(
    Task task,
    TaskFilterCriteria criteria, {
    required Map<String, String> tagNames,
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
