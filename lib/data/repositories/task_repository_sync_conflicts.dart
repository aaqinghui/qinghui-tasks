// Resolves task, project and folder conflicts within the shared SQLite transaction.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskSyncConflicts on TaskRepository {
  List<SyncConflictRecord> _implListConflicts() {
    return _db
        .select(
          'SELECT * FROM sync_conflicts ORDER BY created_at DESC, id DESC',
        )
        .map(
          (row) => SyncConflictRecord(
            id: row['id'] as int,
            entityType: row['entity_type'] as String,
            entityId: row['entity_id'] as String,
            mutationId: row['mutation_id'] as String,
            serverJson: row['server_json'] as String,
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              row['created_at'] as int,
              isUtc: true,
            ),
          ),
        )
        .toList(growable: false);
  }

  // A failed HTTP transaction applied none of these deletes. Retrying only
  // one sibling would turn the guarded batch into independent deletions.
  bool _resolveImportGroup(Row conflict, {required bool keepLocal}) {
    if (conflict['entity_type'] != 'task') return false;
    final group = _db.select(
      'SELECT group_id FROM transfer_undo WHERE request=?',
      [conflict['mutation_id']],
    ).firstOrNull?['group_id'];
    if (group == null) return false;
    final members = _db.select(
      '''SELECT m.*,o.rowid AS seq FROM transfer_undo m JOIN sync_outbox o ON m.request=o.mutation_id
      WHERE m.group_id=? AND o.state IN ('pending','conflict') ORDER BY o.rowid DESC''',
      [group],
    );
    if (members.isEmpty) return false;
    final version =
        (jsonDecode(conflict['server_json'] as String) as Map)['version'];
    for (final m in members) {
      final id = m['entity'] as String;
      if (keepLocal) {
        // Only rebase the rejected member, keeping the group and delete guard.
        final next = _uuid.v4();
        _db.execute("UPDATE sync_outbox SET state='done' WHERE mutation_id=?", [
          m['request'],
        ]);
        _db.execute(
          "UPDATE sync_outbox SET mutation_id=?,state='pending',base_version=? WHERE mutation_id=?",
          [
            next,
            id == conflict['entity_id'] && version is int
                ? version
                : m['original_version'],
            m['request'],
          ],
        );
        _db.execute('UPDATE transfer_undo SET request=? WHERE request=?', [
          next,
          m['request'],
        ]);
      } else {
        _db.execute("UPDATE sync_outbox SET state='done' WHERE mutation_id=?", [
          m['request'],
        ]);
        _db.execute(
          'UPDATE tasks SET deleted_at=NULL,version=?,dirty=0 WHERE id=? AND purged_at IS NULL',
          [m['original_version'], id],
        );
        if (id == conflict['entity_id']) {
          final entity = Map<String, dynamic>.from(
            jsonDecode(conflict['server_json'] as String) as Map,
          );
          if (entity['id'] == id) _applyRemoteTask(entity);
        }
      }
      _db.execute(
        "DELETE FROM sync_conflicts WHERE entity_type='task' AND mutation_id=?",
        [m['request']],
      );
    }
    return true;
  }

  bool _undoInFlight(String id) => _db
      .select(
        '''SELECT 1 FROM transfer_undo m LEFT JOIN sync_outbox o ON o.mutation_id=m.request
    WHERE m.entity=? AND m.confirmed=0 AND (m.channel!='http' OR o.state!='done') LIMIT 1''',
        [id],
      )
      .isNotEmpty;

  void _implResolveConflictWithServer(int conflictId, bool folderSyncEnabled) {
    _database.transaction(() {
      final rows = _db.select('SELECT * FROM sync_conflicts WHERE id = ?', [
        conflictId,
      ]);
      if (rows.isEmpty) return;
      final row = rows.single;
      if (_resolveImportGroup(row, keepLocal: false)) return;
      final entityId = row['entity_id'] as String;
      if (row['entity_type'] == 'projectFolder') {
        _resolveFolder(row, local: false);
        return;
      }
      if (row['entity_type'] == 'project') {
        _resolveProject(row, local: false, placement: folderSyncEnabled);
        return;
      }
      if (row['entity_type'] == 'category' || row['entity_type'] == 'filter') {
        final entityType = row['entity_type'] as String;
        _db.execute(
          '''
          UPDATE metadata_outbox SET state = 'done'
          WHERE entity_type = ? AND entity_id = ?
            AND state IN ('pending', 'conflict')
          ''',
          [entityType, entityId],
        );
        _db.execute(
          'DELETE FROM sync_conflicts WHERE entity_type = ? AND entity_id = ?',
          [entityType, entityId],
        );
        if (entityType == 'category') {
          _db.execute('UPDATE categories SET dirty = 0 WHERE id = ?', [
            entityId,
          ]);
        } else {
          _db.execute('UPDATE saved_task_filters SET dirty = 0 WHERE id = ?', [
            entityId,
          ]);
        }
        final server = jsonDecode(row['server_json'] as String);
        if (server is Map) {
          final payload = Map<String, dynamic>.from(server);
          if (entityType == 'category') {
            _applyRemoteCategory(payload, deleted: payload['deleted'] == true);
          } else {
            _applyRemoteFilter(payload);
          }
        }
        return;
      }
      if (TaskRepository.organizerSyncKinds.contains(row['entity_type'])) {
        final kind = row['entity_type'] as String;
        _db.execute(
          "UPDATE organizer_outbox SET state = 'done' WHERE kind = ? AND document_id = ? AND state IN ('pending', 'conflict')",
          [kind, entityId],
        );
        _db.execute(
          'DELETE FROM sync_conflicts WHERE entity_type = ? AND entity_id = ?',
          [kind, entityId],
        );
        final server = jsonDecode(row['server_json'] as String);
        if (server is Map) {
          final data = server['data'];
          _db.execute(
            '''
            INSERT INTO organizer_documents(
              kind, id, data_json, version, updated_at, dirty, deleted
            ) VALUES (?, ?, ?, ?, ?, 0, ?)
            ON CONFLICT(kind, id) DO UPDATE SET
              data_json = excluded.data_json,
              version = excluded.version,
              updated_at = excluded.updated_at,
              dirty = 0,
              deleted = excluded.deleted
            ''',
            [
              kind,
              entityId,
              jsonEncode(data is Map ? data : <String, Object?>{}),
              server['version'] as int? ?? 1,
              server['modifiedAt'] as int? ??
                  _clock().toUtc().millisecondsSinceEpoch,
              data is Map && data['deleted'] == true ? 1 : 0,
            ],
          );
        }
        return;
      }
      chooseHistoryBranch('http', entityId, 'server');
      _discardPendingBranch(entityId, 'http-server');
      _db.execute(
        "UPDATE sync_outbox SET state = 'done' WHERE entity_id = ? AND state IN ('pending', 'conflict')",
        [entityId],
      );
      _db.execute(
        "DELETE FROM sync_conflicts WHERE entity_type = 'task' AND entity_id = ?",
        [entityId],
      );
      final server = jsonDecode(row['server_json'] as String);
      if (server is Map) {
        final entity = Map<String, dynamic>.from(server);
        entity['id'] = entity['id'] ?? entityId;
        _applyRemoteTask(entity);
      }
    });
  }

  void _implResolveConflictKeepingLocal(
    int conflictId,
    bool folderSyncEnabled,
  ) {
    _database.transaction(() {
      final rows = _db.select('SELECT * FROM sync_conflicts WHERE id = ?', [
        conflictId,
      ]);
      if (rows.isEmpty) return;
      final row = rows.single;
      if (_resolveImportGroup(row, keepLocal: true)) return;
      final entityId = row['entity_id'] as String;
      if (row['entity_type'] == 'projectFolder') {
        _resolveFolder(row, local: true);
        return;
      }
      if (row['entity_type'] == 'project') {
        _resolveProject(row, local: true, placement: folderSyncEnabled);
        return;
      }
      if (row['entity_type'] == 'category' || row['entity_type'] == 'filter') {
        final entityType = row['entity_type'] as String;
        final server = jsonDecode(row['server_json'] as String);
        final serverVersion = server is Map
            ? server['version'] as int? ?? 0
            : 0;
        final now = _clock().toUtc().millisecondsSinceEpoch;
        if (entityType == 'category') {
          final current = listCategories(
            includeDeleted: true,
          ).where((category) => category.id == entityId).firstOrNull;
          if (current == null) return;
          _db.execute(
            '''
            UPDATE metadata_outbox SET state = 'done'
            WHERE entity_type = 'category' AND entity_id = ?
              AND state IN ('pending', 'conflict')
            ''',
            [entityId],
          );
          _db.execute(
            'DELETE FROM sync_conflicts WHERE entity_type = ? AND entity_id = ?',
            [entityType, entityId],
          );
          final updated = current.copyWith(
            version: serverVersion + 1,
            updatedAt: now > current.updatedAt ? now : current.updatedAt + 1,
            dirty: true,
          );
          _db.execute(
            '''
            UPDATE categories
            SET version = ?, updated_at = ?, dirty = 1
            WHERE id = ?
            ''',
            [updated.version, updated.updatedAt, entityId],
          );
          _enqueueCategoryMutation(updated, deleted: updated.deleted);
          return;
        }
        final current = listSavedFilters(
          includeDeleted: true,
        ).where((filter) => filter.id == entityId).firstOrNull;
        if (current == null) return;
        _db.execute(
          '''
          UPDATE metadata_outbox SET state = 'done'
          WHERE entity_type = 'filter' AND entity_id = ?
            AND state IN ('pending', 'conflict')
          ''',
          [entityId],
        );
        _db.execute(
          'DELETE FROM sync_conflicts WHERE entity_type = ? AND entity_id = ?',
          [entityType, entityId],
        );
        final updated = current.copyWith(
          version: serverVersion + 1,
          updatedAt: now > current.updatedAt ? now : current.updatedAt + 1,
          dirty: true,
        );
        _db.execute(
          '''
          UPDATE saved_task_filters
          SET version = ?, updated_at = ?, dirty = 1
          WHERE id = ?
          ''',
          [updated.version, updated.updatedAt, entityId],
        );
        _enqueueFilterMutation(updated);
        return;
      }
      if (TaskRepository.organizerSyncKinds.contains(row['entity_type'])) {
        final kind = row['entity_type'] as String;
        final server = jsonDecode(row['server_json'] as String);
        final serverVersion = server is Map
            ? server['version'] as int? ?? 0
            : 0;
        final document = findOrganizerDocument(kind, entityId);
        if (document == null) return;
        _db.execute(
          "UPDATE organizer_outbox SET state = 'done' WHERE kind = ? AND document_id = ? AND state IN ('pending', 'conflict')",
          [kind, entityId],
        );
        _db.execute(
          'DELETE FROM sync_conflicts WHERE entity_type = ? AND entity_id = ?',
          [kind, entityId],
        );
        final now = _clock().toUtc();
        final mutationId = _uuid.v4();
        _db.execute(
          '''
          UPDATE organizer_documents
          SET version = ?, updated_at = ?, dirty = 1, deleted = ?
          WHERE kind = ? AND id = ?
          ''',
          [
            serverVersion + 1,
            now.millisecondsSinceEpoch,
            document.deleted ? 1 : 0,
            kind,
            entityId,
          ],
        );
        _db.execute(
          '''
          INSERT INTO organizer_outbox(
            mutation_id, kind, document_id, base_version, payload,
            created_at, state
          ) VALUES (?, ?, ?, ?, ?, ?, 'pending')
          ''',
          [
            mutationId,
            kind,
            entityId,
            serverVersion,
            jsonEncode(document.data),
            now.millisecondsSinceEpoch,
          ],
        );
        return;
      }
      final server = jsonDecode(row['server_json'] as String);
      final serverMap = server is Map
          ? Map<String, dynamic>.from(server)
          : const <String, dynamic>{};
      final serverVersion = serverMap['version'] is num
          ? (serverMap['version'] as num).toInt()
          : 0;
      final remoteDeleted =
          serverMap['deletedAt'] is String &&
          (serverMap['deletedAt'] as String).trim().isNotEmpty;
      final remotePurged =
          serverMap['purgedAt'] is String &&
          (serverMap['purgedAt'] as String).trim().isNotEmpty;
      final local = findById(entityId);
      if (local == null) return;
      if (!local.deleted && remotePurged) {
        throw const TaskValidationException('任务已在服务器彻底删除，无法恢复；请保留本地内容为新任务');
      }
      final baseline = row['local_version'] as int? ?? 0;
      if (serverVersion > baseline) {
        _db.execute(
          'INSERT OR IGNORE INTO history_http_boundaries(scope,task_id,base,through,decision) VALUES(?,?,?,?,?)',
          [_historyHttpScope(), entityId, baseline, serverVersion, _uuid.v4()],
        );
      }
      chooseHistoryBranch('http', entityId, 'local');
      _db.execute(
        "UPDATE sync_outbox SET state = 'done' WHERE entity_type = 'task' "
        "AND entity_id = ? AND state IN ('pending', 'conflict')",
        [entityId],
      );
      _db.execute(
        "DELETE FROM sync_conflicts WHERE entity_type = 'task' AND entity_id = ?",
        [entityId],
      );
      if (local.deleted && local.purgedAt != null && !remoteDeleted) {
        _db.execute('UPDATE tasks SET version = ?, dirty = 1 WHERE id = ?', [
          serverVersion + 2,
          entityId,
        ]);
        _enqueue(
          local.copyWith(purgedAt: null),
          operation: 'delete',
          baseVersion: serverVersion,
        );
        _enqueue(local, operation: 'delete', baseVersion: serverVersion + 1);
        return;
      }
      _db.execute('UPDATE tasks SET version = ?, dirty = 1 WHERE id = ?', [
        serverVersion,
        entityId,
      ]);
      final operation = local.deleted
          ? 'delete'
          : (remoteDeleted ? 'restore' : 'upsert');
      _saveTask(findById(entityId)!, operation: operation);
    });
  }
}
