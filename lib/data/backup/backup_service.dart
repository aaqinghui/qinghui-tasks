import 'dart:convert';

import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../repositories/task_repository.dart';

class BackupDecodeResult {
  const BackupDecodeResult({
    required this.tasks,
    required this.metadata,
    required this.organizer,
    required this.extras,
  });

  final List<Task> tasks;
  final BackupMetadata metadata;
  final List<BackupOrganizerEntry> organizer;
  final Map<String, Object?> extras;
}

class BackupOrganizerEntry {
  const BackupOrganizerEntry({
    required this.kind,
    required this.id,
    required this.data,
    required this.updatedAt,
  });

  final String kind;
  final String id;
  final Map<String, dynamic> data;
  final int updatedAt;
}

class BackupMetadata {
  const BackupMetadata({required this.categories, required this.projects});

  final List<TaskCategory> categories;
  final List<TaskProject> projects;
}

class BackupService {
  BackupService(this._repository);

  static const format = 'qinghui.tasks.backup';
  static const version = 1;
  static const maxBytes = 25 * 1024 * 1024;
  static const maxTasks = 100000;

  final TaskRepository _repository;

  String exportJson() {
    final tasks = _repository.listAllForBackup();
    if (tasks.length > maxTasks) {
      throw const BackupException('任务数量超过备份支持范围');
    }
    final root = <String, Object?>{
      'format': format,
      'version': version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'tasks': tasks.map(_taskToBackup).toList(growable: false),
      'categories': _repository
          .listCategories()
          .map(
            (category) => {
              'id': category.id,
              'name': category.name,
              'color': category.color,
              'icon': category.icon,
            },
          )
          .toList(growable: false),
      'projects': _repository
          .listProjects(includeArchived: true)
          .map(
            (project) => {
              'id': project.id,
              'name': project.name,
              'color': project.color,
              'icon': project.icon,
              'sort': project.sortOrder,
              'archived': project.archived,
            },
          )
          .toList(growable: false),
      'kanbanStatuses': const [],
      'projectFolders': const [],
      'taskFilters': const [],
    };
    for (final entry in _repository.readBackupExtras().entries) {
      root[entry.key] = entry.value;
    }
    _overlayOrganizer(root);
    final encoded = const JsonEncoder.withIndent('  ').convert(root);
    if (utf8.encode(encoded).length > maxBytes) {
      throw const BackupException('备份文件将超过 25 MB');
    }
    return encoded;
  }

  BackupImportResult importJson(String raw, {bool save = true}) {
    final decoded = decode(raw);
    if (!save) {
      return BackupImportResult(imported: decoded.tasks.length, skipped: 0);
    }
    return _repository.runInTransaction(() {
      _repository.saveBackupExtras(decoded.extras);
      for (final category in decoded.metadata.categories) {
        _repository.ensureCategoryMetadata(
          id: category.id,
          name: category.name,
          color: category.color,
          icon: category.icon,
        );
      }
      for (final project in decoded.metadata.projects) {
        final inserted = _repository.ensureProjectMetadata(
          id: project.id,
          name: project.name,
          color: project.color,
          sortOrder: project.sortOrder,
          archived: project.archived,
        );
        if (inserted) _repository.enqueueImportedProject(project);
      }
      for (final entry in decoded.organizer) {
        _repository.importOrganizerDocument(
          kind: entry.kind,
          id: entry.id,
          data: entry.data,
          updatedAtMs: entry.updatedAt,
        );
      }
      return _repository.importTasks(decoded.tasks);
    });
  }

