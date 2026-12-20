// Task and occurrence commands called inside the existing operation ledger.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'agent_tool_executor.dart';

extension _AgentToolTaskWrites on AgentToolExecutor {
  Map<String, Object?> _taskCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    final title = _requiredString(args['title'], 'title');
    final projectId =
        _optionalString(args['projectId'], 'projectId') ?? 'inbox';
    _requireProject(projectId);
    final categoryId =
        _optionalString(args['categoryId'], 'categoryId') ?? 'life';
    _requireCategory(categoryId);
    final dueDate = _optionalDate(args['dueDate'], 'dueDate');
    final repeat = parseAgentRepeat(raw: args['repeat']);
    var dueTime = _optionalTime(args['dueTime'], 'dueTime');
    var endTime = _optionalTime(args['endTime'], 'endTime');
    final explicitAllDay = _optionalBool(args['allDay'], 'allDay');
    if (explicitAllDay == true) {
      dueTime = null;
      endTime = null;
    }
    if (explicitAllDay == false && dueTime == null && endTime == null) {
      throw const AgentToolException(
        'UNSUPPORTED_FIELD',
        '非全天任务需要提供 dueTime 或 endTime',
      );
    }
    final reminders = args.containsKey('reminderTimes')
        ? _timeList(args['reminderTimes'])
        : dueTime != null && explicitAllDay != true
        ? <String>[dueTime]
        : <String>[];
    final parentId = _optionalString(args['parentId'], 'parentId');
    if (parentId != null) _rejectExternalId(parentId);
    final timezone = _optionalTimezone(args['timezone']);
    final sortOrder = args.containsKey('sortOrder')
        ? _requiredNonNegativeInt(args['sortOrder'], 'sortOrder')
        : null;
    final priority = _priorityValue(
      args['priority'],
      fallback: TaskPriority.none,
    );
    final tagNames = _stringList(args['tagNames'], 'tagNames', maxItems: 32);
    final labels = _resolveTagNames(tagNames, projectId);
    final kanbanStatus =
        _optionalString(args['kanbanStatus'], 'kanbanStatus') ?? '';
    if (kanbanStatus.length > QhControlPolicy.agentMaxKanbanStatus) {
      throw const AgentToolException('INVALID_ARGUMENT', '看板状态过长');
    }
    final taskId = _stableId('task_agent', operationId);
    final draft = TaskDraft(
      title: title,
      note: _optionalString(args['note'], 'note') ?? '',
      url: _optionalString(args['url'], 'url') ?? '',
      projectId: projectId,
      categoryId: categoryId,
      parentId: parentId,
      priority: priority,
      pinned: _optionalBool(args['pinned'], 'pinned') ?? false,
      dueDate: dueDate,
      dueTimeMinutes: dueTime == null ? null : _parseTime(dueTime),
      endDate: _optionalDate(args['endDate'], 'endDate'),
      endTimeMinutes: endTime == null ? null : _parseTime(endTime),
      deadlineDate: _optionalDate(args['deadlineDate'], 'deadlineDate'),
      repeatKind: repeat.kind,
      repeatInterval: repeat.interval,
      repeatUntil: repeat.until,
      repeatConfig: repeat.kind == TaskRepeatKind.none
          ? const {}
          : repeat.config,
      kanbanColumnId: kanbanStatus,
      labels: labels,
      checklistItems: _checklist(args['checklistItems'], scope: taskId),
      reminders: [
        for (var index = 0; index < reminders.length; index++)
          TaskReminder(
            id: '$taskId:reminder:$index',
            minuteOfDay: _parseTime(reminders[index]),
          ),
      ],
      timezone: timezone,
    );
    var task = _repository.createTask(draft, id: taskId);
    if (sortOrder != null) {
      task = _repository.saveTask(
        task.copyWith(sortOrder: sortOrder, updatedAt: _clock().toUtc()),
      );
    }
    return {'task': _taskJson(task), 'replayed': false};
  }

  Map<String, Object?> _taskUpdate(Map<String, dynamic> args) {
    final taskId = _requiredString(args['taskId'], 'taskId');
    _rejectExternalId(taskId);
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final task = _repository.findById(taskId);
    if (task == null || task.purged) {
      throw const AgentToolException('NOT_FOUND', '任务不存在');
    }
    if (task.deleted) {
      throw const AgentToolException('NOT_FOUND', '任务已在最近删除中');
    }
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowedFields = {
      'title',
      'note',
      'url',
      'priority',
      'pinned',
      'dueDate',
      'dueTime',
      'endDate',
      'endTime',
      'deadlineDate',
      'timezone',
      'allDay',
      'projectId',
      'categoryId',
      'tagNames',
      'reminderTimes',
      'repeat',
      'parentId',
      'checklistItems',
      'kanbanStatus',
      'sortOrder',
    };
    final unknown = patch.keys.where((key) => !allowedFields.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    var updated = task;
    if (patch.containsKey('title')) {
      updated = updated.copyWith(
        title: _requiredString(patch['title'], 'title'),
      );
    }
    if (patch.containsKey('note')) {
      updated = updated.copyWith(
        note: _optionalString(patch['note'], 'note') ?? '',
      );
    }
    if (patch.containsKey('url')) {
      updated = updated.copyWith(
        url: _optionalString(patch['url'], 'url') ?? '',
      );
    }
    String? targetProjectId;
    if (patch.containsKey('projectId')) {
      final projectId = _requiredString(patch['projectId'], 'projectId');
      _requireProject(projectId);
      targetProjectId = projectId;
      updated = updated.copyWith(projectId: projectId);
    }
    if (patch.containsKey('categoryId')) {
      final categoryId = _requiredString(patch['categoryId'], 'categoryId');
      _requireCategory(categoryId);
      updated = updated.copyWith(categoryId: categoryId);
    }
    if (patch.containsKey('parentId')) {
      final parentId = _optionalString(patch['parentId'], 'parentId');
      if (parentId != null) _rejectExternalId(parentId);
      updated = updated.copyWith(parentId: parentId);
    }
    if (patch.containsKey('priority')) {
      if (patch['priority'] == null) {
        throw const AgentToolException('INVALID_ARGUMENT', 'priority 不能为空');
      }
      updated = updated.copyWith(priority: _priorityValue(patch['priority']));
    }
    if (patch.containsKey('pinned')) {
      updated = updated.copyWith(
        pinned: _requiredBool(patch['pinned'], 'pinned'),
      );
    }
    if (patch.containsKey('dueDate')) {
      updated = updated.copyWith(
        dueDate: _optionalDate(patch['dueDate'], 'dueDate'),
      );
    }
    if (patch.containsKey('dueTime')) {
      final time = _optionalTime(patch['dueTime'], 'dueTime');
      updated = updated.copyWith(
        dueTimeMinutes: time == null ? null : _parseTime(time),
      );
    }
    if (patch.containsKey('endDate')) {
      updated = updated.copyWith(
        endDate: _optionalDate(patch['endDate'], 'endDate'),
      );
    }
    if (patch.containsKey('endTime')) {
      final time = _optionalTime(patch['endTime'], 'endTime');
      updated = updated.copyWith(
        endTimeMinutes: time == null ? null : _parseTime(time),
      );
    }
    if (patch.containsKey('deadlineDate')) {
      updated = updated.copyWith(
        deadlineDate: _optionalDate(patch['deadlineDate'], 'deadlineDate'),
      );
    }
    if (patch.containsKey('timezone')) {
      final timezone = _optionalTimezone(patch['timezone']);
      if (timezone != null) {
        updated = updated.copyWith(timezone: timezone);
      }
    }
    List<String>? patchTagNames;
    if (patch.containsKey('tagNames')) {
      patchTagNames = _stringList(patch['tagNames'], 'tagNames', maxItems: 32);
    }
    if (patch.containsKey('checklistItems')) {
      updated = updated.copyWith(
        checklistItems: _checklist(patch['checklistItems'], scope: task.id),
      );
    }
    if (patch.containsKey('kanbanStatus')) {
      updated = updated.copyWith(
        kanbanColumnId:
            _optionalString(patch['kanbanStatus'], 'kanbanStatus') ?? '',
      );
    }
    if (patch.containsKey('sortOrder')) {
      final order = _requiredNonNegativeInt(patch['sortOrder'], 'sortOrder');
      updated = updated.copyWith(sortOrder: order);
    }
    if (patch.containsKey('reminderTimes')) {
      final times = _timeList(patch['reminderTimes']);
      updated = updated.copyWith(
        reminders: _remindersFor(task.id, times, existing: task.reminders),
      );
    }
    if (patch.containsKey('allDay')) {
      final allDay = _requiredBool(patch['allDay'], 'allDay');
      if (allDay) {
        updated = updated.copyWith(dueTimeMinutes: null, endTimeMinutes: null);
      } else if (updated.dueTimeMinutes == null &&
          updated.endTimeMinutes == null) {
        throw const AgentToolException(
          'UNSUPPORTED_FIELD',
          '非全天任务需要提供 dueTime 或 endTime',
        );
      }
    }
    if (patch.containsKey('repeat')) {
      if (patch['repeat'] == null) {
        throw const AgentToolException(
          'INVALID_ARGUMENT',
          'repeat 必须是对象；关闭重复请传 enabled: false',
        );
      }
      final repeat = parseAgentRepeat(raw: patch['repeat']);
      updated = updated.copyWith(
        repeatKind: repeat.kind,
        repeatInterval: repeat.interval,
        repeatUntil: repeat.until,
        repeatConfig: repeat.kind == TaskRepeatKind.none
            ? const {}
            : repeat.config,
      );
    }
    if (updated.repeatKind == TaskRepeatKind.yearlyLunar &&
        updated.dueDate == null) {
      throw const AgentToolException('INVALID_ARGUMENT', '农历重复需要任务日期');
    }
    final targetProject = targetProjectId ?? updated.projectId;
    if (targetProjectId != null && targetProjectId != task.projectId) {
      final labels = patchTagNames != null
          ? _resolveTagNames(patchTagNames, targetProject)
          : _filterLabelsForProject(task.labels, targetProject);
      updated = updated.copyWith(
        labels: labels,
        kanbanColumnId: '',
        sortOrder: 0,
      );
    } else if (patchTagNames != null) {
      updated = updated.copyWith(
        labels: _resolveTagNames(patchTagNames, targetProject),
      );
    }
    if (_taskContentSignature(task) == _taskContentSignature(updated)) {
      return {'task': _taskJson(task), 'replayed': true};
    }
    if (task.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '任务已变化，请刷新后重试');
    }
    final saved = _repository.saveTask(
      updated.copyWith(updatedAt: _clock().toUtc()),
    );
    return {'task': _taskJson(saved)};
  }

  Map<String, Object?> _taskComplete(Map<String, dynamic> args) {
    final taskId = _requiredString(args['taskId'], 'taskId');
    _rejectExternalId(taskId);
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final completed = _requiredBool(args['completed'], 'completed');
    final task = _requireTaskForWrite(taskId);
    if (task.completed == completed) {
      return {'task': _taskJson(task), 'replayed': true};
    }
    if (task.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '任务已变化，请刷新后重试');
    }
    final saved = _repository.setCompleted(taskId, completed);
    return {'task': _taskJson(saved)};
  }

  Map<String, Object?> _taskMove(Map<String, dynamic> args) {
    final taskId = _requiredString(args['taskId'], 'taskId');
    _rejectExternalId(taskId);
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final projectId = _requiredString(args['projectId'], 'projectId');
    _requireProject(projectId);
    final task = _requireTaskForWrite(taskId);
    if (task.projectId == projectId) {
      return {'task': _taskJson(task), 'replayed': true};
    }
    if (task.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '任务已变化，请刷新后重试');
    }
    final saved = _repository.saveTask(_moveTaskToProject(task, projectId));
    return {'task': _taskJson(saved)};
  }

  Map<String, Object?> _taskDelete(Map<String, dynamic> args) {
    final taskId = _requiredString(args['taskId'], 'taskId');
    _rejectExternalId(taskId);
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final task = _repository.findById(taskId);
    if (task == null || task.purged) {
      throw const AgentToolException('NOT_FOUND', '任务不存在');
    }
    if (task.deleted) {
      return {'task': _taskJson(task), 'deleted': true, 'replayed': true};
    }
    if (task.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '任务已变化，请刷新后重试');
    }
    final saved = _repository.moveToTrash(taskId);
    return {'task': _taskJson(saved), 'deleted': true};
  }

  Map<String, Object?> _taskRestore(Map<String, dynamic> args) {
    final taskId = _requiredString(args['taskId'], 'taskId');
    _rejectExternalId(taskId);
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final task = _repository.findById(taskId);
    if (task == null) {
      throw const AgentToolException('NOT_FOUND', '任务不存在');
    }
    if (task.purged) {
      throw const AgentToolException('INVALID_ARGUMENT', '任务已彻底删除，无法恢复');
    }
    if (!task.deleted) {
      return {'task': _taskJson(task), 'replayed': true};
    }
    if (task.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '任务已变化，请刷新后重试');
    }
    final saved = _repository.restoreFromTrash(taskId);
    return {'task': _taskJson(saved)};
  }

  Map<String, Object?> _taskPurge(Map<String, dynamic> args) {
    final taskId = _requiredString(args['taskId'], 'taskId');
    _rejectExternalId(taskId);
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final task = _repository.findById(taskId);
    if (task == null || task.purged) {
      throw const AgentToolException('NOT_FOUND', '任务不存在');
    }
    if (!task.deleted) {
      throw const AgentToolException('INVALID_ARGUMENT', '任务不在最近删除中');
    }
    if (task.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '任务已变化，请刷新后重试');
    }
    final saved = _repository.purgeFromTrash(taskId);
    return {'task': _taskJson(saved), 'deleted': true};
  }

  Map<String, Object?> _taskBatchReschedule(Map<String, dynamic> args) {
    final targets = _batchTargets(args['tasks']);
    final dueDate = _requiredDate(args['dueDate'], 'dueDate');
    final hasDueTime = args.containsKey('dueTime');
    final hasEndDate = args.containsKey('endDate');
    final hasEndTime = args.containsKey('endTime');
    final dueTime = hasDueTime
        ? _optionalTime(args['dueTime'], 'dueTime')
        : null;
    final endDate = hasEndDate
        ? _optionalDate(args['endDate'], 'endDate')
        : null;
    final endTime = hasEndTime
        ? _optionalTime(args['endTime'], 'endTime')
        : null;
    final timezone = _optionalTimezone(args['timezone']);
    final updated = <Map<String, Object?>>[];
    final failed = <Map<String, Object?>>[];
    for (final target in targets) {
      final taskId = target.taskId;
      try {
        final task = _requireTaskForWrite(taskId);
        final next = task.copyWith(
          dueDate: dueDate,
          dueTimeMinutes: hasDueTime
              ? (dueTime == null ? null : _parseTime(dueTime))
              : task.dueTimeMinutes,
          endDate: hasEndDate ? endDate : task.endDate,
          endTimeMinutes: hasEndTime
              ? (endTime == null ? null : _parseTime(endTime))
              : task.endTimeMinutes,
          timezone: timezone ?? task.timezone,
        );
        if (_rescheduleSignature(task) == _rescheduleSignature(next)) {
          updated.add(_taskJson(task));
          continue;
        }
        if (task.version != target.expectedVersion) {
          throw const AgentToolException('VERSION_CONFLICT', '任务已变化，请刷新后重试');
        }
        final saved = _repository.saveTask(
          next.copyWith(updatedAt: _clock().toUtc()),
        );
        updated.add(_taskJson(saved));
      } on AgentToolException catch (error) {
        failed.add({
          'taskId': taskId,
          'code': error.code,
          'message': error.message,
        });
      } on TaskValidationException catch (error) {
        failed.add({
          'taskId': taskId,
          'code': 'INVALID_ARGUMENT',
          'message': error.message,
        });
      }
    }
    return {
      'updated': updated,
      'failed': failed,
      'revision': _repository.readSyncState().lastRevision,
    };
  }

  Map<String, Object?> _taskBatchMove(Map<String, dynamic> args) {
    final targets = _batchTargets(args['tasks']);
    final projectId = _requiredString(args['projectId'], 'projectId');
    _requireProject(projectId);
    final updated = <Map<String, Object?>>[];
    final failed = <Map<String, Object?>>[];
    for (final target in targets) {
      final taskId = target.taskId;
      try {
        final task = _requireTaskForWrite(taskId);
        if (task.projectId == projectId) {
          updated.add(_taskJson(task));
          continue;
        }
        if (task.version != target.expectedVersion) {
          throw const AgentToolException('VERSION_CONFLICT', '任务已变化，请刷新后重试');
        }
        final saved = _repository.saveTask(_moveTaskToProject(task, projectId));
        updated.add(_taskJson(saved));
      } on AgentToolException catch (error) {
        failed.add({
          'taskId': taskId,
          'code': error.code,
          'message': error.message,
        });
      } on TaskValidationException catch (error) {
        failed.add({
          'taskId': taskId,
          'code': 'INVALID_ARGUMENT',
          'message': error.message,
        });
      }
    }
    return {
      'updated': updated,
      'failed': failed,
      'revision': _repository.readSyncState().lastRevision,
    };
  }
}
