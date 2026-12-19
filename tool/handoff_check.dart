import 'dart:convert';
import 'dart:io';

import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';

void main(List<String> args) {
  exitCode = runHandoffCheck(args);
}

int runHandoffCheck(List<String> args, {StringSink? out, StringSink? err}) {
  final output = out ?? stdout;
  final error = err ?? stderr;
  if (args.length < 2) {
    _usage(error);
    return 64;
  }
  final database = QhDatabase.inMemory();
  try {
    final service = BackupService(TaskRepository(database));
    switch (args.first) {
      case 'backup':
        final before = _decode(service, args[1]);
        output.writeln(
          const JsonEncoder.withIndent(
            '  ',
          ).convert(buildHandoffSummary(before)),
        );
        return 0;
      case 'compare':
        if (args.length != 3) {
          _usage(error);
          return 64;
        }
        final before = _decode(service, args[1]);
        final after = _decode(service, args[2]);
        final report = buildHandoffComparison(before, after);
        output.writeln(const JsonEncoder.withIndent('  ').convert(report));
        final differences = report['differences'] as Map<String, Object?>;
        final integrityProblem =
            _hasIntegrityProblem(report['before']) ||
            _hasIntegrityProblem(report['after']);
        return differences.values.any((value) => value != 0) || integrityProblem
            ? 2
            : 0;
      default:
        _usage(error);
        return 64;
    }
  } on BackupException catch (exception) {
    error.writeln('备份校验失败：${exception.message}');
    return 65;
  } on Object catch (exception) {
    error.writeln('交接核对失败：$exception');
    return 66;
  } finally {
    database.close();
  }
}

bool _hasIntegrityProblem(Object? summary) {
  if (summary is! Map) return true;
  final integrity = summary['integrity'];
  if (integrity is! Map) return true;
  return integrity.values.any((value) => value is num && value != 0);
}

void _usage(StringSink error) {
  error.writeln(
    'Usage:\n'
    '  dart run tool/handoff_check.dart backup <backup.json>\n'
    '  dart run tool/handoff_check.dart compare <before.json> <after.json>',
  );
}

BackupDecodeResult _decode(BackupService service, String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw const BackupException('文件不存在');
  }
  return service.decode(file.readAsStringSync());
}

Map<String, Object?> buildHandoffSummary(BackupDecodeResult backup) {
  final taskIds = backup.tasks.map((task) => task.id).toSet();
  final projectIds = backup.metadata.projects
      .map((project) => project.id)
      .toSet();
  final categoryIds = backup.metadata.categories
      .map((category) => category.id)
      .toSet();
  var orphanParents = 0;
  var missingProjects = 0;
  var missingCategories = 0;
  for (final task in backup.tasks) {
    if (task.parentId != null && !taskIds.contains(task.parentId)) {
      orphanParents++;
    }
    if (!projectIds.contains(task.projectId)) missingProjects++;
    if (!categoryIds.contains(task.categoryId)) missingCategories++;
  }
  return {
    'tasks': {
      'total': backup.tasks.length,
      'active': backup.tasks
          .where((task) => !task.deleted && !task.purged)
          .length,
      'completed': backup.tasks
          .where((task) => task.completed && !task.purged)
          .length,
      'trashed': backup.tasks
          .where((task) => task.deleted && !task.purged)
          .length,
      'purged': backup.tasks.where((task) => task.purged).length,
      'repeating': backup.tasks.where((task) => task.repeats).length,
      'withChildren': backup.tasks
          .where((task) => task.parentId != null)
          .length,
      'withOverrides': backup.tasks
          .where((task) => task.repeatConfig['instances'] is Map)
          .length,
    },
    'projects': {
      'total': backup.metadata.projects.length,
      'archived': backup.metadata.projects
          .where((project) => project.archived)
          .length,
    },
    'categories': {
      'total': backup.metadata.categories.length,
      'deleted': backup.metadata.categories
          .where((category) => category.deleted)
          .length,
    },
    'folders': backup.metadata.folders.length,
    'filters': backup.metadata.filters.length,
    'tags': backup.metadata.tags.length,
    'organizerDocuments': backup.organizer.length,
    'integrity': {
      'duplicateTaskIds': backup.tasks.length - taskIds.length,
      'orphanParents': orphanParents,
      'missingProjects': missingProjects,
      'missingCategories': missingCategories,
    },
  };
}

Map<String, Object?> buildHandoffComparison(
  BackupDecodeResult before,
  BackupDecodeResult after,
) {
  return {
    'before': buildHandoffSummary(before),
    'after': buildHandoffSummary(after),
    'differences': _differences(before, after),
  };
}

