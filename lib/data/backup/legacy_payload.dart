// Read-only adapters for the final native Android v21 and HarmonyOS v15 stores.
// Project only user records into the existing personal backup contract.
// Auth, sync baselines, raw conflict envelopes and assistant state never cross.
import 'dart:convert';
import 'package:sqlite3/sqlite3.dart';
import 'backup_service.dart';

typedef _Json = Map<String, dynamic>;

/// Raised on an ambiguous conversion. Never interpolate personal row data.
class LegacyDataError implements Exception {
  const LegacyDataError(this.message);
  final String message;
}

void _require(bool condition) {
  if (!condition) throw const LegacyDataError('旧版数据有缺失或不兼容的记录。');
}

int? _time(Object? value) => value is int && value > 0 ? value : null;

List<dynamic> _array(Object? raw) {
  if (raw == '') return const [];
  return jsonDecode(raw as String) as List;
}

void _checkTime(Object? time) {
  if (time == '') return;
  final fields = (time as String).split(':');
  _require(
    fields.length >= 2 &&
        int.parse(fields[0]) >= 0 &&
        int.parse(fields[0]) < 24 &&
        int.parse(fields[1]) >= 0 &&
        int.parse(fields[1]) < 60,
  );
}

/// Translate only the released native schemas, never infer one from its number.
class LegacyPayload {
  LegacyPayload(this.db);
  final Database db;
  late final bool harmony = db.userVersion == 15;
  late final String _prefix = harmony ? '' : 'metadata_';

  List<Row> _rows(String table) {
    final rows = db.select('SELECT * FROM $table');
    if (harmony || !rows.columnNames.contains('sort_index')) return rows;
    return rows.toList()..sort(
      (a, b) => (a['sort_index'] as int).compareTo(b['sort_index'] as int),
    );
  }

  _Json _task(Row row) {
    final day = harmony ? 'schedule' : 'due';
    final steps = row[harmony ? 'checklist_json' : 'checklist_items_json'];
    final reminders = row[harmony ? 'reminders_json' : 'reminder_times_json'];
    final created = row['created_at'];
    final conflicts = harmony
        ? ['conflict_json', 'restore_json']
        : ['conflict_remote_json', 'http_conflict_remote_json'];
    if (conflicts.any((field) => row[field] != '') ||
        (!harmony &&
            [
              'conflict_remote_deleted',
              'http_conflict_remote_deleted',
              'restore_pending',
            ].any((k) => row[k] == 1))) {
      throw const LegacyDataError('旧版有未处理的同步冲突或待恢复记录，暂未合并。');
    }
    // The personal codec otherwise treats a deleted row without a timestamp
    // as active. Never resurrect a tombstone when its date is unknowable.
    final deleted = row['deleted'] == 1;
    final purgedAt = _time(row['purged_at']);
    final deletedAt =
        _time(row['deleted_at']) ??
        purgedAt ??
        (deleted ? _time(row['updated_at']) : null);
    _require(deleted == (deletedAt != null));
    final repeat = row['repeat_json'] as String;
    final rule = repeat.isEmpty ? null : jsonDecode(repeat) as _Json?;
    // The native scheduler required explicit enablement. A remembered
    // frequency on a disabled task must never schedule new occurrences.
    final enabled = rule?['enabled'];
    _require(enabled == null || enabled is bool);
    final tags = [
      for (final value in _array(row['tag_ids_json']))
        value is Map ? value['id'] : value,
    ];
    final clocks = [
      for (final value in _array(reminders))
        value is Map ? value['time'] : value,
    ];
    final column = row['kanban_status'] as String;
    final prefix = "${row['project_id']}__";
    final checklist = _array(steps);
    _require(
      tags.length <= 32 &&
          tags.every((e) => e is String && e.trim().isNotEmpty),
    );
    _require(
      checklist.length <= 200 &&
          checklist.every(
            (e) =>
                e is Map &&
                ((e['title'] ?? e['text']) as String).trim().isNotEmpty,
          ),
    );
    _checkTime(row['${day}_time']);
    _checkTime(row['end_time']);
    for (final time in clocks) {
      _checkTime(time);
      _require(time != '');
    }
    _require(
      created is int || created is String && DateTime.tryParse(created) != null,
    );
    return {
      'id': row['id'],
      'title': row['title'],
      'note': row['note'],
      'projectId': row['project_id'],
      'categoryId': row['category_id'],
      'parentId': row['parent_id'],
      'tagIdsJson': jsonEncode(tags),
      'checklistItemsJson': steps,
      'reminderTimesJson': jsonEncode(clocks),
      'dueDate': row['${day}_date'],
      'dueTime': row['${day}_time'],
      'endDate': row['end_date'],
      'endTime': row['end_time'],
      'deadlineDate': row['deadline_date'],
      'timezone': row['timezone'],
      'url': row['url'],
      'priority': row['priority'],
      'pinned': row['pinned'] == 1,
      'kanbanStatus': harmony && column.startsWith(prefix)
          ? column.substring(prefix.length)
          : column,
      'sortOrder': row['sort_order'],
      'repeatJson': enabled == true ? repeat : '',
      'completed': row['completed'] == 1,
      'completedAt': _time(row['completed_at']),
      'deleted': deleted,
      'deletedAt': deletedAt,
      'purgedAt': purgedAt,
      'createdAt': created is int
          ? DateTime.fromMillisecondsSinceEpoch(
              created,
              isUtc: true,
            ).toIso8601String()
          : created,
      'updatedAt': row['updated_at'],
    };
  }

