// Pure calendar scheduling math shared by the timeline picker, conflict
// checks and drag/drop. Window values are local wall-clock DateTime fields;
// duration arithmetic is done on a UTC mirror so DST never changes the span.
import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';

/// Wall-clock interval on the calendar timeline.
class CalendarScheduleWindow {
  const CalendarScheduleWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  int get durationMinutes => end.difference(start).inMinutes;

  bool overlaps(CalendarScheduleWindow other) =>
      start.isBefore(other.end) && other.start.isBefore(end);

  String get label {
    final startText =
        '${isoDate(start)} ${formatWallTime(start.hour * 60 + start.minute)}';
    final endClock = formatWallTime(end.hour * 60 + end.minute);
    final endLabel = isoDate(end) == isoDate(start)
        ? endClock
        : '${isoDate(end)} $endClock';
    return '$startText–$endLabel';
  }
}

/// One conflicting event reported by a schedule proposal.
class CalendarScheduleConflict {
  const CalendarScheduleConflict({required this.task, required this.window});

  final Task task;
  final CalendarScheduleWindow window;
}

/// Returns the current timed window for [task], or `null` for all-day tasks.
CalendarScheduleWindow? taskScheduleWindow(Task task) {
  final startDate = task.dueDate ?? task.endDate;
  final startMinutes = task.dueTimeMinutes;
  if (startDate == null || startMinutes == null) return null;
  final start = _wallMoment(dateOnly(startDate), startMinutes);
  final endDate = dateOnly(task.endDate ?? startDate);
  final spanDays = calendarDayDifference(startDate, endDate).clamp(0, 100000);
  var endMinutes =
      startMinutes +
      spanDays * 24 * 60 +
      (task.endTimeMinutes == null ? 30 : 0);
  if (task.endTimeMinutes != null) {
    final sameOrEarlier = spanDays == 0 && task.endTimeMinutes! <= startMinutes;
    endMinutes = sameOrEarlier
        ? startMinutes + 30
        : spanDays * 24 * 60 + task.endTimeMinutes!;
  }
  if (endMinutes <= startMinutes) endMinutes = startMinutes + 30;
  return CalendarScheduleWindow(
    start: start,
    end: _addWallMinutes(start, endMinutes - startMinutes),
  );
}

/// Default duration when opening the schedule picker for [task].
int defaultCalendarScheduleMinutes(Task task) =>
    taskScheduleWindow(task)?.durationMinutes ?? 30;

/// Builds a proposed window from a wall-clock [start] and [durationMinutes].
CalendarScheduleWindow proposedCalendarSchedule(
  DateTime start, {
  int? durationMinutes,
}) {
  final minutes = durationMinutes ?? 30;
  if (minutes < 1 || minutes > 100000) {
    throw ArgumentError.value(minutes, 'durationMinutes', '排期时长无效');
  }
  final wallStart = DateTime(
    start.year,
    start.month,
    start.day,
    start.hour,
    start.minute,
  );
  return CalendarScheduleWindow(
    start: wallStart,
    end: _addWallMinutes(wallStart, minutes),
  );
}

/// Finds active timed tasks or occurrences overlapping [proposed].
///
/// The target task/id is excluded as Android does for whole-series moves.
List<CalendarScheduleConflict> findCalendarScheduleConflicts({
  required Iterable<Task> tasks,
  required Task target,
  required CalendarScheduleWindow proposed,
}) {
  final rangeStart = dateOnly(proposed.start);
  final lastDay = _addWallMinutes(proposed.end, -1);
  final rangeEnd = DateTime(lastDay.year, lastDay.month, lastDay.day);
  final projected = RecurrenceProjector.projectRange(
    tasks,
    start: rangeStart,
    end: rangeEnd,
    maxPerTask: 1000,
  );
  final seen = <String>{};
  final conflicts = <CalendarScheduleConflict>[];
  for (final task in projected) {
    if (task.id == target.id ||
        task.deleted ||
        task.purged ||
        task.completed ||
        task.status == TaskStatus.cancelled) {
      continue;
    }
    final window = taskScheduleWindow(task);
    if (window == null || !window.overlaps(proposed)) continue;
    if (seen.add(task.id)) {
      conflicts.add(CalendarScheduleConflict(task: task, window: window));
    }
  }
  conflicts.sort(
    (left, right) => left.window.start.compareTo(right.window.start),
  );
  return conflicts;
}

/// Active open tasks without a clock time, in the order provided by the store.
List<Task> unscheduledCalendarTasks({
  required Iterable<Task> tasks,
  required Set<String> activeProjectIds,
}) {
  final seen = <String>{};
  return [
    for (final task in tasks)
      if (!task.deleted &&
          !task.purged &&
          !task.completed &&
          task.status != TaskStatus.cancelled &&
          activeProjectIds.contains(task.projectId) &&
          task.dueTimeMinutes == null &&
          seen.add(task.id))
        task,
  ];
}

/// Converts a pointer Y offset inside the timeline grid to a snap-aligned
/// minute-of-day value. The result never exceeds 23:45 so it stays on the day.
int snappedTimelineDropMinutes({
  required double localY,
  required double hourHeight,
  required int firstHour,
  required int totalHours,
}) {
  if (hourHeight <= 0 || totalHours <= 0) return firstHour * 60;
  final raw = (localY / hourHeight * 60).floor().clamp(0, totalHours * 60 - 1);
  final snapped = (raw ~/ 15) * 15;
  return (firstHour * 60 + snapped).clamp(0, 23 * 60 + 45);
}

DateTime _wallMoment(DateTime date, int minutesOfDay) {
  return DateTime(
    date.year,
    date.month,
    date.day,
    minutesOfDay ~/ 60,
    minutesOfDay % 60,
  );
}

DateTime _addWallMinutes(DateTime start, int minutes) {
  final shifted = DateTime.utc(
    start.year,
    start.month,
    start.day,
    start.hour,
    start.minute,
  ).add(Duration(minutes: minutes));
  return DateTime(
    shifted.year,
    shifted.month,
    shifted.day,
    shifted.hour,
    shifted.minute,
  );
}
