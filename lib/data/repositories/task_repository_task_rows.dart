// Maps task aggregates and their related rows between Dart and SQLite.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskTaskRows on TaskRepository {
  List<Object?> _taskParameters(Task task) {
    return [
      task.id,
      task.title,
      task.note,
      task.projectId,
      task.categoryId,
      task.parentId,
      task.status.wireValue,
      task.priority.wireValue,
      task.pinned ? 1 : 0,
      task.dueDate == null ? null : isoDate(task.dueDate!),
      task.dueTimeMinutes,
      task.endDate == null ? null : isoDate(task.endDate!),
      task.endTimeMinutes,
      task.timezone,
      task.sortOrder,
      task.createdAt.millisecondsSinceEpoch,
      task.updatedAt.millisecondsSinceEpoch,
      task.completedAt?.millisecondsSinceEpoch,
      task.deletedAt?.millisecondsSinceEpoch,
      task.purgedAt?.millisecondsSinceEpoch,
      task.version,
      task.dirty ? 1 : 0,
      task.url,
      task.repeatKind.wireValue,
      task.repeatInterval,
      task.repeatUntil == null ? null : isoDate(task.repeatUntil!),
      task.kanbanColumnId,
    ];
  }

  void _replaceRelations(Task task, {bool fresh = false}) {
    if (!fresh) {
      _db.execute('DELETE FROM checklist_items WHERE task_id = ?', [task.id]);
      _db.execute('DELETE FROM reminders WHERE task_id = ?', [task.id]);
      _db.execute('DELETE FROM task_tags WHERE task_id = ?', [task.id]);
    }
    for (var index = 0; index < task.checklistItems.length; index++) {
      final item = task.checklistItems[index];
      _db.execute(
        'INSERT INTO checklist_items(id, task_id, title, completed, sort_order) VALUES (?, ?, ?, ?, ?)',
        [
          item.id,
          task.id,
          item.title.trim(),
          item.completed ? 1 : 0,
          item.sortOrder == 0 ? index : item.sortOrder,
        ],
      );
    }
    for (final reminder in task.reminders) {
      _db.execute(
        'INSERT INTO reminders(id, task_id, minute_of_day, anchor) VALUES (?, ?, ?, ?)',
        [reminder.id, task.id, reminder.minuteOfDay, reminder.anchor],
      );
    }
    for (final label in task.labels) {
      _db.execute('INSERT INTO task_tags(task_id, tag_name) VALUES (?, ?)', [
        task.id,
        label,
      ]);
    }
    if (task.repeatConfig.isEmpty) {
      if (!fresh) {
        _db.execute('DELETE FROM task_repeat_configs WHERE task_id = ?', [
          task.id,
        ]);
      }
    } else {
      _db.execute(
        'INSERT OR REPLACE INTO task_repeat_configs(task_id, config_json) VALUES (?, ?)',
        [task.id, jsonEncode(task.repeatConfig)],
      );
    }
    if (task.deadlineDate == null && task.scheduleReminderEnabled) {
      if (!fresh) {
        _db.execute('DELETE FROM task_extras WHERE task_id = ?', [task.id]);
      }
    } else {
      _db.execute(
        'INSERT OR REPLACE INTO task_extras(task_id, deadline_date, schedule_reminder_enabled) VALUES (?, ?, ?)',
        [
          task.id,
          task.deadlineDate == null ? null : isoDate(task.deadlineDate!),
          task.scheduleReminderEnabled ? 1 : 0,
        ],
      );
    }
  }

  // Remote state only identifies completed days. A title-only update must
  // neither replace real local times nor manufacture a time for new rows.
  void _reconcileCompletedDays(Task task) {
    final previous = _db
        .select(
          'SELECT occurrence_date FROM task_occurrence_completions WHERE task_id=?',
          [task.id],
        )
        .map((row) => row['occurrence_date'] as String)
        .toSet();
    for (final date in previous.difference(task.completedOccurrences)) {
      _db.execute(
        'DELETE FROM task_occurrence_completions WHERE task_id=? AND occurrence_date=?',
        [task.id, date],
      );
    }
    for (final date in task.completedOccurrences.difference(previous)) {
      _db.execute(
        'INSERT INTO task_occurrence_completions(task_id,occurrence_date) VALUES (?,?)',
        [task.id, date],
      );
    }
  }

  List<Task> _withRelations(ResultSet rows) {
    if (rows.isEmpty) return const [];
    // Keep relation queries below the smallest supported SQLite bind limit.
    if (rows.length <= 900) return _readRelations(rows);
    return _database.transaction(
      () => [
        for (int i = 0; i < rows.length; i += 900)
          ..._readRelations(
            rows.sublist(i, i + 900 > rows.length ? rows.length : i + 900),
          ),
      ],
    );
  }

  List<Task> _readRelations(List<Row> rows) {
    final taskIds = rows.map((row) => row['id'] as String).toList();
    final marks = List.filled(taskIds.length, '?').join(',');
    final checklists = <String, List<TaskChecklistItem>>{};
    for (final row in _db.select(
      'SELECT * FROM checklist_items WHERE task_id IN ($marks) ORDER BY sort_order ASC, id ASC',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (checklists[taskId] ??= []).add(
        TaskChecklistItem(
          id: row['id'] as String,
          title: row['title'] as String,
          completed: (row['completed'] as int) == 1,
          sortOrder: row['sort_order'] as int,
        ),
      );
    }
    final reminders = <String, List<TaskReminder>>{};
    for (final row in _db.select(
      'SELECT * FROM reminders WHERE task_id IN ($marks) ORDER BY minute_of_day ASC, id ASC',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (reminders[taskId] ??= []).add(
        TaskReminder(
          id: row['id'] as String,
          minuteOfDay: row['minute_of_day'] as int,
          anchor: row['anchor'] as String,
        ),
      );
    }
    final labels = <String, List<String>>{};
    for (final row in _db.select(
      'SELECT * FROM task_tags WHERE task_id IN ($marks) ORDER BY tag_name ASC',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (labels[taskId] ??= []).add(row['tag_name'] as String);
    }
    final completions = <String, Set<String>>{};
    for (final row in _db.select(
      'SELECT task_id, occurrence_date FROM task_occurrence_completions WHERE task_id IN ($marks)',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (completions[taskId] ??= {}).add(row['occurrence_date'] as String);
    }
    final occurrenceRevisions = <String, Map<String, int>>{};
    for (final row in _db.select(
      'SELECT task_id, occurrence_date, revision FROM task_occurrence_revisions WHERE task_id IN ($marks)',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (occurrenceRevisions[taskId] ??= {})[row['occurrence_date'] as String] =
          row['revision'] as int;
    }
    final repeatConfigs = <String, Map<String, dynamic>>{};
    for (final row in _db.select(
      'SELECT task_id, config_json FROM task_repeat_configs WHERE task_id IN ($marks)',
      taskIds,
    )) {
      final id = row['task_id'] as String;
      // Mark invalid input in memory, never replace the original stored JSON.
      repeatConfigs[id] = const {'type': 'invalid'};
      try {
        final value = jsonDecode(row['config_json'] as String);
        if (value is Map) repeatConfigs[id] = Map<String, dynamic>.from(value);
      } on FormatException {
        continue;
      }
    }
    final muted = <String>{};
    final deadlines = <String, DateTime?>{};
    for (final row in _db.select(
      'SELECT task_id, deadline_date, schedule_reminder_enabled FROM task_extras WHERE task_id IN ($marks)',
      taskIds,
    )) {
      if (row['schedule_reminder_enabled'] == 0) {
        muted.add(row['task_id'] as String);
      }
      deadlines[row['task_id'] as String] = parseIsoDate(
        row['deadline_date'] as String?,
      );
    }
    return rows
        .map(
          (row) => _taskFromRow(
            row,
            checklistItems: checklists[row['id']] ?? const [],
            reminders: reminders[row['id']] ?? const [],
            labels: labels[row['id']] ?? const [],
            completedOccurrences: completions[row['id']] ?? const {},
            occurrenceRevisions: occurrenceRevisions[row['id']] ?? const {},
            repeatConfig: repeatConfigs[row['id']] ?? const {},
            scheduleReminderEnabled: !muted.contains(row['id']),
            deadlineDate: deadlines[row['id']],
          ),
        )
        .toList(growable: false);
  }

  Task _taskFromRow(
    Row row, {
    required List<TaskChecklistItem> checklistItems,
    required List<TaskReminder> reminders,
    required List<String> labels,
    required Set<String> completedOccurrences,
    required Map<String, int> occurrenceRevisions,
    required Map<String, dynamic> repeatConfig,
    required DateTime? deadlineDate,
    required bool scheduleReminderEnabled,
  }) {
    DateTime? utcMillis(Object? value) => value == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(value as int, isUtc: true);
    return Task(
      id: row['id'] as String,
      title: row['title'] as String,
      note: row['note'] as String,
      projectId: row['project_id'] as String,
      categoryId: row['category_id'] as String,
      parentId: row['parent_id'] as String?,
      status: TaskStatus.fromWire(row['status'] as String?),
      priority: TaskPriority.fromWire(row['priority'] as String?),
      pinned: (row['pinned'] as int) == 1,
      dueDate: parseIsoDate(row['due_date'] as String?),
      dueTimeMinutes: row['due_time'] as int?,
      endDate: parseIsoDate(row['end_date'] as String?),
      endTimeMinutes: row['end_time'] as int?,
      timezone: row['timezone'] as String,
      sortOrder: row['sort_order'] as int,
      kanbanColumnId: row['kanban_column_id'] as String? ?? '',
      repeatKind: TaskRepeatKind.fromWire(row['repeat_kind'] as String?),
      repeatInterval: row['repeat_interval'] as int? ?? 1,
      repeatUntil: parseIsoDate(row['repeat_until'] as String?),
      repeatConfig:
          TaskRepeatKind.values.any((v) => v.wireValue == row['repeat_kind'])
          ? repeatConfig
          : {...repeatConfig, 'type': row['repeat_kind']},
      completedOccurrences: completedOccurrences,
      occurrenceRevisions: occurrenceRevisions,
      deadlineDate: deadlineDate,
      scheduleReminderEnabled: scheduleReminderEnabled,
      createdAt: utcMillis(row['created_at'])!,
      updatedAt: utcMillis(row['updated_at'])!,
      completedAt: utcMillis(row['completed_at']),
      deletedAt: utcMillis(row['deleted_at']),
      purgedAt: utcMillis(row['purged_at']),
      version: row['version'] as int,
      dirty: (row['dirty'] as int) == 1,
      labels: labels,
      checklistItems: checklistItems,
      reminders: reminders,
      url: row['url'] as String? ?? '',
    );
  }

  Set<String> _changedOccurrenceDates(Task? previous, Task next) {
    final changed = <String>{};
    final oldCompleted = previous?.completedOccurrences ?? const <String>{};
    final allDates = {...oldCompleted, ...next.completedOccurrences};
    for (final date in allDates) {
      if (oldCompleted.contains(date) !=
          next.completedOccurrences.contains(date)) {
        changed.add(date);
      }
    }
    Map<String, Object?> overrideMap(Task? task) {
      final raw = task?.repeatConfig['instances'];
      if (raw is! Map) return const {};
      return {
        for (final entry in raw.entries)
          if (entry.value is Map)
            entry.key.toString(): Map<String, dynamic>.from(entry.value as Map)
              ..remove('completed'),
      };
    }

    final oldOverrides = overrideMap(previous);
    final newOverrides = overrideMap(next);
    final keys = {...oldOverrides.keys, ...newOverrides.keys};
    for (final date in keys) {
      if (jsonEncode(oldOverrides[date]) != jsonEncode(newOverrides[date])) {
        changed.add(date);
      }
    }
    return changed;
  }

  void _bumpOccurrenceRevision(String taskId, String occurrenceDate) {
    _db.execute(
      '''
      INSERT INTO task_occurrence_revisions(task_id, occurrence_date, revision)
      VALUES (?, ?, 1)
      ON CONFLICT(task_id, occurrence_date) DO UPDATE SET
        revision = revision + 1
      ''',
      [taskId, occurrenceDate],
    );
  }

  List<String> _cleanLabels(List<String> values) {
    final seen = <String>{};
    return values
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty && seen.add(value.toLowerCase()))
        .take(32)
        .toList(growable: false);
  }

  List<TaskChecklistItem> _cleanChecklist(List<TaskChecklistItem> values) {
    final seen = <String>{};
    return values
        .where((item) => item.title.trim().isNotEmpty && seen.add(item.id))
        .map((item) => item.copyWith(title: item.title.trim()))
        .take(200)
        .toList(growable: false);
  }
}
