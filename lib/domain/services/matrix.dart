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
  if (task.deleted || task.purged) return null;
  if (!task.repeats) return task.isOpen ? task : null;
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

  if (!task.isOpen) {
    // A closed series can contribute only explicit exceptions. Scanning
    // ordinary dates here would walk the entire future horizon on each edit.
    final instances = task.repeatConfig['instances'];
    if (instances is! Map) return null;
    final oldest = addCalendarDays(
      reference,
      -QhControlPolicy.filterOverdueLookbackDays,
    );
    Task? latest;
    Task? next;
    for (final entry in instances.entries) {
      final change = entry.value;
      if (change is! Map || entry.key is! String) continue;
      if (task.completed && change['completed'] != false) continue;
      final original = parseIsoDate(entry.key as String);
      if (original == null) continue;
      final item = RecurrenceProjector.occurrenceAt(task, original);
      if (item == null || !item.isOpen) continue;
      final day = item.dueDate!;
      if (day.isAfter(reference)) {
        if (next == null || scheduleOrder(item, next) < 0) next = item;
      } else if (!day.isBefore(oldest) &&
          (latest == null || scheduleOrder(item, latest) > 0)) {
        latest = item;
      }
    }
    return latest ?? next;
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

String matrixScheduleDateKey(Task task) {
  final date = task.dueDate ?? task.endDate;
  return date == null ? '' : isoDate(date);
}

int matrixScheduleTimeKey(Task task) {
  final minutes = task.dueTimeMinutes ?? task.endTimeMinutes;
  return minutes ?? -1;
}

/// Matches Android taskListComparator(Date) for matrix buckets: pinned/root
/// metadata first, then dueDate ?? endDate and dueTime ?? endTime.
int compareMatrixTasks(
  Task left,
  Task right, {
  Map<String, Task> roots = const {},
}) {
  Task rootOf(Task task) {
    final parentId = task.parentId;
    if (parentId == null || parentId.isEmpty) return task;
    return roots[parentId] ?? task;
  }

  final leftRoot = rootOf(left);
  final rightRoot = rootOf(right);
  final completed = (left.completed ? 1 : 0).compareTo(right.completed ? 1 : 0);
  if (completed != 0) return completed;
  final leftPinned = left.pinned;
  final rightPinned = right.pinned;
  if (leftPinned != rightPinned) return leftPinned ? -1 : 1;

  int scheduleOrder(Task first, Task second) {
    final date = matrixScheduleDateKey(
      first,
    ).compareTo(matrixScheduleDateKey(second));
    if (date != 0) return date;
    return matrixScheduleTimeKey(
      first,
    ).compareTo(matrixScheduleTimeKey(second));
  }

  final rootSchedule = scheduleOrder(leftRoot, rightRoot);
  if (rootSchedule != 0) return rootSchedule;
  final rootId = leftRoot.id.compareTo(rightRoot.id);
  if (rootId != 0) return rootId;
  final parentOrder = (left.parentId == null || left.parentId!.isEmpty ? 0 : 1)
      .compareTo(right.parentId == null || right.parentId!.isEmpty ? 0 : 1);
  if (parentOrder != 0) return parentOrder;
  return scheduleOrder(left, right);
}
