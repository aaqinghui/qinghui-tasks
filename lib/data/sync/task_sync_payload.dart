// Pure serialization for task upserts and repeating-instance receipts.
// Keeps wire fields aligned with server/internal/httpapi/tasks.go;
// project-scoped tag names are resolved to stable server tag IDs here.
import 'dart:convert';

import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/tag_references.dart';

/// Builds the task JSON accepted by `/v1/sync/push`.
///
/// [tags] are the target project's metadata, including known tombstones.
/// Unknown label names are sent with an empty ID so the server can create a
/// matching project tag before task relations are rebuilt.
Map<String, Object?> taskSyncPayload(
  Task task, {
  required Iterable<TaskTag> tags,
}) {
  final byId = {for (final tag in tags) tag.id: tag};
  final localTags = {
    for (final tag in tags)
      if (!tag.deleted) tag.name.toLowerCase(): tag,
  };
  final tagIds = <String>[];
  final tagNames = <String>[];
  final tagSpecs = <Map<String, Object?>>[];
  for (final raw in task.labels) {
    final name = raw.trim();
    if (name.isEmpty) continue;
    if (byId[name]?.deleted == true) continue;
    final tag = byId[name] ?? localTags[name.toLowerCase()];
    if (tag == null && isTagReference(name)) {
      tagIds.add(name);
      continue;
    }
    if (tag != null) {
      tagIds.add(tag.id);
      tagNames.add(tag.name);
      tagSpecs.add({'id': tag.id, 'name': tag.name, 'color': tag.color});
    } else {
      tagNames.add(name);
      tagSpecs.add({'id': '', 'name': name, 'color': '#4D6EF5'});
    }
  }
  return {
    'id': task.id,
    'title': task.title,
    'note': task.note,
    'projectId': task.projectId,
    'categoryId': task.categoryId,
    'parentId': task.parentId,
    'status': task.status.wireValue,
    'completed': task.completed,
    'priority': task.priority.wireValue,
    'pinned': task.pinned,
    'dueDate': task.dueDate == null ? null : isoDate(task.dueDate!),
    'dueTime': task.dueTimeMinutes == null
        ? null
        : formatWallTime(task.dueTimeMinutes!),
    'endDate': task.endDate == null ? null : isoDate(task.endDate!),
    'endTime': task.endTimeMinutes == null
        ? null
        : formatWallTime(task.endTimeMinutes!),
    'deadlineDate': task.deadlineDate == null
        ? null
        : isoDate(task.deadlineDate!),
    'timezone': task.timezone,
    'allDay': task.allDay,
    'sortOrder': task.sortOrder,
    'sortOrderExplicit': true,
    'kanbanColumnId':
        task.status == TaskStatus.cancelled || task.kanbanColumnId.isEmpty
        ? null
        : task.kanbanColumnId,
    'kanbanStatus': task.status == TaskStatus.cancelled
        ? 'abandoned'
        : task.kanbanColumnId,
    'createdAt': task.createdAt.toUtc().toIso8601String(),
    'completedAt': task.completedAt?.toUtc().toIso8601String(),
    'tagIds': tagIds,
    'tagNames': tagNames,
    'tags': tagSpecs,
    'scheduleReminderEnabled': task.scheduleReminderEnabled,
    'reminderTimes': task.reminders
        .map((item) => formatWallTime(item.minuteOfDay))
        .toList(growable: false),
    'reminderAnchors': task.reminders
        .map((item) => item.anchor)
        .toList(growable: false),
    'repeat': taskRepeatPayload(task),
    'checklistItems': task.checklistItems
        .map(
          (item) => {
            'id': item.id,
            'title': item.title,
            'completed': item.completed,
            'sortOrder': item.sortOrder,
          },
        )
        .toList(growable: false),
    'url': task.url,
  };
}

/// Encodes repeat settings together with per-occurrence overrides.
Map<String, dynamic>? taskRepeatPayload(Task task) {
  if (!task.repeats) return null;
  final config = task.repeatConfig.isEmpty
      ? <String, dynamic>{}
      : Map<String, dynamic>.from(
          jsonDecode(jsonEncode(task.repeatConfig)) as Map,
        );
  config['enabled'] = true;
  config['type'] = task.repeatKind.wireValue;
  config['interval'] = task.repeatInterval;
  config['until'] = task.repeatUntil == null
      ? null
      : isoDate(task.repeatUntil!);
  final existing = config['instances'];
  final instances = existing is Map
      ? Map<String, dynamic>.from(jsonDecode(jsonEncode(existing)) as Map)
      : <String, dynamic>{};
  final keys = instances.keys.toList(growable: false);
  for (final date in keys) {
    final value = instances[date];
    if (value is! Map) continue;
    final entry = Map<String, dynamic>.from(value);
    if (entry['completed'] == true) {
      entry.remove('completed');
      entry.remove('completedTime');
    } else if (task.completed && entry['completed'] == false) {
      // Preserve an explicit per-instance reopen under a completed series.
    } else {
      entry.remove('completed');
      entry.remove('completedTime');
    }
    if (entry.isEmpty) {
      instances.remove(date);
    } else {
      instances[date] = entry;
    }
  }
  for (final date in task.completedOccurrences) {
    final current = instances[date];
    instances[date] = {
      if (current is Map) ...Map<String, dynamic>.from(current),
      'completed': true,
    };
  }
  config['instances'] = instances;
  return config;
}
