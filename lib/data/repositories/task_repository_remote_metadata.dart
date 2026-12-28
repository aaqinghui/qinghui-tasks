// Applies the server metadata projection using the existing pull transaction.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskRemoteMetadata on TaskRepository {
  void _implApplyRemoteMetadata(Map<String, dynamic> metadata) {
    _database.transaction(() {
      final folders = metadata['folders'];
      if (folders is List) {
        for (final raw in folders.whereType<Map>()) {
          _applyRemoteFolder(Map<String, dynamic>.from(raw));
        }
      }
      final capabilities = metadata['capabilities'];
      final enabled =
          capabilities is List && capabilities.contains('project-folder-sync');
      final projects = metadata['projects'];
      if (projects is List) {
        for (final raw in projects.whereType<Map>()) {
          final project = Map<String, dynamic>.from(raw);
          _applyRemoteProjectMetadata(project, enabled);
          final tags = project['tags'];
          if (tags is List) {
            for (final tagRaw in tags.whereType<Map>()) {
              _applyRemoteTagMetadata(
                Map<String, dynamic>.from(tagRaw),
                projectId: project['id'] as String? ?? '',
              );
            }
          }
        }
      }
      final categories = metadata['categories'];
      if (categories is List) {
        for (final raw in categories.whereType<Map>()) {
          _applyRemoteCategory(Map<String, dynamic>.from(raw), deleted: false);
        }
      }
      final tombstones = metadata['categoryTombstones'];
      if (tombstones is List) {
        for (final raw in tombstones.whereType<Map>()) {
          _applyRemoteCategory(Map<String, dynamic>.from(raw), deleted: true);
        }
      }
      final filters = metadata['filters'];
      if (filters is List) {
        for (final raw in filters.whereType<Map>()) {
          _applyRemoteFilter(Map<String, dynamic>.from(raw));
        }
      }
    });
  }

  void _implApplyRemoteCategory(
    Map<String, dynamic> entity, {
    required bool deleted,
  }) {
    _database.transaction(() => _applyRemoteCategory(entity, deleted: deleted));
  }

  void _implApplyRemoteFilters(Iterable<Map<String, dynamic>> filters) {
    _database.transaction(() {
      for (final filter in filters) {
        _applyRemoteFilter(filter);
      }
    });
  }

  void _applyRemoteProjectMetadata(Map<String, dynamic> entity, bool enabled) {
    final id = entity['id'] as String? ?? '';
    if (id.isNotEmpty) _noteRemoteEntity('project', id);
    final name = (entity['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) return;
    final pending = _db.select(
      "SELECT 1 FROM project_outbox WHERE project_id = ? "
      "AND state IN ('pending', 'conflict') LIMIT 1",
      [id],
    ).isNotEmpty;
    if (pending) return;
    final existingRows = _db.select('SELECT * FROM projects WHERE id = ?', [
      id,
    ]);
    final remoteModifiedAt = entity['modifiedAt'] is num
        ? (entity['modifiedAt'] as num).toInt()
        : _clock().toUtc().millisecondsSinceEpoch;
    final remoteVersion = entity['version'] is num
        ? (entity['version'] as num).toInt()
        : 1;
    final color = _normalizedColor(entity['color'] as String?, '#4772FA');
    final archived = entity['archived'] == true;
    final remoteFolder = enabled && entity['folderId'] is String
        ? entity['folderId'] as String
        : '';
    final remoteSort =
        enabled && entity.containsKey('folderId') && entity['sort'] is num
        ? (entity['sort'] as num).toInt()
        : null;
    if (existingRows.isEmpty) {
      final maxOrder =
          _db
                  .select(
                    'SELECT coalesce(max(sort_order), 0) AS value FROM projects',
                  )
                  .single['value']
              as int;
      _db.execute(
        '''
        INSERT INTO projects(
          id, name, color, icon, sort_order, archived, version, dirty,
          updated_at, folder_id, folder_dirty
        ) VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?, 0)
        ''',
        [
          id,
          name,
          color,
          entity['icon'] as String? ?? '',
          remoteSort ?? maxOrder + 10,
          archived ? 1 : 0,
          remoteVersion,
          remoteModifiedAt,
          remoteFolder,
        ],
      );
      return;
    }
    final row = existingRows.single;
    final localVersion = row['version'] as int;
    if (remoteVersion < localVersion) return;
    final hasPlacement = enabled && entity.containsKey('folderId');
    final dirty = row['folder_dirty'] == 1;
    if (dirty && hasPlacement && remoteVersion > localVersion) {
      if (remoteFolder != row['folder_id']) {
        // Offline placement has no project mutation yet. Quarantine the
        // competing snapshot before preparing a write at the newer version.
        _db.execute(
          '''INSERT INTO sync_conflicts(entity_type,entity_id,mutation_id,local_version,server_json,created_at)
          VALUES('project',?,'',?,?,?) ON CONFLICT(entity_type,entity_id,mutation_id)
          DO UPDATE SET server_json=excluded.server_json''',
          [
            id,
            localVersion,
            jsonEncode(entity),
            _clock().toUtc().millisecondsSinceEpoch,
          ],
        );
        return;
      }
      _db.execute(
        "DELETE FROM sync_conflicts WHERE entity_type='project' AND entity_id=? AND mutation_id=''",
        [id],
      );
      _db.execute('UPDATE projects SET folder_dirty=0 WHERE id=?', [id]);
    }
    final keepFolder = !hasPlacement || dirty;
    _db.execute(
      '''
      UPDATE projects
      SET name = ?, color = ?, icon = ?, sort_order = ?, archived = ?,
          version = ?, updated_at = ?, dirty = 0,
          folder_id = CASE WHEN ? = 1 THEN folder_id ELSE ? END
      WHERE id = ?
      ''',
      [
        name,
        color,
        entity['icon'] as String? ?? row['icon'] as String? ?? '',
        id == 'inbox'
            ? row['sort_order'] as int
            : remoteSort ?? row['sort_order'] as int,
        id == 'inbox' ? 0 : (archived ? 1 : 0),
        remoteVersion,
        remoteModifiedAt,
        keepFolder ? 1 : 0,
        remoteFolder,
        id,
      ],
    );
  }

  void _applyRemoteTagMetadata(
    Map<String, dynamic> entity, {
    required String projectId,
  }) {
    final id = entity['id'] as String? ?? '';
    final name = (entity['name'] as String? ?? '').trim();
    if (id.isEmpty || projectId.isEmpty || name.isEmpty) return;
    final pending = _db.select(
      "SELECT 1 FROM organizer_outbox WHERE kind = 'tag' AND document_id = ? "
      "AND state IN ('pending', 'conflict') LIMIT 1",
      [id],
    ).isNotEmpty;
    if (pending) return;
    final version = entity['version'] is num
        ? (entity['version'] as num).toInt()
        : 1;
    final modifiedAt = entity['modifiedAt'] is num
        ? (entity['modifiedAt'] as num).toInt()
        : _clock().toUtc().millisecondsSinceEpoch;
    final existing = findOrganizerDocument('tag', id, includeDeleted: true);
    if (existing != null) {
      final existingAt = existing.updatedAt.millisecondsSinceEpoch;
      if (existingAt > modifiedAt ||
          (existingAt == modifiedAt && existing.version > version)) {
        return;
      }
    }
    final data = {
      'id': id,
      'projectId': projectId,
      'name': name,
      'color': _normalizedColor(entity['color'] as String?, '#4D6EF5'),
      'deleted': entity['deleted'] == true,
    };
    _reconcileRemoteTag(id, existing, data);
    _db.execute(
      '''
      INSERT INTO organizer_documents(
        kind, id, data_json, version, updated_at, dirty, deleted
      ) VALUES ('tag', ?, ?, ?, ?, 0, ?)
      ON CONFLICT(kind, id) DO UPDATE SET
        data_json = excluded.data_json,
        version = excluded.version,
        updated_at = excluded.updated_at,
        dirty = 0,
        deleted = excluded.deleted
      ''',
      [
        id,
        jsonEncode(data),
        version,
        modifiedAt,
        entity['deleted'] == true ? 1 : 0,
      ],
    );
  }

  void _applyRemoteCategory(
    Map<String, dynamic> entity, {
    required bool deleted,
  }) {
    final id = entity['id'] as String? ?? '';
    if (id.isEmpty) return;
    final pending = _db.select(
      "SELECT 1 FROM metadata_outbox WHERE entity_type = 'category' "
      "AND entity_id = ? AND state IN ('pending', 'conflict') LIMIT 1",
      [id],
    ).isNotEmpty;
    if (pending) return;
    final existing = listCategories(
      includeDeleted: true,
    ).where((category) => category.id == id).firstOrNull;
    final remoteVersion = entity['version'] is num
        ? (entity['version'] as num).toInt()
        : 1;
    final remoteUpdatedAt = entity['updatedAt'] is num
        ? (entity['updatedAt'] as num).toInt()
        : entity['deletedAt'] is num
        ? (entity['deletedAt'] as num).toInt()
        : _clock().toUtc().millisecondsSinceEpoch;
    if (existing != null &&
        (existing.updatedAt > remoteUpdatedAt ||
            (existing.updatedAt == remoteUpdatedAt &&
                existing.version > remoteVersion))) {
      return;
    }
    final name = (entity['name'] as String? ?? existing?.name ?? '').trim();
    if (name.isEmpty) return;
    final color = _normalizedColor(
      entity['color'] as String?,
      existing?.color ?? '#4D6EF5',
    );
    final icon = entity['icon'] as String? ?? existing?.icon ?? '';
    final deletedAtValue = deleted
        ? (entity['deletedAt'] is num
              ? (entity['deletedAt'] as num).toInt()
              : remoteUpdatedAt)
        : null;
    final sortOrder = existing?.sortOrder ?? 99;
    _db.execute(
      '''
      INSERT INTO categories(
        id, name, color, icon, sort_order, version, updated_at, deleted_at,
        dirty
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        color = excluded.color,
        icon = excluded.icon,
        version = excluded.version,
        updated_at = excluded.updated_at,
        deleted_at = excluded.deleted_at,
        dirty = 0
      ''',
      [
        id,
        name,
        color,
        icon,
        sortOrder,
        remoteVersion,
        remoteUpdatedAt,
        deletedAtValue,
      ],
    );
  }

  void _applyRemoteFolder(Map<String, dynamic> entity, {bool force = false}) {
    final id = entity['id'] as String? ?? '';
    final name = (entity['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) return;
    final existing = _db.select(
      'SELECT version,dirty FROM project_folders WHERE id=?',
      [id],
    ).firstOrNull;
    if (!force &&
        _db.select(
          "SELECT 1 FROM organizer_outbox WHERE kind='projectFolder' AND document_id=? AND state!='done' LIMIT 1",
          [id],
        ).isNotEmpty) {
      return;
    }
    final remoteVersion = entity['version'] is num
        ? (entity['version'] as num).toInt()
        : 1;
    final remoteUpdatedAt = entity['modifiedAt'] is num
        ? (entity['modifiedAt'] as num).toInt()
        : _clock().toUtc().millisecondsSinceEpoch;
    if (!force &&
        existing != null &&
        (existing['dirty'] == 1 ||
            (existing['version'] as int) > remoteVersion)) {
      return;
    }
    final deleted = entity['deleted'] == true;
    var parent = entity['parentId'] as String? ?? '';
    if (parent.isNotEmpty &&
        _db.select(
          'SELECT 1 FROM project_folders WHERE id=? AND deleted_at IS NOT NULL AND dirty=0',
          [parent],
        ).isNotEmpty) {
      parent = '';
    }
    _db.execute(
      '''
      INSERT INTO project_folders(
        id, parent_id, name, icon, sort_order, collapsed, version,
        updated_at, dirty, deleted_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, ?)
      ON CONFLICT(id) DO UPDATE SET
        parent_id = excluded.parent_id,
        name = excluded.name,
        icon = excluded.icon,
        sort_order = excluded.sort_order,
        collapsed = excluded.collapsed,
        version = excluded.version,
        updated_at = excluded.updated_at,
        dirty = 0,
        deleted_at = excluded.deleted_at
      ''',
      [
        id,
        parent,
        name,
        entity['icon'] as String? ?? '📂',
        entity['sort'] is num ? (entity['sort'] as num).toInt() : 0,
        entity['collapsed'] == true ? 1 : 0,
        remoteVersion,
        remoteUpdatedAt,
        deleted ? remoteUpdatedAt : null,
      ],
    );
    if (deleted) _detachFolder(id);
  }

  void _applyRemoteFilter(Map<String, dynamic> entity) {
    final id = entity['id'] as String? ?? '';
    final name = (entity['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) return;
    final pending = _db.select(
      "SELECT 1 FROM metadata_outbox WHERE entity_type = 'filter' "
      "AND entity_id = ? AND state IN ('pending', 'conflict') LIMIT 1",
      [id],
    ).isNotEmpty;
    if (pending) return;
    final existing = listSavedFilters(
      includeDeleted: true,
    ).where((filter) => filter.id == id).firstOrNull;
    final remoteVersion = entity['version'] is num
        ? (entity['version'] as num).toInt()
        : 1;
    final remoteUpdatedAt = entity['updatedAt'] is num
        ? (entity['updatedAt'] as num).toInt()
        : _clock().toUtc().millisecondsSinceEpoch;
    if (existing != null &&
        (existing.updatedAt > remoteUpdatedAt ||
            (existing.updatedAt == remoteUpdatedAt &&
                existing.version > remoteVersion))) {
      return;
    }
    final criteriaRaw = entity['criteria'];
    final criteria = criteriaRaw is Map
        ? TaskFilterCriteria.fromJson(Map<String, dynamic>.from(criteriaRaw))
        : const TaskFilterCriteria();
    final deleted = entity['deleted'] == true;
    _db.execute(
      '''
      INSERT INTO saved_task_filters(
        id, name, criteria_json, updated_at, version, deleted, dirty
      ) VALUES (?, ?, ?, ?, ?, ?, 0)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        criteria_json = excluded.criteria_json,
        updated_at = excluded.updated_at,
        version = excluded.version,
        deleted = excluded.deleted,
        dirty = 0
      ''',
      [
        id,
        name,
        jsonEncode(criteria.toJson()),
        remoteUpdatedAt,
        remoteVersion,
        deleted ? 1 : 0,
      ],
    );
  }
}
