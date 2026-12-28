// Reads and updates the task, project and organizer outboxes plus sync cursor state.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskSyncOutbox on TaskRepository {
  List<Map<String, Object?>> _implPendingMutations() {
    return _db
        .select('''
          SELECT o.* FROM sync_outbox o
          WHERE o.state = 'pending'
            AND NOT EXISTS (
              SELECT 1 FROM transfer_undo u JOIN sync_outbox prior ON prior.mutation_id=u.request
              WHERE u.entity=o.entity_id AND prior.state!='done' AND prior.rowid<o.rowid
            )
            AND NOT EXISTS (
              SELECT 1 FROM transfer_undo u JOIN transfer_undo m ON m.group_id=u.group_id
              JOIN sync_outbox peer ON peer.mutation_id=m.request
              WHERE u.request=o.mutation_id AND (peer.state='conflict' OR EXISTS(
                SELECT 1 FROM sync_conflicts f WHERE f.entity_type='task' AND f.entity_id=m.entity))
            )
            AND NOT EXISTS (
              SELECT 1 FROM sync_conflicts c
              WHERE c.entity_type = 'task' AND c.entity_id = o.entity_id
            )
          ORDER BY o.created_at ASC, o.rowid ASC
          ''')
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  List<Map<String, Object?>> _implPendingProjectMutations() {
    return _db
        .select('''
          SELECT o.* FROM project_outbox o
          WHERE o.state = 'pending'
            AND NOT EXISTS (
              SELECT 1 FROM sync_conflicts c
              WHERE c.entity_type = 'project' AND c.entity_id = o.project_id
            )
          ORDER BY o.created_at ASC, o.rowid ASC
          ''')
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  List<Map<String, Object?>> _implPendingOrganizerMutations() {
    return _db
        .select('''
          SELECT o.* FROM organizer_outbox o
          WHERE o.state = 'pending' AND o.kind!='projectFolder'
            AND NOT EXISTS (
              SELECT 1 FROM sync_conflicts c
              WHERE c.entity_type = o.kind AND c.entity_id = o.document_id
            )
          ORDER BY o.created_at ASC, o.rowid ASC
          ''')
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  ({bool pending, int? conflictId, String serverJson})
  _implBoardColumnsSyncStatus(String projectId) {
    final pending = _db.select(
      "SELECT 1 FROM organizer_outbox WHERE kind = 'boardColumns' "
      "AND document_id = ? AND state IN ('pending', 'conflict') LIMIT 1",
      [projectId],
    ).isNotEmpty;
    final conflicts = _db.select(
      "SELECT id, server_json FROM sync_conflicts WHERE entity_type = "
      "'boardColumns' AND entity_id = ? ORDER BY created_at DESC, id DESC LIMIT 1",
      [projectId],
    );
    return (
      pending: pending,
      conflictId: conflicts.isEmpty ? null : conflicts.single['id'] as int,
      serverJson: conflicts.isEmpty
          ? ''
          : conflicts.single['server_json'] as String,
    );
  }

  List<MetadataOutboxRow> _implPendingMetadataMutations({String? entityType}) {
    final rows = _db.select(
      entityType == null
          ? '''
            SELECT o.* FROM metadata_outbox o
            WHERE o.state = 'pending'
              AND NOT EXISTS (
                SELECT 1 FROM sync_conflicts c
                WHERE c.entity_type = o.entity_type
                  AND c.entity_id = o.entity_id
              )
            ORDER BY o.created_at ASC, o.rowid ASC
            '''
          : '''
            SELECT o.* FROM metadata_outbox o
            WHERE o.state = 'pending'
              AND o.entity_type = ?
              AND NOT EXISTS (
                SELECT 1 FROM sync_conflicts c
                WHERE c.entity_type = o.entity_type
                  AND c.entity_id = o.entity_id
              )
            ORDER BY o.created_at ASC, o.rowid ASC
            ''',
      entityType == null ? const [] : [entityType],
    );
    final result = <MetadataOutboxRow>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row['payload'] as String);
        if (decoded is! Map) continue;
        result.add(
          MetadataOutboxRow(
            mutationId: row['mutation_id'] as String,
            entityType: row['entity_type'] as String,
            entityId: row['entity_id'] as String,
            operation: row['operation'] as String,
            baseVersion: row['base_version'] as int,
            payload: Map<String, dynamic>.from(decoded),
            createdAt: row['created_at'] as int,
          ),
        );
      } on FormatException {
        continue;
      }
    }
    return result;
  }

  void _implMarkMetadataMutationsDone(Iterable<String> mutationIds) {
    final ids = mutationIds.toList(growable: false);
    if (ids.isEmpty) return;
    _database.transaction(() {
      for (final id in ids) {
        final rows = _db.select(
          'SELECT entity_type, entity_id FROM metadata_outbox WHERE mutation_id = ?',
          [id],
        );
        _db.execute(
          "UPDATE metadata_outbox SET state = 'done' WHERE mutation_id = ?",
          [id],
        );
        if (rows.isEmpty) continue;
        final entityType = rows.single['entity_type'] as String;
        final entityId = rows.single['entity_id'] as String;
        final pending = _db.select(
          "SELECT 1 FROM metadata_outbox WHERE entity_type = ? AND entity_id = ? "
          "AND state IN ('pending', 'conflict') LIMIT 1",
          [entityType, entityId],
        ).isNotEmpty;
        if (pending) continue;
        if (entityType == 'category') {
          _db.execute('UPDATE categories SET dirty = 0 WHERE id = ?', [
            entityId,
          ]);
        } else if (entityType == 'filter') {
          _db.execute('UPDATE saved_task_filters SET dirty = 0 WHERE id = ?', [
            entityId,
          ]);
        }
      }
    });
  }

  void _implMarkMetadataConflict(String mutationId, Object? serverEntity) {
    _database.transaction(() {
      final rows = _db.select(
        'SELECT entity_type, entity_id, base_version FROM metadata_outbox WHERE mutation_id = ?',
        [mutationId],
      );
      if (rows.isEmpty) return;
      final row = rows.single;
      final entityType = row['entity_type'] as String;
      final entityId = row['entity_id'] as String;
      _db.execute(
        '''
        UPDATE metadata_outbox
        SET state = 'conflict',
            attempt_count = attempt_count + CASE WHEN mutation_id = ? THEN 1 ELSE 0 END
        WHERE entity_type = ? AND entity_id = ?
          AND state IN ('pending', 'conflict')
        ''',
        [mutationId, entityType, entityId],
      );
      _db.execute(
        'DELETE FROM sync_conflicts WHERE entity_type = ? AND entity_id = ?',
        [entityType, entityId],
      );
      _db.execute(
        '''
        INSERT INTO sync_conflicts(
          entity_type, entity_id, mutation_id, local_version, server_json, created_at
        ) VALUES (?, ?, ?, ?, ?, ?)
        ''',
        [
          entityType,
          entityId,
          mutationId,
          row['base_version'],
          jsonEncode(serverEntity ?? const <String, Object?>{}),
          _clock().toUtc().millisecondsSinceEpoch,
        ],
      );
    });
  }

  void _implMarkOrganizerMutationsDone(Iterable<String> mutationIds) {
    _database.transaction(() {
      for (final id in mutationIds) {
        final rows = _db.select(
          'SELECT kind, document_id FROM organizer_outbox WHERE mutation_id = ?',
          [id],
        );
        _db.execute(
          "UPDATE organizer_outbox SET state = 'done' WHERE mutation_id = ?",
          [id],
        );
        if (rows.isEmpty) continue;
        final kind = rows.single['kind'] as String;
        final documentId = rows.single['document_id'] as String;
        final pending = _db.select(
          "SELECT 1 FROM organizer_outbox WHERE kind = ? AND document_id = ? AND state IN ('pending', 'conflict') LIMIT 1",
          [kind, documentId],
        ).isNotEmpty;
        if (!pending && kind == 'projectFolder') {
          _db.execute('UPDATE project_folders SET dirty=0 WHERE id=?', [
            documentId,
          ]);
        } else if (!pending) {
          _db.execute(
            'UPDATE organizer_documents SET dirty = 0 WHERE kind = ? AND id = ?',
            [kind, documentId],
          );
        }
      }
    });
  }

  void _implMarkOrganizerConflict(String mutationId, Object? serverEntity) {
    _database.transaction(() {
      final rows = _db.select(
        'SELECT kind, document_id, base_version FROM organizer_outbox WHERE mutation_id = ?',
        [mutationId],
      );
      if (rows.isEmpty) return;
      final row = rows.single;
      final kind = row['kind'] as String;
      final documentId = row['document_id'] as String;
      _db.execute(
        '''
        UPDATE organizer_outbox
        SET state = 'conflict',
            attempt_count = attempt_count + CASE WHEN mutation_id = ? THEN 1 ELSE 0 END
        WHERE kind = ? AND document_id = ?
          AND state IN ('pending', 'conflict')
        ''',
        [mutationId, kind, documentId],
      );
      _db.execute(
        'DELETE FROM sync_conflicts WHERE entity_type = ? AND entity_id = ?',
        [kind, documentId],
      );
      _db.execute(
        '''
        INSERT INTO sync_conflicts(
          entity_type, entity_id, mutation_id, local_version, server_json, created_at
        ) VALUES (?, ?, ?, ?, ?, ?)
        ''',
        [
          kind,
          documentId,
          mutationId,
          row['base_version'],
          jsonEncode(serverEntity ?? const <String, Object?>{}),
          _clock().toUtc().millisecondsSinceEpoch,
        ],
      );
    });
  }

  void _implApplyRemoteOrganizerPage(
    List<Map<String, dynamic>> changes,
    int cursor,
  ) {
    _database.transaction(() {
      for (final change in changes) {
        final raw = change['entity'];
        if (raw is! Map) continue;
        _applyRemoteOrganizerEntity(Map<String, dynamic>.from(raw));
      }
      _db.execute('UPDATE sync_state SET organizer_cursor = ? WHERE id = 1', [
        cursor,
      ]);
    });
  }

  void _implApplyRemoteOrganizerEntity(Map<String, dynamic> entity) {
    _database.transaction(() => _applyRemoteOrganizerEntity(entity));
  }

  void _applyRemoteOrganizerEntity(Map<String, dynamic> entity) {
    final kind = entity['kind'] as String?;
    final id = entity['id'] as String?;
    if (kind == 'projectFolder') {
      if (id == null || id.isEmpty || entity['data'] is! Map) {
        throw const TaskValidationException('文件夹增量数据不完整');
      }
      _applyFolderEntity(entity);
      return;
    }
    if (kind == null ||
        id == null ||
        !TaskRepository.organizerSyncKinds.contains(kind) ||
        id.isEmpty) {
      return;
    }
    final pending = _db.select(
      "SELECT 1 FROM organizer_outbox WHERE kind = ? AND document_id = ? AND state IN ('pending', 'conflict') LIMIT 1",
      [kind, id],
    ).isNotEmpty;
    if (pending) return;
    final rawData = entity['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : <String, dynamic>{};
    final version = entity['version'] is num
        ? (entity['version'] as num).toInt()
        : 1;
    final modifiedAt = entity['modifiedAt'] is num
        ? (entity['modifiedAt'] as num).toInt()
        : _clock().toUtc().millisecondsSinceEpoch;
    if (kind == 'tag' && data['deleted'] != true) {
      final projectId = data['projectId'] as String? ?? '';
      final name = (data['name'] as String? ?? '').trim().toLowerCase();
      final duplicate = listTags(projectId: projectId).any(
        (existing) => existing.id != id && existing.name.toLowerCase() == name,
      );
      if (duplicate) return;
    }
    if (kind == 'tag') {
      final previous = findOrganizerDocument(kind, id, includeDeleted: true);
      if (previous != null && previous.version > version) return;
      _reconcileRemoteTag(id, previous, data);
    }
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
        id,
        jsonEncode(data),
        version,
        modifiedAt,
        data['deleted'] == true ? 1 : 0,
      ],
    );
  }

  void _implMarkProjectMutationsDone(Iterable<String> mutationIds) {
    _database.transaction(() {
      for (final id in mutationIds) {
        final rows = _db.select(
          'SELECT project_id FROM project_outbox WHERE mutation_id = ?',
          [id],
        );
        _db.execute(
          "UPDATE project_outbox SET state = 'done' WHERE mutation_id = ?",
          [id],
        );
        if (rows.isNotEmpty) {
          final projectId = rows.single['project_id'] as String;
          _noteRemoteEntity('project', projectId);
          final pending = _db.select(
            "SELECT 1 FROM project_outbox WHERE project_id = ? "
            "AND state IN ('pending', 'conflict') LIMIT 1",
            [projectId],
          ).isNotEmpty;
          if (!pending) {
            _db.execute('UPDATE projects SET dirty = 0 WHERE id = ?', [
              projectId,
            ]);
          }
        }
      }
    });
  }

  void _implMarkProjectMutationConflict(
    String mutationId,
    Object? serverEntity,
  ) {
    _database.transaction(() {
      final rows = _db.select(
        'SELECT project_id, base_version FROM project_outbox WHERE mutation_id = ?',
        [mutationId],
      );
      if (rows.isEmpty) return;
      final row = rows.single;
      final projectId = row['project_id'] as String;
      _db.execute(
        '''
        UPDATE project_outbox
        SET state = 'conflict'
        WHERE project_id = ? AND state IN ('pending', 'conflict')
        ''',
        [projectId],
      );
      _db.execute(
        "DELETE FROM sync_conflicts WHERE entity_type = 'project' AND entity_id = ?",
        [projectId],
      );
      _db.execute(
        '''
        INSERT INTO sync_conflicts(
          entity_type, entity_id, mutation_id, local_version, server_json, created_at
        ) VALUES ('project', ?, ?, ?, ?, ?)
        ''',
        [
          projectId,
          mutationId,
          row['base_version'],
          jsonEncode(serverEntity ?? const <String, Object?>{}),
          _clock().toUtc().millisecondsSinceEpoch,
        ],
      );
    });
  }

  SyncState _implReadSyncState() {
    final row = _db.select('SELECT * FROM sync_state WHERE id = 1').single;
    return SyncState(
      serverUrl: row['server_url'] as String? ?? '',
      workspaceId: row['workspace_id'] as String? ?? '',
      lastRevision: row['last_revision'] as int? ?? 0,
      organizerCursor: row['organizer_cursor'] as int? ?? 0,
      lastSyncAt: row['last_sync_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              row['last_sync_at'] as int,
              isUtc: true,
            ),
      lastError: row['last_error'] as String? ?? '',
    );
  }

  void _implConfigureSync({
    required String serverUrl,
    required String workspaceId,
  }) {
    final current = readSyncState();
    final bound =
        current.serverUrl.isNotEmpty && current.workspaceId.isNotEmpty;
    final sameWorkspace =
        current.serverUrl == serverUrl && current.workspaceId == workspaceId;
    if (bound && !sameWorkspace) {
      throw const SyncDataSpaceMismatchException(
        '本机已绑定其他账号或服务器。请先导出个人备份，再在新安装中登录目标工作区。',
      );
    }
    _database.transaction(() {
      _db.execute(
        '''
        UPDATE sync_state
        SET server_url = ?, workspace_id = ?, last_revision = ?, last_error = ''
        WHERE id = 1
        ''',
        [serverUrl, workspaceId, sameWorkspace ? current.lastRevision : 0],
      );
      if (!bound) {
        _db.execute(
          "UPDATE sync_outbox SET workspace_id = ? WHERE workspace_id = 'local'",
          [workspaceId],
        );
      }
    });
  }

  void _implRecordSyncSuccess(int revision) {
    _db.execute(
      '''
      UPDATE sync_state
      SET last_revision = ?, last_sync_at = ?, last_error = ''
      WHERE id = 1
      ''',
      [revision, _clock().toUtc().millisecondsSinceEpoch],
    );
  }

  void _implRecordSyncError(String message) {
    _db.execute('UPDATE sync_state SET last_error = ? WHERE id = 1', [message]);
  }

  void _implMarkMutationsDone(Iterable<String> mutationIds) {
    final ids = mutationIds.toList(growable: false);
    if (ids.isEmpty) return;
    _database.transaction(() {
      for (final id in ids) {
        _db.execute(
          "UPDATE sync_outbox SET state = 'done' WHERE mutation_id = ?",
          [id],
        );
      }
    });
  }

  void _implMarkMutationConflict(String mutationId, Object? serverEntity) {
    _database.transaction(() {
      final rows = _db.select(
        'SELECT entity_type, entity_id, base_version FROM sync_outbox WHERE mutation_id = ?',
        [mutationId],
      );
      if (rows.isEmpty) return;
      final row = rows.single;
      final entityType = row['entity_type'] as String;
      final entityId = row['entity_id'] as String;
      _db.execute(
        '''
        UPDATE sync_outbox
        SET state = 'conflict',
            attempt_count = attempt_count + CASE WHEN mutation_id = ? THEN 1 ELSE 0 END
        WHERE entity_type = ? AND entity_id = ?
          AND state IN ('pending', 'conflict')
        ''',
        [mutationId, entityType, entityId],
      );
      _db.execute(
        'DELETE FROM sync_conflicts WHERE entity_type = ? AND entity_id = ?',
        [entityType, entityId],
      );
      _db.execute(
        '''
        INSERT INTO sync_conflicts(
          entity_type, entity_id, mutation_id, local_version, server_json, created_at
        ) VALUES (?, ?, ?, ?, ?, ?)
        ''',
        [
          entityType,
          entityId,
          mutationId,
          row['base_version'],
          jsonEncode(serverEntity ?? const <String, Object?>{}),
          _clock().toUtc().millisecondsSinceEpoch,
        ],
      );
    });
  }
}
