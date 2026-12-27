// Folder rows, organizer receipts and project placement share one SQLite writer.
// Never replace a payload after a request may have reached the server.
// A deletion detaches children only when its tombstone has been confirmed.
part of 'task_repository.dart';

/// Durable folder queue used by the foreground sync and the HTTP smoke test.
extension FolderSyncRepository on TaskRepository {
  Map<String, dynamic> _folderData(Row row) => {
    'name': row['name'],
    'icon': row['icon'],
    'sort': row['sort_order'],
    'parentId': row['parent_id'] == '' ? null : row['parent_id'],
    'collapsed': row['collapsed'] == 1,
    'deleted': row['deleted_at'] != null,
  };

  Row _folderRow(String id) =>
      _db.select('SELECT * FROM project_folders WHERE id=?', [id]).single;

  void _queueFolder(String id, int base) {
    final pending = _db.select(
      """SELECT * FROM organizer_outbox
      WHERE kind='projectFolder' AND document_id=? AND state!='done' ORDER BY rowid DESC""",
      [id],
    );
    if (pending.any((r) => r['state'] == 'conflict')) return;
    final payload = jsonEncode(_folderData(_folderRow(id)));
    if (pending.isNotEmpty) {
      final last = pending.first;
      if (last['attempt_count'] == 0 &&
          _db.select(
            'SELECT 1 FROM sync_attempt WHERE queue=? AND request_id=?',
            ['organizer_outbox', last['mutation_id']],
          ).isEmpty) {
        _db.execute(
          'UPDATE organizer_outbox SET payload=? WHERE mutation_id=?',
          [payload, last['mutation_id']],
        );
        return;
      }
      base = (last['base_version'] as int) + 1;
    }
    _db.execute(
      """INSERT INTO organizer_outbox(mutation_id,kind,document_id,base_version,payload,created_at)
      VALUES(?,'projectFolder',?,?,?,?)""",
      [_uuid.v4(), id, base, payload, _clock().toUtc().millisecondsSinceEpoch],
    );
  }

  /// Legacy servers cannot acknowledge either folder documents or list moves.
  bool get hasPendingPlacement =>
      _db
          .select('SELECT 1 FROM project_folders WHERE dirty=1 LIMIT 1')
          .isNotEmpty ||
      _db
          .select('SELECT 1 FROM projects WHERE folder_dirty=1 LIMIT 1')
          .isNotEmpty;

  /// Recover pre-upgrade edits and imported folders that have no receipt yet.
  void prepareFolderSync() => _database.transaction(() {
    for (final r in _db.select("""SELECT id FROM project_folders f WHERE dirty=1
      AND NOT EXISTS(SELECT 1 FROM organizer_outbox o WHERE o.kind='projectFolder'
        AND o.document_id=f.id AND o.state!='done')""")) {
      _queueFolder(r['id'] as String, 0);
    }
  });

  /// Returns creation order. The sender resolves parent dependencies before dispatch.
  List<Map<String, Object?>> pendingFolderMutations() {
    final rows = _db.select(
      """SELECT o.* FROM organizer_outbox o WHERE kind='projectFolder'
      AND state='pending' ORDER BY rowid""",
    );
    return rows.map((r) => Map<String, Object?>.from(r)).toList();
  }

  /// Read the latest coalesced payload and freeze it before the first await.
  Map<String, Object?>? beginFolderPush(
    String mutation,
  ) => _database.transaction(() {
    final row = _db
        .select(
          """SELECT * FROM organizer_outbox WHERE kind='projectFolder'
      AND mutation_id=? AND state='pending'""",
          [mutation],
        )
        .firstOrNull;
    if (row == null) return null;
    _db.execute(
      'UPDATE organizer_outbox SET attempt_count=attempt_count+1 WHERE mutation_id=?',
      [mutation],
    );
    return Map<String, Object?>.from(row);
  });

  /// A definite rejection can be retried with the latest edit and the original base.
  void rejectFolderPush(String mutation) => _database.transaction(() {
    ledger.rejectAttempt('organizer_outbox', mutation);
    final row = _db
        .select(
          """SELECT * FROM organizer_outbox WHERE mutation_id=?
      AND kind='projectFolder' AND state='pending'""",
          [mutation],
        )
        .firstOrNull;
    if (row == null) return;
    final id = row['document_id'] as String;
    _db.execute(
      """DELETE FROM organizer_outbox WHERE kind='projectFolder' AND document_id=?
      AND state='pending' AND attempt_count=0""",
      [id],
    );
    _db.execute(
      'UPDATE organizer_outbox SET attempt_count=0,payload=? WHERE mutation_id=?',
      [jsonEncode(_folderData(_folderRow(id))), mutation],
    );
  });

