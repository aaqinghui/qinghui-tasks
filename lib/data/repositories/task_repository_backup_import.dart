// Imports backup tasks transactionally using create-only semantics; extras stay separate from task rows.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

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
      final pendingParents = <Task>[];
      final importedTasks = <Task>[];
      for (final source in tasks) {
        if (findById(source.id) != null) {
          skipped++;
          continue;
        }
        ensureProjectMetadata(id: source.projectId, name: source.projectId);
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
          checklistItems: _cleanChecklist(source.checklistItems),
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
        _replaceRelations(task);
        if (task.completedOccurrences.isNotEmpty) {
          for (final date in task.completedOccurrences) {
            _db.execute(
              'INSERT OR REPLACE INTO task_occurrence_completions(task_id, occurrence_date, completed_at) VALUES (?, ?, ?)',
              [task.id, date, _clock().toUtc().millisecondsSinceEpoch],
            );
          }
        }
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
      for (final task in importedTasks) {
        final stored = findById(task.id);
        if (stored != null && !stored.deleted && !stored.purged) {
          _validateRelations(stored, allowArchivedProject: true);
          _enqueue(stored, operation: 'upsert', baseVersion: 0);
        }
      }
    });
    return BackupImportResult(imported: imported, skipped: skipped);
  }
}
