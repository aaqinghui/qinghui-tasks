// SQLite source of truth for tasks, metadata, backups, outbox and agent ledger.
// Writes use one transaction for the business row, relations and sync mutations;
// conflict quarantine keeps unresolved entities out of later pushes. Echo
// acknowledgement protects newer local edits and replays restore content safely.
// Keep protocol fields aligned with the shared sync contract and Go server DTOs.
import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/task.dart';
import '../../domain/models/task_draft.dart';
import '../../domain/models/sync_state.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/agent.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/generated/qh_control_policy.dart';
import '../../domain/services/manual_sort.dart';
import '../../domain/services/recurrence.dart';
import '../../domain/services/system_timezone.dart';
import '../../domain/services/task_definition.dart';
import '../database/qh_database.dart';
import '../sync/task_sync_payload.dart';

part 'task_repository_scheduling.dart';

typedef TaskTarget = ({String id, String? occurrenceDate});
typedef TaskRescheduleTarget = ({String id, String? occurrenceDate});

/// Single SQLite data boundary for tasks, metadata, backups and sync queues.
class TaskRepository {
  TaskRepository(
    this._database, {
    Uuid uuid = const Uuid(),
    DateTime Function()? clock,
  }) : _uuid = uuid,
       _clock = clock ?? DateTime.now;

  final QhDatabase _database;
  final Uuid _uuid;
  final DateTime Function() _clock;

  Database get _db => _database.raw;

  T runInTransaction<T>(T Function() action) => _database.transaction(action);

  static const organizerKinds = {'dayPlan', 'listTemplate', 'boardColumns'};
  static const organizerSyncKinds = {
    'dayPlan',
    'listTemplate',
    'boardColumns',
    'tag',
  };
  static const organizerStoredKinds = {...organizerKinds, 'tag'};

  List<Task> listActive() {
    final rows = _db.select('''
      SELECT * FROM tasks
      WHERE deleted_at IS NULL AND purged_at IS NULL
      ORDER BY pinned DESC, sort_order ASC, created_at DESC, id ASC
    ''');
    return _withRelations(rows);
  }

  List<Task> listTrash() {
    final rows = _db.select('''
      SELECT * FROM tasks
      WHERE deleted_at IS NOT NULL AND purged_at IS NULL
      ORDER BY deleted_at DESC, id ASC
    ''');
    return _withRelations(rows);
  }

  List<Task> listAllForBackup() {
    return _withRelations(
      _db.select('SELECT * FROM tasks ORDER BY created_at ASC, id ASC'),
    );
  }