  /// Rebase the next edit against the actual receipt, including no-op writes.
  void acceptFolderPush(
    String mutation,
    Map<String, dynamic> entity,
  ) => _database.transaction(() {
    final id = entity['id'];
    final version = entity['version'];
    if (entity['kind'] != 'projectFolder' ||
        id is! String ||
        version is! int ||
        version < 1 ||
        entity['data'] is! Map) {
      throw const TaskValidationException('文件夹同步回执不完整');
    }
    final row = _db
        .select(
          """SELECT document_id FROM organizer_outbox WHERE mutation_id=?
       AND kind='projectFolder' AND state='pending'""",
          [mutation],
        )
        .firstOrNull;
    if (row == null || row['document_id'] != id) {
      throw const TaskValidationException('文件夹同步回执不匹配');
    }
    _db.execute(
      "UPDATE organizer_outbox SET state='done' WHERE mutation_id=?",
      [mutation],
    );
    final newer = _db
        .select(
          """SELECT 1 FROM organizer_outbox WHERE kind='projectFolder'
      AND document_id=? AND state='pending'""",
          [id],
        )
        .isNotEmpty;
    if (newer) {
      _db.execute(
        """UPDATE organizer_outbox SET base_version=? WHERE kind='projectFolder'
        AND document_id=? AND state='pending' AND attempt_count=0""",
        [version, id],
      );
      _db.execute('UPDATE project_folders SET version=? WHERE id=?', [
        version + 1,
        id,
      ]);
      return;
    }
    _applyFolderEntity(entity, force: true);
  });

  void _applyFolderEntity(Map<String, dynamic> entity, {bool force = false}) {
    final data = Map<String, dynamic>.from(entity['data'] as Map);
    final name = data['name'];
    if (name is! String ||
        name.trim().isEmpty ||
        entity['version'] is! int ||
        (entity['version'] as int) < 1) {
      throw const TaskValidationException('文件夹同步数据不完整');
    }
    _applyRemoteFolder({
      ...data,
      'id': entity['id'],
      'version': entity['version'],
      'modifiedAt': entity['modifiedAt'],
    }, force: force);
  }

  void _detachFolder(String id) {
    // A move into a deleted target is no longer an actionable choice. Only
    // clear placement-only conflicts, never a pending content edit or 409.
    _db.execute(
      '''DELETE FROM sync_conflicts
      WHERE entity_type='project' AND mutation_id=''
        AND entity_id IN (SELECT id FROM projects WHERE folder_id=? AND dirty=0)
        AND NOT EXISTS (SELECT 1 FROM project_outbox o
          WHERE o.project_id=sync_conflicts.entity_id AND o.state!='done')''',
      [id],
    );
    _db.execute("UPDATE project_folders SET parent_id='' WHERE parent_id=?", [
      id,
    ]);
    _db.execute(
      "UPDATE projects SET folder_id='',folder_dirty=0 WHERE folder_id=?",
      [id],
    );
    // Attempted mutations must replay byte-for-byte. The server will reject
    // stale references, allowing an explicit rebase rather than key reuse.
    for (final row in _db.select(
      """SELECT mutation_id,payload FROM organizer_outbox
      WHERE state='pending' AND kind='projectFolder' AND attempt_count=0""",
    )) {
      final data = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      if (data['parentId'] != id) continue;
      data['parentId'] = null;
      _db.execute('UPDATE organizer_outbox SET payload=? WHERE mutation_id=?', [
        jsonEncode(data),
        row['mutation_id'],
      ]);
    }
  }

  void _resolveFolder(Row conflict, {required bool local}) {
    final id = conflict['entity_id'] as String;
    final server =
        jsonDecode(conflict['server_json'] as String) as Map<String, dynamic>;
    final version = server['version'];
    if (server['id'] != id || version is! int || server['data'] is! Map) {
      throw const TaskValidationException('缺少服务端文件夹版本，请重新同步');
    }
    _db.execute(
      """UPDATE organizer_outbox SET state='done' WHERE kind='projectFolder' AND document_id=?""",
      [id],
    );
    _db.execute('DELETE FROM sync_conflicts WHERE id=?', [conflict['id']]);
    if (local) {
      _db.execute('UPDATE project_folders SET version=?,dirty=1 WHERE id=?', [
        version + 1,
        id,
      ]);
      _queueFolder(id, version);
    } else {
      _applyFolderEntity(server, force: true);
    }
  }

  /// A dirty or deleted folder cannot yet be a new remote project target.
  bool folderReady(String id) =>
      id.isEmpty ||
      _db.select(
        'SELECT 1 FROM project_folders WHERE id=? AND dirty=0 AND deleted_at IS NULL',
        [id],
      ).isNotEmpty;

