import '../models/organizer.dart';
import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';

List<Task> resolveDayPlanTasks({
  required List<DayPlanItem> items,
  required Iterable<Task> tasks,
  required DateTime date,
}) {
  final byId = {for (final task in tasks) task.id: task};
  final result = <Task>[];
  final seen = <String>{};
  final target = dateOnly(date);
  for (final item in items) {
    final series = byId[item.taskId];
    if (series == null || series.deleted || series.purged) continue;
    Task? resolved;
    if (item.occurrenceDate == null) {
      resolved = series;
    } else {
      final occurrenceDate = parseIsoDate(item.occurrenceDate);
      if (occurrenceDate == null) continue;
      final occurrences = RecurrenceProjector.projectRange(
        [series],
        start: occurrenceDate,
        end: occurrenceDate,
      );
      for (final occurrence in occurrences) {
        if (occurrence.occurrenceDate == item.occurrenceDate &&
            !occurrence.completed) {
          resolved = occurrence;
          break;
        }
      }
    }
    if (resolved == null) continue;
    if (item.occurrenceDate != null &&
        resolved.dueDate != null &&
        dateOnly(resolved.dueDate!) != target) {
      // A recurring instance retains its original instance date in the plan.
      // It is still a valid selected item for the target day.
    }
    final key = '${resolved.id}:${resolved.occurrenceDate ?? ''}';
    if (seen.add(key)) result.add(resolved);
  }
  return result;
}
