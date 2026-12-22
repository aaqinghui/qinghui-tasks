// Validates task relations and keeps catalog mutation envelopes on the same database.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskValidation on TaskRepository {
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
    if (!TaskRepository.organizerStoredKinds.contains(kind)) {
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
}
