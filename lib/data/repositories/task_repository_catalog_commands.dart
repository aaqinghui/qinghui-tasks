// Local catalog commands preserve metadata validation and outbox writes.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskCatalogCommands on TaskRepository {
  ProjectFolder _implSaveProjectFolder({
    String? id,
    required String name,
    String parentId = '',
    String icon = '📂',
    int? sortOrder,
    bool? collapsed,
  }) {
    final normalized = name.trim();
    if (normalized.isEmpty ||
        normalized.runes.length > 80 ||
        RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(normalized)) {
      throw const TaskValidationException('文件夹名称需为 1 到 80 个字符');
    }
    final normalizedIcon = icon.trim().isEmpty ? '📂' : icon.trim();
    if (normalizedIcon.runes.length > 16 || (sortOrder ?? 0) < 0) {
      throw const TaskValidationException('文件夹图标或排序无效');
    }
    final existing = id == null ? null : findProjectFolder(id);
    final folderId = existing?.id ?? id ?? _uuid.v4();
    if (id != null && existing == null) {
      throw const TaskValidationException('文件夹不存在');
    }
    final storedParent = existing == null
        ? ''
        : _folderRow(existing.id)['parent_id'] as String;
    final nextParent =
        parentId.trim().isEmpty &&
            storedParent.isNotEmpty &&
            findProjectFolder(storedParent) == null
        ? storedParent
        : parentId.trim();
    if (nextParent == folderId) {
      throw const TaskValidationException('文件夹不能包含自身');
    }
    if (nextParent.isNotEmpty && nextParent != storedParent) {
      final parent = findProjectFolder(nextParent);
      if (parent == null) {
        throw const TaskValidationException('上级文件夹不存在');
      }
      var cursor = parent;
      final visited = <String>{};
      while (cursor.parentId.isNotEmpty && visited.add(cursor.id)) {
        if (cursor.parentId == folderId) {
          throw const TaskValidationException('文件夹不能移动到自己的子文件夹');
        }
        final ancestor = findProjectFolder(cursor.parentId);
        if (ancestor == null) break;
        cursor = ancestor;
      }
    }
    final duplicate = listProjectFolders().any(
      (folder) =>
          folder.id != folderId &&
          folder.parentId == nextParent &&
          folder.name.toLowerCase() == normalized.toLowerCase(),
    );
    if (duplicate) throw const TaskValidationException('同一层级已有同名文件夹');
    final nextSort =
        sortOrder ??
        existing?.sortOrder ??
        (_db
                    .select(
                      'SELECT coalesce(max(sort_order), 0) AS value FROM project_folders',
                    )
                    .single['value']
                as int) +
            10;
    if (existing != null &&
        existing.name == normalized &&
        existing.icon == normalizedIcon &&
        storedParent == nextParent &&
        existing.sortOrder == nextSort &&
        (collapsed == null || collapsed == existing.collapsed)) {
      return existing;
    }
    final now = _clock().toUtc().millisecondsSinceEpoch;
    _db.execute(
      '''
      INSERT INTO project_folders(
        id, parent_id, name, icon, sort_order, collapsed, version,
        updated_at, dirty, deleted_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, NULL)
      ON CONFLICT(id) DO UPDATE SET
        parent_id = excluded.parent_id,
        name = excluded.name,
        icon = excluded.icon,
        sort_order = excluded.sort_order,
        collapsed = excluded.collapsed,
        version = excluded.version,
        updated_at = excluded.updated_at,
        dirty = 1,
        deleted_at = NULL
      ''',
      [
        folderId,
        nextParent,
        normalized,
        normalizedIcon,
        nextSort,
        (collapsed ?? existing?.collapsed ?? false) ? 1 : 0,
        (existing?.version ?? 0) + 1,
        now,
      ],
    );
    _queueFolder(
      folderId,
      existing == null || existing.dirty ? 0 : existing.version,
    );
    return ProjectFolder(
      id: folderId,
      name: normalized,
      parentId: nextParent,
      icon: normalizedIcon,
      sortOrder: nextSort,
      collapsed: collapsed ?? existing?.collapsed ?? false,
      version: (existing?.version ?? 0) + 1,
      updatedAt: now,
      dirty: true,
    );
  }

  void _implDeleteProjectFolder(String id) {
    final existing = findProjectFolder(id);
    if (existing == null) return;
    _database.transaction(() {
      final now = _clock().toUtc().millisecondsSinceEpoch;
      _db.execute(
        'UPDATE project_folders SET deleted_at=?,updated_at=?,dirty=1,version=version+1 WHERE id=?',
        [now, now, id],
      );
      _queueFolder(id, existing.dirty ? 0 : existing.version);
    });
  }

  ProjectFolder _implToggleProjectFolderCollapsed(String id, bool collapsed) {
    final existing = findProjectFolder(id);
    if (existing == null) throw const TaskValidationException('文件夹不存在');
    if (existing.collapsed == collapsed) return existing;
    _db.execute(
      'UPDATE project_folders SET collapsed=?,dirty=1,updated_at=?,version=version+1 WHERE id=?',
      [collapsed ? 1 : 0, _clock().toUtc().millisecondsSinceEpoch, id],
    );
    _queueFolder(id, existing.dirty ? 0 : existing.version);
    return findProjectFolder(id)!;
  }

  TaskCategory _implCreateCategory({
    required String name,
    String color = '#4D6EF5',
    String icon = '📌',
  }) {
    final normalized = _validateCategoryName(name);
    _validateColor(color, '分类颜色格式无效');
    final normalizedIcon = icon.trim();
    if (normalizedIcon.runes.length > 16) {
      throw const TaskValidationException('分类图标最多 16 个字符');
    }
    final duplicate = listCategories().any(
      (category) => category.name.toLowerCase() == normalized.toLowerCase(),
    );
    if (duplicate) throw const TaskValidationException('已有同名分类');
    final id = _uuid.v4();
    final sortOrder =
        (_db
                .select(
                  'SELECT coalesce(max(sort_order), 0) AS value FROM categories',
                )
                .single['value']
            as int) +
        10;
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final category = TaskCategory(
      id: id,
      name: normalized,
      color: color,
      icon: normalizedIcon,
      sortOrder: sortOrder,
      version: 1,
      updatedAt: now,
      dirty: true,
    );
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO categories(
          id, name, color, icon, sort_order, version, updated_at, dirty
        ) VALUES (?, ?, ?, ?, ?, 1, ?, 1)
        ''',
        [id, normalized, color, normalizedIcon, sortOrder, now],
      );
      _enqueueCategoryMutation(category, deleted: false);
    });
    return category;
  }

  TaskCategory _implUpdateCategory(
    String id, {
    String? name,
    String? color,
    String? icon,
  }) {
    final existing = listCategories(
      includeDeleted: true,
    ).where((category) => category.id == id && !category.deleted).firstOrNull;
    if (existing == null) {
      throw const TaskValidationException('分类不存在');
    }
    final normalized = _validateCategoryName(name ?? existing.name);
    final nextColor = color ?? existing.color;
    _validateColor(nextColor, '分类颜色格式无效');
    final normalizedIcon = (icon ?? existing.icon).trim();
    if (normalizedIcon.runes.length > 16) {
      throw const TaskValidationException('分类图标最多 16 个字符');
    }
    final duplicate = listCategories().any(
      (category) =>
          category.id != id &&
          category.name.toLowerCase() == normalized.toLowerCase(),
    );
    if (duplicate) throw const TaskValidationException('已有同名分类');
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final updated = existing.copyWith(
      name: normalized,
      color: nextColor,
      icon: normalizedIcon,
      version: existing.version + 1,
      updatedAt: now,
      dirty: true,
    );
    _database.transaction(() {
      _db.execute(
        '''
        UPDATE categories
        SET name = ?, color = ?, icon = ?, version = ?, updated_at = ?,
            dirty = 1, deleted_at = NULL
        WHERE id = ?
        ''',
        [normalized, nextColor, normalizedIcon, updated.version, now, id],
      );
      _enqueueCategoryMutation(updated, deleted: false);
    });
    return updated;
  }

  TaskCategory _implDeleteCategory(String id) {
    final existing = listCategories(
      includeDeleted: true,
    ).where((category) => category.id == id && !category.deleted).firstOrNull;
    if (existing == null) {
      throw const TaskValidationException('分类不存在');
    }
    final inUse = _db.select(
      'SELECT 1 FROM tasks WHERE category_id = ? AND deleted_at IS NULL LIMIT 1',
      [id],
    ).isNotEmpty;
    if (inUse) {
      throw const TaskValidationException('仍有任务使用此分类，请先调整任务分类');
    }
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final deleted = existing.copyWith(
      version: existing.version + 1,
      updatedAt: now,
      deletedAt: now,
      dirty: true,
    );
    _database.transaction(() {
      _db.execute(
        '''
        UPDATE categories
        SET version = ?, updated_at = ?, deleted_at = ?, dirty = 1
        WHERE id = ?
        ''',
        [deleted.version, now, now, id],
      );
      _enqueueCategoryMutation(deleted, deleted: true);
    });
    return deleted;
  }

  SavedTaskFilter _implSaveSavedFilter({
    String? id,
    required String name,
    required TaskFilterCriteria criteria,
  }) {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.runes.length > 120) {
      throw const TaskValidationException('筛选器名称需为 1 到 120 个字符');
    }
    final existing = id == null
        ? null
        : listSavedFilters(
            includeDeleted: true,
          ).where((filter) => filter.id == id).firstOrNull;
    if (id != null && (existing == null || existing.deleted)) {
      throw const TaskValidationException('筛选器不存在');
    }
    final filterId = existing?.id ?? id ?? 'filter_${_uuid.v4()}';
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final updatedAt = now > (existing?.updatedAt ?? 0)
        ? now
        : (existing?.updatedAt ?? 0) + 1;
    final filter = SavedTaskFilter(
      id: filterId,
      name: normalized,
      criteria: criteria,
      updatedAt: updatedAt,
      version: (existing?.version ?? 0) + 1,
      dirty: true,
    );
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO saved_task_filters(
          id, name, criteria_json, updated_at, version, deleted, dirty
        ) VALUES (?, ?, ?, ?, ?, 0, 1)
        ON CONFLICT(id) DO UPDATE SET
          name = excluded.name,
          criteria_json = excluded.criteria_json,
          updated_at = excluded.updated_at,
          version = excluded.version,
          deleted = 0,
          dirty = 1
        ''',
        [
          filter.id,
          filter.name,
          jsonEncode(criteria.toJson()),
          filter.updatedAt,
          filter.version,
        ],
      );
      _enqueueFilterMutation(filter);
    });
    return filter;
  }

  SavedTaskFilter _implDeleteSavedFilter(String id) {
    final existing = listSavedFilters(
      includeDeleted: true,
    ).where((filter) => filter.id == id && !filter.deleted).firstOrNull;
    if (existing == null) {
      throw const TaskValidationException('筛选器不存在');
    }
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final deleted = existing.copyWith(
      updatedAt: now > existing.updatedAt ? now : existing.updatedAt + 1,
      version: existing.version + 1,
      deleted: true,
      dirty: true,
    );
    _database.transaction(() {
      _db.execute(
        '''
        UPDATE saved_task_filters
        SET name = ?, criteria_json = ?, updated_at = ?, version = ?,
            deleted = 1, dirty = 1
        WHERE id = ?
        ''',
        [
          deleted.name,
          jsonEncode(deleted.criteria.toJson()),
          deleted.updatedAt,
          deleted.version,
          id,
        ],
      );
      _enqueueFilterMutation(deleted);
    });
    return deleted;
  }

  TaskTag _implSaveTag({
    String? id,
    required String projectId,
    required String name,
    String color = '#4D6EF5',
  }) {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.runes.length > 120) {
      throw const TaskValidationException('标签名称需为 1 到 120 个字符');
    }
    _validateColor(color, '标签颜色格式无效');
    final projectExists = _db.select('SELECT 1 FROM projects WHERE id = ?', [
      projectId,
    ]).isNotEmpty;
    if (!projectExists) throw const TaskValidationException('所属清单不存在');
    final existing = id == null
        ? null
        : findOrganizerDocument('tag', id, includeDeleted: true);
    if (id != null && existing == null) {
      throw const TaskValidationException('标签不存在');
    }
    final duplicate = listTags(projectId: projectId).any(
      (tag) =>
          tag.id != (id ?? '') &&
          tag.name.toLowerCase() == normalized.toLowerCase(),
    );
    if (duplicate) throw const TaskValidationException('该清单已有同名标签');
    final tagId = id ?? _uuid.v4();
    final data = <String, dynamic>{
      'projectId': projectId,
      'name': normalized,
      'color': color,
      'deleted': false,
    };
    final saved = _database.transaction(() {
      final result = saveOrganizerDocument(
        kind: 'tag',
        id: tagId,
        data: data,
        deleted: false,
      );
      final oldName = existing?.data['name'];
      if (existing != null &&
          !existing.deleted &&
          existing.data['projectId'] == projectId &&
          oldName is String &&
          oldName != normalized) {
        _bindRenamedTag(projectId, tagId, oldName);
      }
      return result;
    });
    return TaskTag(
      id: tagId,
      projectId: projectId,
      name: normalized,
      color: color,
      version: saved.version,
    );
  }

  // Old tasks can carry either a name or an ID. Bind only references owned
  // by this project, including explicitly moved instances, before commit.
  void _bindRenamedTag(String projectId, String tagId, String oldName) {
    final normalized = oldName.toLowerCase();
    List<String> bind(List<String> values) => values
        .map((v) => v.toLowerCase() == normalized ? tagId : v)
        .toSet()
        .toList();
    bool needsId(Iterable<String> values) =>
        values.any((v) => v != tagId && v.toLowerCase() == normalized);
    for (final task in listActive()) {
      final root = task.projectId == projectId && needsId(task.labels);
      final raw = task.repeatConfig['instances'];
      Map<String, dynamic>? edits;
      if (raw is Map) {
        for (final entry in raw.entries) {
          final instance = entry.value;
          if (instance is! Map ||
              (instance['projectId'] ?? task.projectId) != projectId) {
            continue;
          }
          final values = instance['tagIds'] ?? instance['tagNames'];
          if (values is! List || !needsId(values.whereType<String>())) continue;
          final updated = Map<String, dynamic>.from(instance)
            ..remove('tagNames');
          updated['tagIds'] = bind(values.whereType<String>().toList());
          (edits ??= Map<String, dynamic>.from(raw))[entry.key as String] =
              updated;
        }
      }
      if (!root && edits == null) continue;
      _saveTask(
        task.copyWith(
          labels: root ? bind(task.labels) : task.labels,
          repeatConfig: edits == null
              ? task.repeatConfig
              : {...task.repeatConfig, 'instances': edits},
        ),
      );
    }
  }

  TaskTag _implDeleteTag(String id) {
    final existing = findOrganizerDocument('tag', id, includeDeleted: true);
    final data = existing?.data;
    if (existing == null || data == null || data['deleted'] == true) {
      throw const TaskValidationException('标签不存在');
    }
    final deletedData = {...data, 'deleted': true};
    final saved = saveOrganizerDocument(
      kind: 'tag',
      id: id,
      data: deletedData,
      deleted: true,
    );
    return TaskTag(
      id: id,
      projectId: data['projectId'] as String? ?? '',
      name: data['name'] as String? ?? '',
      color: data['color'] as String? ?? '#4D6EF5',
      version: saved.version,
      deleted: true,
    );
  }
}
