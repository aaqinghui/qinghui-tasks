import 'dart:convert';

import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';

class WidgetSnapshot {
  const WidgetSnapshot({
    required this.generatedAt,
    required this.dateLabel,
    required this.tasks,
  });

  final int generatedAt;
  final String dateLabel;
  final List<WidgetTaskSnapshot> tasks;

  Map<String, Object?> toJson() => {
    'version': 1,
    'generatedAt': generatedAt,
    'dateLabel': dateLabel,
    'tasks': tasks.map((task) => task.toJson()).toList(growable: false),
  };

  String encode() => jsonEncode(toJson());
}

class WidgetTaskSnapshot {
  const WidgetTaskSnapshot({
    required this.taskId,
    required this.title,
    required this.version,
    required this.completed,
    required this.timeLabel,
  });

  final String taskId;
  final String title;
  final int version;
  final bool completed;
  final String timeLabel;

  Map<String, Object> toJson() => {
    'taskId': taskId,
    'title': title,
    'version': version,
    'completed': completed,
    'timeLabel': timeLabel,
  };
}

abstract final class WidgetSnapshotPlanner {
  static WidgetSnapshot build(Iterable<Task> tasks, {required DateTime now}) {
    final today = dateOnly(now);
    final projected = RecurrenceProjector.projectRange(
      tasks,
      start: today.subtract(const Duration(days: 30)),
      end: today,
    );
    final nonRepeating = projected.where(
      (task) => task.isOpen && task.occurrenceDate == null,
    );
    final latestOccurrence = <String, Task>{};
    for (final task in projected) {
      if (!task.isOpen || task.occurrenceDate == null) continue;
      final previous = latestOccurrence[task.id];
      if (previous == null || task.dueDate!.isAfter(previous.dueDate!)) {
        latestOccurrence[task.id] = task;
      }
    }
    final candidates = [...nonRepeating, ...latestOccurrence.values].where((
      task,
    ) {
      if (task.dueDate == null) return false;
      return !dateOnly(task.dueDate!).isAfter(today);
    }).toList();
    candidates.sort((left, right) {
      final leftDate = dateOnly(left.dueDate!);
      final rightDate = dateOnly(right.dueDate!);
      final date = leftDate.compareTo(rightDate);
      if (date != 0) return date;
      final time = (left.dueTimeMinutes ?? 1440).compareTo(
        right.dueTimeMinutes ?? 1440,
      );
      if (time != 0) return time;
      return left.id.compareTo(right.id);
    });
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    return WidgetSnapshot(
      generatedAt: now.toUtc().millisecondsSinceEpoch,
      dateLabel: '${now.month}月${now.day}日 周${weekdays[now.weekday - 1]}',
      tasks: candidates
          .take(4)
          .map((task) {
            final due = dateOnly(task.dueDate!);
            final time = task.dueTimeMinutes == null
                ? ''
                : ' ${formatWallTime(task.dueTimeMinutes!)}';
            final label = due.isBefore(today)
                ? '逾期'
                : task.dueTimeMinutes == null
                ? '全天'
                : formatWallTime(task.dueTimeMinutes!);
            return WidgetTaskSnapshot(
              taskId: task.id,
              title: task.title,
              version: task.version,
              completed: false,
              timeLabel: due.isBefore(today) ? '$label$time' : label,
            );
          })
          .toList(growable: false),
    );
  }
}
