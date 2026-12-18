import 'dart:convert';

import '../models/task.dart';
import 'local_date.dart';
import 'recurrence.dart';

class WidgetSnapshot {
  const WidgetSnapshot({
    required this.generatedAt,
    required this.expiresAt,
    required this.dateLabel,
    required this.tasks,
    required this.dataSpaceId,
    required this.writerGeneration,
  });

  final int generatedAt;
  final int expiresAt;
  final String dateLabel;
  final List<WidgetTaskSnapshot> tasks;
  final String dataSpaceId;
  final int writerGeneration;

  Map<String, Object?> toJson() => {
    'version': 1,
    'generatedAt': generatedAt,
    'expiresAt': expiresAt,
    'dateLabel': dateLabel,
    'tasks': tasks.map((task) => task.toJson()).toList(growable: false),
    'dataSpaceId': dataSpaceId,
    'writerGeneration': writerGeneration,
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
  static WidgetSnapshot build(
    Iterable<Task> tasks, {
    required DateTime now,
    required String dataSpaceId,
    required int writerGeneration,
  }) {
    final today = dateOnly(now);
    final projected = RecurrenceProjector.projectRange(
      tasks,
      start: addCalendarDays(today, -30),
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
      expiresAt: now
          .add(const Duration(hours: 36))
          .toUtc()
          .millisecondsSinceEpoch,
      dateLabel: '${now.month}月${now.day}日 周${weekdays[now.weekday - 1]}',
      dataSpaceId: dataSpaceId,
      writerGeneration: writerGeneration,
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