  Task? findById(String id, {bool includeDeleted = true}) {
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM tasks WHERE id = ?'
          : 'SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL AND purged_at IS NULL',
      [id],
    );
    if (rows.isEmpty) return null;
    return _withRelations(rows).single;
  }

  List<TaskProject> listProjects({bool includeArchived = false}) {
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
            folderId: row['folder_id'] as String? ?? '',
            version: row['version'] as int? ?? 1,
            updatedAt: row['updated_at'] as int? ?? 0,
            dirty: (row['dirty'] as int? ?? 0) == 1,
            folderDirty: (row['folder_dirty'] as int? ?? 0) == 1,
          ),
        )
        .toList(growable: false);
  }

  List<TaskCategory> listCategories({bool includeDeleted = false}) {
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

  List<ProjectFolder> listProjectFolders({bool includeDeleted = false}) {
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
            parentId: row['parent_id'] as String? ?? '',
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

  List<TaskTag> listTags({String? projectId, bool includeDeleted = false}) {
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

  List<SavedTaskFilter> listSavedFilters({bool includeDeleted = false}) {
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

  ProjectFolder? findProjectFolder(String id, {bool includeDeleted = false}) {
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

  ProjectFolder saveProjectFolder({
    String? id,
    required String name,
    String parentId = '',
    String icon = '📂',
    int? sortOrder,
    bool? collapsed,
  }) {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.runes.length > 80) {
      throw const TaskValidationException('文件夹名称需为 1 到 80 个字符');
    }
    final normalizedIcon = icon.trim().isEmpty ? '📂' : icon.trim();
    final existing = id == null ? null : findProjectFolder(id);
    final folderId = existing?.id ?? id ?? _uuid.v4();
    if (id != null && existing == null) {
      throw const TaskValidationException('文件夹不存在');
    }
    final nextParent = parentId.trim();
    if (nextParent == folderId) {
      throw const TaskValidationException('文件夹不能包含自身');
    }
    if (nextParent.isNotEmpty) {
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

  void deleteProjectFolder(String id) {
    final existing = findProjectFolder(id);
    if (existing == null) return;
    _database.transaction(() {
      _db.execute(
        "UPDATE project_folders SET parent_id = '' WHERE parent_id = ?",
        [id],
      );
      _db.execute(
        "UPDATE projects SET folder_id = '', folder_dirty = 1 WHERE folder_id = ?",
        [id],
      );
      _db.execute('DELETE FROM project_folders WHERE id = ?', [id]);
    });
  }

  ProjectFolder toggleProjectFolderCollapsed(String id, bool collapsed) {
    final existing = findProjectFolder(id);
    if (existing == null) {
      throw const TaskValidationException('文件夹不存在');
    }
    _db.execute(
      'UPDATE project_folders SET collapsed = ?, dirty = 1, updated_at = ? WHERE id = ?',
      [collapsed ? 1 : 0, _clock().toUtc().millisecondsSinceEpoch, id],
    );
    return existing.copyWith(collapsed: collapsed, dirty: true);
  }

  TaskCategory createCategory({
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

  TaskCategory updateCategory(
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

  TaskCategory deleteCategory(String id) {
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

  SavedTaskFilter saveSavedFilter({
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

  SavedTaskFilter deleteSavedFilter(String id) {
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

  TaskTag saveTag({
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
    final saved = saveOrganizerDocument(
      kind: 'tag',
      id: tagId,
      data: data,
      deleted: false,
    );
    return TaskTag(
      id: tagId,
      projectId: projectId,
      name: normalized,
      color: color,
      version: saved.version,
    );
  }

  TaskTag deleteTag(String id) {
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

  TaskProject createProject({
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
            'mutationId': mutationId,
            'baseVersion': 0,
            'updatedAt': now,
          }),
          now,
        ],
      );
    });
    return project;
  }

  TaskProject updateProject({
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
    if (nextFolderId.isNotEmpty && findProjectFolder(nextFolderId) == null) {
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
          'UPDATE projects SET folder_id = ?, folder_dirty = 1 WHERE id = ?',
          [nextFolderId, id],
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
        updatedAt: row['updated_at'] as int? ?? 0,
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

  bool ensureProjectMetadata({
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

  void enqueueImportedProject(TaskProject project) {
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
        'UPDATE projects SET dirty = 1, updated_at = ?, version = 1 WHERE id = ?',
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
            'mutationId': mutationId,
            'baseVersion': 0,
            'updatedAt': now,
          }),
          now,
        ],
      );
    });
  }

  void ensureCategoryMetadata({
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

  void importProjectFolder(ProjectFolder folder) {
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

  void importCategory(TaskCategory category) {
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

  void importSavedFilter(SavedTaskFilter filter) {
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

  void importTagMetadata(TaskTag tag) {
    if (tag.id.isEmpty || tag.projectId.isEmpty || tag.name.trim().isEmpty) {
      return;
    }
    if (findOrganizerDocument('tag', tag.id, includeDeleted: true) != null) {
      return;
    }
    final duplicate = listTags(projectId: tag.projectId, includeDeleted: true)
        .any(
          (existing) =>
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

  void applyRemoteMetadata(Map<String, dynamic> metadata) {
    _database.transaction(() {
      final projects = metadata['projects'];
      if (projects is List) {
        for (final raw in projects.whereType<Map>()) {
          final project = Map<String, dynamic>.from(raw);
          _applyRemoteProjectMetadata(project);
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
      final folders = metadata['folders'];
      if (folders is List) {
        for (final raw in folders.whereType<Map>()) {
          _applyRemoteFolder(Map<String, dynamic>.from(raw));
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

  void applyRemoteCategory(
    Map<String, dynamic> entity, {
    required bool deleted,
  }) {
    _database.transaction(() => _applyRemoteCategory(entity, deleted: deleted));
  }

  void applyRemoteFilters(Iterable<Map<String, dynamic>> filters) {
    _database.transaction(() {
      for (final filter in filters) {
        _applyRemoteFilter(filter);
      }
    });
  }

  void _applyRemoteProjectMetadata(Map<String, dynamic> entity) {
    final id = entity['id'] as String? ?? '';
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
    final remoteFolder = entity['folderId'] is String
        ? entity['folderId'] as String
        : '';
    final remoteSort = entity['sort'] is num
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
    final localUpdatedAt = row['updated_at'] as int? ?? 0;
    final localVersion = row['version'] as int? ?? 0;
    if (localUpdatedAt > remoteModifiedAt ||
        (localUpdatedAt == remoteModifiedAt && localVersion > remoteVersion)) {
      return;
    }
    final keepFolder = (row['folder_dirty'] as int? ?? 0) == 1;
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

  void _applyRemoteFolder(Map<String, dynamic> entity) {
    final id = entity['id'] as String? ?? '';
    final name = (entity['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) return;
    final existing = findProjectFolder(id, includeDeleted: true);
    final remoteVersion = entity['version'] is num
        ? (entity['version'] as num).toInt()
        : 1;
    final remoteUpdatedAt = entity['modifiedAt'] is num
        ? (entity['modifiedAt'] as num).toInt()
        : _clock().toUtc().millisecondsSinceEpoch;
    if (existing != null &&
        (existing.updatedAt > remoteUpdatedAt ||
            (existing.updatedAt == remoteUpdatedAt &&
                existing.version > remoteVersion))) {
      return;
    }
    _db.execute(
      '''
      INSERT INTO project_folders(
        id, parent_id, name, icon, sort_order, collapsed, version,
        updated_at, dirty, deleted_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, NULL)
      ON CONFLICT(id) DO UPDATE SET
        parent_id = excluded.parent_id,
        name = excluded.name,
        icon = excluded.icon,
        sort_order = excluded.sort_order,
        collapsed = excluded.collapsed,
        version = excluded.version,
        updated_at = excluded.updated_at,
        dirty = 0,
        deleted_at = NULL
      ''',
      [
        id,
        entity['parentId'] as String? ?? '',
        name,
        entity['icon'] as String? ?? '📂',
        entity['sort'] is num ? (entity['sort'] as num).toInt() : 0,
        entity['collapsed'] == true ? 1 : 0,
        remoteVersion,
        remoteUpdatedAt,
      ],
    );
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

  Map<String, Object?> readBackupExtras() {
    final result = <String, Object?>{};
    for (final row in _db.select('SELECT key, value_json FROM backup_extras')) {
      try {
        result[row['key'] as String] = jsonDecode(row['value_json'] as String);
      } on FormatException {
        // Ignore an unreadable optional legacy collection on export.
      }
    }
    return result;
  }

  void saveBackupExtras(Map<String, Object?> extras) {
    if (extras.isEmpty) return;
    _database.transaction(() {
      for (final entry in extras.entries) {
        _db.execute(
          'INSERT OR REPLACE INTO backup_extras(key, value_json) VALUES (?, ?)',
          [entry.key, jsonEncode(entry.value)],
        );
      }
    });
  }

  List<OrganizerDocument> listOrganizerDocuments(
    String kind, {
    bool includeDeleted = false,
  }) {
    _requireOrganizerKind(kind);
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM organizer_documents WHERE kind = ? ORDER BY id ASC'
          : 'SELECT * FROM organizer_documents WHERE kind = ? AND deleted = 0 ORDER BY id ASC',
      [kind],
    );
    final result = <OrganizerDocument>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row['data_json'] as String);
        if (decoded is! Map) continue;
        result.add(
          OrganizerDocument.fromRow(
            Map<String, Object?>.from(row),
            Map<String, dynamic>.from(decoded),
          ),
        );
      } on FormatException {
        continue;
      }
    }
    return result;
  }

  OrganizerDocument? findOrganizerDocument(
    String kind,
    String id, {
    bool includeDeleted = false,
  }) {
    _requireOrganizerKind(kind);
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM organizer_documents WHERE kind = ? AND id = ?'
          : 'SELECT * FROM organizer_documents WHERE kind = ? AND id = ? AND deleted = 0',
      [kind, id],
    );
    if (rows.isEmpty) return null;
    try {
      final decoded = jsonDecode(rows.single['data_json'] as String);
      if (decoded is! Map) return null;
      return OrganizerDocument.fromRow(
        Map<String, Object?>.from(rows.single),
        Map<String, dynamic>.from(decoded),
      );
    } on FormatException {
      return null;
    }
  }

  OrganizerDocument saveOrganizerDocument({
    required String kind,
    required String id,
    required Map<String, dynamic> data,
    bool deleted = false,
  }) {
    _requireOrganizerKind(kind);
    if (id.trim().isEmpty) {
      throw const TaskValidationException('组织文档 ID 不能为空');
    }
    final existing = findOrganizerDocument(kind, id, includeDeleted: true);
    final version = (existing?.version ?? 0) + 1;
    final now = _clock().toUtc();
    final mutationId = _uuid.v4();
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO organizer_documents(
          kind, id, data_json, version, updated_at, dirty, deleted
        ) VALUES (?, ?, ?, ?, ?, 1, ?)
        ON CONFLICT(kind, id) DO UPDATE SET
          data_json = excluded.data_json,
          version = excluded.version,
          updated_at = excluded.updated_at,
          dirty = 1,
          deleted = excluded.deleted
        ''',
        [
          kind,
          id,
          jsonEncode(data),
          version,
          now.millisecondsSinceEpoch,
          deleted ? 1 : 0,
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
          id,
          existing?.version ?? 0,
          jsonEncode(data),
          now.millisecondsSinceEpoch,
        ],
      );
    });
    return OrganizerDocument(
      kind: kind,
      id: id,
      data: data,
      version: version,
      updatedAt: now,
      dirty: true,
      deleted: deleted,
    );
  }

  bool importOrganizerDocument({
    required String kind,
    required String id,
    required Map<String, dynamic> data,
    required int updatedAtMs,
  }) {
    _requireOrganizerKind(kind);
    if (id.trim().isEmpty) return false;
    if (findOrganizerDocument(kind, id, includeDeleted: true) != null) {
      return false;
    }
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final updatedAt = updatedAtMs > 0 ? updatedAtMs : now;
    final mutationId = _uuid.v4();
    _database.transaction(() {
      _db.execute(
        '''
        INSERT INTO organizer_documents(
          kind, id, data_json, version, updated_at, dirty, deleted
        ) VALUES (?, ?, ?, 1, ?, 1, 0)
        ''',
        [kind, id, jsonEncode(data), updatedAt],
      );
      _db.execute(
        '''
        INSERT INTO organizer_outbox(
          mutation_id, kind, document_id, base_version, payload,
          created_at, state
        ) VALUES (?, ?, ?, 0, ?, ?, 'pending')
        ''',
        [mutationId, kind, id, jsonEncode(data), now],
      );
    });
    return true;
  }

  BackupImportResult importTasks(List<Task> tasks) {
    var imported = 0;
    var skipped = 0;
    _database.transaction(() {
      final pendingParents = <Task>[];
      final importedTasks = <Task>[];
      for (final source in tasks) {
        if (findById(source.id) != null) {
          skipped++;
          continue;
        }
        ensureProjectMetadata(id: source.projectId, name: source.projectId);
        final task = Task(
          id: source.id,
          title: source.title.trim(),
          note: source.note,
          projectId: source.projectId,
          categoryId: source.categoryId,
          parentId: source.parentId,
          priority: source.priority,
          pinned: source.pinned,
          dueDate: source.dueDate,
          dueTimeMinutes: source.dueTimeMinutes,
          endDate: source.endDate,
          endTimeMinutes: source.endTimeMinutes,
          deadlineDate: source.deadlineDate,
          timezone: source.timezone,
          sortOrder: source.sortOrder,
          kanbanColumnId: source.kanbanColumnId,
          repeatKind: source.repeatKind,
          repeatInterval: source.repeatInterval,
          repeatUntil: source.repeatUntil,
          repeatConfig: source.repeatConfig,
          completedOccurrences: source.completedOccurrences,
          createdAt: source.createdAt,
          updatedAt: source.updatedAt,
          completedAt: source.completedAt,
          status: source.status,
          deletedAt: source.deletedAt,
          purgedAt: source.purgedAt,
          version: 1,
          dirty: true,
          labels: _cleanLabels(source.labels),
          checklistItems: _cleanChecklist(source.checklistItems),
          reminders: source.reminders,
          url: source.url,
        );
        if (task.title.isEmpty) {
          skipped++;
          continue;
        }
        _db.execute(
          '''
          INSERT INTO tasks(
            id, title, note, project_id, category_id, parent_id, status, priority,
            pinned, due_date, due_time, end_date, end_time, timezone, sort_order,
            created_at, updated_at, completed_at, deleted_at, purged_at,
            version, dirty, url, repeat_kind, repeat_interval, repeat_until,
            kanban_column_id
          ) VALUES (?, ?, ?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 1, ?, ?, ?, ?, ?)
          ''',
          _taskParameters(task).sublist(0, 5) +
              [
                task.status.wireValue,
                task.priority.wireValue,
                task.pinned ? 1 : 0,
                task.dueDate == null ? null : isoDate(task.dueDate!),
                task.dueTimeMinutes,
                task.endDate == null ? null : isoDate(task.endDate!),
                task.endTimeMinutes,
                task.timezone,
                task.sortOrder,
                task.createdAt.millisecondsSinceEpoch,
                task.updatedAt.millisecondsSinceEpoch,
                task.completedAt?.millisecondsSinceEpoch,
                task.deletedAt?.millisecondsSinceEpoch,
                task.purgedAt?.millisecondsSinceEpoch,
                task.url,
                task.repeatKind.wireValue,
                task.repeatInterval,
                task.repeatUntil == null ? null : isoDate(task.repeatUntil!),
                task.kanbanColumnId,
              ],
        );
        _replaceRelations(task);
        if (task.completedOccurrences.isNotEmpty) {
          for (final date in task.completedOccurrences) {
            _db.execute(
              'INSERT OR REPLACE INTO task_occurrence_completions(task_id, occurrence_date, completed_at) VALUES (?, ?, ?)',
              [task.id, date, _clock().toUtc().millisecondsSinceEpoch],
            );
          }
        }
        importedTasks.add(task);
        if (source.parentId != null) pendingParents.add(source);
        imported++;
      }
      for (final source in pendingParents) {
        final parent = findById(source.parentId!);
        if (parent == null || parent.deleted || parent.purged) {
          _db.execute('UPDATE tasks SET parent_id = NULL WHERE id = ?', [
            source.id,
          ]);
          continue;
        }
        _db.execute('UPDATE tasks SET parent_id = ? WHERE id = ?', [
          source.parentId,
          source.id,
        ]);
      }
      for (final task in importedTasks) {
        final stored = findById(task.id);
        if (stored != null && !stored.deleted && !stored.purged) {
          _validateRelations(stored, allowArchivedProject: true);
          _enqueue(stored, operation: 'upsert', baseVersion: 0);
        }
      }
    });
    return BackupImportResult(imported: imported, skipped: skipped);
  }

  Task createTask(TaskDraft draft, {String? id}) {
    final title = draft.title.trim();
    if (title.isEmpty) {
      throw const TaskValidationException('任务标题不能为空');
    }
    final now = _clock().toUtc();
    final dueDate = draft.dueDate == null
        ? (draft.repeatKind == TaskRepeatKind.none ? null : dateOnly(_clock()))
        : dateOnly(draft.dueDate!);
    final task = Task(
      id: id ?? _uuid.v4(),
      title: title,
      note: draft.note.trim(),
      projectId: draft.projectId,
      categoryId: draft.categoryId,
      parentId: draft.parentId,
      priority: draft.priority,
      pinned: draft.pinned,
      dueDate: dueDate,
      dueTimeMinutes: draft.dueTimeMinutes,
      endDate: draft.endDate == null ? null : dateOnly(draft.endDate!),
      endTimeMinutes: draft.endTimeMinutes,
      deadlineDate: draft.deadlineDate == null
          ? null
          : dateOnly(draft.deadlineDate!),
      labels: _cleanLabels(draft.labels),
      checklistItems: _cleanChecklist(draft.checklistItems),
      reminders: draft.reminders,
      url: draft.url.trim(),
      repeatKind: draft.repeatKind,
      repeatInterval: draft.repeatInterval < 1 ? 1 : draft.repeatInterval,
      repeatUntil: draft.repeatUntil == null
          ? null
          : dateOnly(draft.repeatUntil!),
      repeatConfig: Map<String, dynamic>.from(draft.repeatConfig),
      kanbanColumnId: draft.kanbanColumnId,
      timezone: draft.timezone,
      createdAt: now,
      updatedAt: now,
      version: 1,
      dirty: true,
    );
    _validateRelations(task);
    _database.transaction(() {
      _db.execute('''
        INSERT INTO tasks(
          id, title, note, project_id, category_id, parent_id, status, priority,
          pinned, due_date, due_time, end_date, end_time, timezone, sort_order,
          created_at, updated_at, completed_at, deleted_at, purged_at,
          version, dirty, url, repeat_kind, repeat_interval, repeat_until,
          kanban_column_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''', _taskParameters(task));
      _replaceRelations(task);
      _enqueue(task, operation: 'upsert', baseVersion: 0);
    });
    return task;
  }

  Task saveTask(Task task) => _saveTask(task);

  List<Task> createTasksWithIds(List<(String, TaskDraft)> items) {
    return _database.transaction(() {
      return [for (final item in items) createTask(item.$2, id: item.$1)];
    });
  }

  Task _saveTask(Task task, {String operation = 'upsert'}) {
    final existing = findById(task.id);
    if (existing == null) {
      throw const TaskValidationException('任务已不存在');
    }
    final title = task.title.trim();
    if (title.isEmpty) {
      throw const TaskValidationException('任务标题不能为空');
    }
    final now = _clock().toUtc();
    final updated = task.copyWith(
      title: title,
      note: task.note.trim(),
      url: task.url.trim(),
      labels: _cleanLabels(task.labels),
      checklistItems: _cleanChecklist(task.checklistItems),
      dueDate: task.repeatKind == TaskRepeatKind.none
          ? task.dueDate
          : task.dueDate ?? dateOnly(_clock()),
      repeatInterval: task.repeatInterval < 1 ? 1 : task.repeatInterval,
      repeatUntil: task.repeatUntil == null
          ? null
          : dateOnly(task.repeatUntil!),
      updatedAt: now,
      version: existing.version + 1,
      dirty: true,
    );
    _validateRelations(
      updated,
      allowArchivedProject: existing.projectId == updated.projectId,
    );
    _database.transaction(() {
      _db.execute(
        '''
        UPDATE tasks SET
          title = ?, note = ?, project_id = ?, category_id = ?, parent_id = ?,
          status = ?, priority = ?, pinned = ?, due_date = ?, due_time = ?,
          end_date = ?, end_time = ?, timezone = ?, sort_order = ?,
          updated_at = ?, completed_at = ?, deleted_at = ?, purged_at = ?,
          version = ?, dirty = ?, url = ?, repeat_kind = ?,
          repeat_interval = ?, repeat_until = ?, kanban_column_id = ?
        WHERE id = ?
        ''',
        [
          updated.title,
          updated.note,
          updated.projectId,
          updated.categoryId,
          updated.parentId,
          updated.status.wireValue,
          updated.priority.wireValue,
          updated.pinned ? 1 : 0,
          updated.dueDate == null ? null : isoDate(updated.dueDate!),
          updated.dueTimeMinutes,
          updated.endDate == null ? null : isoDate(updated.endDate!),
          updated.endTimeMinutes,
          updated.timezone,
          updated.sortOrder,
          updated.updatedAt.millisecondsSinceEpoch,
          updated.completedAt?.millisecondsSinceEpoch,
          updated.deletedAt?.millisecondsSinceEpoch,
          updated.purgedAt?.millisecondsSinceEpoch,
          updated.version,
          updated.dirty ? 1 : 0,
          updated.url,
          updated.repeatKind.wireValue,
          updated.repeatInterval,
          updated.repeatUntil == null ? null : isoDate(updated.repeatUntil!),
          updated.kanbanColumnId,
          updated.id,
        ],
      );
      for (final date in _changedOccurrenceDates(existing, updated)) {
        _bumpOccurrenceRevision(updated.id, date);
      }
      _replaceRelations(updated);
      _enqueue(updated, operation: operation, baseVersion: existing.version);
    });
    return findById(updated.id) ?? updated;
  }

  Task setCompleted(String id, bool completed) {
    final task = _requireTask(id);
    final now = _clock().toUtc();
    return saveTask(
      task.copyWith(
        status: completed ? TaskStatus.completed : TaskStatus.open,
        completedAt: completed ? now : null,
        updatedAt: now,
      ),
    );
  }

  Task setOccurrenceCompleted(
    String taskId,
    String occurrenceDate,
    bool completed,
  ) {
    final task = _requireTask(taskId);
    if (!task.repeats) {
      return setCompleted(taskId, completed);
    }
    final rawState = _occurrenceOverride(task, occurrenceDate);
    final stateHasCompleted = rawState.containsKey('completed');
    final stateCompleted = rawState['completed'];
    final tableCompleted = task.completedOccurrences.contains(occurrenceDate);
    final needsTableChange = tableCompleted != completed;
    final needsStateChange = completed
        ? stateHasCompleted
        : task.completed
        ? stateCompleted != false
        : stateHasCompleted;
    if (!needsTableChange && !needsStateChange) return task;
    return _database.transaction(() {
      if (completed) {
        _db.execute(
          'INSERT OR REPLACE INTO task_occurrence_completions(task_id, occurrence_date, completed_at) VALUES (?, ?, ?)',
          [taskId, occurrenceDate, _clock().toUtc().millisecondsSinceEpoch],
        );
      } else {
        _db.execute(
          'DELETE FROM task_occurrence_completions WHERE task_id = ? AND occurrence_date = ?',
          [taskId, occurrenceDate],
        );
      }
      _db.execute(
        '''
        INSERT INTO task_occurrence_revisions(task_id, occurrence_date, revision)
        VALUES (?, ?, 1)
        ON CONFLICT(task_id, occurrence_date) DO UPDATE SET
          revision = revision + 1
        ''',
        [taskId, occurrenceDate],
      );
      final rows = _db.select(
        'SELECT occurrence_date FROM task_occurrence_completions WHERE task_id = ?',
        [taskId],
      );
      final revisions = _db.select(
        'SELECT occurrence_date, revision FROM task_occurrence_revisions WHERE task_id = ?',
        [taskId],
      );
      final config = task.repeatConfig.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(
              jsonDecode(jsonEncode(task.repeatConfig)) as Map,
            );
      final rawInstances = config['instances'];
      final instances = rawInstances is Map
          ? Map<String, dynamic>.from(
              jsonDecode(jsonEncode(rawInstances)) as Map,
            )
          : <String, dynamic>{};
      final rawCurrent = instances[occurrenceDate];
      final current = rawCurrent is Map
          ? Map<String, dynamic>.from(jsonDecode(jsonEncode(rawCurrent)) as Map)
          : <String, dynamic>{};
      if (completed) {
        current.remove('completed');
        current.remove('completedTime');
      } else if (task.completed) {
        current['completed'] = false;
      } else {
        current.remove('completed');
        current.remove('completedTime');
      }
      if (current.isEmpty) {
        instances.remove(occurrenceDate);
      } else {
        instances[occurrenceDate] = current;
      }
      if (instances.isEmpty && rawInstances is! Map) {
        config.remove('instances');
      } else {
        config['instances'] = instances;
      }
      return _saveTask(
        task.copyWith(
          completedOccurrences: rows
              .map((row) => row['occurrence_date'] as String)
              .toSet(),
          occurrenceRevisions: {
            for (final row in revisions)
              row['occurrence_date'] as String: row['revision'] as int,
          },
          repeatConfig: config,
          updatedAt: _clock().toUtc(),
        ),
      );
    });
  }

  Task moveOccurrenceToColumn(
    String taskId,
    String occurrenceDate,
    String columnId,
  ) {
    final task = _requireTask(taskId);
    final originalDate = parseIsoDate(occurrenceDate);
    if (!task.repeats || originalDate == null) {
      throw const TaskValidationException('重复实例参数无效');
    }
    final occurrence = RecurrenceProjector.occurrenceAt(task, originalDate);
    if (occurrence == null) {
      throw const TaskValidationException('所选重复事项已变化，请重新选择');
    }
    final currentColumn = occurrence.completed
        ? 'completed'
        : occurrence.status == TaskStatus.cancelled
        ? 'abandoned'
        : occurrence.kanbanColumnId;
    if (currentColumn == columnId) return task;
    final targetCompleted = columnId == 'completed';
    final targetKanban = switch (columnId) {
      'completed' => null,
      'abandoned' => 'abandoned',
      '' => null,
      _ => columnId,
    };
    return _database.transaction(() {
      if (targetCompleted) {
        _db.execute(
          'INSERT OR REPLACE INTO task_occurrence_completions(task_id, occurrence_date, completed_at) VALUES (?, ?, ?)',
          [taskId, occurrenceDate, _clock().toUtc().millisecondsSinceEpoch],
        );
      } else {
        _db.execute(
          'DELETE FROM task_occurrence_completions WHERE task_id = ? AND occurrence_date = ?',
          [taskId, occurrenceDate],
        );
      }
      final rows = _db.select(
        'SELECT occurrence_date FROM task_occurrence_completions WHERE task_id = ?',
        [taskId],
      );
      final config = task.repeatConfig.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(
              jsonDecode(jsonEncode(task.repeatConfig)) as Map,
            );
      final rawInstances = config['instances'];
      final instances = rawInstances is Map
          ? Map<String, dynamic>.from(
              jsonDecode(jsonEncode(rawInstances)) as Map,
            )
          : <String, dynamic>{};
      final rawCurrent = instances[occurrenceDate];
      final current = rawCurrent is Map
          ? Map<String, dynamic>.from(jsonDecode(jsonEncode(rawCurrent)) as Map)
          : <String, dynamic>{};
      if (targetCompleted) {
        current.remove('completed');
        current.remove('completedTime');
      } else if (task.completed) {
        current['completed'] = false;
      } else {
        current.remove('completed');
        current.remove('completedTime');
      }
      if (targetKanban == null) {
        current.remove('kanbanStatus');
      } else {
        current['kanbanStatus'] = targetKanban;
      }
      if (current.isEmpty) {
        instances.remove(occurrenceDate);
      } else {
        instances[occurrenceDate] = current;
      }
      if (instances.isEmpty && rawInstances is! Map) {
        config.remove('instances');
      } else {
        config['instances'] = instances;
      }
      final beforeRevision = task.occurrenceRevisions[occurrenceDate] ?? 0;
      final saved = _saveTask(
        task.copyWith(
          completedOccurrences: rows
              .map((row) => row['occurrence_date'] as String)
              .toSet(),
          repeatConfig: config,
          updatedAt: _clock().toUtc(),
        ),
      );
      if ((saved.occurrenceRevisions[occurrenceDate] ?? 0) <= beforeRevision) {
        _bumpOccurrenceRevision(taskId, occurrenceDate);
      }
      return _requireTask(taskId);
    });
  }

  Task setOccurrenceOverride(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> patch,
  ) {
    final task = _requireTask(taskId);
    if (!task.repeats || !_isIsoDate(occurrenceDate)) {
      throw const TaskValidationException('重复实例参数无效');
    }
    final config = task.repeatConfig.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(
            jsonDecode(jsonEncode(task.repeatConfig)) as Map,
          );
    final rawInstances = config['instances'];
    final instances = rawInstances is Map
        ? Map<String, dynamic>.from(jsonDecode(jsonEncode(rawInstances)) as Map)
        : <String, dynamic>{};
    final rawCurrent = instances[occurrenceDate];
    final current = rawCurrent is Map
        ? Map<String, dynamic>.from(rawCurrent)
        : <String, dynamic>{};
    for (final entry in patch.entries) {
      if (entry.value == null) {
        current.remove(entry.key);
      } else {
        current[entry.key] = entry.value;
      }
    }
    if (current.isEmpty) {
      instances.remove(occurrenceDate);
    } else {
      instances[occurrenceDate] = current;
    }
    config['instances'] = instances;
    return _saveTask(
      task.copyWith(repeatConfig: config, updatedAt: _clock().toUtc()),
    );
  }

  Task setPinned(String id, bool pinned) {
    final task = _requireTask(id);
    return saveTask(task.copyWith(pinned: pinned, updatedAt: _clock().toUtc()));
  }

  int moveTasksToProject(Iterable<TaskTarget> targets, String projectId) {
    if (projectId != 'inbox') {
      final exists = _db.select(
        'SELECT 1 FROM projects WHERE id = ? AND archived = 0',
        [projectId],
      );
      if (exists.isEmpty) {
        throw const TaskValidationException('所选清单不存在或已归档');
      }
    }
    final unique = <String, TaskTarget>{};
    for (final target in targets) {
      unique['${target.id}|${target.occurrenceDate ?? ''}'] = target;
    }
    if (unique.isEmpty) return 0;
    return _database.transaction(() {
      var changed = 0;
      final allowedTags = listTags(projectId: projectId);
      final allowed = {
        for (final tag in allowedTags) ...[tag.id, tag.name.toLowerCase()],
      };
      final allowedColumns = _allowedBoardColumnIds(projectId);
      List<String> filterLabels(Iterable<String> labels) => labels
          .where(
            (label) =>
                allowed.contains(label) ||
                allowed.contains(label.toLowerCase()),
          )
          .toList(growable: false);

      Map<String, dynamic> sanitizeInheritedOverrides(Task task) {
        final rawConfig = task.repeatConfig;
        if (rawConfig.isEmpty) return rawConfig;
        final config = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(rawConfig)) as Map,
        );
        final rawInstances = config['instances'];
        if (rawInstances is! Map) return config;
        final instances = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(rawInstances)) as Map,
        );
        for (final date in instances.keys.toList(growable: false)) {
          final rawState = instances[date];
          if (rawState is! Map) continue;
          final state = Map<String, dynamic>.from(rawState);
          if (state.containsKey('projectId')) continue;
          for (final key in const ['tagIds', 'tagNames']) {
            final rawTags = state[key];
            if (rawTags is List) {
              state[key] = filterLabels(rawTags.whereType<String>());
            }
          }
          final kanban = state['kanbanStatus'];
          if (kanban is String &&
              kanban.isNotEmpty &&
              !allowedColumns.contains(kanban)) {
            state.remove('kanbanStatus');
          }
          if (state.isEmpty) {
            instances.remove(date);
          } else {
            instances[date] = state;
          }
        }
        if (instances.isEmpty) {
          config.remove('instances');
        } else {
          config['instances'] = instances;
        }
        return config;
      }

      for (final target in unique.values) {
        final current = findById(target.id);
        if (current == null || current.deleted || current.purged) continue;
        final occurrence = target.occurrenceDate;
        if (occurrence != null && occurrence.isNotEmpty) {
          final originalDate = parseIsoDate(occurrence);
          if (originalDate == null) continue;
          final effective = RecurrenceProjector.occurrenceAt(
            current,
            originalDate,
          );
          if (effective == null) continue;
          if (effective.projectId == projectId) continue;
          setOccurrenceOverride(target.id, occurrence, {
            'projectId': projectId,
            'tagIds': filterLabels(effective.labels),
            'kanbanStatus': '',
          });
        } else {
          if (current.projectId == projectId) continue;
          _saveTask(
            current.copyWith(
              projectId: projectId,
              labels: filterLabels(current.labels),
              kanbanColumnId: '',
              sortOrder: 0,
              repeatConfig: sanitizeInheritedOverrides(current),
              updatedAt: _clock().toUtc(),
            ),
          );
        }
        changed++;
      }
      return changed;
    });
  }

  Set<String> _allowedBoardColumnIds(String projectId) {
    final columns = <String>{};
    final documents = listOrganizerDocuments('boardColumns');
    final document = documents
        .where((item) => item.id == projectId)
        .firstOrNull;
    final raw = document?.data['columns'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map && item['id'] is String) {
          final id = item['id'] as String;
          if (id.isNotEmpty) columns.add(id);
        }
      }
    }
    if (columns.isEmpty) {
      columns.addAll(const ['doing', 'short_term', 'long_term']);
    }
    columns.addAll(const ['completed', 'abandoned']);
    return columns;
  }

  int rescheduleTasks(Iterable<TaskRescheduleTarget> targets, DateTime date) {
    return rescheduleTasksWithUndo(targets, date).changed;
  }

  ({int changed, List<TaskScheduleUndo> undo}) rescheduleTasksWithUndo(
    Iterable<TaskRescheduleTarget> targets,
    DateTime date,
  ) {
    final target = dateOnly(date);
    final targetIso = isoDate(target);
    final unique = <String, TaskRescheduleTarget>{};
    for (final item in targets) {
      unique['${item.id}|${item.occurrenceDate ?? ''}'] = item;
    }
    if (unique.isEmpty) return (changed: 0, undo: const []);
    return _database.transaction(() {
      var changed = 0;
      final undo = <TaskScheduleUndo>[];
      for (final item in unique.values) {
        final current = findById(item.id);
        if (current == null || current.deleted || current.purged) continue;
        final occurrence = item.occurrenceDate;
        if (occurrence != null && occurrence.isNotEmpty) {
          final originalDate = parseIsoDate(occurrence);
          if (originalDate == null) continue;
          final effective = RecurrenceProjector.occurrenceAt(
            current,
            originalDate,
          );
          if (effective == null) continue;
          final currentStartRaw = effective.dueDate ?? effective.endDate;
          final currentStart = currentStartRaw == null
              ? null
              : dateOnly(currentStartRaw);
          if (currentStart != null && currentStart == target) continue;
          final shiftDays = currentStart == null
              ? 0
              : calendarDayDifference(currentStart, target);
          var nextEnd = effective.endDate == null
              ? null
              : addCalendarDays(dateOnly(effective.endDate!), shiftDays);
          if (nextEnd != null && nextEnd.isBefore(target)) nextEnd = target;
          final rawState = _occurrenceOverride(current, occurrence);
          final beforeDate = rawState['date'];
          final beforeEnd = rawState['endDate'];
          final updated = setOccurrenceOverride(item.id, occurrence, {
            'date': targetIso,
            'endDate': nextEnd == null ? null : isoDate(nextEnd),
          });
          undo.add(
            TaskScheduleUndo(
              taskId: item.id,
              occurrenceDate: occurrence,
              dueTimeMinutes: effective.dueTimeMinutes,
              endTimeMinutes: effective.endTimeMinutes,
              hadDateOverride: rawState.containsKey('date'),
              originalDateOverride: beforeDate,
              hadEndDateOverride: rawState.containsKey('endDate'),
              originalEndDateOverride: beforeEnd,
              originalOccurrenceOverride: _scheduleOverrideSnapshot(rawState),
              afterOrganizationSignature: _organizationSignature(updated),
            ),
          );
        } else {
          final currentStart = current.dueDate ?? current.endDate;
          if (currentStart != null && isoDate(currentStart) == targetIso) {
            continue;
          }
          final start = currentStart == null ? null : dateOnly(currentStart);
          final shiftDays = start == null
              ? 0
              : calendarDayDifference(start, target);
          var nextEnd = current.endDate == null
              ? null
              : addCalendarDays(dateOnly(current.endDate!), shiftDays);
          if (nextEnd != null && nextEnd.isBefore(target)) nextEnd = target;
          final beforeDue = current.dueDate;
          final beforeEnd = current.endDate;
          final updated = _saveTask(
            current.copyWith(
              dueDate: target,
              endDate: nextEnd,
              updatedAt: _clock().toUtc(),
            ),
          );
          undo.add(
            TaskScheduleUndo(
              taskId: item.id,
              dueDate: beforeDue,
              dueTimeMinutes: current.dueTimeMinutes,
              endDate: beforeEnd,
              endTimeMinutes: current.endTimeMinutes,
              afterOrganizationSignature: _organizationSignature(updated),
            ),
          );
        }
        changed++;
      }
      return (changed: changed, undo: undo);
    });
  }

  int undoTaskSchedule(List<TaskScheduleUndo> undo) {
    if (undo.isEmpty) return 0;
    var restored = 0;
    _database.transaction(() {
      for (final entry in undo.reversed) {
        final current = findById(entry.taskId);
        if (current == null || current.deleted || current.purged) continue;
        if (_organizationSignature(current) !=
            entry.afterOrganizationSignature) {
          continue;
        }
        final occurrence = entry.occurrenceDate;
        if (occurrence != null && occurrence.isNotEmpty) {
          if (!current.repeats) continue;
          final original = entry.originalOccurrenceOverride;
          setOccurrenceOverride(current.id, occurrence, {
            for (final key in _scheduleOverrideFields)
              key: original == null
                  ? (key == 'date'
                        ? (entry.hadDateOverride
                              ? entry.originalDateOverride
                              : null)
                        : key == 'endDate'
                        ? (entry.hadEndDateOverride
                              ? entry.originalEndDateOverride
                              : null)
                        : null)
                  : original[key],
          });
        } else {
          _saveTask(
            current.copyWith(
              dueDate: entry.dueDate,
              dueTimeMinutes: entry.dueTimeMinutes,
              endDate: entry.endDate,
              endTimeMinutes: entry.endTimeMinutes,
              updatedAt: _clock().toUtc(),
            ),
          );
        }
        restored++;
      }
    });
    return restored;
  }

  Map<String, dynamic> _occurrenceOverride(Task task, String occurrenceDate) {
    final instances = task.repeatConfig['instances'];
    if (instances is! Map) return const {};
    final raw = instances[occurrenceDate];
    return raw is Map ? Map<String, dynamic>.from(raw) : const {};
  }

  void reorderTasks(Iterable<String> orderedIds) {
    final ids = <String>[];
    for (final id in orderedIds) {
      if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
    }
    if (ids.isEmpty) return;
    _database.transaction(() {
      var order = QhControlPolicy.stateManualGap;
      for (final id in ids) {
        final task = findById(id);
        if (task == null || task.deleted || task.purged) continue;
        _saveTask(task.copyWith(sortOrder: order, updatedAt: _clock().toUtc()));
        order += QhControlPolicy.stateManualGap;
      }
    });
  }

  Task moveTaskRelative(
    String taskId,
    String targetId, {
    required bool before,
  }) {
    final moved = _requireTask(taskId);
    if (taskId == targetId) return moved;
    final target = _requireTask(targetId);
    if (moved.deleted || moved.purged || target.deleted || target.purged) {
      throw const TaskValidationException('不能在已删除任务之间排序');
    }
    if (moved.projectId != target.projectId) {
      throw const TaskValidationException('只能在同一个清单内排序');
    }
    if (manualTaskGroup(moved) != manualTaskGroup(target)) {
      throw const TaskValidationException('任务分组已变化，请重新拖动');
    }
    return _database.transaction(() {
      final ordered = _manualSiblings(moved);
      ordered.removeWhere((task) => task.id == moved.id);
      final targetIndex = ordered.indexWhere((task) => task.id == target.id);
      if (targetIndex < 0) {
        throw const TaskValidationException('任务分组已变化，请重新拖动');
      }
      final insertAt = before ? targetIndex : targetIndex + 1;
      final previous = insertAt > 0 ? ordered[insertAt - 1] : null;
      final next = insertAt < ordered.length ? ordered[insertAt] : null;
      final position = _rankBetween(previous, next);
      if (position != null) {
        return _saveTask(
          moved.copyWith(sortOrder: position, updatedAt: _clock().toUtc()),
        );
      }
      final normalized = [...ordered]..insert(insertAt, moved);
      final now = _clock().toUtc();
      var order = QhControlPolicy.stateManualGap;
      for (final task in normalized) {
        if (task.sortOrder != order) {
          _saveTask(
            task.copyWith(sortOrder: order, updatedAt: now),
            operation: 'upsert',
          );
        }
        order += QhControlPolicy.stateManualGap;
      }
      return findById(moved.id) ?? moved;
    });
  }

  void reorderTaskGroup(Iterable<String> orderedIds) {
    final ids = <String>[];
    for (final id in orderedIds) {
      if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
    }
    if (ids.length < 2) return;
    final first = _requireTask(ids.first);
    if (first.deleted || first.purged) {
      throw const TaskValidationException('不能在已删除任务之间排序');
    }
    final group = manualTaskGroup(first);
    for (final id in ids) {
      final task = _requireTask(id);
      if (task.deleted || task.purged) {
        throw const TaskValidationException('不能在已删除任务之间排序');
      }
      if (task.projectId != first.projectId) {
        throw const TaskValidationException('只能在同一个清单内排序');
      }
      if (manualTaskGroup(task) != group) {
        throw const TaskValidationException('不能跨越手动排序分组排序');
      }
    }
    _database.transaction(() {
      var current = _manualSiblings(
        first,
      ).map((task) => task.id).toList(growable: false);
      if (!ids.every(current.contains)) {
        throw const TaskValidationException('排序任务已发生变化，请重试');
      }
      for (var index = 0; index < ids.length; index++) {
        final desired = ids[index];
        if (index >= current.length || current[index] == desired) continue;
        final anchor = current[index];
        moveTaskRelative(desired, anchor, before: true);
        current = _manualSiblings(
          first,
        ).map((task) => task.id).toList(growable: false);
      }
    });
  }

  List<Task> _manualSiblings(Task seed) {
    final rows = _db.select(
      'SELECT * FROM tasks WHERE deleted_at IS NULL AND purged_at IS NULL '
      'AND project_id = ?',
      [seed.projectId],
    );
    final group = manualTaskGroup(seed);
    final tasks = _withRelations(
      rows,
    ).where((task) => manualTaskGroup(task) == group).toList();
    tasks.sort((left, right) {
      final leftZero = left.sortOrder == 0;
      final rightZero = right.sortOrder == 0;
      if (leftZero != rightZero) return leftZero ? 1 : -1;
      final order = left.sortOrder.compareTo(right.sortOrder);
      if (order != 0) return order;
      return left.id.compareTo(right.id);
    });
    return tasks;
  }

  int? _rankBetween(Task? previous, Task? next) {
    if (previous != null && previous.sortOrder == 0) return null;
    final lower = previous?.sortOrder ?? 0;
    final nextOrder = next?.sortOrder;
    final upper = nextOrder == null || nextOrder == 0 ? null : nextOrder;
    if (upper == null) {
      final candidate = lower + QhControlPolicy.stateManualGap;
      return candidate > lower ? candidate : null;
    }
    final candidate = lower + (upper - lower) ~/ 2;
    return candidate > lower && candidate < upper ? candidate : null;
  }

  Task moveToTrash(String id) {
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

  Task restoreFromTrash(String id, {String? projectId}) {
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

  Task purgeFromTrash(String id) {
    final task = _requireTask(id);
    return _saveTask(
      task.copyWith(purgedAt: _clock().toUtc(), updatedAt: _clock().toUtc()),
      operation: 'delete',
    );
  }

  List<Task> purgeTasksFromTrash(Iterable<String> ids) {
    final unique = <String>[];
    for (final id in ids) {
      if (id.isNotEmpty && !unique.contains(id)) unique.add(id);
    }
    if (unique.isEmpty) return const [];
    return _database.transaction(() {
      final purged = <Task>[];
      for (final id in unique) {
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
      return purged;
    });
  }

  void restorePurgedTasks(List<Task> rows) {
    if (rows.isEmpty) return;
    _database.transaction(() {
      for (final row in rows.reversed) {
        final current = findById(row.id);
        if (current == null ||
            current.purgedAt == null ||
            row.purgedAt == null ||
            current.purgedAt != row.purgedAt ||
            current.deletedAt != row.deletedAt) {
          continue;
        }
        _saveTask(
          current.copyWith(purgedAt: null, updatedAt: _clock().toUtc()),
          operation: 'delete',
        );
      }
    });
  }

  int purgeExpiredTrash(int retentionDays, {DateTime? now}) {
    if (retentionDays <= 0) return 0;
    final cutoff = (now ?? _clock()).toUtc().subtract(
      Duration(days: retentionDays),
    );
    final expired = listTrash()
        .where(
          (task) =>
              task.deletedAt != null &&
              task.deletedAt!.toUtc().isBefore(cutoff),
        )
        .toList(growable: false);
    purgeTasksFromTrash(expired.map((task) => task.id));
    return expired.length;
  }

  NativeCommandResult applyNativeCommand({
    required String commandId,
    required String type,
    required String taskId,
    required int? expectedVersion,
    required int issuedAt,
    String? occurrenceDate,
    String definitionKey = '',
  }) {
    final payloadHash =
        '$type:$taskId:$occurrenceDate:$definitionKey:$expectedVersion:$issuedAt';
    return _database.transaction(() {
      final existing = _db.select(
        'SELECT payload_hash, result_json FROM command_receipts WHERE command_id = ?',
        [commandId],
      );
      if (existing.isNotEmpty) {
        if (existing.single['payload_hash'] != payloadHash) {
          throw const NativeCommandConflictException('命令 ID 对应的内容不一致');
        }
        return NativeCommandResult.fromJson(
          jsonDecode(existing.single['result_json'] as String)
              as Map<String, dynamic>,
        );
      }

      final task = findById(taskId);
      NativeCommandResult result;
      if (task == null || task.deleted || task.purged) {
        result = const NativeCommandResult(
          status: 'rejected',
          reason: '任务已删除或不存在',
        );
      } else if (type == 'complete') {
        if (task.repeats && occurrenceDate == null) {
          result = const NativeCommandResult(
            status: 'rejected',
            reason: '重复任务缺少实例日期',
          );
        } else if (task.repeats &&
            (occurrenceDate == null || !_isIsoDate(occurrenceDate))) {
          result = const NativeCommandResult(
            status: 'rejected',
            reason: '重复实例参数无效',
          );
        } else if (task.repeats && definitionKey.isEmpty) {
          result = const NativeCommandResult(
            status: 'stale',
            reason: '旧提醒缺少任务规则版本',
          );
        } else if (task.repeats &&
            definitionKey != taskOccurrenceKeyFor(task, occurrenceDate)) {
          result = const NativeCommandResult(
            status: 'stale',
            reason: '重复任务规则已经变化',
          );
        } else if (task.repeats) {
          final date = occurrenceDate!;
          final alreadyDone =
              task.completed || task.completedOccurrences.contains(date);
          final updated = alreadyDone
              ? task
              : setOccurrenceCompleted(task.id, date, true);
          result = NativeCommandResult(
            status: 'applied',
            taskId: updated.id,
            version: updated.version,
          );
        } else if (occurrenceDate != null) {
          result = const NativeCommandResult(
            status: 'rejected',
            reason: '非重复任务不接受实例日期',
          );
        } else if (expectedVersion != null && task.version != expectedVersion) {
          result = const NativeCommandResult(status: 'stale', reason: '任务已经变化');
        } else {
          final updated = task.completed ? task : setCompleted(task.id, true);
          result = NativeCommandResult(
            status: 'applied',
            taskId: updated.id,
            version: updated.version,
          );
        }
      } else if (type == 'snooze') {
        result = expectedVersion != null && task.version != expectedVersion
            ? const NativeCommandResult(status: 'stale', reason: '任务已经变化')
            : NativeCommandResult(status: 'applied', taskId: task.id);
      } else {
        result = const NativeCommandResult(
          status: 'rejected',
          reason: '不支持的命令',
        );
      }

      _db.execute(
        'INSERT INTO command_receipts(command_id, payload_hash, result_json, created_at) VALUES (?, ?, ?, ?)',
        [
          commandId,
          payloadHash,
          jsonEncode(result.toJson()),
          _clock().toUtc().millisecondsSinceEpoch,
        ],
      );
      return result;
    });
  }

  bool _isIsoDate(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
    final parsed = DateTime.tryParse(value);
    return parsed != null && isoDate(parsed) == value;
  }

  List<AgentConversation> listAgentConversations(String workspaceKey) {
    final rows = _db.select(
      '''
      SELECT * FROM agent_conversations
      WHERE workspace_key = ? AND deleted = 0
      ORDER BY updated_at DESC, id ASC
      ''',
      [workspaceKey],
    );
    return rows
        .map(
          (row) => AgentConversation(
            id: row['id'] as String,
            title: row['title'] as String,
            updatedAt: row['updated_at'] as int,
            deleted: (row['deleted'] as int? ?? 0) == 1,
            snapshotJson: row['snapshot_json'] as String? ?? '',
          ),
        )
        .toList(growable: false);
  }

  AgentConversation? findAgentConversation(
    String id, {
    required String workspaceKey,
    bool includeDeleted = false,
  }) {
    final rows = _db.select(
      includeDeleted
          ? 'SELECT * FROM agent_conversations WHERE id = ? AND workspace_key = ?'
          : 'SELECT * FROM agent_conversations WHERE id = ? AND workspace_key = ? AND deleted = 0',
      [id, workspaceKey],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return AgentConversation(
      id: row['id'] as String,
      title: row['title'] as String,
      updatedAt: row['updated_at'] as int,
      deleted: (row['deleted'] as int? ?? 0) == 1,
      snapshotJson: row['snapshot_json'] as String? ?? '',
    );
  }

  AgentConversation saveAgentConversation({
    required String id,
    required String workspaceKey,
    required String title,
    required String snapshotJson,
    required int updatedAt,
  }) {
    if (id.trim().isEmpty) {
      throw const TaskValidationException('会话 ID 不能为空');
    }
    if (snapshotJson.length > 4 * 1024 * 1024) {
      throw const TaskValidationException('会话快照超过大小限制');
    }
    final rawTitle = title.trim().isEmpty ? '新会话' : title.trim();
    final normalizedTitle = rawTitle.length <= 80
        ? rawTitle
        : rawTitle.substring(0, 80);
    final existing = findAgentConversation(
      id,
      workspaceKey: workspaceKey,
      includeDeleted: true,
    );
    if (existing?.deleted == true) return existing!;
    _db.execute(
      '''
      INSERT INTO agent_conversations(
        id, workspace_key, title, updated_at, deleted, snapshot_json
      ) VALUES (?, ?, ?, ?, 0, ?)
      ON CONFLICT(workspace_key, id) DO UPDATE SET
        workspace_key = excluded.workspace_key,
        title = CASE
          WHEN agent_conversations.workspace_key = excluded.workspace_key
            AND agent_conversations.title != '新会话'
            AND agent_conversations.title != ''
          THEN agent_conversations.title
          ELSE excluded.title
        END,
        updated_at = excluded.updated_at,
        deleted = 0,
        snapshot_json = excluded.snapshot_json
      WHERE agent_conversations.deleted = 0
      ''',
      [id, workspaceKey, normalizedTitle, updatedAt, snapshotJson],
    );
    return AgentConversation(
      id: id,
      title: normalizedTitle,
      updatedAt: updatedAt,
      snapshotJson: snapshotJson,
    );
  }

  void renameAgentConversation({
    required String id,
    required String workspaceKey,
    required String title,
  }) {
    final normalized = title.trim();
    if (normalized.isEmpty || normalized.runes.length > 80) {
      throw const TaskValidationException('会话名称需为 1 到 80 个字符');
    }
    _db.execute(
      '''
      UPDATE agent_conversations
      SET title = ?, updated_at = ?
      WHERE id = ? AND workspace_key = ? AND deleted = 0
      ''',
      [normalized, _clock().toUtc().millisecondsSinceEpoch, id, workspaceKey],
    );
  }

  void deleteAgentConversation({
    required String id,
    required String workspaceKey,
  }) {
    _db.execute(
      '''
      UPDATE agent_conversations
      SET deleted = 1, snapshot_json = '', updated_at = ?
      WHERE id = ? AND workspace_key = ?
      ''',
      [_clock().toUtc().millisecondsSinceEpoch, id, workspaceKey],
    );
  }

  Map<String, dynamic> executeAgentOperation({
    required String operationId,
    required String toolName,
    required Map<String, dynamic> arguments,
    required Map<String, dynamic> Function() action,
  }) {
    final normalizedId = operationId.trim();
    if (normalizedId.isEmpty || normalizedId.length > 256) {
      throw const AgentToolException('INVALID_OPERATION', 'operationId 无效');
    }
    final payloadHash = _canonicalJson({
      'tool': toolName,
      'arguments': arguments,
    });
    return _database.transaction(() {
      final existing = _db.select(
        'SELECT payload_hash, result_json FROM agent_operations WHERE operation_id = ?',
        [normalizedId],
      );
      if (existing.isNotEmpty) {
        final row = existing.single;
        if (row['payload_hash'] != payloadHash) {
          throw const AgentToolException(
            'OPERATION_REUSED',
            '该 operationId 已用于不同的工具操作',
          );
        }
        final decoded = jsonDecode(row['result_json'] as String);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      }
      final result = action();
      _db.execute(
        '''
        INSERT INTO agent_operations(
          operation_id, payload_hash, result_json, created_at
        ) VALUES (?, ?, ?, ?)
        ON CONFLICT(operation_id) DO UPDATE SET
          payload_hash = excluded.payload_hash,
          result_json = excluded.result_json,
          created_at = excluded.created_at
        ''',
        [
          normalizedId,
          payloadHash,
          jsonEncode(result),
          _clock().toUtc().millisecondsSinceEpoch,
        ],
      );
      return result;
    });
  }

  String _canonicalJson(Object? value) {
    if (value == null || value is num || value is bool || value is String) {
      return jsonEncode(value);
    }
    if (value is List) {
      return '[${value.map(_canonicalJson).join(',')}]';
    }
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return '{${keys.map((key) => '${jsonEncode(key)}:${_canonicalJson(value[key])}').join(',')}}';
    }
    return jsonEncode(value.toString());
  }

  List<Map<String, Object?>> pendingMutations() {
    return _db
        .select('''
          SELECT o.* FROM sync_outbox o
          WHERE o.state = 'pending'
            AND NOT EXISTS (
              SELECT 1 FROM sync_conflicts c
              WHERE c.entity_type = 'task' AND c.entity_id = o.entity_id
            )
          ORDER BY o.created_at ASC, o.rowid ASC
          ''')
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  List<Map<String, Object?>> pendingProjectMutations() {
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

  List<Map<String, Object?>> pendingOrganizerMutations() {
    return _db
        .select('''
          SELECT o.* FROM organizer_outbox o
          WHERE o.state = 'pending'
            AND NOT EXISTS (
              SELECT 1 FROM sync_conflicts c
              WHERE c.entity_type = o.kind AND c.entity_id = o.document_id
            )
          ORDER BY o.created_at ASC, o.rowid ASC
          ''')
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  /// Reports pending or conflicted board-column metadata for one project.
  ({bool pending, int? conflictId, String serverJson}) boardColumnsSyncStatus(
    String projectId,
  ) {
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

  List<MetadataOutboxRow> pendingMetadataMutations({String? entityType}) {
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

  void markMetadataMutationsDone(Iterable<String> mutationIds) {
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

  void markMetadataConflict(String mutationId, Object? serverEntity) {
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

  void markOrganizerMutationsDone(Iterable<String> mutationIds) {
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
        if (!pending) {
          _db.execute(
            'UPDATE organizer_documents SET dirty = 0 WHERE kind = ? AND id = ?',
            [kind, documentId],
          );
        }
      }
    });
  }

  void markOrganizerConflict(String mutationId, Object? serverEntity) {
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

  void applyRemoteOrganizerPage(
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

  void applyRemoteOrganizerEntity(Map<String, dynamic> entity) {
    _database.transaction(() => _applyRemoteOrganizerEntity(entity));
  }

  void _applyRemoteOrganizerEntity(Map<String, dynamic> entity) {
    final kind = entity['kind'] as String?;
    final id = entity['id'] as String?;
    if (kind == null ||
        id == null ||
        !organizerSyncKinds.contains(kind) ||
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
      final duplicate = listTags(projectId: projectId, includeDeleted: true)
          .any(
            (existing) =>
                existing.id != id && existing.name.toLowerCase() == name,
          );
      if (duplicate) return;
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

  void markProjectMutationsDone(Iterable<String> mutationIds) {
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

  void markProjectMutationConflict(String mutationId, Object? serverEntity) {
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

  SyncState readSyncState() {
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

  void configureSync({required String serverUrl, required String workspaceId}) {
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

  void recordSyncSuccess(int revision) {
    _db.execute(
      '''
      UPDATE sync_state
      SET last_revision = ?, last_sync_at = ?, last_error = ''
      WHERE id = 1
      ''',
      [revision, _clock().toUtc().millisecondsSinceEpoch],
    );
  }

  void recordSyncError(String message) {
    _db.execute('UPDATE sync_state SET last_error = ? WHERE id = 1', [message]);
  }

  void markMutationsDone(Iterable<String> mutationIds) {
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

  void markMutationConflict(String mutationId, Object? serverEntity) {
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

  List<SyncConflictRecord> listConflicts() {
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

  void resolveConflictWithServer(int conflictId) {
    _database.transaction(() {
      final rows = _db.select('SELECT * FROM sync_conflicts WHERE id = ?', [
        conflictId,
      ]);
      if (rows.isEmpty) return;
      final row = rows.single;
      final entityId = row['entity_id'] as String;
      if (row['entity_type'] == 'project') {
        _db.execute(
          "UPDATE project_outbox SET state = 'done' WHERE project_id = ? AND state IN ('pending', 'conflict')",
          [entityId],
        );
        _db.execute(
          "DELETE FROM sync_conflicts WHERE entity_type = 'project' AND entity_id = ?",
          [entityId],
        );
        final server = jsonDecode(row['server_json'] as String);
        if (server is Map) {
          _applyRemoteProject(entityId, Map<String, dynamic>.from(server));
        }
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
      if (organizerSyncKinds.contains(row['entity_type'])) {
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

  void resolveConflictKeepingLocal(int conflictId) {
    _database.transaction(() {
      final rows = _db.select('SELECT * FROM sync_conflicts WHERE id = ?', [
        conflictId,
      ]);
      if (rows.isEmpty) return;
      final row = rows.single;
      final entityId = row['entity_id'] as String;
      if (row['entity_type'] == 'project') {
        throw StateError('项目冲突只能采用服务端快照');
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
      if (organizerSyncKinds.contains(row['entity_type'])) {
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

  void applyRemotePage(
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

  void applyPushEchoes(List<Map<String, dynamic>> entities) {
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

  /// Commits one accepted push batch while preserving newer local edits.
  ///
  /// The server acknowledges mutations positionally. A restore response carries the
  /// old tombstone body, so when local content differs it is replayed as a follow-up
  /// upsert instead of overwriting the user's edits.
  void acknowledgeTaskPush({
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

  /// Drops one permanently rejected mutation without blocking later items.
  ///
  /// Purged-task restore rejections collapse the local row to a tombstone
  /// instead of leaving a retry loop that can never succeed.
  void rejectTaskMutation(String mutationId, {bool purged = false}) {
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

  Task? _applyRemoteTask(Map<String, dynamic> entity) {
    final id = entity['id'] as String;
    final existing = findById(id);
    final now = _clock().toUtc();
    final rawTitle = entity['title'];
    final hasTitle = rawTitle is String && rawTitle.trim().isNotEmpty;
    final title = hasTitle ? rawTitle.trim() : existing?.title;
    if (title == null || title.isEmpty) return existing;
    final rawDeletedAt = _parseServerTime(entity['deletedAt']);
    // Legacy servers and old Android clients send only tombstone metadata for deletes.
    // Keep the local snapshot so trash rows retain dates, tags, notices and checklists.
    if (!hasTitle && rawDeletedAt != null && existing != null) {
      final remoteVersion = entity['version'] is num
          ? (entity['version'] as num).toInt()
          : existing.version;
      final purgeKnown = entity.containsKey('purgedAt');
      final remotePurged = _parseServerTime(entity['purgedAt']);
      final purgedAt = existing.dirty
          ? existing.purgedAt ?? remotePurged
          : purgeKnown
          ? remotePurged
          : existing.purgedAt;
      final keepLocalPurge =
          existing.dirty &&
          existing.purgedAt != null &&
          purgeKnown &&
          remotePurged == null;
      _db.execute(
        '''
        UPDATE tasks
        SET deleted_at = ?, purged_at = ?, version = ?, updated_at = ?, dirty = ?
        WHERE id = ?
        ''',
        [
          rawDeletedAt.millisecondsSinceEpoch,
          purgedAt?.millisecondsSinceEpoch,
          remoteVersion,
          (_parseServerTime(entity['updatedAt']) ?? now).millisecondsSinceEpoch,
          keepLocalPurge ? 1 : 0,
          id,
        ],
      );
      return findById(id);
    }
    final projectId =
        entity['projectId'] as String? ?? existing?.projectId ?? 'inbox';
    _db.execute(
      'INSERT OR IGNORE INTO projects(id, name, color, icon, sort_order) VALUES (?, ?, ?, ?, ?)',
      [projectId, projectId, '#4772FA', '', 0],
    );
    final categoryId =
        entity['categoryId'] as String? ?? existing?.categoryId ?? 'life';
    var parentId = entity.containsKey('parentId')
        ? entity['parentId'] as String?
        : existing?.parentId;
    if (parentId != null &&
        _db.select('SELECT 1 FROM tasks WHERE id = ?', [parentId]).isEmpty) {
      parentId = null;
    }
    final hasStatus =
        entity.containsKey('status') ||
        entity.containsKey('completed') ||
        entity.containsKey('kanbanColumnId') ||
        entity.containsKey('kanbanStatus');
    final completed = hasStatus
        ? (entity['completed'] as bool? ?? (entity['status'] == 'completed'))
        : existing?.completed ?? false;
    final rawStatus = entity['status'];
    final rawKanban = entity['kanbanColumnId'] ?? entity['kanbanStatus'];
    final cancelled =
        hasStatus &&
        ((rawStatus == 'cancelled' && !completed) ||
            (rawStatus == null && rawKanban == 'abandoned'));
    final status = hasStatus
        ? TaskStatus.fromWire(
            cancelled
                ? TaskStatus.cancelled.wireValue
                : rawStatus is String
                ? rawStatus
                : completed
                ? TaskStatus.completed.wireValue
                : TaskStatus.open.wireValue,
          )
        : existing?.status ?? TaskStatus.open;
    var kanbanColumnId = hasStatus
        ? (rawKanban is String &&
                  rawKanban.isNotEmpty &&
                  rawKanban != 'abandoned' &&
                  rawKanban != 'completed'
              ? rawKanban
              : '')
        : existing?.kanbanColumnId ?? '';
    final columnPrefix = '${projectId}__';
    if (kanbanColumnId.startsWith(columnPrefix)) {
      kanbanColumnId = kanbanColumnId.substring(columnPrefix.length);
    }
    if (cancelled) kanbanColumnId = '';
    final checklist = <TaskChecklistItem>[];
    final rawChecklist = entity['checklistItems'];
    final hasChecklist = entity.containsKey('checklistItems');
    if (hasChecklist && rawChecklist is List) {
      var order = 0;
      for (final value in rawChecklist) {
        if (value is! Map) continue;
        checklist.add(
          TaskChecklistItem(
            id: value['id'] as String,
            title: value['title'] as String? ?? '',
            completed: value['completed'] == true,
            sortOrder: value['sortOrder'] as int? ?? order,
          ),
        );
        order++;
      }
    } else if (!hasChecklist) {
      checklist.addAll(existing?.checklistItems ?? const <TaskChecklistItem>[]);
    }
    final labels = <String>[];
    final rawTags = entity['tagNames'];
    final hasTagData =
        entity.containsKey('tagNames') || entity.containsKey('tagIds');
    if (!hasTagData) {
      labels.addAll(existing?.labels ?? const <String>[]);
    } else if (rawTags is List) {
      labels.addAll(rawTags.whereType<String>());
    } else if (entity['tagIds'] is List) {
      final tagsById = {
        for (final tag in listTags(projectId: projectId)) tag.id: tag.name,
      };
      labels.addAll(
        (entity['tagIds'] as List).whereType<String>().map(
          (id) => tagsById[id] ?? id,
        ),
      );
    }
    final reminders = <TaskReminder>[];
    final reusableReminderIds = <String, List<String>>{};
    for (final reminder in existing?.reminders ?? const <TaskReminder>[]) {
      final key = '${reminder.minuteOfDay}:${reminder.anchor}';
      (reusableReminderIds[key] ??= []).add(reminder.id);
    }
    final rawReminders = entity['reminderTimes'];
    final hasReminders = entity.containsKey('reminderTimes');
    if (!hasReminders) {
      reminders.addAll(existing?.reminders ?? const <TaskReminder>[]);
    } else if (rawReminders is List) {
      var index = 0;
      for (final value in rawReminders.whereType<String>()) {
        final minutes = _parseWallTime(value);
        if (minutes == null) continue;
        final anchor =
            entity['reminderAnchors'] is List &&
                index < (entity['reminderAnchors'] as List).length &&
                (entity['reminderAnchors'] as List)[index] is String
            ? (entity['reminderAnchors'] as List)[index] as String
            : 'scheduled';
        final reusable = reusableReminderIds['$minutes:$anchor'];
        final reminderId = reusable != null && reusable.isNotEmpty
            ? reusable.removeAt(0)
            : '$id:reminder:$index:$value';
        reminders.add(
          TaskReminder(id: reminderId, minuteOfDay: minutes, anchor: anchor),
        );
        index++;
      }
    }
    final rawRepeat = entity['repeat'];
    final hasRepeat = entity.containsKey('repeat');
    final repeat = hasRepeat
        ? rawRepeat is Map
              ? Map<String, dynamic>.from(rawRepeat)
              : const <String, dynamic>{}
        : existing?.repeatConfig ?? const <String, dynamic>{};
    final repeatKind = hasRepeat
        ? TaskRepeatKind.fromWire(
            repeat['type'] as String? ?? repeat['frequency'] as String?,
          )
        : existing?.repeatKind ?? TaskRepeatKind.none;
    final completedOccurrences = hasRepeat
        ? <String>{}
        : {...?existing?.completedOccurrences};
    final instances = repeat['instances'];
    if (instances is Map) {
      for (final entry in instances.entries) {
        if (entry.value is Map && (entry.value as Map)['completed'] == true) {
          completedOccurrences.add(entry.key.toString());
        }
      }
    }
    final task = Task(
      id: id,
      title: title,
      note: entity.containsKey('note')
          ? entity['note'] as String? ?? ''
          : existing?.note ?? '',
      projectId: projectId,
      categoryId: categoryId,
      parentId: parentId,
      status: status,
      priority: TaskPriority.fromWire(
        entity['priority'] as String? ??
            existing?.priority.wireValue ??
            TaskPriority.none.wireValue,
      ),
      pinned: entity['pinned'] as bool? ?? existing?.pinned ?? false,
      dueDate: entity.containsKey('dueDate')
          ? parseIsoDate(entity['dueDate'] as String?)
          : existing?.dueDate,
      dueTimeMinutes: entity.containsKey('dueTime')
          ? _parseWallTime(entity['dueTime'] as String?)
          : existing?.dueTimeMinutes,
      endDate: entity.containsKey('endDate')
          ? parseIsoDate(entity['endDate'] as String?)
          : existing?.endDate,
      endTimeMinutes: entity.containsKey('endTime')
          ? _parseWallTime(entity['endTime'] as String?)
          : existing?.endTimeMinutes,
      deadlineDate: entity.containsKey('deadlineDate')
          ? parseIsoDate(entity['deadlineDate'] as String?)
          : existing?.deadlineDate,
      timezone: (entity['timezone'] as String?)?.trim().isNotEmpty == true
          ? (entity['timezone'] as String).trim()
          : existing?.timezone ?? systemTimezoneId(),
      sortOrder: entity['sortOrder'] is num
          ? (entity['sortOrder'] as num).toInt()
          : existing?.sortOrder ?? 0,
      kanbanColumnId: kanbanColumnId,
      repeatKind: repeatKind,
      repeatInterval: repeat['interval'] is num
          ? (repeat['interval'] as num).toInt()
          : existing?.repeatInterval ?? 1,
      repeatUntil: hasRepeat
          ? parseIsoDate(
              repeat['until'] as String? ?? repeat['untilDate'] as String?,
            )
          : existing?.repeatUntil,
      repeatConfig: repeat,
      completedOccurrences: completedOccurrences,
      createdAt:
          _parseServerTime(entity['createdAt']) ?? existing?.createdAt ?? now,
      updatedAt: _parseServerTime(entity['updatedAt']) ?? now,
      completedAt: entity.containsKey('completedAt')
          ? _parseServerTime(entity['completedAt'])
          : existing?.completedAt,
      deletedAt: entity.containsKey('deletedAt')
          ? _parseServerTime(entity['deletedAt'])
          : existing?.deletedAt,
      purgedAt: entity.containsKey('purgedAt')
          ? _parseServerTime(entity['purgedAt'])
          : existing?.purgedAt,
      version: entity['version'] is num
          ? (entity['version'] as num).toInt()
          : 1,
      dirty: false,
      labels: labels,
      checklistItems: checklist,
      reminders: reminders,
      url: entity.containsKey('url')
          ? entity['url'] as String? ?? ''
          : existing?.url ?? '',
    );
    _db.execute(
      '''
      INSERT INTO tasks(
        id, title, note, project_id, category_id, parent_id, status, priority,
        pinned, due_date, due_time, end_date, end_time, timezone, sort_order,
        created_at, updated_at, completed_at, deleted_at, purged_at,
        version, dirty, url, repeat_kind, repeat_interval, repeat_until,
        kanban_column_id
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        title = excluded.title,
        note = excluded.note,
        project_id = excluded.project_id,
        category_id = excluded.category_id,
        parent_id = excluded.parent_id,
        status = excluded.status,
        priority = excluded.priority,
        pinned = excluded.pinned,
        due_date = excluded.due_date,
        due_time = excluded.due_time,
        end_date = excluded.end_date,
        end_time = excluded.end_time,
        timezone = excluded.timezone,
        sort_order = excluded.sort_order,
        updated_at = excluded.updated_at,
        completed_at = excluded.completed_at,
        deleted_at = excluded.deleted_at,
        purged_at = excluded.purged_at,
        version = excluded.version,
        dirty = 0,
        url = excluded.url,
        repeat_kind = excluded.repeat_kind,
        repeat_interval = excluded.repeat_interval,
        repeat_until = excluded.repeat_until,
        kanban_column_id = excluded.kanban_column_id
      ''',
      [
        ..._taskParameters(task).sublist(0, 21),
        task.url,
        ..._taskParameters(task).sublist(23),
      ],
    );
    final changedOccurrences = _changedOccurrenceDates(existing, task);
    for (final date in changedOccurrences) {
      _bumpOccurrenceRevision(task.id, date);
    }
    _replaceRelations(task);
    _db.execute('DELETE FROM task_occurrence_completions WHERE task_id = ?', [
      task.id,
    ]);
    for (final date in task.completedOccurrences) {
      _db.execute(
        'INSERT INTO task_occurrence_completions(task_id, occurrence_date, completed_at) VALUES (?, ?, ?)',
        [task.id, date, _clock().toUtc().millisecondsSinceEpoch],
      );
    }
    return task;
  }

  void _applyRemoteProject(String id, Map<String, dynamic> entity) {
    final name = (entity['name'] as String?)?.trim();
    if (name == null || name.isEmpty) return;
    final existing = _db.select('SELECT * FROM projects WHERE id = ?', [id]);
    final now = _clock().toUtc().millisecondsSinceEpoch;
    final rawModifiedAt = entity['modifiedAt'];
    final modifiedAt = rawModifiedAt is int
        ? rawModifiedAt
        : _parseServerTime(rawModifiedAt)?.millisecondsSinceEpoch ?? now;
    if (existing.isEmpty) {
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
          updated_at, folder_id
        ) VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?)
        ''',
        [
          id,
          name,
          entity['color'] as String? ?? '#4D6EF5',
          entity['icon'] as String? ?? '',
          id == 'inbox'
              ? -2147483648
              : entity['sort'] is num
              ? (entity['sort'] as num).toInt()
              : maxOrder + 10,
          entity['archived'] == true ? 1 : 0,
          entity['version'] is num ? (entity['version'] as num).toInt() : 1,
          modifiedAt,
          entity['folderId'] is String ? entity['folderId'] as String : '',
        ],
      );
    } else {
      final current = existing.single;
      final keepFolder =
          (current['folder_dirty'] as int? ?? 0) == 1 ||
          entity['folderId'] is! String;
      _db.execute(
        '''
        UPDATE projects
        SET name = ?, color = ?, icon = ?, sort_order = ?, archived = ?,
            version = ?, dirty = 0, updated_at = ?, folder_id = ?
        WHERE id = ?
        ''',
        [
          name,
          entity['color'] as String? ?? current['color'],
          entity['icon'] is String
              ? entity['icon'] as String
              : current['icon'] as String? ?? '',
          id == 'inbox'
              ? current['sort_order'] as int
              : entity['sort'] is num
              ? (entity['sort'] as num).toInt()
              : current['sort_order'] as int,
          entity['archived'] == true ? 1 : 0,
          entity['version'] is num
              ? (entity['version'] as num).toInt()
              : current['version'] as int,
          modifiedAt,
          keepFolder
              ? current['folder_id'] as String? ?? ''
              : entity['folderId'] as String,
          id,
        ],
      );
    }
  }

  static DateTime? _parseServerTime(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }

  static int? _parseWallTime(Object? value) {
    if (value is! String) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  Task _requireTask(String id) {
    final task = findById(id);
    if (task == null) {
      throw const TaskValidationException('任务已不存在');
    }
    return task;
  }

  String _validateCategoryName(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty || normalized.runes.length > 120) {
      throw const TaskValidationException('分类名称需为 1 到 120 个字符');
    }
    return normalized;
  }

  void _validateColor(String value, String message) {
    if (!RegExp(r'^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$').hasMatch(value.trim())) {
      throw TaskValidationException(message);
    }
  }

  String _normalizedColor(String? value, String fallback) {
    final candidate = value?.trim() ?? '';
    return RegExp(r'^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$').hasMatch(candidate)
        ? candidate
        : fallback;
  }

  void _enqueueCategoryMutation(
    TaskCategory category, {
    required bool deleted,
  }) {
    _enqueueMetadataMutation(
      entityType: 'category',
      entityId: category.id,
      operation: deleted ? 'delete' : 'upsert',
      baseVersion: category.version - 1,
      payload: {
        'id': category.id,
        'name': category.name,
        'color': category.color,
        'icon': category.icon,
        'deleted': deleted,
      },
    );
  }

  void _enqueueFilterMutation(SavedTaskFilter filter) {
    _enqueueMetadataMutation(
      entityType: 'filter',
      entityId: filter.id,
      operation: filter.deleted ? 'delete' : 'upsert',
      baseVersion: filter.version - 1,
      payload: {
        'id': filter.id,
        'name': filter.name,
        'criteria': filter.criteria.toJson(),
        'updatedAt': filter.updatedAt,
        'version': filter.version,
        'deleted': filter.deleted,
      },
    );
  }

  void _enqueueMetadataMutation({
    required String entityType,
    required String entityId,
    required String operation,
    required int baseVersion,
    required Map<String, dynamic> payload,
  }) {
    final mutationId = _uuid.v4();
    final now = _clock().toUtc().millisecondsSinceEpoch;
    _db.execute(
      '''
      INSERT INTO metadata_outbox(
        mutation_id, entity_type, entity_id, operation, base_version,
        payload, created_at, state
      ) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending')
      ''',
      [
        mutationId,
        entityType,
        entityId,
        operation,
        baseVersion,
        jsonEncode(payload),
        now,
      ],
    );
  }

  void _requireOrganizerKind(String kind) {
    if (!organizerStoredKinds.contains(kind)) {
      throw TaskValidationException('不支持的组织数据类型：$kind');
    }
  }

  void _validateRelations(Task task, {bool allowArchivedProject = false}) {
    final projectExists = _db.select(
      allowArchivedProject
          ? 'SELECT 1 FROM projects WHERE id = ?'
          : 'SELECT 1 FROM projects WHERE id = ? AND archived = 0',
      [task.projectId],
    ).isNotEmpty;
    if (!projectExists) {
      throw const TaskValidationException('清单不存在或已归档');
    }
    final categoryExists = _db.select('SELECT 1 FROM categories WHERE id = ?', [
      task.categoryId,
    ]).isNotEmpty;
    if (!categoryExists) {
      throw const TaskValidationException('分类不存在');
    }
    if (task.parentId == task.id) {
      throw const TaskValidationException('任务不能成为自己的子任务');
    }
    if (task.parentId != null) {
      final parent = findById(task.parentId!);
      if (parent == null || parent.deleted || parent.purged) {
        throw const TaskValidationException('父任务不存在');
      }
      final seen = <String>{task.id};
      var cursor = parent;
      while (cursor.parentId != null) {
        if (!seen.add(cursor.id)) {
          throw const TaskValidationException('任务父子关系不能形成循环');
        }
        final next = findById(cursor.parentId!);
        if (next == null) break;
        cursor = next;
      }
      if (!seen.add(cursor.id)) {
        throw const TaskValidationException('任务父子关系不能形成循环');
      }
    }
  }

  List<Object?> _taskParameters(Task task) {
    return [
      task.id,
      task.title,
      task.note,
      task.projectId,
      task.categoryId,
      task.parentId,
      task.status.wireValue,
      task.priority.wireValue,
      task.pinned ? 1 : 0,
      task.dueDate == null ? null : isoDate(task.dueDate!),
      task.dueTimeMinutes,
      task.endDate == null ? null : isoDate(task.endDate!),
      task.endTimeMinutes,
      task.timezone,
      task.sortOrder,
      task.createdAt.millisecondsSinceEpoch,
      task.updatedAt.millisecondsSinceEpoch,
      task.completedAt?.millisecondsSinceEpoch,
      task.deletedAt?.millisecondsSinceEpoch,
      task.purgedAt?.millisecondsSinceEpoch,
      task.version,
      task.dirty ? 1 : 0,
      task.url,
      task.repeatKind.wireValue,
      task.repeatInterval,
      task.repeatUntil == null ? null : isoDate(task.repeatUntil!),
      task.kanbanColumnId,
    ];
  }

  void _replaceRelations(Task task) {
    _db.execute('DELETE FROM checklist_items WHERE task_id = ?', [task.id]);
    _db.execute('DELETE FROM reminders WHERE task_id = ?', [task.id]);
    _db.execute('DELETE FROM task_tags WHERE task_id = ?', [task.id]);
    for (var index = 0; index < task.checklistItems.length; index++) {
      final item = task.checklistItems[index];
      _db.execute(
        'INSERT INTO checklist_items(id, task_id, title, completed, sort_order) VALUES (?, ?, ?, ?, ?)',
        [
          item.id,
          task.id,
          item.title.trim(),
          item.completed ? 1 : 0,
          item.sortOrder == 0 ? index : item.sortOrder,
        ],
      );
    }
    for (final reminder in task.reminders) {
      _db.execute(
        'INSERT INTO reminders(id, task_id, minute_of_day, anchor) VALUES (?, ?, ?, ?)',
        [reminder.id, task.id, reminder.minuteOfDay, reminder.anchor],
      );
    }
    for (final label in task.labels) {
      _db.execute('INSERT INTO task_tags(task_id, tag_name) VALUES (?, ?)', [
        task.id,
        label,
      ]);
    }
    if (task.repeatConfig.isEmpty) {
      _db.execute('DELETE FROM task_repeat_configs WHERE task_id = ?', [
        task.id,
      ]);
    } else {
      _db.execute(
        'INSERT OR REPLACE INTO task_repeat_configs(task_id, config_json) VALUES (?, ?)',
        [task.id, jsonEncode(task.repeatConfig)],
      );
    }
    if (task.deadlineDate == null) {
      _db.execute('DELETE FROM task_extras WHERE task_id = ?', [task.id]);
    } else {
      _db.execute(
        'INSERT OR REPLACE INTO task_extras(task_id, deadline_date) VALUES (?, ?)',
        [task.id, isoDate(task.deadlineDate!)],
      );
    }
  }

  void _enqueue(
    Task task, {
    required String operation,
    required int baseVersion,
  }) {
    final createdAt = _clock().toUtc().millisecondsSinceEpoch;
    final payload = switch (operation) {
      'delete' =>
        task.purgedAt == null
            ? {'deletedAt': task.deletedAt?.toUtc().toIso8601String()}
            : {'purgedAt': task.purgedAt!.toUtc().toIso8601String()},
      'restore' => {'projectId': task.projectId},
      _ => taskSyncPayload(task, tags: listTags(projectId: task.projectId)),
    };
    _db.execute(
      '''
      INSERT INTO sync_outbox(
        mutation_id, entity_type, entity_id, operation, base_version,
        workspace_id, payload, created_at, state
      ) VALUES (?, 'task', ?, ?, ?, 'local', ?, ?, 'pending')
      ''',
      [
        _uuid.v4(),
        task.id,
        operation,
        baseVersion,
        jsonEncode(payload),
        createdAt,
      ],
    );
  }

  List<Task> _withRelations(ResultSet rows) {
    if (rows.isEmpty) return const [];
    final taskIds = rows.map((row) => row['id'] as String).toList();
    final marks = List.filled(taskIds.length, '?').join(',');
    final checklists = <String, List<TaskChecklistItem>>{};
    for (final row in _db.select(
      'SELECT * FROM checklist_items WHERE task_id IN ($marks) ORDER BY sort_order ASC, id ASC',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (checklists[taskId] ??= []).add(
        TaskChecklistItem(
          id: row['id'] as String,
          title: row['title'] as String,
          completed: (row['completed'] as int) == 1,
          sortOrder: row['sort_order'] as int,
        ),
      );
    }
    final reminders = <String, List<TaskReminder>>{};
    for (final row in _db.select(
      'SELECT * FROM reminders WHERE task_id IN ($marks) ORDER BY minute_of_day ASC, id ASC',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (reminders[taskId] ??= []).add(
        TaskReminder(
          id: row['id'] as String,
          minuteOfDay: row['minute_of_day'] as int,
          anchor: row['anchor'] as String,
        ),
      );
    }
    final labels = <String, List<String>>{};
    for (final row in _db.select(
      'SELECT * FROM task_tags WHERE task_id IN ($marks) ORDER BY tag_name ASC',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (labels[taskId] ??= []).add(row['tag_name'] as String);
    }
    final completions = <String, Set<String>>{};
    for (final row in _db.select(
      'SELECT task_id, occurrence_date FROM task_occurrence_completions WHERE task_id IN ($marks)',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (completions[taskId] ??= {}).add(row['occurrence_date'] as String);
    }
    final occurrenceRevisions = <String, Map<String, int>>{};
    for (final row in _db.select(
      'SELECT task_id, occurrence_date, revision FROM task_occurrence_revisions WHERE task_id IN ($marks)',
      taskIds,
    )) {
      final taskId = row['task_id'] as String;
      (occurrenceRevisions[taskId] ??= {})[row['occurrence_date'] as String] =
          row['revision'] as int;
    }
    final repeatConfigs = <String, Map<String, dynamic>>{};
    for (final row in _db.select(
      'SELECT task_id, config_json FROM task_repeat_configs WHERE task_id IN ($marks)',
      taskIds,
    )) {
      try {
        final value = jsonDecode(row['config_json'] as String);
        if (value is Map) {
          repeatConfigs[row['task_id'] as String] = Map<String, dynamic>.from(
            value,
          );
        }
      } on FormatException {
        // Corrupt derived repeat metadata degrades to the typed rule columns.
      }
    }
    final deadlines = <String, DateTime?>{};
    for (final row in _db.select(
      'SELECT task_id, deadline_date FROM task_extras WHERE task_id IN ($marks)',
      taskIds,
    )) {
      deadlines[row['task_id'] as String] = parseIsoDate(
        row['deadline_date'] as String?,
      );
    }
    return rows
        .map(
          (row) => _taskFromRow(
            row,
            checklistItems: checklists[row['id']] ?? const [],
            reminders: reminders[row['id']] ?? const [],
            labels: labels[row['id']] ?? const [],
            completedOccurrences: completions[row['id']] ?? const {},
            occurrenceRevisions: occurrenceRevisions[row['id']] ?? const {},
            repeatConfig: repeatConfigs[row['id']] ?? const {},
            deadlineDate: deadlines[row['id']],
          ),
        )
        .toList(growable: false);
  }

  Task _taskFromRow(
    Row row, {
    required List<TaskChecklistItem> checklistItems,
    required List<TaskReminder> reminders,
    required List<String> labels,
    required Set<String> completedOccurrences,
    required Map<String, int> occurrenceRevisions,
    required Map<String, dynamic> repeatConfig,
    required DateTime? deadlineDate,
  }) {
    DateTime? utcMillis(Object? value) => value == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(value as int, isUtc: true);
    return Task(
      id: row['id'] as String,
      title: row['title'] as String,
      note: row['note'] as String,
      projectId: row['project_id'] as String,
      categoryId: row['category_id'] as String,
      parentId: row['parent_id'] as String?,
      status: TaskStatus.fromWire(row['status'] as String?),
      priority: TaskPriority.fromWire(row['priority'] as String?),
      pinned: (row['pinned'] as int) == 1,
      dueDate: parseIsoDate(row['due_date'] as String?),
      dueTimeMinutes: row['due_time'] as int?,
      endDate: parseIsoDate(row['end_date'] as String?),
      endTimeMinutes: row['end_time'] as int?,
      timezone: row['timezone'] as String,
      sortOrder: row['sort_order'] as int,
      kanbanColumnId: row['kanban_column_id'] as String? ?? '',
      repeatKind: TaskRepeatKind.fromWire(row['repeat_kind'] as String?),
      repeatInterval: row['repeat_interval'] as int? ?? 1,
      repeatUntil: parseIsoDate(row['repeat_until'] as String?),
      repeatConfig: repeatConfig,
      completedOccurrences: completedOccurrences,
      occurrenceRevisions: occurrenceRevisions,
      deadlineDate: deadlineDate,
      createdAt: utcMillis(row['created_at'])!,
      updatedAt: utcMillis(row['updated_at'])!,
      completedAt: utcMillis(row['completed_at']),
      deletedAt: utcMillis(row['deleted_at']),
      purgedAt: utcMillis(row['purged_at']),
      version: row['version'] as int,
      dirty: (row['dirty'] as int) == 1,
      labels: labels,
      checklistItems: checklistItems,
      reminders: reminders,
      url: row['url'] as String? ?? '',
    );
  }

  Set<String> _changedOccurrenceDates(Task? previous, Task next) {
    final changed = <String>{};
    final oldCompleted = previous?.completedOccurrences ?? const <String>{};
    final allDates = {...oldCompleted, ...next.completedOccurrences};
    for (final date in allDates) {
      if (oldCompleted.contains(date) !=
          next.completedOccurrences.contains(date)) {
        changed.add(date);
      }
    }
    Map<String, Object?> overrideMap(Task? task) {
      final raw = task?.repeatConfig['instances'];
      if (raw is! Map) return const {};
      return {
        for (final entry in raw.entries)
          if (entry.value is Map)
            entry.key.toString(): Map<String, dynamic>.from(entry.value as Map)
              ..remove('completed'),
      };
    }

    final oldOverrides = overrideMap(previous);
    final newOverrides = overrideMap(next);
    final keys = {...oldOverrides.keys, ...newOverrides.keys};
    for (final date in keys) {
      if (jsonEncode(oldOverrides[date]) != jsonEncode(newOverrides[date])) {
        changed.add(date);
      }
    }
    return changed;
  }

  void _bumpOccurrenceRevision(String taskId, String occurrenceDate) {
    _db.execute(
      '''
      INSERT INTO task_occurrence_revisions(task_id, occurrence_date, revision)
      VALUES (?, ?, 1)
      ON CONFLICT(task_id, occurrence_date) DO UPDATE SET
        revision = revision + 1
      ''',
      [taskId, occurrenceDate],
    );
  }

  List<String> _cleanLabels(List<String> values) {
    final seen = <String>{};
    return values
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty && seen.add(value.toLowerCase()))
        .take(32)
        .toList(growable: false);
  }

  List<TaskChecklistItem> _cleanChecklist(List<TaskChecklistItem> values) {
    final seen = <String>{};
    return values
        .where((item) => item.title.trim().isNotEmpty && seen.add(item.id))
        .map((item) => item.copyWith(title: item.title.trim()))
        .take(200)
        .toList(growable: false);
  }
}

class TaskValidationException implements Exception {
  const TaskValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AgentToolException implements Exception {
  const AgentToolException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => '$code: $message';
}

class NativeCommandConflictException implements Exception {
  const NativeCommandConflictException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NativeCommandResult {
  const NativeCommandResult({
    required this.status,
    this.taskId,
    this.version,
    this.reason,
  });

  factory NativeCommandResult.fromJson(Map<String, dynamic> json) {
    return NativeCommandResult(
      status: json['status'] as String? ?? 'rejected',
      taskId: json['taskId'] as String?,
      version: json['version'] as int?,
      reason: json['reason'] as String?,
    );
  }

  final String status;
  final String? taskId;
  final int? version;
  final String? reason;

  Map<String, Object?> toJson() => {
    'status': status,
    if (taskId != null) 'taskId': taskId,
    if (version != null) 'version': version,
    if (reason != null) 'reason': reason,
  };
}

class BackupImportResult {
  const BackupImportResult({required this.imported, required this.skipped});

  final int imported;
  final int skipped;
}

class SyncDataSpaceMismatchException implements Exception {
  const SyncDataSpaceMismatchException(this.message);

  final String message;

  @override
  String toString() => message;
}
