part of 'task_repository.dart';

const _scheduleOverrideFields = [
  'date',
  'time',
  'dueTime',
  'endDate',
  'endTime',
];

/// Undo snapshot for a single scheduled task or repeating occurrence.
class TaskScheduleUndo {
  const TaskScheduleUndo({
    required this.taskId,
    this.occurrenceDate,
    this.dueDate,
    this.dueTimeMinutes,
    this.endDate,
    this.endTimeMinutes,
    this.hadDateOverride = false,
    this.originalDateOverride,
    this.hadEndDateOverride = false,
    this.originalEndDateOverride,
    this.originalOccurrenceOverride,
    this.afterOrganizationSignature = '',
    this.afterTask,
  });

  final String taskId;
  final String? occurrenceDate;
  final DateTime? dueDate;
  final int? dueTimeMinutes;
  final DateTime? endDate;
  final int? endTimeMinutes;
  final bool hadDateOverride;
  final Object? originalDateOverride;
  final bool hadEndDateOverride;
  final Object? originalEndDateOverride;
  final Map<String, Object?>? originalOccurrenceOverride;
  final String afterOrganizationSignature;
  final Task? afterTask;
}

extension TaskRepositoryScheduling on TaskRepository {
  /// Schedules one task or repeating occurrence into a wall-clock interval.
  ///
  /// The returned undo token is guarded by the post-write organization
  /// signature so a later edit or sync cannot be silently rolled back.
  ({Task task, TaskScheduleUndo undo})? scheduleTaskInterval({
    required String taskId,
    Task? expected,
    String? occurrenceDate,
    required DateTime start,
    required int durationMinutes,
  }) {
    if (durationMinutes < 1 || durationMinutes > 100000) {
      throw const TaskValidationException('排期时长无效');
    }
    final startWall = DateTime.utc(
      start.year,
      start.month,
      start.day,
      start.hour,
      start.minute,
    );
    final endWall = startWall.add(Duration(minutes: durationMinutes));
    final startDate = DateTime(start.year, start.month, start.day);
    final endDate = DateTime(endWall.year, endWall.month, endWall.day);
    final startMinutes = start.hour * 60 + start.minute;
    final endMinutes = endWall.hour * 60 + endWall.minute;
    return _database.transaction(() {
      final current = findById(taskId);
      if (current == null || current.deleted || current.purged) return null;
      if (expected != null &&
          (expected.id != taskId ||
              !_sameTaskRevision(current, expected, occurrenceDate))) {
        return null;
      }
      if (occurrenceDate != null && occurrenceDate.isNotEmpty) {
        if (!current.repeats) return null;
        final originalDate = parseIsoDate(occurrenceDate);
        if (originalDate == null ||
            RecurrenceProjector.occurrenceAt(current, originalDate) == null) {
          return null;
        }
        final original = _scheduleOverrideSnapshot(
          _occurrenceOverride(current, occurrenceDate),
        );
        final updated = setOccurrenceOverride(taskId, occurrenceDate, {
          'date': isoDate(startDate),
          'time': formatWallTime(startMinutes),
          'endDate': isoDate(endDate),
          'endTime': formatWallTime(endMinutes),
        });
        return (
          task: updated,
          undo: TaskScheduleUndo(
            taskId: taskId,
            occurrenceDate: occurrenceDate,
            originalOccurrenceOverride: original,
            afterTask: expected == null ? null : updated,
            afterOrganizationSignature: _organizationSignature(updated),
          ),
        );
      }
      final before = current;
      final updated = _saveTask(
        current.copyWith(
          dueDate: startDate,
          dueTimeMinutes: startMinutes,
          endDate: endDate,
          endTimeMinutes: endMinutes,
          updatedAt: _clock().toUtc(),
        ),
      );
      return (
        task: updated,
        undo: TaskScheduleUndo(
          taskId: taskId,
          dueDate: before.dueDate,
          dueTimeMinutes: before.dueTimeMinutes,
          endDate: before.endDate,
          endTimeMinutes: before.endTimeMinutes,
          afterTask: expected == null ? null : updated,
          afterOrganizationSignature: _organizationSignature(updated),
        ),
      );
    });
  }
}

Map<String, Object?> _scheduleOverrideSnapshot(Map<String, dynamic> raw) {
  return {
    for (final key in _scheduleOverrideFields)
      if (raw.containsKey(key)) key: raw[key],
  };
}

String _organizationSignature(Task task) {
  final labels = [...task.labels]..sort();
  final completedOccurrences = [...task.completedOccurrences]..sort();
  final revisionKeys = task.occurrenceRevisions.keys.toList()..sort();
  return _canonicalJsonValue({
    'dueDate': task.dueDate == null ? null : isoDate(task.dueDate!),
    'dueTime': task.dueTimeMinutes,
    'endDate': task.endDate == null ? null : isoDate(task.endDate!),
    'endTime': task.endTimeMinutes,
    'projectId': task.projectId,
    'labels': labels,
    'kanbanColumnId': task.kanbanColumnId,
    'repeatConfig': task.repeatConfig,
    'sortOrder': task.sortOrder,
    'parentId': task.parentId,
    'pinned': task.pinned,
    'completed': task.completed,
    'completedOccurrences': completedOccurrences,
    'occurrenceRevisions': {
      for (final key in revisionKeys) key: task.occurrenceRevisions[key],
    },
  });
}

String _canonicalJsonValue(Object? value) {
  if (value == null || value is num || value is bool || value is String) {
    return jsonEncode(value);
  }
  if (value is List) {
    return '[${value.map(_canonicalJsonValue).join(',')}]';
  }
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return '{${keys.map((key) => '${jsonEncode(key)}:${_canonicalJsonValue(value[key])}').join(',')}}';
  }
  return jsonEncode(value.toString());
}
