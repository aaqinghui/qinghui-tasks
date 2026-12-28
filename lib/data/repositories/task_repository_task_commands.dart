// Owns task upserts and exact occurrence mutations on the shared SQLite transaction.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskTaskCommands on TaskRepository {
  Task _implCreateTask(TaskDraft draft, {String? id}) {
    final title = draft.title.trim();
    if (title.isEmpty) {
      throw const TaskValidationException('任务标题不能为空');
    }
    final now = _clock().toUtc();
    final dueDate = draft.dueDate == null
        ? (draft.repeatKind == TaskRepeatKind.none ? null : dateOnly(_clock()))
        : dateOnly(draft.dueDate!);
    final candidate = Task(
      id: id ?? _uuid.v4(),
      title: title,
      note: draft.note,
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
      scheduleReminderEnabled: draft.scheduleReminderEnabled,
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
    final task = _withoutDeletedTags(candidate);
    if (!TaskRepeatKind.validRuleShape(task.repeatConfig)) {
      throw const TaskValidationException('重复规则或单次提醒时间无效');
    }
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
      final mutation = _enqueue(task, operation: 'upsert', baseVersion: 0);
      withHistoryContext(
        () => _captureTask(null, task, mutation),
        checkedAt: draft.checkedAt,
      );
    });
    return task;
  }

  Task _implSaveTask(Task task) => _saveTask(task);

  List<Task> _implCreateTasksWithIds(List<(String, TaskDraft)> items) {
    return _database.transaction(() {
      return [for (final item in items) createTask(item.$2, id: item.$1)];
    });
  }

  Task _saveTask(
    Task task, {
    String operation = 'upsert',
    Task? historyBefore,
    bool recordSort = true,
  }) {
    task = _withoutDeletedTags(task);
    final existing = findById(task.id);
    if (existing == null) {
      throw const TaskValidationException('任务已不存在');
    }
    if (existing.hasUnsupportedRule || task.hasUnsupportedRule) {
      throw const TaskValidationException('重复规则暂不支持，请先同步修正版本或升级');
    }
    final title = task.title.trim();
    if (title.isEmpty) {
      throw const TaskValidationException('任务标题不能为空');
    }
    final now = _clock().toUtc();
    final updated = task.copyWith(
      title: title,
      note: task.note,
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
      // A user edit, even one later reverted, removes this row from the
      // destructive part of a batch undo. Pure sync receipts bypass this path.
      _db.execute(
        "UPDATE transfer_members SET signature='' WHERE entity=? AND signature<>''",
        [updated.id],
      );
      _replaceRelations(updated);
      final mutation = _enqueue(
        updated,
        operation: operation,
        baseVersion: existing.version,
      );
      _captureTask(
        historyBefore ?? existing,
        updated,
        mutation,
        recordSort: recordSort,
      );
    });
    return findById(updated.id) ?? updated;
  }

  Task _implSetCompleted(String id, bool completed) {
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

  Task _implSetOccurrenceCompleted(
    String taskId,
    String occurrenceDate,
    bool completed, {
    Map<String, Object?> patch = const {},
  }) {
    final task = _requireTask(taskId);
    if (!task.repeats) {
      throw const TaskValidationException('重复系列已变化，请重新打开');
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
    if (!needsTableChange && !needsStateChange) {
      if (patch.isEmpty) return task;
      return _writeOccurrenceOverride(taskId, occurrenceDate, patch);
    }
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
      for (final entry in patch.entries) {
        if (entry.value == null) {
          current.remove(entry.key);
        } else {
          current[entry.key] = entry.value;
        }
      }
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
        historyBefore: task,
      );
    });
  }

  Task _implMoveTaskToColumn(
    String taskId,
    String columnId, {
    required String projectId,
  }) {
    return _database.transaction(() {
      final current = _requireTask(taskId);
      if (current.deleted || current.purged) {
        throw const TaskValidationException('任务已不可用');
      }
      if (current.projectId != projectId) {
        throw const TaskValidationException('任务已移出清单');
      }
      if (columnId.isNotEmpty &&
          !_allowedBoardColumnIds(projectId).contains(columnId)) {
        throw const TaskValidationException('看板列已不可用');
      }
      final currentColumn = current.completed
          ? 'completed'
          : current.status == TaskStatus.cancelled
          ? 'abandoned'
          : current.kanbanColumnId == 'completed' ||
                current.kanbanColumnId == 'abandoned'
          ? ''
          : current.kanbanColumnId;
      if (currentColumn == columnId) return current;
      final now = _clock().toUtc();
      final Task updated;
      if (columnId == 'completed') {
        updated = current.copyWith(
          status: TaskStatus.completed,
          completedAt: current.completed ? current.completedAt ?? now : now,
          kanbanColumnId: '',
          updatedAt: now,
        );
      } else if (columnId == 'abandoned') {
        updated = current.copyWith(
          status: TaskStatus.cancelled,
          completedAt: null,
          kanbanColumnId: '',
          updatedAt: now,
        );
      } else {
        updated = current.copyWith(
          status: TaskStatus.open,
          completedAt: null,
          kanbanColumnId: columnId,
          updatedAt: now,
        );
      }
      return _saveTask(updated);
    });
  }

  Task _implRestoreTaskBoardMove(
    String taskId, {
    required String projectId,
    required TaskStatus expectedStatus,
    required String expectedKanbanColumnId,
    required TaskStatus status,
    required String kanbanColumnId,
    required DateTime? completedAt,
  }) {
    return _database.transaction(() {
      final latest = findById(taskId);
      if (latest == null || latest.deleted || latest.purged) {
        throw const TaskValidationException('任务已不可用');
      }
      if (latest.projectId != projectId) {
        throw const TaskValidationException('任务已移出清单');
      }
      if (latest.status != expectedStatus ||
          latest.kanbanColumnId != expectedKanbanColumnId) {
        throw const TaskValidationException('卡片已再次移动，无法撤销');
      }
      return _saveTask(
        latest.copyWith(
          status: status,
          completedAt: completedAt,
          kanbanColumnId: kanbanColumnId,
          updatedAt: _clock().toUtc(),
        ),
      );
    });
  }

  Task _implMoveOccurrenceToColumn(
    String taskId,
    String occurrenceDate,
    String columnId,
  ) {
    final task = _requireTask(taskId);
    if (task.deleted || task.purged) {
      throw const TaskValidationException('任务已不可用');
    }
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
      'completed' => 'completed',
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
        // Persist an explicit clear (empty string) instead of deleting the
        // key: RecurrenceProjector treats a missing override as "inherit from
        // the series", which would make moving an occurrence back to todo a
        // silent no-op for tasks in another column or an abandoned series.
        current['kanbanStatus'] = '';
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
        historyBefore: task,
      );
      if ((saved.occurrenceRevisions[occurrenceDate] ?? 0) <= beforeRevision) {
        _bumpOccurrenceRevision(taskId, occurrenceDate);
      }
      return _requireTask(taskId);
    });
  }

  Task _implRestoreOccurrenceBoardMove(
    String taskId,
    String occurrenceDate, {
    required Map<String, Object?> overrideFields,
    required bool inCompletionTable,
  }) {
    final task = _requireTask(taskId);
    if (task.deleted || task.purged) {
      throw const TaskValidationException('任务已不可用');
    }
    final originalDate = parseIsoDate(occurrenceDate);
    if (!task.repeats || originalDate == null) {
      throw const TaskValidationException('重复实例参数无效');
    }
    if (RecurrenceProjector.occurrenceAt(task, originalDate) == null) {
      throw const TaskValidationException('任务已不可用');
    }
    return _database.transaction(() {
      if (inCompletionTable) {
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
          ? Map<String, dynamic>.from(rawInstances)
          : <String, dynamic>{};
      final rawCurrent = instances[occurrenceDate];
      final current = rawCurrent is Map
          ? Map<String, dynamic>.from(rawCurrent)
          : <String, dynamic>{};
      for (final key in const ['kanbanStatus', 'completed', 'completedTime']) {
        current.remove(key);
      }
      for (final entry in overrideFields.entries) {
        current[entry.key] = entry.value;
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
        historyBefore: task,
      );
      if ((saved.occurrenceRevisions[occurrenceDate] ?? 0) <= beforeRevision) {
        _bumpOccurrenceRevision(taskId, occurrenceDate);
      }
      return _requireTask(taskId);
    });
  }

  Task _implSetOccurrenceOverride(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> patch,
  ) => _writeOccurrenceOverride(taskId, occurrenceDate, patch);

  /// Applies an occurrence override through the single task save path.
  ///
  /// Null patch values remove keys for the public override command. Undo
  /// restores schedule snapshots with [preserveNullKeys] for fields that
  /// explicitly stored JSON null (Android's cleared endDate), so null values
  /// are kept instead of deleting the key and reverting to series inheritance.
  Task _writeOccurrenceOverride(
    String taskId,
    String occurrenceDate,
    Map<String, Object?> patch, {
    Set<String> preserveNullKeys = const {},
  }) {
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
      if (entry.value == null && !preserveNullKeys.contains(entry.key)) {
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
}
