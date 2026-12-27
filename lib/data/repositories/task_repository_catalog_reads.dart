// Reads and decodes the local list, folder, category, filter and tag catalog.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskCatalogReads on TaskRepository {
  // Missing parents are virtual roots. Keep the stored reference for a later
  // parent page or a rejected deletion, including in the offline editor.
  Set<String> _visibleFolderIds() => _db
      .select('SELECT id FROM project_folders WHERE deleted_at IS NULL')
      .map((r) => r['id'] as String)
      .toSet();

  List<TaskProject> _implListProjects({bool includeArchived = false}) {
    final folders = _visibleFolderIds();
    final rows = _db.select(
      includeArchived
          ? 'SELECT * FROM projects ORDER BY sort_order ASC, name ASC'
          : 'SELECT * FROM projects WHERE archived = 0 ORDER BY sort_order ASC, name ASC',
    );
    return rows
        .map(
          (row) => TaskProject(
            id: row['id'] as String,
            name: row['name'] as String,
            color: row['color'] as String,
            icon: row['icon'] as String? ?? '',
            sortOrder: row['sort_order'] as int,
            archived: (row['archived'] as int) == 1,
            folderId: folders.contains(row['folder_id'])
                ? row['folder_id'] as String
                : '',
            version: row['version'] as int? ?? 1,
            updatedAt: row['updated_at'] as int? ?? 0,
            dirty: (row['dirty'] as int? ?? 0) == 1,
            folderDirty: (row['folder_dirty'] as int? ?? 0) == 1,
          ),
        )
        .toList(growable: false);
  }

  List<TaskCategory> _implListCategories({bool includeDeleted = false}) {
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM categories ORDER BY sort_order ASC, name ASC'
          : 'SELECT * FROM categories WHERE deleted_at IS NULL '
                'ORDER BY sort_order ASC, name ASC',
    );
    return rows
        .map(
          (row) => TaskCategory(
            id: row['id'] as String,
            name: row['name'] as String,
            color: row['color'] as String,
            icon: row['icon'] as String,
            sortOrder: row['sort_order'] as int,
            version: row['version'] as int? ?? 1,
            updatedAt: row['updated_at'] as int? ?? 0,
            deletedAt: row['deleted_at'] as int?,
            dirty: (row['dirty'] as int? ?? 0) == 1,
          ),
        )
        .toList(growable: false);
  }

  List<ProjectFolder> _implListProjectFolders({bool includeDeleted = false}) {
    final folders = _visibleFolderIds();
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM project_folders ORDER BY sort_order ASC, name ASC, id ASC'
          : 'SELECT * FROM project_folders WHERE deleted_at IS NULL '
                'ORDER BY sort_order ASC, name ASC, id ASC',
    );
    return rows
        .map(
          (row) => ProjectFolder(
            id: row['id'] as String,
            name: row['name'] as String,
            parentId: includeDeleted || folders.contains(row['parent_id'])
                ? row['parent_id'] as String
                : '',
            icon: row['icon'] as String? ?? '📂',
            sortOrder: row['sort_order'] as int? ?? 0,
            collapsed: (row['collapsed'] as int? ?? 0) == 1,
            version: row['version'] as int? ?? 1,
            updatedAt: row['updated_at'] as int? ?? 0,
            dirty: (row['dirty'] as int? ?? 0) == 1,
          ),
        )
        .toList(growable: false);
  }

  List<TaskTag> _implListTags({
    String? projectId,
    bool includeDeleted = false,
  }) {
    final result = <TaskTag>[];
    for (final document in listOrganizerDocuments(
      'tag',
      includeDeleted: includeDeleted,
    )) {
      final data = document.data;
      final id = data['id'] is String ? data['id'] as String : document.id;
      final name = (data['name'] as String? ?? '').trim();
      final tagProjectId = data['projectId'] as String? ?? '';
      if (id.isEmpty || name.isEmpty || tagProjectId.isEmpty) continue;
      if (projectId != null && tagProjectId != projectId) continue;
      result.add(
        TaskTag(
          id: id,
          projectId: tagProjectId,
          name: name,
          color: data['color'] as String? ?? '#4D6EF5',
          version: document.version,
          deleted: document.deleted || data['deleted'] == true,
        ),
      );
    }
    result.sort((left, right) {
      final byName = left.name.toLowerCase().compareTo(
        right.name.toLowerCase(),
      );
      return byName != 0 ? byName : left.id.compareTo(right.id);
    });
    return result;
  }

  List<SavedTaskFilter> _implListSavedFilters({bool includeDeleted = false}) {
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM saved_task_filters ORDER BY name COLLATE NOCASE ASC, id ASC'
          : 'SELECT * FROM saved_task_filters WHERE deleted = 0 '
                'ORDER BY name COLLATE NOCASE ASC, id ASC',
    );
    final result = <SavedTaskFilter>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row['criteria_json'] as String);
        if (decoded is! Map) continue;
        result.add(
          SavedTaskFilter(
            id: row['id'] as String,
            name: row['name'] as String,
            criteria: TaskFilterCriteria.fromJson(
              Map<String, dynamic>.from(decoded),
            ),
            updatedAt: row['updated_at'] as int,
            version: row['version'] as int? ?? 1,
            deleted: (row['deleted'] as int? ?? 0) == 1,
            dirty: (row['dirty'] as int? ?? 0) == 1,
          ),
        );
      } on FormatException {
        continue;
      }
    }
    return result;
  }

  ProjectFolder? _implFindProjectFolder(
    String id, {
    bool includeDeleted = false,
  }) {
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM project_folders WHERE id = ?'
          : 'SELECT * FROM project_folders WHERE id = ? AND deleted_at IS NULL',
      [id],
    );
    if (rows.isEmpty) return null;
    return listProjectFolders(
      includeDeleted: includeDeleted,
    ).where((folder) => folder.id == id).firstOrNull;
  }
}