  BackupDecodeResult decode(String raw) {
    final bytes = utf8.encode(raw);
    if (bytes.isEmpty) throw const BackupException('备份文件为空');
    if (bytes.length > maxBytes) {
      throw const BackupException('备份文件超过 25 MB');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const BackupException('备份文件不是有效的 JSON');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != format ||
        decoded['version'] != version) {
      throw const BackupException('这不是受支持的清辉清单备份');
    }
    final rawTasks = decoded['tasks'];
    if (rawTasks is! List) throw const BackupException('备份缺少任务数据');
    if (rawTasks.length > maxTasks) {
      throw const BackupException('备份中的任务数量过多');
    }
    final tasks = <Task>[];
    for (var index = 0; index < rawTasks.length; index++) {
      final value = rawTasks[index];
      if (value is! Map) {
        throw BackupException('第 ${index + 1} 条任务格式错误');
      }
      tasks.add(_taskFromBackup(Map<String, dynamic>.from(value)));
    }
    return BackupDecodeResult(
      tasks: tasks,
      metadata: BackupMetadata(
        categories: _categoriesFromBackup(decoded['categories']),
        projects: _projectsFromBackup(decoded['projects']),
      ),
      organizer: _organizerFromBackup(decoded),
      extras: {
        for (final key in const [
          'kanbanStatuses',
          'projectFolders',
          'taskFilters',
          'organizer',
          'dayPlans',
          'listTemplates',
          'boardColumns',
        ])
          if (decoded.containsKey(key)) key: decoded[key],
      },
    );
  }

  void _overlayOrganizer(Map<String, Object?> root) {
    final organizerByKey = <String, Map<String, Object?>>{};
    final existing = root['organizer'];
    if (existing is List) {
      for (final value in existing.whereType<Map>()) {
        final kind = value['kind'] as String?;
        final id = value['id'] as String?;
        if (kind == null || id == null || kind.isEmpty || id.isEmpty) continue;
        final data = value['data'];
        if (data is! Map) continue;
        organizerByKey['$kind:$id'] = {
          'kind': kind,
          'id': id,
          'updatedAt': value['updatedAt'] is int ? value['updatedAt'] : 0,
          'data': Map<String, dynamic>.from(data),
        };
      }
    }
    const legacyKeys = {
      'dayPlan': 'dayPlans',
      'listTemplate': 'listTemplates',
      'boardColumns': 'boardColumns',
    };
    for (final entry in legacyKeys.entries) {
      final kind = entry.key;
      final legacyKey = entry.value;
      final legacyById = <String, Map<String, Object?>>{};
      final previous = root[legacyKey];
      if (previous is List) {
        for (final value in previous.whereType<Map>()) {
          final id = value['id'] as String?;
          final data = value['data'];
          if (id == null || id.isEmpty || data is! Map) continue;
          legacyById[id] = {'id': id, 'data': Map<String, dynamic>.from(data)};
        }
      }
      for (final document in _repository.listOrganizerDocuments(kind)) {
        final entryValue = {
          'kind': kind,
          'id': document.id,
          'updatedAt': document.updatedAt.millisecondsSinceEpoch,
          'data': document.data,
        };
        organizerByKey['$kind:${document.id}'] = entryValue;
        legacyById[document.id] = {'id': document.id, 'data': document.data};
      }
      if (legacyById.isNotEmpty) {
        final values = legacyById.entries.toList()
          ..sort((left, right) => left.key.compareTo(right.key));
        root[legacyKey] = values.map((entry) => entry.value).toList();
      }
    }
    if (organizerByKey.isNotEmpty) {
      final values = organizerByKey.entries.toList()
        ..sort((left, right) => left.key.compareTo(right.key));
      root['organizer'] = values.map((entry) => entry.value).toList();
    }
  }

