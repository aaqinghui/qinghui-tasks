// Matrix quadrant classification and display-occurrence selection.
// The latest completed/abandoned occurrence suppresses older missed instances;
// far-future next instances are scanned using the shared matrix horizon.
import '../models/task.dart';
import 'generated/qh_control_policy.dart';
import 'local_date.dart';
import 'recurrence.dart';

enum MatrixQuadrant {
  importantUrgent,
  importantNotUrgent,
  notImportantUrgent,
  notImportantNotUrgent,
}

MatrixQuadrant matrixQuadrant(Task task, DateTime today) {
  final important =
      task.priority == TaskPriority.high ||
      task.priority == TaskPriority.medium;
  final rawDue = task.dueDate ?? task.endDate;
  final due = rawDue == null ? null : dateOnly(rawDue);
  final urgent =
      due != null && !due.isAfter(addCalendarDays(dateOnly(today), 3));
  return switch ((important, urgent)) {
    (true, true) => MatrixQuadrant.importantUrgent,
    (true, false) => MatrixQuadrant.importantNotUrgent,
    (false, true) => MatrixQuadrant.notImportantUrgent,
    _ => MatrixQuadrant.notImportantNotUrgent,
  };
}

Task? matrixDisplayTask(Task task, DateTime today) {
  final reference = dateOnly(today);
  if (task.deleted ||
      task.purged ||
      task.completed ||
      task.status != TaskStatus.open) {
    return null;
  }
  if (!task.repeats) return task;
  final rawAnchor = task.dueDate;
  if (rawAnchor == null) return null;
  final anchor = dateOnly(rawAnchor);

  int scheduleOrder(Task left, Task right) {
    final date = (left.dueDate ?? left.endDate ?? DateTime(9999)).compareTo(
      right.dueDate ?? right.endDate ?? DateTime(9999),
    );
    if (date != 0) return date;
    final time = (left.dueTimeMinutes ?? 1440).compareTo(
      right.dueTimeMinutes ?? 1440,
    );
    return time != 0 ? time : left.id.compareTo(right.id);
  }

  bool tracked(Task item) =>
      !item.deleted &&
      !item.purged &&
      (item.dueDate != null || item.endDate != null);

  final previous = RecurrenceProjector.projectRange(
    [task],
    start: addCalendarDays(
      reference,
      -QhControlPolicy.filterOverdueLookbackDays,
    ),
    end: reference,
    maxPerTask: 5000,
  ).where(tracked).toList()..sort(scheduleOrder);
  final latest = previous.lastOrNull;
  if (latest != null && latest.isOpen) return latest;

  final anchorInFuture = anchor.isAfter(reference);
  final futureStart = anchorInFuture ? anchor : addCalendarDays(reference, 1);
  final horizonEnd = addCalendarDays(
    anchorInFuture ? anchor : reference,
    QhControlPolicy.repeatMatrixNextMaxScannedDays,
  );
  if (futureStart.isAfter(horizonEnd)) return null;
  final future =
      RecurrenceProjector.projectRange(
          [task],
          start: futureStart,
          end: horizonEnd,
          maxPerTask: 5000,
          matrixNextAfter: reference,
        ).where((item) {
          if (!tracked(item) || !item.isOpen || item.dueDate == null) {
            return false;
          }
          return dateOnly(item.dueDate!).isAfter(reference);
        }).toList()
        ..sort(scheduleOrder);
  return future.firstOrNull;
}
