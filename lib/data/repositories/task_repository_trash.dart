// Task lifecycle commands preserve tombstone and undo guards.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

// The authority ledger and history must release the same task at the
// same instant, including on the first automatic sync after the snackbar.
const _purgeUndoWindow = Duration(seconds: 5);

extension _TaskTrash on TaskRepository {
  Task _implMoveToTrash(String id) {
    final task = _requireTask(id);
    return _saveTask(
      task.copyWith(
        deletedAt: _clock().toUtc(),
        purgedAt: null,
        updatedAt: _clock().toUtc(),
      ),
      operation: 'delete',
    );
  }

  Task _implRestoreFromTrash(String id, {String? projectId}) {
    final task = _requireTask(id);
    if (task.purgedAt != null) {
      throw const TaskValidationException('已彻底删除的任务无法恢复');
    }
    final destination = projectId ?? task.projectId;
    final project = listProjects(
      includeArchived: true,
    ).where((item) => item.id == destination).firstOrNull;
    if (project == null || project.archived) {
      throw const TaskValidationException('无法恢复到该清单，请选择仍可用的清单。');
    }
    // Version 1 is reserved for imported/local-only rows. A deleted row that
    // already advanced past version 1 was either synced or has delete outbox
    // history, so the server expects restore rather than an upsert on a tombstone.
    final serverKnowsTombstone =
        task.version > 1 ||
        _db.select(
          "SELECT 1 FROM sync_outbox WHERE entity_type = 'task' "
          "AND entity_id = ? AND operation = 'delete' LIMIT 1",
          [task.id],
        ).isNotEmpty;
    return _saveTask(
      task.copyWith(
        projectId: destination,
        deletedAt: null,
        purgedAt: null,
        updatedAt: _clock().toUtc(),
      ),
      operation: serverKnowsTombstone ? 'restore' : 'upsert',
    );
  }

  Task _implPurgeFromTrash(String id) {
    if (_undoInFlight(id)) {
      throw const TaskValidationException('撤销导入仍待核对，暂不能彻底删除');
    }
    final task = _requireTask(id);
    // This API has no undo token. Only purgeTasksFromTrash returns the
    // guarded rows used by the interactive trash snackbar.
    return _database.transaction(() {
      final saved = _saveTask(
        task.copyWith(purgedAt: _clock().toUtc(), updatedAt: _clock().toUtc()),
        operation: 'delete',
      );
      ledger.put('purge', id, 'final');
      _purgeHistory(id);
      _sweepHistoryBlobs();
      return saved;
    });
  }

  List<Task> _implPurgeTasksFromTrash(Iterable<String> ids) {
    final unique = <String>[];
    for (final id in ids) {
      if (id.isNotEmpty && !unique.contains(id)) unique.add(id);
    }
    if (unique.isEmpty) return const [];
    return _database.transaction(() {
      final purged = <Task>[];
      for (final id in unique) {
        if (_undoInFlight(id)) continue;
        final task = findById(id);
        if (task == null || task.purgedAt != null || task.deletedAt == null) {
          continue;
        }
        final now = _clock().toUtc();
        purged.add(
          _saveTask(
            task.copyWith(purgedAt: now, updatedAt: now),
            operation: 'delete',
          ),
        );
      }
      for (final task in purged) {
        final row = _db.select(
          "SELECT mutation_id FROM sync_outbox WHERE entity_id=? AND operation='delete' ORDER BY rowid DESC LIMIT 1",
          [task.id],
        ).single;
        ledger.put(
          'undo',
          task.id,
          jsonEncode({
            'until': task.purgedAt!
                .add(_purgeUndoWindow)
                .millisecondsSinceEpoch,
            'version': task.version,
            'request': row['mutation_id'],
          }),
        );
      }
      return purged;
    });
  }

  void _implRestorePurgedTasks(List<Task> rows) {
    if (rows.isEmpty) return;
    _database.transaction(() {
      final held = heldPurges;
      for (final row in rows.reversed) {
        if (!held.contains(row.id)) continue;
        final current = findById(row.id);
        if (current == null ||
            current.purgedAt == null ||
            row.purgedAt == null ||
            current.purgedAt != row.purgedAt ||
            current.deletedAt != row.deletedAt) {
          continue;
        }
        final raw = ledger.get('undo', row.id);
        if (raw == null) continue;
        final Json guard = jsonDecode(raw);
        if (guard['version'] != current.version ||
            guard['until'] < _clock().millisecondsSinceEpoch ||
            ledger.get('purge', row.id) == 'final') {
          continue;
        }
        // Only an unattempted request may be collapsed to a soft deletion.
        _db.execute(
          """UPDATE sync_outbox SET payload=? WHERE mutation_id=? AND entity_id=? AND state='pending'
         AND NOT EXISTS(SELECT 1 FROM sync_attempt WHERE request_id=?)""",
          [
            jsonEncode({'deletedAt': current.deletedAt?.toIso8601String()}),
            guard['request'],
            row.id,
            guard['request'],
          ],
        );
        if (_db.updatedRows != 1) continue;
        ledger.put('undo', row.id, null);
        _saveTask(
          current.copyWith(purgedAt: null, updatedAt: _clock().toUtc()),
          operation: 'delete',
        );
      }
    });
  }

  int _implPurgeExpiredTrash(int retentionDays, {DateTime? now}) {
    if (retentionDays <= 0) return 0;
    final cutoff = (now ?? _clock()).toUtc().subtract(
      Duration(days: retentionDays),
    );
    final expired = listTrash()
        .where(
          (task) =>
              !_undoInFlight(task.id) &&
              task.deletedAt != null &&
              task.deletedAt!.toUtc().isBefore(cutoff),
        )
        .toList(growable: false);
    _database.transaction(() {
      final purged = purgeTasksFromTrash(expired.map((task) => task.id));
      for (final task in purged) {
        _purgeHistory(task.id);
      }
      if (purged.isNotEmpty) _sweepHistoryBlobs();
    });
    return expired.length;
  }
}
