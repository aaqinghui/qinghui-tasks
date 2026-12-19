import 'dart:convert';

import '../data/repositories/external_calendar_repository.dart';
import '../data/repositories/task_repository.dart';
import '../domain/models/agent.dart';
import '../domain/models/organizer.dart';
import '../domain/models/task.dart';
import '../domain/models/task_draft.dart';
import '../domain/services/local_date.dart';

class AgentToolExecutor {
  AgentToolExecutor({
    required TaskRepository repository,
    required ExternalCalendarRepository externalCalendars,
    DateTime Function()? clock,
  }) : _repository = repository,
       _externalCalendars = externalCalendars,
       _clock = clock ?? DateTime.now;

  final TaskRepository _repository;
  final ExternalCalendarRepository _externalCalendars;
  final DateTime Function() _clock;

  Map<String, Object?> execute({
    required String name,
    required Map<String, dynamic> arguments,
    required String operationId,
  }) {
    if (AgentToolCatalog.find(name) == null) {
      throw AgentToolException('UNKNOWN_TOOL', '不支持的工具：$name');
    }
    if (AgentToolCatalog.isWrite(name)) {
      return _repository.executeAgentOperation(
        operationId: operationId,
        toolName: name,
        arguments: arguments,
        action: () {
          try {
            return _executeWrite(name, arguments, operationId);
          } on TaskValidationException catch (error) {
            throw AgentToolException('INVALID_ARGUMENT', error.message);
          }
        },
      );
    }
    return _executeRead(name, arguments);
  }

  Map<String, Object?> _executeRead(String name, Map<String, dynamic> args) {
    return switch (name) {
      'current_time' => _currentTime(),
      'metadata_list' => _metadataList(args),
      'task_list' => _taskList(args),
      'task_get' => _taskGet(args),
      _ => throw const AgentToolException('UNKNOWN_TOOL', '不支持的工具'),
    };
  }

  Map<String, Object?> _executeWrite(
    String name,
    Map<String, dynamic> args,
    String operationId,
  ) {
    return switch (name) {
      'task_create' => _taskCreate(args, operationId),
      'task_update' => _taskUpdate(args),
      'task_complete' => _taskComplete(args),
      'task_move' => _taskMove(args),
      'task_delete' => _taskDelete(args),
      'task_restore' => _taskRestore(args),
      'task_purge' => _taskPurge(args),
      'task_batch_reschedule' => _taskBatchReschedule(args),
      'task_batch_move' => _taskBatchMove(args),
      'project_create' => _projectCreate(args, operationId),
      'project_update' => _projectUpdate(args),
      'category_create' => _categoryCreate(args, operationId),
      'category_update' => _categoryUpdate(args),
      'category_delete' => _categoryDelete(args),
      'tag_create' => _tagCreate(args, operationId),
      'tag_update' => _tagUpdate(args),
      'tag_delete' => _tagDelete(args),
      'filter_create' => _filterCreate(args, operationId),
      'filter_update' => _filterUpdate(args),
      'filter_delete' => _filterDelete(args),
      _ => throw const AgentToolException('UNKNOWN_TOOL', '不支持的工具'),
    };
  }

  Map<String, Object?> _currentTime() {
    final now = _clock();
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    String two(int value) => value.toString().padLeft(2, '0');
    return {
      'datetime':
          '${now.year}-${two(now.month)}-${two(now.day)} '
          '${two(now.hour)}:${two(now.minute)}',
      'date': isoDate(now),
      'time': '${two(now.hour)}:${two(now.minute)}',
      'weekday': weekdays[now.weekday - 1],
      'timezone': now.timeZoneName,
      'iso': now.toIso8601String(),
      'epochMs': now.millisecondsSinceEpoch,
    };
  }

  Map<String, Object?> _metadataList(Map<String, dynamic> args) {
    final kind = args['kind'] as String? ?? 'all';
    final projects = _repository
        .listProjects(includeArchived: true)
        .map(_projectJson)
        .toList(growable: false);
    final categories = _repository
        .listCategories()
        .map(_categoryJson)
        .toList(growable: false);
    final tags = _repository.listTags().map(_tagJson).toList(growable: false);
    final filters = _repository
        .listSavedFilters()
        .map(_filterJson)
        .toList(growable: false);
    final metadata = <String, Object?>{
      'revision': _repository.readSyncState().lastRevision,
      'projects': projects,
      'categories': categories,
      'tags': tags,
      'filters': filters,
      'folders': _repository
          .listProjectFolders()
          .map(_folderJson)
          .toList(growable: false),
    };
    if (kind == 'all') return {'metadata': metadata};
    if (!const {'projects', 'categories', 'tags', 'filters'}.contains(kind)) {
      throw const AgentToolException('INVALID_ARGUMENT', 'kind 参数无效');
    }
    return {
      'metadata': {
        ...metadata,
        for (final key in const ['projects', 'categories', 'tags', 'filters'])
          key: key == kind ? metadata[key] : const [],
      },
    };
  }