  List<BackupOrganizerEntry> _organizerFromBackup(Map<String, dynamic> root) {
    final byKey = <String, BackupOrganizerEntry>{};
    void add(String? kind, Object? raw) {
      if (kind == null ||
          !TaskRepository.organizerKinds.contains(kind) ||
          raw is! Map) {
        return;
      }
      final id = raw['id'] as String?;
      final data = raw['data'];
      if (id == null || id.isEmpty || data is! Map) return;
      byKey.putIfAbsent(
        '$kind:$id',
        () => BackupOrganizerEntry(
          kind: kind,
          id: id,
          data: Map<String, dynamic>.from(data),
          updatedAt: raw['updatedAt'] is int ? raw['updatedAt'] as int : 0,
        ),
      );
    }

    final organizer = root['organizer'];
    if (organizer is List) {
      for (final value in organizer) {
        if (value is! Map) continue;
        add(value['kind'] as String?, value);
      }
    }
    for (final entry in const {
      'dayPlans': 'dayPlan',
      'listTemplates': 'listTemplate',
      'boardColumns': 'boardColumns',
    }.entries) {
      final values = root[entry.key];
      if (values is! List) continue;
      for (final value in values) {
        if (value is! Map) continue;
        add(entry.value, value);
      }
    }
    return byKey.values.toList(growable: false);
  }

  Map<String, Object?> _taskToBackup(Task task) {
    return {
      'id': task.id,
      'title': task.title,
      'note': task.note,
      'checklistItemsJson': task.checklistItems.isEmpty
          ? ''
          : jsonEncode(
              task.checklistItems
                  .map(
                    (item) => {
                      'id': item.id,
                      'title': item.title,
                      'completed': item.completed,
                    },
                  )
                  .toList(growable: false),
            ),
      'tagIdsJson': task.labels.isEmpty ? '' : jsonEncode(task.labels),
      'dueDate': task.dueDate == null ? '' : isoDate(task.dueDate!),
      'deadlineDate': task.deadlineDate == null
          ? null
          : isoDate(task.deadlineDate!),
      'dueTime': task.dueTimeMinutes == null
          ? ''
          : formatWallTime(task.dueTimeMinutes!),
      'endDate': task.endDate == null ? '' : isoDate(task.endDate!),
      'endTime': task.endTimeMinutes == null
          ? ''
          : formatWallTime(task.endTimeMinutes!),
      'timezone': task.timezone,
      'allDay': task.allDay,
      'url': task.url,
      'reminderTimesJson': task.reminders.isEmpty
          ? ''
          : jsonEncode(
              task.reminders
                  .map((reminder) => formatWallTime(reminder.minuteOfDay))
                  .toList(growable: false),
            ),
      'repeatJson': task.repeats ? jsonEncode(_repeatConfig(task)) : '',
      'priority': task.priority.wireValue,
      'kanbanStatus': task.status == TaskStatus.cancelled
          ? 'abandoned'
          : task.kanbanColumnId,
      'categoryId': task.categoryId,
      'projectId': task.projectId,
      'parentId': task.parentId,
      'completed': task.completed,
      'completedAt': task.completedAt?.millisecondsSinceEpoch,
      'pinned': task.pinned,
      'sortOrder': task.sortOrder,
      'createdAt': task.createdAt.toUtc().toIso8601String(),
      'updatedAt': task.updatedAt.millisecondsSinceEpoch,
      'dirty': task.dirty,
      'deleted': task.deletedAt != null,
      'deletedAt': task.deletedAt?.millisecondsSinceEpoch,
      'purgedAt': task.purgedAt?.millisecondsSinceEpoch,
      'restorePending': false,
      'conflictRemoteJson': '',
      'conflictRemoteDeleted': false,
      'remoteJson': '',
      'baselineJson': '',
      'serverVersion': task.version,
      'serverRevision': 0,
      'updatedBy': '',
      'localVersion': task.version,
      'httpRemoteJson': '',
      'httpConflictRemoteJson': '',
      'httpConflictRemoteDeleted': false,
    };
  }

