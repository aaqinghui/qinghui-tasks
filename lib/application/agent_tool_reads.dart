// Read-only clock, metadata and task query handlers.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'agent_tool_executor.dart';

extension _AgentToolReads on AgentToolExecutor {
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
      'timezone': systemTimezoneId(),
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
    final numericLimit = rawLimit as num?;
    if (numericLimit != null && numericLimit != numericLimit.truncate()) {
      throw const AgentToolException('INVALID_ARGUMENT', 'limit 必须是整数');
    }
    final limit = numericLimit?.toInt() ?? QhControlPolicy.agentMaxList;
    if (limit < 1 || limit > QhControlPolicy.agentMaxListTotal) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'limit 必须在 1 到 ${QhControlPolicy.agentMaxListTotal} 之间',
      );
    }
    final from = _optionalDate(args['from'], 'from');
    final to = _optionalDate(args['to'], 'to');
    final completedPreset = _optionalString(
      args['completedPreset'],
      'completedPreset',
    );
    final completedFrom = _optionalDate(args['completedFrom'], 'completedFrom');
    final completedTo = _optionalDate(args['completedTo'], 'completedTo');
    if (completedPreset != null &&
        (completedFrom != null || completedTo != null)) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'completedPreset 不能与 completedFrom/completedTo 同时使用',
      );
    }
    if (completedPreset != null && completedPreset != 'this_week') {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'completedPreset 目前只支持 this_week',
      );
    }
    if ((completedFrom == null) != (completedTo == null)) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'completedFrom 和 completedTo 必须同时提供',
      );
    }
    if (completedFrom != null &&
        completedTo != null &&
        completedTo.isBefore(completedFrom)) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'completedTo 不能早于 completedFrom',
      );
    }
    if ((completedPreset != null || completedFrom != null) &&
        status != 'completed') {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        '完成时间筛选必须同时使用 status=completed',
      );
    }
    DateTime? completedStart;
    DateTime? completedEnd;
    if (completedPreset == 'this_week') {
      final today = dateOnly(_clock());
      completedStart = addCalendarDays(today, -(today.weekday - 1));
      completedEnd = addCalendarDays(completedStart, 7);
    } else if (completedFrom != null && completedTo != null) {
      completedStart = dateOnly(completedFrom);
      completedEnd = addCalendarDays(dateOnly(completedTo), 1);
    }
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
      if (status == 'completed' && !task.completed && completedStart == null) {
        return false;
      }
      if (projectId != null && task.projectId != projectId) return false;
      if (categoryId != null && task.categoryId != categoryId) return false;
      if (completedStart != null && completedEnd != null) {
        final completedAt = task.completedAt;
        final completedInstant =
            completedAt != null &&
            !completedAt.isBefore(completedStart) &&
            completedAt.isBefore(completedEnd);
        final completedOccurrence = task.completedOccurrences.any((date) {
          final parsed = parseIsoDate(date);
          return parsed != null &&
              !parsed.isBefore(dateOnly(completedStart!)) &&
              parsed.isBefore(dateOnly(completedEnd!));
        });
        if (!completedInstant && !completedOccurrence) return false;
      }
      final schedule = task.dueDate ?? task.endDate;
      if (from != null && (schedule == null || schedule.isBefore(from))) {
        return false;
      }
      if (to != null && (schedule == null || schedule.isAfter(to))) {
        return false;
      }
      if (query.isEmpty) return true;
      return task.title.toLowerCase().contains(query) ||
          taskNoteText(task.note).toLowerCase().contains(query) ||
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
        status == 'all' &&
        projectId == null &&
        categoryId == null &&
        completedStart == null;
    final externalEvents = <Map<String, Object?>>[];
    final subscriptions = _externalCalendars
        .subscriptions()
        .where((subscription) => subscription.enabled)
        .toList(growable: false);
    final activeSubscriptionIds = {
      for (final subscription in subscriptions) subscription.id,
    };
    final externalWindowFrom = from ?? addCalendarDays(dateOnly(_clock()), -30);
    final externalWindowTo = to ?? addCalendarDays(dateOnly(_clock()), 90);
    var externalStatus = 'not_included';
    var externalReason = '当前清单、分类或状态筛选不包含外部日程。';
    ExternalCalendarCoverage? coverage;
    final warnings = <String>[];
    if (includeExternal && subscriptions.isEmpty) {
      externalStatus = 'not_configured';
      externalReason = '尚未配置启用的外部日历订阅。';
    } else if (includeExternal) {
      try {
        for (final event in _externalCalendars.events()) {
          if (!activeSubscriptionIds.contains(event.subscriptionId)) continue;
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
        coverage = _externalCalendars.coverage();
        final covered =
            coverage?.covers(externalWindowFrom, externalWindowTo) ?? false;
        if (!covered && _externalCalendars.syncing) {
          externalStatus = 'syncing';
          externalReason = '外部日历正在首次同步。';
        } else if (!covered) {
          externalStatus = 'cache_miss';
          externalReason = '外部日历缓存未覆盖查询范围，结果可能不完整。';
          warnings.add(externalReason);
        } else {
          externalStatus = 'ok';
          externalReason = '';
        }
      } catch (_) {
        externalStatus = 'error';
        externalReason = '外部日历读取失败。';
        warnings.add('外部日历读取失败，本次结果只包含清辉任务。');
      }
    }
    final externalTruncated = externalEvents.length > limit;
    final externalFetchedAt =
        coverage?.fetchedAt.toIso8601String() ??
        _externalCalendars.cachedAt()?.toIso8601String() ??
        '';
    return {
      'tasks': page,
      'revision': _repository.readSyncState().lastRevision,
      'truncated': truncated,
      'externalEvents': externalEvents.take(limit).toList(growable: false),
      'external': {
        'status': externalStatus,
        'readOnly': true,
        'available': externalStatus == 'ok' || externalStatus == 'syncing',
        'truncated': externalTruncated,
        'from': isoDate(externalWindowFrom),
        'to': isoDate(externalWindowTo),
        'reason': externalReason,
        'fetchedAt': externalFetchedAt,
        'coverageFrom': coverage == null ? '' : isoDate(coverage.from),
        'coverageTo': coverage == null ? '' : isoDate(coverage.to),
      },
      'warnings': warnings,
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
}