  Map<String, Object?> _taskList(Map<String, dynamic> args) {
    final status = _optionalString(args['status'], 'status') ?? 'all';
    if (!const {'open', 'completed', 'all', 'deleted'}.contains(status)) {
      throw const AgentToolException('INVALID_ARGUMENT', 'status 参数无效');
    }
    final projectId = _optionalString(args['projectId'], 'projectId');
    final categoryId = _optionalString(args['categoryId'], 'categoryId');
    final query = (_optionalString(args['query'], 'query') ?? '').toLowerCase();
    final rawLimit = args['limit'];
    if (rawLimit != null && rawLimit is! num) {
      throw const AgentToolException('INVALID_ARGUMENT', 'limit 必须是整数');
    }
    final limit = ((rawLimit as num?)?.toInt() ?? 100).clamp(1, 1000);
    final from = _optionalDate(args['from'], 'from');
    final to = _optionalDate(args['to'], 'to');
    List<Task> tasks;
    if (status == 'deleted') {
      tasks = _repository.listTrash();
    } else {
      tasks = _repository.listActive();
    }
    final projectNames = {
      for (final project in _repository.listProjects(includeArchived: true))
        project.id: project.name.toLowerCase(),
    };
    final categoryNames = {
      for (final category in _repository.listCategories())
        category.id: category.name.toLowerCase(),
    };
    final tagNames = {
      for (final tag in _repository.listTags()) tag.id: tag.name.toLowerCase(),
    };
    bool matches(Task task) {
      if (status == 'open' && !task.isOpen) return false;
      if (status == 'completed' && !task.completed) return false;
      if (projectId != null && task.projectId != projectId) return false;
      if (categoryId != null && task.categoryId != categoryId) return false;
      final due = task.dueDate == null ? null : dateOnly(task.dueDate!);
      if (from != null && (due == null || due.isBefore(from))) return false;
      if (to != null && (due == null || due.isAfter(to))) return false;
      if (query.isEmpty) return true;
      return task.title.toLowerCase().contains(query) ||
          task.note.toLowerCase().contains(query) ||
          task.url.toLowerCase().contains(query) ||
          task.labels.any(
            (label) => (tagNames[label] ?? label.toLowerCase()).contains(query),
          ) ||
          (projectNames[task.projectId] ?? '').contains(query) ||
          (categoryNames[task.categoryId] ?? '').contains(query) ||
          task.checklistItems.any(
            (item) => item.title.toLowerCase().contains(query),
          );
    }

    final filtered = tasks.where(matches).toList(growable: false);
    final truncated = filtered.length > limit;
    final page = filtered.take(limit).map(_taskJson).toList(growable: false);
    final includeExternal =
        status == 'all' && projectId == null && categoryId == null;
    final externalEvents = <Map<String, Object?>>[];
    final subscriptions = _externalCalendars.subscriptions();
    final externalWindowFrom = from ?? addCalendarDays(dateOnly(_clock()), -30);
    final externalWindowTo = to ?? addCalendarDays(dateOnly(_clock()), 90);
    if (includeExternal && subscriptions.isNotEmpty) {
      for (final event in _externalCalendars.events()) {
        if (event.endDate.isBefore(externalWindowFrom) ||
            event.startDate.isAfter(externalWindowTo)) {
          continue;
        }
        if (from != null && event.endDate.isBefore(from)) continue;
        if (to != null && event.startDate.isAfter(to)) continue;
        if (query.isNotEmpty) {
          final searchable = [
            event.title,
            event.description,
            event.location,
            event.calendarName,
          ].join('\n').toLowerCase();
          if (!searchable.contains(query)) continue;
        }
        externalEvents.add(_externalEventJson(event));
      }
    }
    final externalTruncated = externalEvents.length > limit;
    return {
      'tasks': page,
      'revision': _repository.readSyncState().lastRevision,
      'truncated': truncated,
      'externalEvents': externalEvents.take(limit).toList(growable: false),
      'external': {
        'status': !includeExternal
            ? 'not_included'
            : subscriptions.isEmpty
            ? 'not_configured'
            : 'ok',
        'readOnly': true,
        'truncated': externalTruncated,
        'from': isoDate(externalWindowFrom),
        'to': isoDate(externalWindowTo),
      },
    };
  }

