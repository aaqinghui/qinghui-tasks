import 'dart:convert';
import 'dart:io';

import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main(List<String> arguments) {
  final outputPath = arguments.isEmpty
      ? 'build/acceptance/seed/qinghui-acceptance-backup.json'
      : arguments.first;
  final fixtureFile = File('design/parity/fixtures.json');
  if (!fixtureFile.existsSync()) {
    stderr.writeln('缺少 design/parity/fixtures.json');
    exitCode = 66;
    return;
  }
  final fixture =
      jsonDecode(fixtureFile.readAsStringSync()) as Map<String, dynamic>;
  final database = QhDatabase.inMemory();
  try {
    final repository = TaskRepository(database);
    final today = DateTime.now();
    _seedMetadata(repository, fixture);
    _seedTasks(repository, fixture, today);
    _seedOrganizer(repository, today);
    final json = BackupService(repository).exportJson();
    final output = File(outputPath);
    output.parent.createSync(recursive: true);
    output.writeAsStringSync('$json\n');
    stdout.writeln(
      '已生成合成验收备份：$outputPath '
      '（${repository.listAllForBackup().length} 个任务、'
      '${repository.listProjects(includeArchived: true).length} 个清单）',
    );
  } finally {
    database.close();
  }
}

void _seedMetadata(TaskRepository repository, Map<String, dynamic> fixture) {
  final categories = (fixture['categories'] as List<dynamic>).cast<Map>();
  for (var index = 0; index < categories.length; index++) {
    final item = Map<String, dynamic>.from(categories[index]);
    repository.importCategory(
      TaskCategory(
        id: item['id'] as String,
        name: item['name'] as String,
        color: item['color'] as String,
        icon: item['icon'] as String,
        sortOrder: index,
        updatedAt: 0,
        dirty: false,
      ),
    );
  }
  final projects = (fixture['projects'] as List<dynamic>).cast<Map>();
  for (var index = 0; index < projects.length; index++) {
    final item = Map<String, dynamic>.from(projects[index]);
    final id = item['id'] as String;
    if (id != 'inbox') {
      repository.ensureProjectMetadata(
        id: id,
        name: item['name'] as String,
        color: item['color'] as String,
        sortOrder: index,
      );
    }
    final tags = (item['tags'] as List<dynamic>? ?? const []).cast<Map>();
    for (final tagRaw in tags) {
      final tag = Map<String, dynamic>.from(tagRaw);
      final tagId = tag['id'] as String;
      if (repository.findOrganizerDocument(
            'tag',
            tagId,
            includeDeleted: true,
          ) !=
          null) {
        continue;
      }
      repository.importTagMetadata(
        TaskTag(
          id: tagId,
          projectId: id,
          name: tag['name'] as String,
          color: tag['color'] as String,
        ),
      );
    }
  }
}

void _seedTasks(
  TaskRepository repository,
  Map<String, dynamic> fixture,
  DateTime today,
) {
  final tasks = (fixture['tasks'] as List<dynamic>).cast<Map>();
  for (final raw in tasks) {
    final item = Map<String, dynamic>.from(raw);
    final dueOffset = item['dueOffsetDays'];
    final dueDate = dueOffset is num
        ? _dateOnly(today.add(Duration(days: dueOffset.toInt())))
        : null;
    final time = _parseWallTime(item['time'] as String? ?? '');
    final checklist = <TaskChecklistItem>[];
    final rawChecklist = (item['checklist'] as List<dynamic>? ?? const [])
        .cast<Map>();
    for (var index = 0; index < rawChecklist.length; index++) {
      final check = Map<String, dynamic>.from(rawChecklist[index]);
      checklist.add(
        TaskChecklistItem(
          id: '${item['id']}-${check['id'] as String? ?? 'check-$index'}',
          title: check['title'] as String? ?? '',
          completed: check['completed'] == true,
          sortOrder: index,
        ),
      );
    }
    final repeat = item['repeat'];
    final repeatKind = repeat is Map
        ? TaskRepeatKind.fromWire(repeat['type'] as String?)
        : TaskRepeatKind.none;
    final repeatInterval = repeat is Map && repeat['interval'] is num
        ? (repeat['interval'] as num).toInt()
        : 1;
    final created = repository.createTask(
      TaskDraft(
        title: item['title'] as String,
        note: item['note'] as String? ?? '',
        projectId: item['projectId'] as String? ?? 'inbox',
        categoryId: item['categoryId'] as String? ?? 'life',
        priority: TaskPriority.fromWire(item['priority'] as String?),
        dueDate: dueDate,
        dueTimeMinutes: time,
        repeatKind: repeatKind,
        repeatInterval: repeatInterval < 1 ? 1 : repeatInterval,
        labels: (item['tagIds'] as List<dynamic>? ?? const [])
            .map((value) => value.toString())
            .toList(growable: false),
        checklistItems: checklist,
        url: item['url'] as String? ?? '',
      ),
      id: item['id'] as String,
    );
    if (item['completed'] == true) {
      repository.setCompleted(created.id, true);
    }
  }
}

void _seedOrganizer(TaskRepository repository, DateTime today) {
  final todayIso = _isoDate(today);
  repository.saveOrganizerDocument(
    kind: 'dayPlan',
    id: todayIso,
    data: {
      'items': [
        {'taskId': 'golden_today'},
        {'taskId': 'golden_overdue'},
      ],
    },
  );
  repository.saveOrganizerDocument(
    kind: 'boardColumns',
    id: 'project_release',
    data: {
      'columns': [
        {
          'id': 'next',
          'name': '待处理',
          'color': '#4D6EF5',
          'icon': '',
          'sort': 0,
          'isFixed': false,
        },
        {
          'id': 'doing',
          'name': '进行中',
          'color': '#E0A23E',
          'icon': '',
          'sort': 1,
          'isFixed': false,
        },
      ],
    },
  );
  repository.saveOrganizerDocument(
    kind: 'listTemplate',
    id: 'fixture_release_template',
    data: {
      'name': '发布检查模板',
      'items': [
        {'id': 'template_item_1', 'title': '核对发布清单', 'offsetDays': 0},
        {'id': 'template_item_2', 'title': '整理发布说明', 'offsetDays': 1},
      ],
    },
  );
  repository.importSavedFilter(
    SavedTaskFilter(
      id: 'filter_week',
      name: '本周重点',
      criteria: const TaskFilterCriteria(
        dateScope: TaskFilterDateScope.next7Days,
      ),
      updatedAt: 0,
    ),
  );
}

int? _parseWallTime(String value) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return hour * 60 + minute;
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String _isoDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
