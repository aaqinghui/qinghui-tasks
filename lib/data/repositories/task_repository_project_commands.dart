// Queues project content and defers placement-only changes until capability discovery.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskProjectCommands on TaskRepository {
  TaskProject _implCreateProject({
    required String name,
    String color = '#4D6EF5',
    String icon = '',
    String folderId = '',
  }) {
    final normalized = name.trim();
    if (normalized.isEmpty) {
      throw const TaskValidationException('清单名称不能为空');
    }
    final normalizedFolderId = folderId.trim();
    if (normalizedFolderId.isNotEmpty &&
        findProjectFolder(normalizedFolderId) == null) {
      throw const TaskValidationException('所选文件夹不存在');
    }
    final duplicate = _db.select(
      'SELECT 1 FROM projects WHERE lower(name) = lower(?) AND archived = 0',
      [normalized],
    ).isNotEmpty;
    if (duplicate) {
      throw const TaskValidationException('已有同名清单');
    }
    final id = _uuid.v4();
    final maxOrder =
        _db.select(
              'SELECT coalesce(max(sort_order), 0) AS value FROM projects WHERE id != ?',
              ['inbox'],
            ).single['value']
            as int;
    final project = TaskProject(
      id: id,
      name: normalized,
      color: color,
      icon: icon,
      sortOrder: maxOrder + 10,
      folderId: normalizedFolderId,
      folderDirty: normalizedFolderId.isNotEmpty,
    );
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final mutationId = _uuid.v4();
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO projects(
          id, name, color, icon, sort_order, archived, version, dirty,
          updated_at, folder_id, folder_dirty
        ) VALUES (?, ?, ?, ?, ?, 0, 1, 1, ?, ?, ?)
        ''',
        [
          project.id,
          project.name,
          project.color,
          project.icon,
          project.sortOrder,
          now,
          project.folderId,
          project.folderDirty ? 1 : 0,
        ],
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
            'archived': false,
            'folderId': project.folderId.isEmpty ? null : project.folderId,
            'sort': project.sortOrder,
            'mutationId': mutationId,
            'baseVersion': 0,
            'updatedAt': now,
          }),
          now,
        ],
      );
      _record(
        'projectCreate',
        mutationId,
        projectAfter: project.id,
        after: project.name,
      );
    });
    return project;
  }

  TaskProject _implUpdateProject({
    required String id,
    String? name,
    String? color,
    bool? archived,
    String? folderId,
  }) {
    final rows = _db.select('SELECT * FROM projects WHERE id = ?', [id]);
    if (rows.isEmpty) {
      throw const TaskValidationException('清单不存在');
    }
    if (id == 'inbox') {
      throw const TaskValidationException('收集箱是系统清单，不能修改');
    }
    final conflicted = _db.select(
      "SELECT 1 FROM project_outbox WHERE project_id = ? "
      "AND state = 'conflict' LIMIT 1",
      [id],
    ).isNotEmpty;
    if (conflicted) {
      throw const TaskValidationException('请先解决该清单的同步冲突，再继续修改');
    }
    final row = rows.single;
    final normalizedName = (name ?? row['name'] as String).trim();
    if (normalizedName.isEmpty || normalizedName.runes.length > 120) {
      throw const TaskValidationException('清单名称需为 1 到 120 个字符');
    }
    final nextColor = (color ?? row['color'] as String).trim();
    if (!RegExp(r'^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$').hasMatch(nextColor)) {
      throw const TaskValidationException('清单颜色格式无效');
    }
    final nextArchived = archived ?? ((row['archived'] as int) == 1);
    final currentFolderId = row['folder_id'] as String? ?? '';
    final nextFolderId = folderId?.trim() ?? currentFolderId;
    if (nextFolderId.isNotEmpty &&
        nextFolderId != currentFolderId &&
        findProjectFolder(nextFolderId) == null) {
      throw const TaskValidationException('所选文件夹不存在');
    }
    final folderChanged = nextFolderId != currentFolderId;
    final nextFolderDirty =
        (row['folder_dirty'] as int? ?? 0) == 1 || folderChanged;
    if (!nextArchived) {
      final duplicate = _db.select(
        'SELECT 1 FROM projects WHERE lower(name) = lower(?) '
        'AND archived = 0 AND id != ?',
        [normalizedName, id],
      ).isNotEmpty;
      if (duplicate) throw const TaskValidationException('已有同名清单');
    }
    final baseVersion = row['version'] as int;
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final remoteContentChanged =
        normalizedName != (row['name'] as String) ||
        nextColor != (row['color'] as String) ||
        nextArchived != ((row['archived'] as int) == 1);
    if (!remoteContentChanged) {
      if (folderChanged) {
        _db.execute(
          'UPDATE projects SET folder_id = ?, folder_dirty = 1,updated_at=? WHERE id = ?',
          [nextFolderId, now, id],
        );
      }
      return TaskProject(
        id: id,
        name: normalizedName,
        color: nextColor,
        icon: row['icon'] as String? ?? '',
        sortOrder: row['sort_order'] as int,
        archived: nextArchived,
        folderId: nextFolderId,
        version: baseVersion,
        updatedAt: folderChanged ? now : row['updated_at'] as int? ?? 0,
        dirty: (row['dirty'] as int? ?? 0) == 1,
        folderDirty: nextFolderDirty,
      );
    }
    final mutationId = _uuid.v4();
    final payload = {
      'id': id,
      'name': normalizedName,
      'color': nextColor,
      'archived': nextArchived,
      'folderId': nextFolderId.isEmpty ? null : nextFolderId,
      'sort': row['sort_order'],
      'mutationId': mutationId,
      'baseVersion': baseVersion,
      'updatedAt': now,
    };
    _database.transaction(() {
      _db.execute(
        '''
        UPDATE projects
        SET name = ?, color = ?, archived = ?, version = ?, dirty = 1,
            updated_at = ?, folder_id = ?, folder_dirty = ?
        WHERE id = ?
        ''',
        [
          normalizedName,
          nextColor,
          nextArchived ? 1 : 0,
          baseVersion + 1,
          now,
          nextFolderId,
          nextFolderDirty ? 1 : 0,
          id,
        ],
      );
      _db.execute(
        '''
        INSERT INTO project_outbox(
          mutation_id, project_id, operation, base_version, payload, created_at
        ) VALUES (?, ?, 'update', ?, ?, ?)
        ''',
        [mutationId, id, baseVersion, jsonEncode(payload), now],
      );
      if (normalizedName != row['name']) {
        _record(
          'projectName',
          mutationId,
          projectAfter: id,
          before: row['name'] as String,
          after: normalizedName,
        );
      }
      if (nextArchived != (row['archived'] == 1)) {
        _record(
          nextArchived ? 'archive' : 'unarchive',
          mutationId,
          projectAfter: id,
        );
      }
    });
    return TaskProject(
      id: id,
      name: normalizedName,
      color: nextColor,
      icon: row['icon'] as String? ?? '',
      sortOrder: row['sort_order'] as int,
      archived: nextArchived,
      folderId: nextFolderId,
      version: baseVersion + 1,
      updatedAt: now,
      dirty: true,
      folderDirty: nextFolderDirty,
    );
  }

  bool _implEnsureProjectMetadata({
    required String id,
    required String name,
    String color = '#4772FA',
    int sortOrder = 0,
    bool archived = false,
    String folderId = '',
  }) {
    if (id.isEmpty || name.trim().isEmpty) return false;
    final existed = _db.select('SELECT 1 FROM projects WHERE id = ?', [
      id,
    ]).isNotEmpty;
    _db.execute(
      '''
      INSERT INTO projects(
        id, name, color, icon, sort_order, archived, folder_id
      )
      VALUES (?, ?, ?, '', ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = CASE WHEN projects.name = projects.id THEN excluded.name ELSE projects.name END,
        color = CASE WHEN projects.name = projects.id THEN excluded.color ELSE projects.color END
      ''',
      [id, name.trim(), color, sortOrder, archived ? 1 : 0, folderId],
    );
    return !existed;
  }
}