  Map<String, Object?> _taskGet(Map<String, dynamic> args) {
    final taskId = _requiredString(args['taskId'], 'taskId');
    if (taskId.startsWith('external::')) {
      final id = taskId.substring('external::'.length);
      for (final event in _externalCalendars.events()) {
        if (event.id == id) return {'externalEvent': _externalEventJson(event)};
      }
      throw const AgentToolException('NOT_FOUND', '外部日程不存在');
    }
    final includeDeleted = args['includeDeleted'] == true;
    final task = _repository.findById(taskId);
    final deletedOnly =
        args['includeDeleted'] == true && args['onlyDeleted'] == true;
    if (task == null ||
        task.purged ||
        (!includeDeleted && task.deleted) ||
        (deletedOnly && !task.deleted)) {
      throw const AgentToolException('NOT_FOUND', '任务不存在');
    }
    return {'task': _taskJson(task)};
  }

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
    final repeat = _parseRepeat(args['repeat'], dueDate: dueDate);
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
    if (kanbanStatus.length > 64) {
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
      kanbanColumnId: kanbanStatus,
      labels: labels,
      checklistItems: _checklist(args['checklistItems']),
      reminders: [
        for (var index = 0; index < reminders.length; index++)
          TaskReminder(
            id: '$taskId:reminder:$index',
            minuteOfDay: _parseTime(reminders[index]),
          ),
      ],
    );
    var task = _repository.createTask(draft, id: taskId);
    if (repeat.kind != TaskRepeatKind.none ||
        timezone != null ||
        sortOrder != null) {
      task = _repository.saveTask(
        task.copyWith(
          repeatConfig: repeat.kind == TaskRepeatKind.none
              ? const {}
              : repeat.config,
          timezone: timezone ?? task.timezone,
          sortOrder: sortOrder ?? task.sortOrder,
          updatedAt: _clock().toUtc(),
        ),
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
        checklistItems: _checklist(patch['checklistItems']),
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
      final repeat = _parseRepeat(patch['repeat'], dueDate: updated.dueDate);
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

  Map<String, Object?> _projectCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    if (_optionalString(args['icon'], 'icon') != null) {
      throw const AgentToolException('UNSUPPORTED_FIELD', '暂不支持清单图标');
    }
    final project = _repository.createProject(
      name: _requiredString(args['name'], 'name'),
      color: _optionalString(args['color']) ?? '#4D6EF5',
    );
    return {'project': _projectJson(project), 'projectId': project.id};
  }

  Map<String, Object?> _projectUpdate(Map<String, dynamic> args) {
    final projectId = _requiredString(args['projectId'], 'projectId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowed = {'name', 'color', 'icon', 'archived'};
    final unknown = patch.keys.where((key) => !allowed.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    if (patch.containsKey('icon') &&
        _optionalString(patch['icon'], 'icon') != null) {
      throw const AgentToolException('UNSUPPORTED_FIELD', '暂不支持清单图标');
    }
    final current = _repository
        .listProjects(includeArchived: true)
        .where((project) => project.id == projectId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('PROJECT_NOT_FOUND', '清单不存在');
    }
    final nextName = patch.containsKey('name')
        ? _requiredString(patch['name'], 'name')
        : current.name;
    final nextColor = patch.containsKey('color')
        ? _requiredString(patch['color'], 'color')
        : current.color;
    final nextArchived = patch.containsKey('archived')
        ? _requiredBool(patch['archived'], 'archived')
        : current.archived;
    if (nextName == current.name &&
        nextColor == current.color &&
        nextArchived == current.archived) {
      return {'project': _projectJson(current), 'replayed': true};
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '清单已变化，请刷新后重试');
    }
    final saved = _repository.updateProject(
      id: projectId,
      name: patch.containsKey('name') ? nextName : null,
      color: patch.containsKey('color') ? nextColor : null,
      archived: patch.containsKey('archived') ? nextArchived : null,
    );
    return {'project': _projectJson(saved)};
  }

  Map<String, Object?> _categoryCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    final category = _repository.createCategory(
      name: _requiredString(args['name'], 'name'),
      color: _optionalString(args['color']) ?? '#4D6EF5',
      icon: _optionalString(args['icon']) ?? '📌',
    );
    return {'category': _categoryJson(category), 'categoryId': category.id};
  }

  Map<String, Object?> _categoryUpdate(Map<String, dynamic> args) {
    final categoryId = _requiredString(args['categoryId'], 'categoryId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowed = {'name', 'color', 'icon'};
    final unknown = patch.keys.where((key) => !allowed.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    final current = _repository
        .listCategories()
        .where((category) => category.id == categoryId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('CATEGORY_NOT_FOUND', '分类不存在');
    }
    final nextName = patch.containsKey('name')
        ? _requiredString(patch['name'], 'name')
        : current.name;
    final nextColor = patch.containsKey('color')
        ? _requiredString(patch['color'], 'color')
        : current.color;
    final nextIcon = patch.containsKey('icon')
        ? (_optionalString(patch['icon'], 'icon') ?? '')
        : current.icon;
    if (nextName == current.name &&
        nextColor == current.color &&
        nextIcon == current.icon) {
      return {'category': _categoryJson(current), 'replayed': true};
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '分类已变化，请刷新后重试');
    }
    final saved = _repository.updateCategory(
      categoryId,
      name: patch.containsKey('name') ? nextName : null,
      color: patch.containsKey('color') ? nextColor : null,
      icon: patch.containsKey('icon') ? nextIcon : null,
    );
    return {'category': _categoryJson(saved)};
  }

  Map<String, Object?> _categoryDelete(Map<String, dynamic> args) {
    final categoryId = _requiredString(args['categoryId'], 'categoryId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final current = _repository
        .listCategories()
        .where((category) => category.id == categoryId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('CATEGORY_NOT_FOUND', '分类不存在');
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '分类已变化，请刷新后重试');
    }
    final saved = _repository.deleteCategory(categoryId);
    return {
      'categoryId': categoryId,
      'deleted': true,
      'version': saved.version,
    };
  }

  Map<String, Object?> _tagCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    final projectId = _requiredString(args['projectId'], 'projectId');
    _requireProject(projectId);
    final tag = _repository.saveTag(
      projectId: projectId,
      name: _requiredString(args['name'], 'name'),
      color: _optionalString(args['color']) ?? '#4D6EF5',
    );
    return {'tag': _tagJson(tag), 'tagId': tag.id};
  }

  Map<String, Object?> _tagUpdate(Map<String, dynamic> args) {
    final tagId = _requiredString(args['tagId'], 'tagId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowed = {'name', 'color'};
    final unknown = patch.keys.where((key) => !allowed.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    final current = _repository
        .listTags()
        .where((tag) => tag.id == tagId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('NOT_FOUND', '标签不存在');
    }
    final nextName = patch.containsKey('name')
        ? _requiredString(patch['name'], 'name')
        : current.name;
    final nextColor = patch.containsKey('color')
        ? _requiredString(patch['color'], 'color')
        : current.color;
    if (nextName == current.name && nextColor == current.color) {
      return {'tag': _tagJson(current), 'replayed': true};
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '标签已变化，请刷新后重试');
    }
    final saved = _repository.saveTag(
      id: tagId,
      projectId: current.projectId,
      name: nextName,
      color: nextColor,
    );
    return {'tag': _tagJson(saved)};
  }

  Map<String, Object?> _tagDelete(Map<String, dynamic> args) {
    final tagId = _requiredString(args['tagId'], 'tagId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final current = _repository
        .listTags()
        .where((tag) => tag.id == tagId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('NOT_FOUND', '标签不存在');
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '标签已变化，请刷新后重试');
    }
    final deleted = _repository.deleteTag(tagId);
    for (final task in [
      ..._repository.listActive(),
      ..._repository.listTrash(),
    ]) {
      if (!task.labels.contains(tagId) && !task.labels.contains(current.name)) {
        continue;
      }
      _repository.saveTask(
        task.copyWith(
          labels: task.labels
              .where((label) => label != tagId && label != current.name)
              .toList(growable: false),
          updatedAt: _clock().toUtc(),
        ),
      );
    }
    return {'tagId': tagId, 'deleted': true, 'version': deleted.version};
  }

  Map<String, Object?> _filterCreate(
    Map<String, dynamic> args,
    String operationId,
  ) {
    final criteria = TaskFilterCriteria.fromJson(
      _requiredMap(args['criteria'], 'criteria'),
    );
    final filter = _repository.saveSavedFilter(
      name: _requiredString(args['name'], 'name'),
      criteria: criteria,
    );
    return {'filter': _filterJson(filter), 'filterId': filter.id};
  }

  Map<String, Object?> _filterUpdate(Map<String, dynamic> args) {
    final filterId = _requiredString(args['filterId'], 'filterId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final patch = _requiredMap(args['patch'], 'patch');
    if (patch.isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'patch 不能为空');
    }
    const allowed = {'name', 'criteria'};
    final unknown = patch.keys.where((key) => !allowed.contains(key));
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'INVALID_ARGUMENT',
        '不支持的字段：${unknown.join('、')}',
      );
    }
    final current = _repository
        .listSavedFilters()
        .where((filter) => filter.id == filterId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('NOT_FOUND', '筛选器不存在');
    }
    final nextName = patch.containsKey('name')
        ? _requiredString(patch['name'], 'name')
        : current.name;
    final rawCriteria = patch['criteria'];
    if (patch.containsKey('criteria') && rawCriteria is! Map) {
      throw const AgentToolException('INVALID_ARGUMENT', 'criteria 必须是对象');
    }
    final nextCriteria = patch.containsKey('criteria')
        ? TaskFilterCriteria.fromJson(
            Map<String, dynamic>.from(rawCriteria as Map),
          )
        : current.criteria;
    if (nextName == current.name &&
        jsonEncode(nextCriteria.toJson()) ==
            jsonEncode(current.criteria.toJson())) {
      return {'filter': _filterJson(current), 'replayed': true};
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '筛选器已变化，请刷新后重试');
    }
    final saved = _repository.saveSavedFilter(
      id: filterId,
      name: nextName,
      criteria: nextCriteria,
    );
    return {'filter': _filterJson(saved)};
  }

  Map<String, Object?> _filterDelete(Map<String, dynamic> args) {
    final filterId = _requiredString(args['filterId'], 'filterId');
    final expectedVersion = _requiredPositiveInt(
      args['expectedVersion'],
      'expectedVersion',
    );
    final current = _repository
        .listSavedFilters()
        .where((filter) => filter.id == filterId)
        .firstOrNull;
    if (current == null) {
      throw const AgentToolException('NOT_FOUND', '筛选器不存在');
    }
    if (current.version != expectedVersion) {
      throw const AgentToolException('VERSION_CONFLICT', '筛选器已变化，请刷新后重试');
    }
    final deleted = _repository.deleteSavedFilter(filterId);
    return {'filterId': filterId, 'deleted': true, 'version': deleted.version};
  }

  Task _requireTaskForWrite(String taskId) {
    final task = _repository.findById(taskId);
    if (task == null || task.purged) {
      throw const AgentToolException('NOT_FOUND', '任务不存在');
    }
    if (task.deleted) {
      throw const AgentToolException('NOT_FOUND', '任务已在最近删除中');
    }
    return task;
  }

  void _requireProject(String id) {
    if (!_repository
        .listProjects(includeArchived: true)
        .any((project) => project.id == id && !project.archived)) {
      throw const AgentToolException('PROJECT_NOT_FOUND', '清单不存在');
    }
  }

  void _requireCategory(String id) {
    if (!_repository.listCategories().any((category) => category.id == id)) {
      throw const AgentToolException('CATEGORY_NOT_FOUND', '分类不存在');
    }
  }

  void _rejectExternalId(String id) {
    if (id.startsWith('external::')) {
      throw const AgentToolException(
        'READ_ONLY_EXTERNAL_EVENT',
        '外部日程为只读，不能修改',
      );
    }
  }

  Map<String, Object?> _taskJson(Task task) {
    final tags = {for (final tag in _repository.listTags()) tag.id: tag.name};
    return {
      'id': task.id,
      'title': task.title,
      'note': task.note,
      'url': task.url,
      'projectId': task.projectId,
      'categoryId': task.categoryId,
      'parentId': task.parentId,
      'priority': task.priority.wireValue,
      'pinned': task.pinned,
      'dueDate': task.dueDate == null ? '' : isoDate(task.dueDate!),
      'dueTime': task.dueTimeMinutes == null
          ? ''
          : formatWallTime(task.dueTimeMinutes!),
      'endDate': task.endDate == null ? '' : isoDate(task.endDate!),
      'endTime': task.endTimeMinutes == null
          ? ''
          : formatWallTime(task.endTimeMinutes!),
      'deadlineDate': task.deadlineDate == null
          ? ''
          : isoDate(task.deadlineDate!),
      'timezone': task.timezone,
      'allDay': task.allDay,
      'completed': task.completed,
      'status': task.status.wireValue,
      'deleted': task.deleted,
      'deletedAt': task.deletedAt?.millisecondsSinceEpoch,
      'purgedAt': task.purgedAt?.millisecondsSinceEpoch,
      'sortOrder': task.sortOrder,
      'kanbanStatus': task.kanbanColumnId,
      'kanbanColumnId': task.kanbanColumnId,
      'tagNames': task.labels.map((label) => tags[label] ?? label).toList(),
      'tagIds': task.labels,
      'checklistItems': [
        for (final item in task.checklistItems)
          {
            'id': item.id,
            'title': item.title,
            'completed': item.completed,
            'sortOrder': item.sortOrder,
          },
      ],
      'reminderTimes': [
        for (final reminder in task.reminders)
          formatWallTime(reminder.minuteOfDay),
      ],
      'repeat': {
        for (final entry in task.repeatConfig.entries)
          if (!const {
            'enabled',
            'type',
            'interval',
            'until',
          }.contains(entry.key))
            entry.key: entry.value,
        'enabled': task.repeats,
        'type': task.repeatKind.wireValue,
        'interval': task.repeatInterval,
        'until': task.repeatUntil == null ? '' : isoDate(task.repeatUntil!),
      },
      'version': task.version,
      'createdAt': task.createdAt.toUtc().toIso8601String(),
      'updatedAt': task.updatedAt.millisecondsSinceEpoch,
    };
  }

  Map<String, Object?> _projectJson(TaskProject project) {
    return {
      'id': project.id,
      'name': project.name,
      'color': project.color,
      'sort': project.sortOrder,
      'folderId': project.folderId,
      'archived': project.archived,
      'version': project.version,
      'modifiedAt': project.updatedAt,
    };
  }

  Map<String, Object?> _categoryJson(TaskCategory category) {
    return {
      'id': category.id,
      'name': category.name,
      'color': category.color,
      'icon': category.icon,
      'version': category.version,
      'updatedAt': category.updatedAt,
    };
  }

  Map<String, Object?> _tagJson(TaskTag tag) {
    return {
      'id': tag.id,
      'projectId': tag.projectId,
      'name': tag.name,
      'color': tag.color,
      'version': tag.version,
    };
  }

  Map<String, Object?> _filterJson(SavedTaskFilter filter) {
    return {
      'id': filter.id,
      'name': filter.name,
      'criteria': filter.criteria.toJson(),
      'version': filter.version,
      'updatedAt': filter.updatedAt,
    };
  }

  Map<String, Object?> _folderJson(ProjectFolder folder) {
    return {
      'id': folder.id,
      'name': folder.name,
      'parentId': folder.parentId,
      'icon': folder.icon,
      'sort': folder.sortOrder,
      'collapsed': folder.collapsed,
      'version': folder.version,
    };
  }

  Map<String, Object?> _externalEventJson(dynamic event) {
    return {
      'id': 'external::${event.id}',
      'readOnly': true,
      'source': 'external_calendar',
      'sourceName': event.calendarName,
      'calendarName': event.calendarName,
      'calendarColor': event.color,
      'title': event.title,
      'description': event.description,
      'location': event.location,
      'startDate': isoDate(event.startDate),
      'endDate': isoDate(event.endDate),
      'startTime': event.startTimeMinutes == null
          ? ''
          : formatWallTime(event.startTimeMinutes),
      'endTime': event.endTimeMinutes == null
          ? ''
          : formatWallTime(event.endTimeMinutes),
      'allDay': event.allDay,
    };
  }

  String _requiredString(Object? value, String name) {
    if (value is! String) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是字符串');
    }
    final result = value.trim();
    if (result.isEmpty) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 不能为空');
    }
    return result;
  }

  String? _optionalString(Object? value, [String name = '值']) {
    if (value == null) return null;
    if (value is! String) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是字符串');
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  int _requiredInt(Object? value, String name) {
    if (value is int) return value;
    if (value is num && value.isFinite && value == value.roundToDouble()) {
      return value.toInt();
    }
    throw AgentToolException('INVALID_ARGUMENT', '$name 必须是整数');
  }

  int _requiredPositiveInt(Object? value, String name) {
    final result = _requiredInt(value, name);
    if (result < 1) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是正整数');
    }
    return result;
  }

  int _requiredNonNegativeInt(Object? value, String name) {
    final result = _requiredInt(value, name);
    if (result < 0) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 不能为负数');
    }
    return result;
  }

  bool? _optionalBool(Object? value, String name) {
    if (value == null) return null;
    if (value is! bool) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是布尔值');
    }
    return value;
  }

  bool _requiredBool(Object? value, String name) {
    final result = _optionalBool(value, name);
    if (result == null) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 不能为空');
    }
    return result;
  }

  Map<String, dynamic> _requiredMap(Object? value, String name) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw AgentToolException('INVALID_ARGUMENT', '$name 必须是对象');
  }

  DateTime? _optionalDate(Object? value, [String name = '日期']) {
    if (value == null) return null;
    if (value is! String) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是 YYYY-MM-DD');
    }
    final normalized = value.trim();
    if (normalized.isEmpty) return null;
    return _parseDateText(normalized, name);
  }

  DateTime _parseDateText(String value, String name) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是 YYYY-MM-DD');
    }
    final parsed = parseIsoDate(value);
    if (parsed == null || isoDate(parsed) != value) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是 YYYY-MM-DD');
    }
    return parsed;
  }

  DateTime _requiredDate(Object? value, String name) {
    final result = _optionalDate(value, name);
    if (result == null) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 不能为空');
    }
    return result;
  }

  String? _optionalTime(Object? value, [String name = '时间']) {
    if (value == null) return null;
    if (value is! String) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是 HH:mm');
    }
    final normalized = value.trim();
    if (normalized.isEmpty) return null;
    _parseTime(normalized);
    return normalized;
  }

  String? _optionalTimezone(Object? value) {
    final timezone = _optionalString(value, 'timezone');
    if (timezone == null) return null;
    if (timezone.length > 64 ||
        !RegExp(
          r'^[A-Za-z0-9_+\-]+(?:/[A-Za-z0-9_+\-]+)*$',
        ).hasMatch(timezone)) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'timezone 必须是有效的 IANA 时区',
      );
    }
    return timezone;
  }

  int _parseTime(String value) {
    final parts = value.split(':');
    if (parts.length != 2 || parts[0].length != 2 || parts[1].length != 2) {
      throw const AgentToolException('INVALID_ARGUMENT', '时间格式必须为 HH:mm');
    }
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      throw const AgentToolException('INVALID_ARGUMENT', '时间格式必须为 HH:mm');
    }
    return hour * 60 + minute;
  }

  List<String> _timeList(Object? value, [String name = 'reminderTimes']) {
    if (value == null) return [];
    if (value is! List) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是时间数组');
    }
    if (value.length > 32) {
      throw const AgentToolException('INVALID_ARGUMENT', '提醒数量超过 32 个');
    }
    final result = <String>[];
    for (final item in value) {
      if (item is! String) {
        throw AgentToolException('INVALID_ARGUMENT', '$name 必须是时间数组');
      }
      final normalized = item.trim();
      _parseTime(normalized);
      if (!result.contains(normalized)) result.add(normalized);
    }
    return result;
  }

  List<String> _stringList(Object? value, String name, {int maxItems = 200}) {
    if (value == null) return const [];
    if (value is! List || value.length > maxItems) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 最多包含 $maxItems 项');
    }
    final result = <String>[];
    for (final item in value) {
      if (item is! String) {
        throw AgentToolException('INVALID_ARGUMENT', '$name 必须只包含字符串');
      }
      final normalized = item.trim();
      if (normalized.isEmpty) {
        throw AgentToolException('INVALID_ARGUMENT', '$name 不能包含空值');
      }
      if (!result.contains(normalized)) result.add(normalized);
    }
    return result;
  }

  TaskPriority _priorityValue(
    Object? value, {
    TaskPriority fallback = TaskPriority.none,
  }) {
    if (value == null) return fallback;
    if (value is! String) {
      throw const AgentToolException('INVALID_ARGUMENT', 'priority 必须是字符串');
    }
    final normalized = value.trim();
    for (final priority in TaskPriority.values) {
      if (priority.wireValue == normalized) return priority;
    }
    throw const AgentToolException(
      'INVALID_ARGUMENT',
      'priority 只能是 none、low、medium 或 high',
    );
  }

  List<String> _resolveTagNames(List<String> names, String projectId) {
    if (names.isEmpty) return const [];
    final tags = _repository.listTags(projectId: projectId);
    final byName = {for (final tag in tags) tag.name: tag};
    final byId = {for (final tag in tags) tag.id: tag};
    final resolved = <String>[];
    final unknown = <String>[];
    for (final name in names) {
      final tag = byName[name] ?? byId[name];
      if (tag == null) {
        unknown.add(name);
      } else if (!resolved.contains(tag.id)) {
        resolved.add(tag.id);
      }
    }
    if (unknown.isNotEmpty) {
      throw AgentToolException(
        'TAG_NOT_FOUND',
        '项目中不存在标签：${unknown.join('、')}',
      );
    }
    return resolved;
  }

  List<String> _filterLabelsForProject(List<String> labels, String projectId) {
    final tags = _repository.listTags(projectId: projectId);
    final allowed = {
      for (final tag in tags) ...[tag.id, tag.name],
    };
    return labels.where(allowed.contains).toList(growable: false);
  }

  Task _moveTaskToProject(Task task, String projectId) {
    return task.copyWith(
      projectId: projectId,
      labels: _filterLabelsForProject(task.labels, projectId),
      kanbanColumnId: '',
      sortOrder: 0,
      updatedAt: _clock().toUtc(),
    );
  }

  List<TaskReminder> _remindersFor(
    String taskId,
    List<String> times, {
    required List<TaskReminder> existing,
  }) {
    final reusable = <String, List<String>>{};
    for (final reminder in existing) {
      final key = '${reminder.minuteOfDay}:${reminder.anchor}';
      (reusable[key] ??= []).add(reminder.id);
    }
    return [
      for (var index = 0; index < times.length; index++)
        TaskReminder(
          id: () {
            final minutes = _parseTime(times[index]);
            final available = reusable['$minutes:scheduled'];
            return available != null && available.isNotEmpty
                ? available.removeLast()
                : '$taskId:agent:$index:$minutes';
          }(),
          minuteOfDay: _parseTime(times[index]),
        ),
    ];
  }

  String _taskContentSignature(Task task) {
    return _canonicalJson({
      'title': task.title,
      'note': task.note,
      'url': task.url,
      'projectId': task.projectId,
      'categoryId': task.categoryId,
      'parentId': task.parentId,
      'priority': task.priority.wireValue,
      'pinned': task.pinned,
      'dueDate': task.dueDate == null ? null : isoDate(task.dueDate!),
      'dueTimeMinutes': task.dueTimeMinutes,
      'endDate': task.endDate == null ? null : isoDate(task.endDate!),
      'endTimeMinutes': task.endTimeMinutes,
      'deadlineDate': task.deadlineDate == null
          ? null
          : isoDate(task.deadlineDate!),
      'timezone': task.timezone,
      'sortOrder': task.sortOrder,
      'kanbanColumnId': task.kanbanColumnId,
      'repeatKind': task.repeatKind.wireValue,
      'repeatInterval': task.repeatInterval,
      'repeatUntil': task.repeatUntil == null
          ? null
          : isoDate(task.repeatUntil!),
      'repeatConfig': task.repeatConfig,
      'labels': task.labels,
      'checklistItems': [
        for (final item in task.checklistItems)
          {
            'id': item.id,
            'title': item.title,
            'completed': item.completed,
            'sortOrder': item.sortOrder,
          },
      ],
      'reminders': [
        for (final reminder in task.reminders)
          {
            'id': reminder.id,
            'minuteOfDay': reminder.minuteOfDay,
            'anchor': reminder.anchor,
          },
      ],
    });
  }

  String _rescheduleSignature(Task task) {
    return _canonicalJson({
      'dueDate': task.dueDate == null ? null : isoDate(task.dueDate!),
      'dueTimeMinutes': task.dueTimeMinutes,
      'endDate': task.endDate == null ? null : isoDate(task.endDate!),
      'endTimeMinutes': task.endTimeMinutes,
      'timezone': task.timezone,
    });
  }

  List<({String taskId, int expectedVersion})> _batchTargets(Object? raw) {
    if (raw is! List || raw.isEmpty || raw.length > 200) {
      throw const AgentToolException('INVALID_ARGUMENT', 'tasks 需包含 1 到 200 项');
    }
    final result = <({String taskId, int expectedVersion})>[];
    for (final item in raw) {
      if (item is! Map) {
        throw const AgentToolException('INVALID_ARGUMENT', 'tasks 的每一项必须是对象');
      }
      final values = Map<String, dynamic>.from(item);
      final taskId = _requiredString(values['taskId'], 'taskId');
      _rejectExternalId(taskId);
      final expectedVersion = _requiredPositiveInt(
        values['expectedVersion'],
        'expectedVersion',
      );
      result.add((taskId: taskId, expectedVersion: expectedVersion));
    }
    return result;
  }

  _ParsedRepeat _parseRepeat(Object? raw, {required DateTime? dueDate}) {
    if (raw == null) return _ParsedRepeat.none;
    if (raw is! Map) {
      throw const AgentToolException('INVALID_ARGUMENT', 'repeat 必须是对象');
    }
    final map = Map<String, dynamic>.from(raw);
    if (map.isEmpty) return _ParsedRepeat.none;
    if (map.containsKey('enabled') && map['enabled'] is! bool) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'repeat.enabled 必须是布尔值',
      );
    }
    if (map['enabled'] == false || map['type'] == 'none') {
      return _ParsedRepeat.none;
    }
    final rawType = map['type'];
    if (rawType == null && map['enabled'] != true) return _ParsedRepeat.none;
    if (rawType is! String || rawType.trim().isEmpty) {
      throw const AgentToolException('INVALID_ARGUMENT', 'repeat.type 不能为空');
    }
    final type = rawType.trim();
    final kind = TaskRepeatKind.values
        .where((item) => item != TaskRepeatKind.none && item.wireValue == type)
        .firstOrNull;
    if (kind == null) {
      throw AgentToolException('INVALID_ARGUMENT', '不支持的重复类型：$type');
    }
    final rawInterval =
        map['interval'] ?? (kind == TaskRepeatKind.ebbinghaus ? 15 : 1);
    final interval = _requiredPositiveInt(rawInterval, 'repeat.interval');
    if (interval > 9999) {
      throw const AgentToolException('INVALID_ARGUMENT', '重复间隔不能超过 9999');
    }
    DateTime? until;
    Object? rawUntil = map.containsKey('until') ? map['until'] : map['endDate'];
    if (rawUntil == null || (rawUntil is String && rawUntil.trim().isEmpty)) {
      if (map.containsKey('until') && map.containsKey('endDate')) {
        rawUntil = map['endDate'];
      }
    }
    if (rawUntil != null) {
      if (rawUntil is! String) {
        throw const AgentToolException(
          'INVALID_ARGUMENT',
          'repeat.until 必须是 YYYY-MM-DD',
        );
      }
      if (rawUntil.trim().isNotEmpty) {
        until = _parseDateText(rawUntil.trim(), 'repeat.until');
      }
    }
    final config = Map<String, dynamic>.from(map)
      ..['enabled'] = true
      ..['type'] = kind.wireValue
      ..['interval'] = interval;
    if (until != null) {
      config['until'] = isoDate(until);
    } else {
      config.remove('until');
    }
    final endType = config['endType'];
    if (endType != null) {
      if (endType is! String ||
          !const {'never', 'date', 'count'}.contains(endType)) {
        throw const AgentToolException(
          'INVALID_ARGUMENT',
          'repeat.endType 只能是 never、date 或 count',
        );
      }
      if (endType == 'count') {
        config['endCount'] = _requiredPositiveInt(
          config['endCount'],
          'repeat.endCount',
        );
      } else {
        config.remove('endCount');
      }
    }
    if (kind == TaskRepeatKind.ebbinghaus) {
      config.putIfAbsent('ebbinghausPattern', () => const [1, 2, 4, 7, 15]);
    }
    _validateRepeatConfig(config);
    return _ParsedRepeat(
      kind: kind,
      interval: interval,
      until: until,
      config: config,
    );
  }

  void _validateRepeatConfig(Map<String, dynamic> config) {
    _validateIntList(config['weekDays'], 'repeat.weekDays', 0, 6);
    _validateIntList(config['monthDays'], 'repeat.monthDays', 1, 31);
    _validateIntList(config['months'], 'repeat.months', 1, 12);
    _validateIntList(
      config['ebbinghausPattern'],
      'repeat.ebbinghausPattern',
      0,
      100000,
    );
    final excludeDates = config['excludeDates'];
    if (excludeDates != null) {
      if (excludeDates is! List) {
        throw const AgentToolException(
          'INVALID_ARGUMENT',
          'repeat.excludeDates 必须是数组',
        );
      }
      for (final value in excludeDates) {
        if (value is! String) {
          throw const AgentToolException(
            'INVALID_ARGUMENT',
            'repeat.excludeDates 必须只包含 YYYY-MM-DD',
          );
        }
        _parseDateText(value.trim(), 'repeat.excludeDates');
      }
    }
    if (config['lunarLeap'] != null && config['lunarLeap'] is! bool) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'repeat.lunarLeap 必须是布尔值',
      );
    }
    _validateIntRange(config['lunarMonth'], 'repeat.lunarMonth', 1, 12);
    _validateIntRange(config['lunarDay'], 'repeat.lunarDay', 1, 30);
  }

  void _validateIntList(Object? raw, String name, int minimum, int maximum) {
    if (raw == null) return;
    if (raw is! List) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 必须是整数数组');
    }
    for (final value in raw) {
      _validateIntRange(value, name, minimum, maximum);
    }
  }

  void _validateIntRange(Object? value, String name, int minimum, int maximum) {
    if (value == null) return;
    final parsed = _requiredInt(value, name);
    if (parsed < minimum || parsed > maximum) {
      throw AgentToolException('INVALID_ARGUMENT', '$name 超出允许范围');
    }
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

  List<TaskChecklistItem> _checklist(Object? value) {
    if (value == null) return const [];
    if (value is! List || value.length > 100) {
      throw const AgentToolException('INVALID_ARGUMENT', '清单项最多 100 项');
    }
    final result = <TaskChecklistItem>[];
    final ids = <String>{};
    for (var index = 0; index < value.length; index++) {
      final raw = value[index];
      if (raw is! Map) {
        throw const AgentToolException('INVALID_ARGUMENT', '清单项格式无效');
      }
      final rawTitle = raw['title'];
      if (rawTitle is! String) {
        throw const AgentToolException('INVALID_ARGUMENT', '清单项缺少标题');
      }
      final title = rawTitle.trim();
      if (title.isEmpty || title.length > 500) {
        throw const AgentToolException('INVALID_ARGUMENT', '清单项标题无效');
      }
      final rawId = raw['id'];
      if (rawId != null && rawId is! String) {
        throw const AgentToolException('INVALID_ARGUMENT', '清单项 ID 必须是字符串');
      }
      final id = (rawId as String? ?? '').trim().isEmpty
          ? 'check_$index'
          : (rawId as String).trim();
      if (!ids.add(id)) {
        throw const AgentToolException('INVALID_ARGUMENT', '清单项 ID 重复');
      }
      final completedRaw = raw['completed'];
      if (completedRaw != null && completedRaw is! bool) {
        throw const AgentToolException(
          'INVALID_ARGUMENT',
          '清单项 completed 必须是布尔值',
        );
      }
      result.add(
        TaskChecklistItem(
          id: id,
          title: title,
          completed: completedRaw == true,
          sortOrder: index,
        ),
      );
    }
    return result;
  }

  String _stableId(String prefix, String operationId) {
    var hash = 0xcbf29ce484222325;
    for (final codeUnit in operationId.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return '${prefix}_${hash.toRadixString(16)}';
  }
}

class _ParsedRepeat {
  const _ParsedRepeat({
    required this.kind,
    required this.interval,
    required this.until,
    required this.config,
  });

  static const none = _ParsedRepeat(
    kind: TaskRepeatKind.none,
    interval: 1,
    until: null,
    config: {},
  );

  final TaskRepeatKind kind;
  final int interval;
  final DateTime? until;
  final Map<String, dynamic> config;
}