  /// Queue placement-only changes once their targets are confirmed.
  void prepareProjectPlacements() => _database.transaction(() {
    for (final row in _db.select(
      """SELECT * FROM projects p WHERE folder_dirty=1 AND id!='inbox'
      AND NOT EXISTS(SELECT 1 FROM project_outbox o WHERE o.project_id=p.id AND o.state!='done')
      AND NOT EXISTS(SELECT 1 FROM sync_conflicts c WHERE c.entity_type='project' AND c.entity_id=p.id)""",
    )) {
      if (folderReady(row['folder_id'] as String)) {
        _queueProjectSnapshot(row, row['version'] as int, placementOnly: true);
      }
    }
  });

  void _queueProjectSnapshot(Row row, int base, {bool placementOnly = false}) {
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final key = _uuid.v4();
    final id = row['id'];
    final payload = {
      'id': id,
      'name': row['name'],
      'color': row['color'],
      'archived': row['archived'] == 1,
      'folderId': row['folder_id'] == '' ? null : row['folder_id'],
      'sort': row['sort_order'],
      'mutationId': key,
      'baseVersion': base,
      'updatedAt': now,
      if (placementOnly) 'placementOnly': true,
    };
    _db.execute(
      """INSERT INTO project_outbox(mutation_id,project_id,operation,base_version,payload,created_at)
      VALUES(?,?,'update',?,?,?)""",
      [key, id, base, jsonEncode(payload), now],
    );
    _db.execute('UPDATE projects SET dirty=1,version=? WHERE id=?', [
      base + 1,
      id,
    ]);
  }

  /// Preserve a newer local move even if an older response arrives afterwards.
  void acceptProjectPush(
    Map<String, Object?> sent,
    Map<String, dynamic>? server, {
    required bool placementSent,
  }) => _database.transaction(() {
    final id = sent['id'] as String;
    if ((server != null && server['id'] != id) ||
        (placementSent &&
            (server == null ||
                server['version'] is! int ||
                !server.containsKey('folderId')))) {
      throw const TaskValidationException('清单同步回执不匹配');
    }
    markProjectMutationsDone([sent['mutationId'] as String]);
    final row = _db.select('SELECT * FROM projects WHERE id=?', [id]).single;
    if (row['dirty'] == 1) return;
    final matches =
        placementSent &&
        (sent['folderId'] ?? '') == row['folder_id'] &&
        sent['sort'] == row['sort_order'];
    if (matches &&
        server != null &&
        server.containsKey('folderId') &&
        (server['folderId'] ?? '') == row['folder_id']) {
      _db.execute('UPDATE projects SET folder_dirty=0 WHERE id=?', [id]);
    }
    if (server != null &&
        server['version'] is int &&
        server['name'] == row['name'] &&
        server['color'] == row['color'] &&
        server['archived'] == (row['archived'] == 1)) {
      _db.execute(
        'UPDATE projects SET version=?,updated_at=coalesce(?,updated_at) WHERE id=?',
        [server['version'], server['modifiedAt'], id],
      );
    }
  });

  void _resolveProject(
    Row conflict, {
    required bool local,
    required bool placement,
  }) {
    final id = conflict['entity_id'] as String;
    final server =
        jsonDecode(conflict['server_json'] as String) as Map<String, dynamic>;
    final version = server['version'];
    if (version is! int ||
        server['name'] is! String ||
        (server['id'] != null && server['id'] != id)) {
      throw const TaskValidationException('缺少服务端清单版本，请重新同步');
    }
    _db.execute("UPDATE project_outbox SET state='done' WHERE project_id=?", [
      id,
    ]);
    _db.execute(
      "DELETE FROM sync_conflicts WHERE entity_type='project' AND entity_id=?",
      [id],
    );
    if (local) {
      // A placement-only choice must not undo an unrelated remote rename.
      // If the user also edited content while deciding, keep those newer fields.
      if (conflict['mutation_id'] == '' &&
          _db.select('SELECT dirty FROM projects WHERE id=?', [
                id,
              ]).single['dirty'] ==
              0) {
        _applyRemoteProject(
          id,
          {...server}
            ..remove('folderId')
            ..remove('sort'),
        );
      }
      final row = _db.select('SELECT * FROM projects WHERE id=?', [id]).single;
      _queueProjectSnapshot(row, version);
      if (placement &&
          server.containsKey('folderId') &&
          (server['folderId'] ?? '') != row['folder_id']) {
        _db.execute('UPDATE projects SET folder_dirty=1 WHERE id=?', [id]);
      }
    } else {
      if (placement && server.containsKey('folderId')) {
        _db.execute('UPDATE projects SET folder_dirty=0 WHERE id=?', [id]);
      } else {
        server.remove('folderId');
        server.remove('sort');
      }
      _applyRemoteProject(id, server);
    }
  }
}
