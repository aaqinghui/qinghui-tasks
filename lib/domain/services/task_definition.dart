import 'dart:convert';

import '../models/task.dart';
import 'local_date.dart';

String taskDefinitionKey(Task task) {
  if (task.definitionBaseKey != null) return task.definitionBaseKey!;
  final config = Map<String, dynamic>.from(task.repeatConfig)
    ..remove('instances');
  final reminders = [...task.reminders]
    ..sort((left, right) {
      final minute = left.minuteOfDay.compareTo(right.minuteOfDay);
      return minute != 0 ? minute : left.anchor.compareTo(right.anchor);
    });
  final canonical = _canonical({
    'title': task.title,
    'note': task.note,
    'projectId': task.projectId,
    'categoryId': task.categoryId,
    'parentId': task.parentId,
    'status': task.status.wireValue,
    'priority': task.priority.wireValue,
    'pinned': task.pinned,
    'dueDate': task.dueDate == null ? null : isoDate(task.dueDate!),
    'dueTime': task.dueTimeMinutes,
    'endDate': task.endDate == null ? null : isoDate(task.endDate!),
    'endTime': task.endTimeMinutes,
    'deadlineDate': task.deadlineDate == null
        ? null
        : isoDate(task.deadlineDate!),
    'timezone': task.timezone,
    'repeatKind': task.repeatKind.wireValue,
    'repeatInterval': task.repeatInterval,
    'repeatUntil': task.repeatUntil == null ? null : isoDate(task.repeatUntil!),
    'repeatConfig': config,
    'url': task.url,
    'labels': task.labels,
    'checklist': [
      for (final item in task.checklistItems)
        {
          'id': item.id,
          'title': item.title,
          'completed': item.completed,
          'sortOrder': item.sortOrder,
        },
    ],
    if (!task.scheduleReminderEnabled) 'scheduleReminderEnabled': false,
    'reminders': [
      for (final reminder in reminders)
        {'minuteOfDay': reminder.minuteOfDay, 'anchor': reminder.anchor},
    ],
  });
  final bytes = utf8.encode(jsonEncode(canonical));
  var hash = 0x811c9dc5;
  for (final byte in bytes) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

String taskOccurrenceKey(Task task) {
  return taskOccurrenceKeyFor(task, task.occurrenceDate);
}

String taskOccurrenceKeyFor(Task task, String? occurrenceDate) {
  if (occurrenceDate == null) return taskDefinitionKey(task);
  final instances = task.repeatConfig['instances'];
  Object? override;
  if (instances is Map && instances[occurrenceDate] is Map) {
    final overrideMap = Map<String, dynamic>.from(
      instances[occurrenceDate] as Map,
    )..remove('completed');
    if (overrideMap.isNotEmpty) override = _canonical(overrideMap);
  }
  final raw = jsonEncode(
    _canonical({
      'definition': taskDefinitionKey(task),
      'override': override,
      'revision': task.occurrenceRevisions[occurrenceDate] ?? 0,
    }),
  );
  return _hash(raw);
}

String _hash(String raw) {
  final bytes = utf8.encode(raw);
  var hash = 0x811c9dc5;
  for (final byte in bytes) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

Object? _canonical(Object? value) {
  if (value is Map) {
    final entries = [
      for (final entry in value.entries)
        MapEntry(entry.key.toString(), _canonical(entry.value)),
    ]..sort((left, right) => left.key.compareTo(right.key));
    return {for (final entry in entries) entry.key: entry.value};
  }
  if (value is Iterable) {
    return value.map(_canonical).toList(growable: false);
  }
  return value;
}
