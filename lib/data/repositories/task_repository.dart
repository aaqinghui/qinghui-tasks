import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/task.dart';
import '../../domain/models/task_draft.dart';
import '../../domain/services/local_date.dart';
import '../database/qh_database.dart';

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
          ),
        )
        .toList(growable: false);
  }

  List<TaskCategory> listCategories() {
    final rows = _db.select(
      'SELECT * FROM categories ORDER BY sort_order ASC, name ASC',
    );
    return rows
        .map(
          (row) => TaskCategory(
            id: row['id'] as String,
            name: row['name'] as String,
            color: row['color'] as String,
            icon: row['icon'] as String,
            sortOrder: row['sort_order'] as int,
          ),
        )
        .toList(growable: false);
  }

  Task createTask(TaskDraft draft, {String? id}) {
    final title = draft.title.trim();
    if (title.isEmpty) {
      throw const TaskValidationException('任务标题不能为空');
    }
    final now = _clock().toUtc();
    final task = Task(
      id: id ?? _uuid.v4(),
      title: title,
      note: draft.note.trim(),
      projectId: draft.projectId,
      categoryId: draft.categoryId,
      parentId: draft.parentId,
      priority: draft.priority,
      pinned: draft.pinned,
      dueDate: draft.dueDate == null ? null : dateOnly(draft.dueDate!),
      dueTimeMinutes: draft.dueTimeMinutes,
      endDate: draft.endDate == null ? null : dateOnly(draft.endDate!),
      endTimeMinutes: draft.endTimeMinutes,
      labels: _cleanLabels(draft.labels),
      checklistItems: _cleanChecklist(draft.checklistItems),
      reminders: draft.reminders,
      url: draft.url.trim(),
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
          version, dirty, url
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''', _taskParameters(task));
      _replaceRelations(task);
      _enqueue(task, operation: 'upsert', baseVersion: 0);
    });
    return task;
  }

  Task saveTask(Task task) {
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
      updatedAt: now,
      version: existing.version + 1,
      dirty: true,
    );
    _validateRelations(updated);
    _database.transaction(() {
      _db.execute(
        '''
        UPDATE tasks SET
          title = ?, note = ?, project_id = ?, category_id = ?, parent_id = ?,
          status = ?, priority = ?, pinned = ?, due_date = ?, due_time = ?,
          end_date = ?, end_time = ?, timezone = ?, sort_order = ?,
          updated_at = ?, completed_at = ?, deleted_at = ?, purged_at = ?,
          version = ?, dirty = ?, url = ?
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
          updated.id,
        ],
      );
      _replaceRelations(updated);
      _enqueue(updated, operation: 'upsert', baseVersion: existing.version);
    });
    return updated;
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

  Task setPinned(String id, bool pinned) {
    final task = _requireTask(id);
    return saveTask(task.copyWith(pinned: pinned, updatedAt: _clock().toUtc()));
  }

  Task moveToTrash(String id) {
    final task = _requireTask(id);
    return saveTask(
      task.copyWith(
        deletedAt: _clock().toUtc(),
        purgedAt: null,
        updatedAt: _clock().toUtc(),
      ),
    );
  }

  Task restoreFromTrash(String id) {
    final task = _requireTask(id);
    return saveTask(
      task.copyWith(
        deletedAt: null,
        purgedAt: null,
        updatedAt: _clock().toUtc(),
      ),
    );
  }

  Task purgeFromTrash(String id) {
    final task = _requireTask(id);
    return saveTask(
      task.copyWith(purgedAt: _clock().toUtc(), updatedAt: _clock().toUtc()),
    );
  }

  NativeCommandResult applyNativeCommand({
    required String commandId,
    required String type,
    required String taskId,
    required int? expectedVersion,
    required int issuedAt,
  }) {
    final payloadHash = '$type:$taskId:$expectedVersion:$issuedAt';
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
      } else if (expectedVersion != null && task.version > expectedVersion) {
        if (type == 'complete' && !task.completed) {
          setCompleted(task.id, true);
          result = NativeCommandResult(
            status: 'applied',
            taskId: task.id,
            version: task.version + 1,
          );
        } else {
          result = const NativeCommandResult(status: 'stale', reason: '任务已经变化');
        }
      } else if (type == 'complete') {
        final updated = task.completed ? task : setCompleted(task.id, true);
        result = NativeCommandResult(
          status: 'applied',
          taskId: updated.id,
          version: updated.version,
        );
      } else if (type == 'snooze') {
        result = NativeCommandResult(status: 'applied', taskId: task.id);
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

  List<Map<String, Object?>> pendingMutations() {
    return _db
        .select(
          'SELECT * FROM sync_outbox WHERE state = ? ORDER BY created_at ASC, mutation_id ASC',
          ['pending'],
        )
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  Task _requireTask(String id) {
    final task = findById(id);
    if (task == null) {
      throw const TaskValidationException('任务已不存在');
    }
    return task;
  }

  void _validateRelations(Task task) {
    final projectExists = _db.select(
      'SELECT 1 FROM projects WHERE id = ? AND archived = 0',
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
  }

  void _enqueue(
    Task task, {
    required String operation,
    required int baseVersion,
  }) {
    final createdAt = _clock().toUtc().millisecondsSinceEpoch;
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
        jsonEncode(_taskJson(task)),
        createdAt,
      ],
    );
  }

  Map<String, Object?> _taskJson(Task task) {
    return {
      'id': task.id,
      'title': task.title,
      'note': task.note,
      'projectId': task.projectId,
      'categoryId': task.categoryId,
      'parentId': task.parentId,
      'status': task.status.wireValue,
      'priority': task.priority.wireValue,
      'pinned': task.pinned,
      'dueDate': task.dueDate == null ? null : isoDate(task.dueDate!),
      'dueTime': task.dueTimeMinutes == null
          ? null
          : formatWallTime(task.dueTimeMinutes!),
      'endDate': task.endDate == null ? null : isoDate(task.endDate!),
      'endTime': task.endTimeMinutes == null
          ? null
          : formatWallTime(task.endTimeMinutes!),
      'timezone': task.timezone,
      'sortOrder': task.sortOrder,
      'completedAt': task.completedAt?.millisecondsSinceEpoch,
      'deletedAt': task.deletedAt?.millisecondsSinceEpoch,
      'purgedAt': task.purgedAt?.millisecondsSinceEpoch,
      'version': task.version,
      'labels': task.labels,
      'checklistItems': task.checklistItems
          .map(
            (item) => {
              'id': item.id,
              'title': item.title,
              'completed': item.completed,
              'sortOrder': item.sortOrder,
            },
          )
          .toList(growable: false),
      'reminders': task.reminders
          .map(
            (item) => {
              'id': item.id,
              'minuteOfDay': item.minuteOfDay,
              'anchor': item.anchor,
            },
          )
          .toList(growable: false),
      'url': task.url,
    };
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
    return rows
        .map(
          (row) => _taskFromRow(
            row,
            checklistItems: checklists[row['id']] ?? const [],
            reminders: reminders[row['id']] ?? const [],
            labels: labels[row['id']] ?? const [],
          ),
        )
        .toList(growable: false);
  }

  Task _taskFromRow(
    Row row, {
    required List<TaskChecklistItem> checklistItems,
    required List<TaskReminder> reminders,
    required List<String> labels,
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
