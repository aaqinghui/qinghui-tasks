// Merges backup metadata without taking over fields owned by existing rows.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskBackupMetadata on TaskRepository {
  void _implEnqueueImportedProject(TaskProject project) {
    if (project.id == 'inbox') return;
    final pending = _db.select(
      "SELECT 1 FROM project_outbox WHERE project_id = ? AND state IN ('pending', 'conflict') LIMIT 1",
      [project.id],
    ).isNotEmpty;
    if (pending) return;
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final mutationId = _uuid.v4();
    _database.transaction(() {
      _db.execute(
        "UPDATE projects SET dirty = 1, folder_dirty=CASE WHEN folder_id='' THEN 0 ELSE 1 END, updated_at = ?, version = 1 WHERE id = ?",
        [now, project.id],
      );
      _db.execute(
        '''
        INSERT INTO project_outbox(
          mutation_id, project_id, operation, base_version, payload, created_at
        ) VALUES (?, ?, 'create', 0, ?, ?)
        ''',
        [
          mutationId,
          project.id,
          jsonEncode({
            'id': project.id,
            'name': project.name,
            'color': project.color,
            'archived': project.archived,
            'folderId': project.folderId.isEmpty ? null : project.folderId,
            'sort': project.sortOrder,
            'mutationId': mutationId,
            'baseVersion': 0,
            'updatedAt': now,
          }),
          now,
        ],
      );
    });
  }

  void _implEnsureCategoryMetadata({
    required String id,
    required String name,
    required String color,
    required String icon,
  }) {
    if (id.isEmpty || name.trim().isEmpty) return;
    _db.execute(
      '''
      INSERT OR IGNORE INTO categories(id, name, color, icon, sort_order)
      VALUES (?, ?, ?, ?, 99)
      ''',
      [id, name.trim(), color, icon],
    );
  }

  void _implImportProjectFolder(ProjectFolder folder) {
    if (folder.id.isEmpty || folder.name.trim().isEmpty) return;
    _db.execute(
      '''
      INSERT INTO project_folders(
        id, parent_id, name, icon, sort_order, collapsed, version,
        updated_at, dirty, deleted_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, NULL)
      ON CONFLICT(id) DO NOTHING
      ''',
      [
        folder.id,
        folder.parentId,
        folder.name.trim(),
        folder.icon.trim().isEmpty ? '📂' : folder.icon.trim(),
        folder.sortOrder,
        folder.collapsed ? 1 : 0,
        folder.version,
        folder.updatedAt,
      ],
    );
  }

  void _implImportCategory(TaskCategory category) {
    if (category.id.isEmpty || category.name.trim().isEmpty) return;
    final rows = _db.select('SELECT * FROM categories WHERE id = ?', [
      category.id,
    ]);
    if (rows.isNotEmpty) {
      final row = rows.single;
      final locallyEdited =
          (row['dirty'] as int? ?? 0) == 1 ||
          (row['updated_at'] as int? ?? 0) > 0;
      if (locallyEdited) return;
    }
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final imported = category.copyWith(
      updatedAt: category.updatedAt > 0 ? category.updatedAt : now,
      dirty: true,
    );
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO categories(
          id, name, color, icon, sort_order, version, updated_at, deleted_at,
          dirty
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          color = excluded.color,
          icon = excluded.icon,
          version = excluded.version,
          updated_at = excluded.updated_at,
          deleted_at = excluded.deleted_at,
          dirty = excluded.dirty
        ''',
        [
          imported.id,
          imported.name.trim(),
          imported.color,
          imported.icon,
          imported.sortOrder,
          imported.version < 1 ? 1 : imported.version,
          imported.updatedAt,
          imported.deletedAt,
          imported.deleted ? 0 : 1,
        ],
      );
      if (!imported.deleted) {
        _enqueueCategoryMutation(imported, deleted: false);
      }
    });
  }

  void _implImportSavedFilter(SavedTaskFilter filter) {
    if (filter.id.isEmpty || filter.name.trim().isEmpty) return;
    final existing = _db.select(
      'SELECT 1 FROM saved_task_filters WHERE id = ?',
      [filter.id],
    ).isNotEmpty;
    if (existing) return;
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO saved_task_filters(
          id, name, criteria_json, updated_at, version, deleted, dirty
        ) VALUES (?, ?, ?, ?, ?, ?, 1)
        ''',
        [
          filter.id,
          filter.name.trim(),
          jsonEncode(filter.criteria.toJson()),
          filter.updatedAt > 0
              ? filter.updatedAt
              : _clock().toUtc().millisecondsSinceEpoch,
          filter.version < 1 ? 1 : filter.version,
          filter.deleted ? 1 : 0,
        ],
      );
      if (!filter.deleted) _enqueueFilterMutation(filter);
    });
  }

  void _implImportTagMetadata(TaskTag tag) {
    if (tag.id.isEmpty || tag.projectId.isEmpty || tag.name.trim().isEmpty) {
      return;
    }
    if (findOrganizerDocument('tag', tag.id, includeDeleted: true) != null) {
      return;
    }
    final duplicate = listTags(projectId: tag.projectId, includeDeleted: true)
        .any(
          (existing) =>
              !tag.deleted &&
              !existing.deleted &&
              existing.id != tag.id &&
              existing.name.toLowerCase() == tag.name.trim().toLowerCase(),
        );
    if (duplicate) return;
    saveOrganizerDocument(
      kind: 'tag',
      id: tag.id,
      data: {
        'projectId': tag.projectId,
        'name': tag.name.trim(),
        'color': tag.color,
        'deleted': tag.deleted,
      },
      deleted: tag.deleted,
    );
  }
}
