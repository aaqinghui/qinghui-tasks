// Tool argument parsing, validation and command-signature helpers.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'agent_tool_executor.dart';

extension _AgentToolArguments on AgentToolExecutor {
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

  // Indentation and trailing spaces are part of Markdown, unlike identifiers.
  String _noteSource(Object? value) {
    if (value == null) return '';
    if (value is! String) {
      throw AgentToolException('INVALID_ARGUMENT', 'note 必须是字符串');
    }
    return value;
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
    if (!isValidTimezoneId(timezone)) {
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
    if (value.length > QhControlPolicy.reminderMaxPerTask) {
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
    if (raw is! List ||
        raw.isEmpty ||
        raw.length > QhControlPolicy.agentMaxBatch) {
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

  List<TaskChecklistItem> _checklist(Object? value, {required String scope}) {
    if (value == null) return const [];
    if (value is! List ||
        value.length > QhControlPolicy.agentMaxChecklistItems) {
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
      if (title.isEmpty ||
          title.length > QhControlPolicy.agentMaxChecklistTitle) {
        throw const AgentToolException('INVALID_ARGUMENT', '清单项标题无效');
      }
      final rawId = raw['id'];
      if (rawId != null && rawId is! String) {
        throw const AgentToolException('INVALID_ARGUMENT', '清单项 ID 必须是字符串');
      }
      final id = (rawId as String? ?? '').trim().isEmpty
          ? '$scope:checklist:$index'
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
