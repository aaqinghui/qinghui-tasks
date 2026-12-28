// Decodes remote task and project entities into SQLite rows without changing the wire contract.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskSyncEntityRows on TaskRepository {
  Task? _applyRemoteTask(Map<String, dynamic> entity) {
    final id = entity['id'] as String;
    if (entity['purgeFinal'] == true) {
      if (entity['purgedAt'] == null || entity['deletedAt'] == null) {
        throw const SyncScopeException('服务器清除状态不完整');
      }
      ledger.put('purge', id, 'final');
    } else if (ledger.get('purge', id) == 'final' &&
        entity['purgedAt'] == null) {
      return findById(id);
    }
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
      if (remotePurged != null) {
        _purgeHistory(id);
        _sweepHistoryBlobs();
      }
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
    } else {
      final ids = entity['tagIds'];
      // HTTP supplies parallel lists. Names are presentation data when the
      // stable ID exists, but name-only legacy responses remain readable.
      if (ids is List && ids.isNotEmpty) {
        for (var i = 0; i < ids.length; i++) {
          final id = ids[i];
          if (id is String && id.isNotEmpty) {
            labels.add(id);
          } else if (rawTags is List &&
              i < rawTags.length &&
              rawTags[i] is String) {
            labels.add(rawTags[i] as String);
          }
        }
        if (rawTags is List && rawTags.length > ids.length) {
          labels.addAll(rawTags.skip(ids.length).whereType<String>());
        }
      } else if (rawTags is List) {
        labels.addAll(rawTags.whereType<String>());
      }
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
    if (!TaskRepeatKind.validRuleShape(rawRepeat, wire: true)) {
      throw const FormatException('同步任务的重复规则损坏，本页未应用');
    }
    final hasRepeat = entity.containsKey('repeat');
    final repeat = hasRepeat
        ? rawRepeat is Map
              ? Map<String, dynamic>.from(rawRepeat)
              : const <String, dynamic>{}
        : existing?.repeatConfig ?? const <String, dynamic>{};
    final repeatKind = hasRepeat
        ? TaskRepeatKind.fromWire(
            (repeat['type'] ?? repeat['frequency'])?.toString(),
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
    final incoming = Task(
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
          _parseServerTime(entity['createdAt']) ??
          existing?.createdAt ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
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
    final task = _withoutDeletedTags(incoming);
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
        created_at = excluded.created_at,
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
    if (task.purged && entity['purgedAt'] != null) {
      _purgeHistory(id);
      _sweepHistoryBlobs();
    }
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
          !entity.containsKey('folderId');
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
              : entity['folderId'] as String? ?? '',
          id,
        ],
      );
    }
  }

  DateTime? _parseServerTime(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }

  int? _parseWallTime(Object? value) {
    if (value is! String) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }
}
