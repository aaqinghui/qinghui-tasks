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
  // The plan date selects the saved document. An item may have been
  // scheduled for another day or moved again after it was added.
  for (final item in items) {
    final series = byId[item.taskId];
    if (series == null || series.deleted || series.purged) continue;
    Task? resolved;
    if (item.occurrenceDate == null) {
      resolved = series;
    } else {
      final occurrenceDate = parseIsoDate(item.occurrenceDate);
      if (occurrenceDate == null) continue;
      resolved = RecurrenceProjector.occurrenceAt(series, occurrenceDate);
      if (resolved == null || !resolved.isOpen) continue;
    }
    final key = '${resolved.id}:${resolved.occurrenceDate ?? ''}';
    if (seen.add(key)) result.add(resolved);
  }
  return result;
}
