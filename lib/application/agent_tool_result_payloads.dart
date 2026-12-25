// Tool result models and lookups, including label resolution for task payloads.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'agent_tool_executor.dart';

extension _AgentToolResultPayloads on AgentToolExecutor {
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
      'completedAt': task.completedAt?.toUtc().toIso8601String() ?? '',
      'completedOccurrenceDates': task.completedOccurrences.toList()..sort(),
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
}
