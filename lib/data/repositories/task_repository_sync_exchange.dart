// Applies pull pages, positional push acknowledgements and permanent rejections atomically.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskSyncExchange on TaskRepository {
  void _implApplyRemotePage(
    List<Map<String, dynamic>> changes,
    int revision, {
    String deviceId = '',
  }) {
    _database.transaction(() {
      for (final change in changes) {
        if (change['entityType'] == 'project') {
          final rawEntity = change['entity'];
          if (rawEntity is! Map) continue;
          final project = Map<String, dynamic>.from(rawEntity);
          final projectId =
              project['id'] as String? ?? change['entityId'] as String?;
          if (projectId == null) continue;
          final pending = _db.select(
            "SELECT 1 FROM project_outbox WHERE project_id = ? AND state IN ('pending', 'conflict') LIMIT 1",
            [projectId],
          ).isNotEmpty;
          if (!pending) _applyRemoteProject(projectId, project);
          continue;
        }
        if (change['entityType'] != 'task') continue;
        final entityId =
            change['entityId'] as String? ??
            (change['entity'] as Map?)?['id'] as String?;
        if (entityId == null || entityId.isEmpty) continue;
        final rawEntity = change['entity'];
        if (rawEntity is! Map) continue;
        final entity = Map<String, dynamic>.from(rawEntity);
        entity['id'] = entityId;
        final rawVersion = entity['version'] ?? change['entityVersion'];
        final remoteVersion = rawVersion is num ? rawVersion.toInt() : 0;
        if (remoteVersion <= 0) continue;
        entity['version'] = remoteVersion;
        if (change['operation'] == 'delete' && entity['deletedAt'] is! String) {
          entity['deletedAt'] = _clock().toUtc().toIso8601String();
        }

        final existingConflict = _db.select(
          '''
          SELECT id, server_json FROM sync_conflicts
          WHERE entity_type = 'task' AND entity_id = ?
          ORDER BY id ASC LIMIT 1
          ''',
          [entityId],
        );
        if (existingConflict.isNotEmpty) {
          final current = existingConflict.single;
          Map<String, dynamic> previous = const {};
          try {
            final decoded = jsonDecode(current['server_json'] as String);
            if (decoded is Map) {
              previous = Map<String, dynamic>.from(decoded);
            }
          } on FormatException {
            previous = const {};
          }
          final previousVersion = previous['version'] is num
              ? (previous['version'] as num).toInt()
              : 0;
          if (remoteVersion > previousVersion) {
            _db.execute(
              '''
              UPDATE sync_conflicts SET server_json = ?
              WHERE entity_type = 'task' AND entity_id = ?
              ''',
              [
                jsonEncode({...previous, ...entity}),
                entityId,
              ],
            );
          }
          continue;
        }

        final outbox = _db.select(
          '''
          SELECT mutation_id, operation, base_version FROM sync_outbox
          WHERE entity_type = 'task' AND entity_id = ?
            AND state IN ('pending', 'conflict')
          ORDER BY created_at ASC, rowid ASC
          ''',
          [entityId],
        );
        if (outbox.isEmpty) {
          _applyRemoteTask(entity);
          continue;
        }
        final local = findById(entityId);
        if (local == null) continue;
        var serverBase = outbox.first['base_version'] as int;
        for (final row in outbox.skip(1)) {
          final value = row['base_version'] as int;
          if (value < serverBase) serverBase = value;
        }
        if (remoteVersion <= serverBase) continue;

        final updatedBy = entity['updatedBy'];
        final ownEcho =
            deviceId.isNotEmpty &&
            updatedBy is String &&
            updatedBy == deviceId &&
            remoteVersion <= local.version;
        if (ownEcho) {
          var remaining = 0;
          for (final row in outbox) {
            if ((row['base_version'] as int) < remoteVersion) {
              _db.execute(
                "UPDATE sync_outbox SET state = 'done' WHERE mutation_id = ?",
                [row['mutation_id']],
              );
            } else {
              remaining++;
            }
          }
          if (remaining == 0 && remoteVersion >= local.version) {
            _applyRemoteTask(entity);
          }
          continue;
        }

        _recordTaskPullConflict(entityId, entity, serverBase);
      }
      _db.execute(
        '''
        UPDATE sync_state
        SET last_revision = ?, last_sync_at = ?, last_error = ''
        WHERE id = 1
        ''',
        [revision, _clock().toUtc().millisecondsSinceEpoch],
      );
    });
  }

  void _recordTaskPullConflict(
    String entityId,
    Map<String, dynamic> serverEntity,
    int localBaseVersion,
  ) {
    final rows = _db.select(
      '''
      SELECT mutation_id, base_version FROM sync_outbox
      WHERE entity_type = 'task' AND entity_id = ?
        AND state IN ('pending', 'conflict')
      ORDER BY created_at ASC, rowid ASC
      ''',
      [entityId],
    );
    if (rows.isEmpty) return;
    final primaryMutation = rows.first['mutation_id'] as String;
    _db.execute(
      '''
      UPDATE sync_outbox
      SET state = 'conflict',
          attempt_count = attempt_count + CASE WHEN mutation_id = ? THEN 1 ELSE 0 END
      WHERE entity_type = 'task' AND entity_id = ?
        AND state IN ('pending', 'conflict')
      ''',
      [primaryMutation, entityId],
    );
    _db.execute(
      "DELETE FROM sync_conflicts WHERE entity_type = 'task' AND entity_id = ?",
      [entityId],
    );
    _db.execute(
      '''
      INSERT INTO sync_conflicts(
        entity_type, entity_id, mutation_id, local_version, server_json, created_at
      ) VALUES ('task', ?, ?, ?, ?, ?)
      ''',
      [
        entityId,
        primaryMutation,
        localBaseVersion,
        jsonEncode(serverEntity),
        _clock().toUtc().millisecondsSinceEpoch,
      ],
    );
  }

  void _implApplyPushEchoes(List<Map<String, dynamic>> entities) {
    if (entities.isEmpty) return;
    _database.transaction(() {
      final lastById = <String, Map<String, dynamic>>{};
      for (final raw in entities) {
        final entity = Map<String, dynamic>.from(raw);
        final id = entity['id'];
        if (id is String && id.isNotEmpty) lastById[id] = entity;
      }
      for (final entry in lastById.entries) {
        final remainingOutbox = _db.select(
          "SELECT 1 FROM sync_outbox WHERE entity_type = 'task' "
          "AND entity_id = ? AND state IN ('pending', 'conflict') LIMIT 1",
          [entry.key],
        ).isNotEmpty;
        final remainingConflict = _db.select(
          "SELECT 1 FROM sync_conflicts WHERE entity_type = 'task' "
          "AND entity_id = ? LIMIT 1",
          [entry.key],
        ).isNotEmpty;
        if (remainingOutbox || remainingConflict) continue;
        _applyRemoteTask(entry.value);
      }
    });
  }

  void _implAcknowledgeTaskPush({
    required List<Map<String, Object?>> sent,
    required List<Map<String, dynamic>> entities,
  }) {
    if (sent.length != entities.length) {
      throw StateError('同步回执数量与待发送记录不一致');
    }
    _database.transaction(() {
      for (var index = 0; index < sent.length; index++) {
        final mutation = sent[index];
        final entity = entities[index];
        final mutationId = mutation['mutation_id'] as String? ?? '';
        final entityId = mutation['entity_id'] as String? ?? '';
        final operation = mutation['operation'] as String? ?? 'upsert';
        final baseVersion = mutation['base_version'] as int? ?? 0;
        if (mutationId.isNotEmpty) {
          _db.execute(
            '''
            UPDATE sync_outbox SET state = 'done'
            WHERE mutation_id = ? AND state IN ('pending', 'conflict')
            ''',
            [mutationId],
          );
        }
        final hasPending = _db
            .select(
              '''
          SELECT 1 FROM sync_outbox
          WHERE entity_type = 'task' AND entity_id = ?
            AND state IN ('pending', 'conflict') LIMIT 1
          ''',
              [entityId],
            )
            .isNotEmpty;
        final hasConflict = _db
            .select(
              '''
          SELECT 1 FROM sync_conflicts
          WHERE entity_type = 'task' AND entity_id = ? LIMIT 1
          ''',
              [entityId],
            )
            .isNotEmpty;
        if (hasPending || hasConflict) continue;
        final current = findById(entityId);
        if (current == null) {
          _applyRemoteTask(entity);
          continue;
        }
        final remoteVersion = entity['version'] is num
            ? (entity['version'] as num).toInt()
            : 0;
        if (operation == 'restore' &&
            remoteVersion > 0 &&
            current.version == baseVersion + 1) {
          final applied = _applyRemoteTask(entity);
          if (applied != null && !_sameRestoredContent(current, applied)) {
            _saveTask(
              current.copyWith(dirty: true, updatedAt: _clock().toUtc()),
              operation: 'upsert',
            );
          }
          continue;
        }
        // A local edit queued while the request was in flight advances the
        // local version and owns a fresh outbox row; that later row is sent
        // with the server version produced by this acknowledgement.
        if (current.version != baseVersion + 1) continue;
        _applyRemoteTask(entity);
      }
    });
  }

  void _implRejectTaskMutation(String mutationId, {bool purged = false}) {
    _database.transaction(() {
      final rows = _db.select(
        'SELECT entity_id FROM sync_outbox WHERE mutation_id = ?',
        [mutationId],
      );
      if (rows.isEmpty) return;
      final entityId = rows.single['entity_id'] as String;
      _db.execute('DELETE FROM sync_outbox WHERE mutation_id = ?', [
        mutationId,
      ]);
      final remaining = _db
          .select(
            '''
        SELECT 1 FROM sync_outbox
        WHERE entity_type = 'task' AND entity_id = ?
          AND state IN ('pending', 'conflict') LIMIT 1
        ''',
            [entityId],
          )
          .isNotEmpty;
      if (purged) {
        final now = _clock().toUtc().millisecondsSinceEpoch;
        _db.execute(
          'UPDATE sync_outbox SET state = \'done\' WHERE entity_type = \'task\' AND entity_id = ? AND state IN (\'pending\', \'conflict\')',
          [entityId],
        );
        _db.execute(
          'DELETE FROM sync_conflicts WHERE entity_type = \'task\' AND entity_id = ?',
          [entityId],
        );
        _db.execute(
          '''
          UPDATE tasks
          SET deleted_at = coalesce(deleted_at, ?), purged_at = ?,
              dirty = 0
          WHERE id = ?
          ''',
          [now, now, entityId],
        );
        return;
      }
      final stillPaused = _db.select(
        'SELECT 1 FROM sync_conflicts WHERE entity_type = \'task\' AND entity_id = ? LIMIT 1',
        [entityId],
      ).isNotEmpty;
      if (!remaining && !stillPaused) {
        _db.execute('UPDATE tasks SET dirty = 0 WHERE id = ?', [entityId]);
      }
    });
  }

  bool _sameRestoredContent(Task local, Task remote) {
    if (local.title != remote.title ||
        local.note != remote.note ||
        local.url != remote.url ||
        local.projectId != remote.projectId ||
        local.categoryId != remote.categoryId ||
        local.parentId != remote.parentId ||
        local.status != remote.status ||
        local.priority != remote.priority ||
        local.pinned != remote.pinned ||
        local.dueDate != remote.dueDate ||
        local.dueTimeMinutes != remote.dueTimeMinutes ||
        local.endDate != remote.endDate ||
        local.endTimeMinutes != remote.endTimeMinutes ||
        local.deadlineDate != remote.deadlineDate ||
        local.timezone != remote.timezone ||
        local.sortOrder != remote.sortOrder ||
        local.kanbanColumnId != remote.kanbanColumnId ||
        local.repeatKind != remote.repeatKind ||
        local.repeatInterval != remote.repeatInterval ||
        local.repeatUntil != remote.repeatUntil ||
        local.completedAt != remote.completedAt) {
      return false;
    }
    if (jsonEncode(local.repeatConfig) != jsonEncode(remote.repeatConfig) ||
        jsonEncode(local.completedOccurrences.toList()..sort()) !=
            jsonEncode(remote.completedOccurrences.toList()..sort())) {
      return false;
    }
    final localLabels = [...local.labels]..sort();
    final remoteLabels = [...remote.labels]..sort();
    if (jsonEncode(localLabels) != jsonEncode(remoteLabels)) return false;
    if (jsonEncode(_checklistSignature(local.checklistItems)) !=
        jsonEncode(_checklistSignature(remote.checklistItems))) {
      return false;
    }
    return jsonEncode(_reminderSignature(local.reminders)) ==
        jsonEncode(_reminderSignature(remote.reminders));
  }

  List<Map<String, Object?>> _checklistSignature(
    List<TaskChecklistItem> items,
  ) {
    return [
      for (final item in items)
        {
          'id': item.id,
          'title': item.title,
          'completed': item.completed,
          'sortOrder': item.sortOrder,
        },
    ]..sort(
      (left, right) => (left['id'] as String).compareTo(right['id'] as String),
    );
  }

  List<Map<String, Object?>> _reminderSignature(List<TaskReminder> items) {
    return [
      for (final item in items)
        {'minuteOfDay': item.minuteOfDay, 'anchor': item.anchor},
    ]..sort((left, right) {
      final byMinute = (left['minuteOfDay'] as int).compareTo(
        right['minuteOfDay'] as int,
      );
      return byMinute != 0
          ? byMinute
          : (left['anchor'] as String).compareTo(right['anchor'] as String);
    });
  }
}