  Task _taskFromBackup(Map<String, dynamic> json) {
    final id = (json['id'] as String? ?? '').trim();
    final title = (json['title'] as String? ?? '').trim();
    if (id.isEmpty) throw const BackupException('备份中有任务缺少 ID');
    if (title.isEmpty) throw BackupException('任务 $id 缺少标题');
    final checklist = <TaskChecklistItem>[];
    final rawChecklist = _decodeJsonArray(json['checklistItemsJson']);
    for (var index = 0; index < rawChecklist.length; index++) {
      final value = rawChecklist[index];
      if (value is! Map) continue;
      final itemTitle = (value['title'] ?? value['text'] ?? '')
          .toString()
          .trim();
      if (itemTitle.isEmpty) continue;
      checklist.add(
        TaskChecklistItem(
          id: (value['id'] as String?)?.trim().isNotEmpty == true
              ? value['id'] as String
              : 'checklist_$index',
          title: itemTitle,
          completed:
              value['completed'] == true ||
              value['isCompleted'] == true ||
              value['status'] == 'completed',
          sortOrder: index,
        ),
      );
    }
    final labels = <String>[];
    for (final value in _decodeJsonArray(json['tagIdsJson'])) {
      if (value is String && value.trim().isNotEmpty) {
        labels.add(value.trim());
      } else if (value is Map && value['name'] is String) {
        labels.add((value['name'] as String).trim());
      }
    }
    final reminders = <TaskReminder>[];
    final rawReminders = _decodeJsonArray(json['reminderTimesJson']);
    for (var index = 0; index < rawReminders.length; index++) {
      final minutes = _parseWallTime(rawReminders[index]);
      if (minutes == null) continue;
      reminders.add(
        TaskReminder(id: '$id:backup:$index', minuteOfDay: minutes),
      );
    }
    final completed = json['completed'] == true;
    final deleted = json['deleted'] == true;
    final rawKanban = json['kanbanStatus'] is String
        ? json['kanbanStatus'] as String
        : '';
    final cancelled = rawKanban == 'abandoned';
    final repeat = _decodeRepeat(json['repeatJson']);
    final completedOccurrences = <String>{};
    final instances = repeat['instances'];
    if (instances is Map) {
      for (final entry in instances.entries) {
        if (entry.value is Map && (entry.value as Map)['completed'] == true) {
          completedOccurrences.add(entry.key.toString());
        }
      }
    }
    final createdAt =
        _parseTime(json['createdAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final updatedAt =
        _parseTime(json['updatedAt']) ??
        DateTime.fromMillisecondsSinceEpoch(
          _intValue(json['updatedAt']) ?? 0,
          isUtc: true,
        );
    return Task(
      id: id,
      title: title,
      note: json['note'] as String? ?? '',
      projectId: json['projectId'] as String? ?? 'inbox',
      categoryId: json['categoryId'] as String? ?? 'life',
      parentId: (json['parentId'] as String?)?.trim().isNotEmpty == true
          ? json['parentId'] as String
          : null,
      status: cancelled
          ? TaskStatus.cancelled
          : completed
          ? TaskStatus.completed
          : TaskStatus.open,
      priority: TaskPriority.fromWire(json['priority'] as String?),
      pinned: json['pinned'] == true,
      dueDate: parseIsoDate(json['dueDate'] as String?),
      dueTimeMinutes: _parseWallTime(json['dueTime']),
      endDate: parseIsoDate(json['endDate'] as String?),
      endTimeMinutes: _parseWallTime(json['endTime']),
      deadlineDate: parseIsoDate(json['deadlineDate'] as String?),
      timezone: (json['timezone'] as String?)?.isNotEmpty == true
          ? json['timezone'] as String
          : 'Asia/Shanghai',
      sortOrder: _intValue(json['sortOrder'] ?? json['sort']) ?? 0,
      kanbanColumnId:
          rawKanban.isEmpty ||
              rawKanban == 'abandoned' ||
              rawKanban == 'completed'
          ? ''
          : rawKanban,
      repeatKind: TaskRepeatKind.fromWire(
        repeat['type'] as String? ?? repeat['frequency'] as String?,
      ),
      repeatInterval: _intValue(repeat['interval']) ?? 1,
      repeatUntil: parseIsoDate(
        repeat['until'] as String? ?? repeat['untilDate'] as String?,
      ),
      repeatConfig: repeat,
      completedOccurrences: completedOccurrences,
      createdAt: createdAt,
      updatedAt: updatedAt,
      completedAt: completed ? _parseTimeOrMillis(json['completedAt']) : null,
      deletedAt: deleted
          ? _parseTimeOrMillis(json['deletedAt'] ?? json['updatedAt'])
          : null,
      purgedAt: deleted ? _parseTimeOrMillis(json['purgedAt']) : null,
      labels: labels,
      checklistItems: checklist,
      reminders: reminders,
      url: json['url'] as String? ?? '',
    );
  }

  List<TaskCategory> _categoriesFromBackup(Object? raw) {
    if (raw is! List) return const [];
    final result = <TaskCategory>[];
    for (final value in raw) {
      if (value is! Map) continue;
      final data = Map<String, dynamic>.from(value);
      final id = data['id'] as String? ?? '';
      final name = data['name'] as String? ?? '';
      if (id.isEmpty || name.isEmpty) continue;
      result.add(
        TaskCategory(
          id: id,
          name: name,
          color: data['color'] as String? ?? '#4D6EF5',
          icon: data['icon'] as String? ?? '',
        ),
      );
    }
    return result;
  }

  List<TaskProject> _projectsFromBackup(Object? raw) {
    if (raw is! List) return const [];
    final result = <TaskProject>[];
    for (final value in raw) {
      if (value is! Map) continue;
      final data = Map<String, dynamic>.from(value);
      final id = data['id'] as String? ?? '';
      final name = data['name'] as String? ?? '';
      if (id.isEmpty || name.isEmpty) continue;
      result.add(
        TaskProject(
          id: id,
          name: name,
          color: data['color'] as String? ?? '#4772FA',
          icon: data['icon'] as String? ?? '',
          sortOrder: _intValue(data['sort'] ?? data['sortOrder']) ?? 0,
          archived: data['archived'] == true,
        ),
      );
    }
    return result;
  }

  List<dynamic> _decodeJsonArray(Object? raw) {
    if (raw is! String || raw.trim().isEmpty || raw == 'null') return const [];
    try {
      final value = jsonDecode(raw);
      return value is List ? value : const [];
    } on FormatException {
      return const [];
    }
  }

  Map<String, dynamic> _decodeRepeat(Object? raw) {
    try {
      final value = raw is String && raw.trim().isNotEmpty
          ? jsonDecode(raw)
          : raw;
      return value is Map ? Map<String, dynamic>.from(value) : const {};
    } on FormatException {
      return const {};
    }
  }

  Map<String, dynamic> _repeatConfig(Task task) {
    final config = task.repeatConfig.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(
            jsonDecode(jsonEncode(task.repeatConfig)) as Map,
          );
    config['enabled'] = true;
    config['type'] = task.repeatKind.wireValue;
    config['interval'] = task.repeatInterval;
    config['until'] = task.repeatUntil == null
        ? null
        : isoDate(task.repeatUntil!);
    final existing = config['instances'];
    final instances = existing is Map
        ? Map<String, dynamic>.from(jsonDecode(jsonEncode(existing)) as Map)
        : <String, dynamic>{};
    for (final date in instances.keys.toList(growable: false)) {
      final value = instances[date];
      if (value is! Map) continue;
      final entry = Map<String, dynamic>.from(value)..remove('completed');
      if (entry.isEmpty) {
        instances.remove(date);
      } else {
        instances[date] = entry;
      }
    }
    for (final date in task.completedOccurrences) {
      final current = instances[date];
      instances[date] = {
        if (current is Map) ...Map<String, dynamic>.from(current),
        'completed': true,
      };
    }
    config['instances'] = instances;
    return config;
  }

  int? _parseWallTime(Object? value) {
    if (value is! String) return null;
    final parts = value.split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return null;
    }
    return hour * 60 + minute;
  }

  DateTime? _parseTime(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }

  DateTime? _parseTimeOrMillis(Object? value) {
    final parsed = _parseTime(value);
    if (parsed != null) return parsed;
    final millis = _intValue(value);
    if (millis == null || millis <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  }

  int? _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}

class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}