  /// Build a v1 payload from a closed, integrity-checked SQLite snapshot.
  String encode() {
    if (db.userVersion != 15 && db.userVersion != 21) {
      throw const LegacyDataError('此旧版数据库格式暂不支持自动迁移。');
    }
    final projects = <String, _Json>{};
    for (final p in _rows('${_prefix}projects')) {
      projects[p['id'] as String] = {
        'id': p['id'],
        'name': p['name'],
        'folderId': p['folder_id'],
        'color': p['color'],
        'modifiedAt': p[harmony ? 'updated_at' : 'modified_at'],
        'archived': p['archived'] == 1,
        'sort': p['sort'],
        'tags': <_Json>[],
      };
    }
    final tags = <String, _Json>{};
    for (final t in _rows(harmony ? 'tags' : 'metadata_project_tags')) {
      final id = t[harmony ? 'id' : 'tag_id'] as String;
      _require(!tags.containsKey(id));
      tags[id] = {
        'id': id,
        'projectId': t['project_id'],
        'name': t['name'],
        'color': t['color'],
      };
    }
    final docs = <_Json>[];
    final boards = <String>{};
    // Android materializes the visible collection by overlaying organizer
    // edits at read time. Its metadata tables alone can be stale even offline.
    var nextSort =
        projects.values
            .where((p) => p['id'] != 'inbox')
            .fold<int>(
              0,
              (max, p) => (p['sort'] as int) > max ? p['sort'] as int : max,
            ) +
        10;
    final edits = harmony
        ? _rows('organizer_entities')
        : db.select('SELECT * FROM organizer ORDER BY edited_at,id');
    for (final row in edits) {
      final kind = row['kind'];
      final id = row['id'] as String;
      if (!harmony && row['hidden'] == 1 && kind != 'project') {
        if (kind == 'tag') tags.remove(id);
        continue;
      }
      if (row[harmony ? 'remote_json' : 'conflict'] != '') {
        throw const LegacyDataError('旧版清单有未处理的同步冲突。');
      }
      final data =
          jsonDecode(row[harmony ? 'data_json' : 'data'] as String) as _Json;
      final color = (data['color'] as String?)?.trim() ?? '';
      if (kind == 'project') {
        if (!harmony && id != 'inbox') {
          final project = projects.putIfAbsent(
            id,
            () => {
              'id': id,
              'folderId': '',
              'color': '#5479D4',
              'sort': nextSort,
              'archived': false,
              'tags': <_Json>[],
            },
          );
          project['name'] = data['name'];
          if (color.isNotEmpty) project['color'] = color;
          if (data['archived'] is bool) project['archived'] = data['archived'];
          project['modifiedAt'] = row['edited_at'];
          nextSort++;
        }
        continue;
      }
      if (kind == 'tag') {
        if (!harmony || data['deleted'] == true || !tags.containsKey(id)) {
          tags[id] = {
            'id': id,
            'projectId': data['projectId'],
            'name': data['name'],
            'color': color.isEmpty ? '#5479D4' : color,
            'deleted': data['deleted'] == true,
          };
        }
        continue;
      }
      if (kind == 'projectFolder') continue;
      _require(
        const ['boardColumns', 'dayPlan', 'listTemplate'].contains(kind),
      );
      if (kind == 'boardColumns') boards.add(id);
      docs.add({
        'kind': kind,
        'id': id,
        'data': data,
        'updatedAt': row[harmony ? 'modified_at' : 'edited_at'],
      });
    }
    for (final tag in tags.values) {
      final project = projects[tag['projectId']];
      if (project == null && tag['deleted'] == true) continue;
      _require(project != null && (tag['name'] as String).trim().isNotEmpty);
      (project!['tags'] as List).add(tag);
    }
    if (!harmony) {
      final columns = <String, List<_Json>>{};
      for (final c in db.select(
        'SELECT * FROM metadata_kanban_statuses ORDER BY sort,id',
      )) {
        final id = c['project_id'] as String;
        if (boards.contains(id)) continue;
        (columns[id] ??= []).add({
          'id': c['id'],
          'name': c['name'],
          'sort': c['sort'],
          'color': c['color'],
          'icon': c['icon'],
          'isFixed': c['is_fixed'] == 1,
        });
      }
      for (final id in projects.keys) {
        final values = columns[id] ?? columns[''];
        if (!boards.contains(id) && values != null) {
          docs.add({
            'kind': 'boardColumns',
            'id': id,
            'data': {'columns': values},
          });
        }
      }
    }
    if (db.select('SELECT COUNT(*) FROM tasks').single.values.first as int >
        BackupService.maxTasks) {
      throw const LegacyDataError('旧版任务超过十万条，需要分批处理。');
    }
    final tasks = [
      for (final row in db.select('SELECT * FROM tasks ORDER BY id'))
        _task(row),
    ];
    // Native deletion can leave a live child pointing at a trashed parent.
    // Match the editable standalone child produced by the backup importer.
    // A wholly missing parent is different: it may signal an incomplete copy.
    final deletedIds = {
      for (final task in tasks)
        if (task['deleted'] == true) task['id'],
    };
    for (final task in tasks) {
      if (deletedIds.contains(task['parentId'])) task['parentId'] = null;
    }
    final folders = [
      for (final f in _rows('${_prefix}project_folders'))
        {
          'id': f['id'],
          'name': f['name'],
          'parentId': f['parent_id'],
          'sort': f['sort'],
          'icon': f['icon'],
          'collapsed': f['collapsed'] == 1,
        },
    ];
    final folderIds = {for (final f in folders) f['id']};
    for (final p in projects.values) {
      if (!folderIds.contains(p['folderId'])) p['folderId'] = '';
    }
    final categories = [
      for (final c in _rows('${_prefix}categories'))
        {
          'id': c['id'],
          'name': c['name'],
          'color': c['color'],
          'icon': c['icon'],
          if (!harmony && c.keys.contains('sort_index'))
            'sortOrder': c['sort_index'],
          'updatedAt': c['updated_at'],
          'deletedAt': _time(c['deleted_at']),
        },
    ];
    final filters = [
      for (final f in _rows(
        harmony ? 'task_filters' : 'metadata_saved_filters',
      ))
        {
          'id': f['id'],
          'name': f['name'],
          'criteria': jsonDecode(f['criteria_json'] as String) as _Json,
          'updatedAt': f['updated_at'],
          'version': f['version'],
          'deleted': f['deleted'] == 1,
        },
    ];
    for (final rows in [projects.values, categories, folders, filters]) {
      for (final row in rows) {
        _require(
          (row['id'] as String).isNotEmpty &&
              (row['name'] as String).trim().isNotEmpty,
        );
      }
    }
    final text = jsonEncode({
      'format': BackupService.format,
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'tasks': tasks,
      'categories': categories,
      'projects': projects.values.toList(),
      'projectFolders': folders,
      'taskFilters': filters,
      'organizer': docs,
    });
    if (utf8.encode(text).length > BackupService.maxBytes) {
      throw const LegacyDataError('转换后的个人备份超过 25 MiB，暂时不能一次导入。');
    }
    return text;
  }
}
