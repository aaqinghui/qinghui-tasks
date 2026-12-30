// Imports backup tasks transactionally using create-only semantics; extras stay separate from task rows.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

/// Portable, opt-in calendar contents never include device choices or consent.
extension CalendarBackupRows on TaskRepository {
  List<Map<String, dynamic>> selectedCalendars(Set<String> ids) {
    if (ids.isEmpty) return [];
    final rows = _db.select(
      'SELECT id,name,color,visibility,content FROM file_calendars WHERE dataset=? AND deleted=0',
      [ledger.lease.dataset],
    );
    return [
      for (final r in rows)
        if (ids.contains(r['id'])) Map<String, dynamic>.from(r),
    ];
  }

  /// Ignore an existing identity, including tombstones, on additive restore.
  bool appendCalendar(Map<String, dynamic> row) {
    _db.execute(
      'INSERT OR IGNORE INTO file_calendars(dataset,id,name,color,visibility,content,version) VALUES(?,?,?,?,?,?,1)',
      [
        ledger.lease.dataset,
        row['id'],
        row['name'],
        row['color'],
        row['visibility'],
        row['content'],
      ],
    );
    return _db.updatedRows == 1;
  }
}

extension _TaskBackupImport on TaskRepository {
  Map<String, Object?> _implReadBackupExtras() {
    final result = <String, Object?>{};
    for (final row in _db.select('SELECT key, value_json FROM backup_extras')) {
      try {
        result[row['key'] as String] = jsonDecode(row['value_json'] as String);
      } on FormatException {
        // Ignore an unreadable optional legacy collection on export.
      }
    }
    return result;
  }

  void _implSaveBackupExtras(Map<String, Object?> extras) {
    if (extras.isEmpty) return;
    _database.transaction(() {
      for (final entry in extras.entries) {
        _db.execute(
          'INSERT OR REPLACE INTO backup_extras(key, value_json) VALUES (?, ?)',
          [entry.key, jsonEncode(entry.value)],
        );
      }
    });
  }

  BackupImportResult _implImportTasks(List<Task> tasks) {
    var imported = 0;
    var skipped = 0;
    _database.transaction(() {
      // Snapshot primary keys, not all text and relationships. No other
      // writer can add a conflicting row within this transaction.
      final existingIds = {
        for (final row in _db.select('SELECT id FROM tasks'))
          row['id'] as String,
      };
      // The native assistant only guaranteed uniqueness within a list.
      // Remap collisions before recording the task AND its outgoing mutation.
      final occupied = {
        for (final row in _db.select('SELECT id FROM checklist_items'))
          row['id'] as String,
      };
      TaskChecklistItem claim(String taskId, TaskChecklistItem item) {
        if (occupied.add(item.id)) return item;
        var attempt = 0;
        String id;
        do {
          final key = jsonEncode([taskId, item.id, attempt++]);
          id =
              'step_${sha256.convert(utf8.encode(key)).toString().substring(0, 32)}';
        } while (!occupied.add(id));
        return TaskChecklistItem(
          id: id,
          title: item.title,
          completed: item.completed,
          sortOrder: item.sortOrder,
        );
      }

      final projects = <String>{};
      final pendingParents = <Task>[];
      final importedTasks = <Task>[];
      for (final source in tasks) {
        if (existingIds.contains(source.id)) {
          skipped++;
          continue;
        }
        if (projects.add(source.projectId)) {
          ensureProjectMetadata(id: source.projectId, name: source.projectId);
        }
        final task = Task(
          id: source.id,
          title: source.title.trim(),
          note: source.note,
          projectId: source.projectId,
          categoryId: source.categoryId,
          parentId: source.parentId,
          priority: source.priority,
          pinned: source.pinned,
          dueDate: source.dueDate,
          dueTimeMinutes: source.dueTimeMinutes,
          endDate: source.endDate,
          endTimeMinutes: source.endTimeMinutes,
          deadlineDate: source.deadlineDate,
          timezone: source.timezone,
          sortOrder: source.sortOrder,
          kanbanColumnId: source.kanbanColumnId,
          repeatKind: source.repeatKind,
          repeatInterval: source.repeatInterval,
          repeatUntil: source.repeatUntil,
          repeatConfig: source.repeatConfig,
          completedOccurrences: source.completedOccurrences,
          createdAt: source.createdAt,
          updatedAt: source.updatedAt,
          completedAt: source.completedAt,
          status: source.status,
          deletedAt: source.deletedAt,
          purgedAt: source.purgedAt,
          version: 1,
          dirty: true,
          labels: _cleanLabels(source.labels),
          checklistItems: [
            for (final item in _cleanChecklist(source.checklistItems))
              claim(source.id, item),
          ],
          scheduleReminderEnabled: source.scheduleReminderEnabled,
          reminders: source.reminders,
          url: source.url,
        );
        if (task.title.isEmpty) {
          skipped++;
          continue;
        }
        _db.execute(
          '''
          INSERT INTO tasks(
            id, title, note, project_id, category_id, parent_id, status, priority,
            pinned, due_date, due_time, end_date, end_time, timezone, sort_order,
            created_at, updated_at, completed_at, deleted_at, purged_at,
            version, dirty, url, repeat_kind, repeat_interval, repeat_until,
            kanban_column_id
          ) VALUES (?, ?, ?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 1, ?, ?, ?, ?, ?)
          ''',
          _taskParameters(task).sublist(0, 5) +
              [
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
                task.url,
                task.repeatKind.wireValue,
                task.repeatInterval,
                task.repeatUntil == null ? null : isoDate(task.repeatUntil!),
                task.kanbanColumnId,
              ],
        );
        existingIds.add(task.id);
        _replaceRelations(task, fresh: true);
        if (task.completedOccurrences.isNotEmpty) _reconcileCompletedDays(task);
        importedTasks.add(task);
        if (source.parentId != null) pendingParents.add(source);
        imported++;
      }
      for (final source in pendingParents) {
        final parent = findById(source.parentId!);
        if (parent == null || parent.deleted || parent.purged) {
          _db.execute('UPDATE tasks SET parent_id = NULL WHERE id = ?', [
            source.id,
          ]);
          continue;
        }
        _db.execute('UPDATE tasks SET parent_id = ? WHERE id = ?', [
          source.parentId,
          source.id,
        ]);
      }
      final tagsByProject = <String, List<TaskTag>>{};
      for (final tag in listTags(includeDeleted: true)) {
        (tagsByProject[tag.projectId] ??= []).add(tag);
      }
      for (final task in importedTasks) {
        // Parent keys may have been detached. Other fields already reflect
        // the exact normalized values inserted above.
        final stored = task.parentId == null ? task : findById(task.id);
        if (stored != null && !stored.deleted && !stored.purged) {
          _validateRelations(stored, allowArchivedProject: true);
          _enqueue(
            stored,
            operation: 'upsert',
            baseVersion: 0,
            knownTags: tagsByProject[stored.projectId] ?? const [],
          );
        }
      }
    });
    return BackupImportResult(imported: imported, skipped: skipped);
  }
}