Map<String, int> _differences(
  BackupDecodeResult before,
  BackupDecodeResult after,
) {
  final beforeTasks = {for (final task in before.tasks) task.id: _task(task)};
  final afterTasks = {for (final task in after.tasks) task.id: _task(task)};
  final beforeProjects = {
    for (final project in before.metadata.projects)
      project.id: {
        'name': project.name,
        'color': project.color,
        'icon': project.icon,
        'sort': project.sortOrder,
        'folderId': project.folderId,
        'archived': project.archived,
      },
  };
  final afterProjects = {
    for (final project in after.metadata.projects)
      project.id: {
        'name': project.name,
        'color': project.color,
        'icon': project.icon,
        'sort': project.sortOrder,
        'folderId': project.folderId,
        'archived': project.archived,
      },
  };
  final beforeCategories = {
    for (final category in before.metadata.categories)
      category.id: {
        'name': category.name,
        'color': category.color,
        'icon': category.icon,
        'deleted': category.deleted,
      },
  };
  final afterCategories = {
    for (final category in after.metadata.categories)
      category.id: {
        'name': category.name,
        'color': category.color,
        'icon': category.icon,
        'deleted': category.deleted,
      },
  };
  final beforeFolders = {
    for (final folder in before.metadata.folders)
      folder.id: {
        'name': folder.name,
        'parentId': folder.parentId,
        'icon': folder.icon,
        'sort': folder.sortOrder,
        'collapsed': folder.collapsed,
      },
  };
  final afterFolders = {
    for (final folder in after.metadata.folders)
      folder.id: {
        'name': folder.name,
        'parentId': folder.parentId,
        'icon': folder.icon,
        'sort': folder.sortOrder,
        'collapsed': folder.collapsed,
      },
  };
  final beforeFilters = {
    for (final filter in before.metadata.filters)
      filter.id: {
        'name': filter.name,
        'criteria': filter.criteria.toJson(),
        'deleted': filter.deleted,
      },
  };
  final afterFilters = {
    for (final filter in after.metadata.filters)
      filter.id: {
        'name': filter.name,
        'criteria': filter.criteria.toJson(),
        'deleted': filter.deleted,
      },
  };
  final beforeTags = {
    for (final tag in before.metadata.tags)
      tag.id: {
        'projectId': tag.projectId,
        'name': tag.name,
        'color': tag.color,
        'deleted': tag.deleted,
      },
  };
  final afterTags = {
    for (final tag in after.metadata.tags)
      tag.id: {
        'projectId': tag.projectId,
        'name': tag.name,
        'color': tag.color,
        'deleted': tag.deleted,
      },
  };
  final beforeOrganizer = {
    for (final entry in before.organizer)
      '${entry.kind}:${entry.id}': {
        'kind': entry.kind,
        'id': entry.id,
        'updatedAt': entry.updatedAt,
        'data': entry.data,
      },
  };
  final afterOrganizer = {
    for (final entry in after.organizer)
      '${entry.kind}:${entry.id}': {
        'kind': entry.kind,
        'id': entry.id,
        'updatedAt': entry.updatedAt,
        'data': entry.data,
      },
  };
  return {
    ..._mapDiff('Task', beforeTasks, afterTasks),
    ..._mapDiff('Project', beforeProjects, afterProjects),
    ..._mapDiff('Category', beforeCategories, afterCategories),
    ..._mapDiff('Folder', beforeFolders, afterFolders),
    ..._mapDiff('Filter', beforeFilters, afterFilters),
    ..._mapDiff('Tag', beforeTags, afterTags),
    ..._mapDiff('Organizer', beforeOrganizer, afterOrganizer),
  };
}

Map<String, int> _mapDiff(
  String prefix,
  Map<String, Object?> before,
  Map<String, Object?> after,
) {
  var missing = 0;
  var added = 0;
  var changed = 0;
  for (final id in before.keys) {
    if (!after.containsKey(id)) {
      missing++;
    } else if (jsonEncode(_canonical(before[id])) !=
        jsonEncode(_canonical(after[id]))) {
      changed++;
    }
  }
  for (final id in after.keys) {
    if (!before.containsKey(id)) added++;
  }
  return {
    '${prefix}Missing': missing,
    '${prefix}Added': added,
    '${prefix}Changed': changed,
  };
}

Object? _canonical(Object? value) {
  if (value is Map) {
    final entries = value.entries.toList()
      ..sort(
        (left, right) => left.key.toString().compareTo(right.key.toString()),
      );
    return {
      for (final entry in entries)
        entry.key.toString(): _canonical(entry.value),
    };
  }
  if (value is List) return value.map(_canonical).toList(growable: false);
  return value;
}

Map<String, Object?> _task(Task task) {
  return {
    'title': task.title,
    'note': task.note,
    'url': task.url,
    'projectId': task.projectId,
    'categoryId': task.categoryId,
    'parentId': task.parentId,
    'status': task.status.wireValue,
    'priority': task.priority.wireValue,
    'pinned': task.pinned,
    'dueDate': task.dueDate?.toIso8601String(),
    'dueTimeMinutes': task.dueTimeMinutes,
    'endDate': task.endDate?.toIso8601String(),
    'endTimeMinutes': task.endTimeMinutes,
    'deadlineDate': task.deadlineDate?.toIso8601String(),
    'timezone': task.timezone,
    'sortOrder': task.sortOrder,
    'kanbanColumnId': task.kanbanColumnId,
    'repeatKind': task.repeatKind.wireValue,
    'repeatInterval': task.repeatInterval,
    'repeatUntil': task.repeatUntil?.toIso8601String(),
    'repeatConfig': task.repeatConfig,
    'completedOccurrences': task.completedOccurrences.toList()..sort(),
    'createdAt': task.createdAt.toUtc().millisecondsSinceEpoch,
    'updatedAt': task.updatedAt.toUtc().millisecondsSinceEpoch,
    'completedAt': task.completedAt?.toUtc().millisecondsSinceEpoch,
    'deletedAt': task.deletedAt?.millisecondsSinceEpoch,
    'purgedAt': task.purgedAt?.millisecondsSinceEpoch,
    'labels': [...task.labels]..sort(),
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
        {'minuteOfDay': reminder.minuteOfDay, 'anchor': reminder.anchor},
    ],
  };
}
