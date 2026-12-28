// Explicit, human-readable columns form the portable task CSV contract.
// References are local to a file, never update commands against the database.
// Unsupported metadata is reported before a transfer can be committed.
import 'dart:convert';
import 'package:timezone/timezone.dart' as tzlib;
import '../models/task.dart';
import '../services/local_date.dart';
import '../services/system_timezone.dart';
import 'csv_table.dart';

/// One validated input row, before local IDs and project mappings are assigned.
class TransferRow {
  const TransferRow(
    this.line,
    this.task,
    this.project,
    this.folder,
    this.category,
    this.warnings,
  );
  final int line;
  final Task task;
  final String project, category;
  final List<String> folder, warnings;
}

/// Issues never contain original titles or descriptions.
class CsvPreview {
  const CsvPreview(this.rows, this.issues, this.headers, this.dida);
  final List<TransferRow> rows;
  final List<String> issues, headers;
  final bool dida;
}

/// CSV adapters use a shared parser and field vocabulary.
abstract final class TaskCsv {
  static const columns = [
    'schema',
    'id',
    'parent_id',
    'project_key',
    'project',
    'folder_path',
    'category',
    'sort_order',
    'title',
    'note',
    'url',
    'labels',
    'priority',
    'pinned',
    'status',
    'start_date',
    'start_time',
    'end_date',
    'end_time',
    'deadline',
    'timezone',
    'created_at',
    'updated_at',
    'completed_at',
    'deleted_at',
    'checklist',
    'reminders',
    'schedule_reminder_enabled',
    'repeat_kind',
    'repeat_interval',
    'repeat_until',
    'repeat_config',
    'completed_occurrences',
    'escaped_fields',
  ];
  static const _format = 'qinghui.csv.v1';
  static const aliases = {
    '编号': 'id',
    'taskid': 'id',
    'task_id': 'id',
    'parentid': 'parent_id',
    '父任务编号': 'parent_id',
    '任务': 'title',
    '任务标题': 'title',
    '任务名称': 'title',
    '标题': 'title',
    'name': 'title',
    'subject': 'title',
    '清单': 'project',
    '清单名称': 'project',
    'list name': 'project',
    'list': 'project',
    '项目': 'project',
    '文件夹': 'folder_path',
    'folder name': 'folder_path',
    '分类': 'category',
    '优先级': 'priority',
    '状态': 'status',
    '描述': 'note',
    '备注': 'note',
    'content': 'note',
    'description': 'note',
    '标签': 'labels',
    'tags': 'labels',
    '日期': 'start_date',
    '开始日期': 'start_date',
    'start date': 'start_date',
    'due date': 'end_date',
    '开始时间': 'start_time',
    '结束时间': 'end_time',
    '结束日期': 'end_date',
    '截止日期': 'deadline',
    '创建时间': 'created_at',
    'created time': 'created_at',
    '完成时间': 'completed_at',
    'completed time': 'completed_at',
    'order': 'sort_order',
    '时区': 'timezone',
    '重复': 'repeat',
    '提醒': 'reminder',
    '链接': 'url',
  };

  static String encode(
    Iterable<Task> tasks, {
    Map<String, String> projectNames = const {},
    Map<String, List<String>> folders = const {},
    Map<String, String> categories = const {},
    Map<String, String> tagNames = const {},
  }) {
    final list = tasks.toList();
    final out = StringBuffer('\ufeff')..writeln('${csvLine(columns)}\r');
    final keys = <String, String>{}, projects = <String, String>{};
    String key(Task t) => '${t.id}/${t.occurrenceDate ?? ""}';
    for (final t in list) {
      keys[key(t)] = 't${keys.length + 1}';
      projects.putIfAbsent(t.projectId, () => 'p${projects.length + 1}');
    }
    String day(DateTime? d) => d == null ? '' : isoDate(d);
    String clock(int? n) => n == null ? '' : formatWallTime(n);
    String stamp(DateTime? d) => d == null || d.millisecondsSinceEpoch == 0
        ? ''
        : d.toUtc().toIso8601String();
    for (final t in list) {
      if (t.purged) continue;
      final rule = Map<String, dynamic>.from(t.repeatConfig);
      String label(String key) => tagNames[key] ?? key;
      if (rule['instances'] case final Map instances) {
        rule['instances'] = {
          for (final item in instances.entries)
            item.key: <String, dynamic>{
              if (item.value['tagIds'] case final List ids)
                'tagNames': [
                  for (final key in ids.whereType<String>()) label(key),
                ],
              if (item.value['projectId'] case final String project) ...{
                'projectKey': projects.putIfAbsent(
                  project,
                  () => 'p${projects.length + 1}',
                ),
                'projectFolderPath': folders[project] ?? const <String>[],
              },
              if (const [
                'abandoned',
                'completed',
                '',
              ].contains(item.value['kanbanStatus']))
                'kanbanStatus': item.value['kanbanStatus'],
              for (final e in (item.value as Map).entries)
                if ({
                  'title',
                  'note',
                  'url',
                  'priority',
                  'time',
                  'dueTime',
                  'date',
                  'endDate',
                  'endTime',
                  'deadlineDate',
                  'completed',
                  'deleted',
                  'reminderTimes',
                  'scheduleReminderEnabled',
                  if (!item.value.containsKey('tagIds')) 'tagNames',
                  'checklistItems',
                  'projectId',
                  'categoryId',
                }.contains(e.key))
                  e.key as String: e.key == 'projectId'
                      ? projectNames[e.value] ?? e.value
                      : e.key == 'categoryId'
                      ? categories[e.value] ?? e.value
                      : e.value,
            },
        };
      }
      final row = <String, String>{
        'schema': _format,
        'id': keys[key(t)]!,
        'parent_id': keys['${t.parentId}/'] ?? '',
        'project_key': projects[t.projectId]!,
        'project': projectNames[t.projectId] ?? t.projectId,
        'folder_path': jsonEncode(folders[t.projectId] ?? []),
        'category': categories[t.categoryId] ?? t.categoryId,
        'sort_order': '${t.sortOrder}',
        'title': t.title,
        'note': t.note,
        'url': t.url,
        'labels': jsonEncode(t.labels.map(label).toList()),
        'priority': t.priority.wireValue,
        'pinned': '${t.pinned}',
        'status': t.status.wireValue,
        'start_date': day(t.dueDate),
        'start_time': clock(t.dueTimeMinutes),
        'end_date': day(t.endDate),
        'end_time': clock(t.endTimeMinutes),
        'deadline': day(t.deadlineDate),
        'timezone': t.timezone,
        'created_at': stamp(t.createdAt),
        'updated_at': stamp(t.updatedAt),
        'completed_at': stamp(t.completedAt),
        'deleted_at': stamp(t.deletedAt),
        'checklist': jsonEncode([
          for (final i in t.checklistItems)
            {
              'title': i.title,
              'completed': i.completed,
              'sortOrder': i.sortOrder,
            },
        ]),
        'reminders': jsonEncode([
          for (final i in t.reminders)
            {'minuteOfDay': i.minuteOfDay, 'anchor': i.anchor},
        ]),
        'schedule_reminder_enabled': '${t.scheduleReminderEnabled}',
        'repeat_kind': t.repeatKind.wireValue,
        'repeat_interval': '${t.repeatInterval}',
        'repeat_until': day(t.repeatUntil),
        'repeat_config': jsonEncode(rule),
        'completed_occurrences': jsonEncode(
          t.completedOccurrences.toList()..sort(),
        ),
      };
      final escaped = [
        for (final e in row.entries)
          if (needsGuard(e.value)) e.key,
      ];
      for (final name in escaped) {
        row[name] = "'${row[name]}";
      }
      row['escaped_fields'] = jsonEncode(escaped);
      out.write('${csvLine(columns.map((c) => row[c] ?? ""))}\r\n');
    }
    return out.toString();
  }

  static String column(String raw) {
    final name = raw.trim().toLowerCase();
    return aliases[name] ?? name;
  }

  /// A product name in the picker alone cannot select numeric conventions.
  static bool isDidaHeader(List<String> headers) {
    final fields = headers.map((v) => v.trim().toLowerCase()).toSet();
    return fields.containsAll(const {
      'title',
      'list name',
      'is all day',
      'priority',
      'status',
      'start date',
      'timezone',
    });
  }

  static CsvPreview parse(
    String input, {
    bool dida = false,
    Map<String, String> mapping = const {},
    String? zone,
  }) {
    final all = readCsv(input);
    if (all.isEmpty) throw const FormatException('文件为空');
    final header =
        int.tryParse(mapping['@header'] ?? '') ??
        all
            .take(20)
            .toList()
            .indexWhere(
              (r) => r.cells.any((k) => (mapping[k] ?? column(k)) == 'title'),
            );
    if (header < 0 || header >= all.length) {
      throw const FormatException('未识别标题，请指定标题列');
    }
    final original = all[header].cells;
    final names = [
      for (final (i, k) in original.indexed)
        mapping['#$i'] ?? mapping[k] ?? column(k),
    ];
    if (!names.contains('title')) throw const FormatException('请选择标题列');
    final recognized = names.where(
      (n) => columns.contains(n) || n == 'repeat' || n == 'reminder',
    );
    if (recognized.toSet().length != recognized.length) {
      throw const FormatException('列名重复，请重新指定映射');
    }
    final unknownVersion = all
        .take(header)
        .any(
          (row) => row.cells.any(
            (v) => RegExp(r'version|版本', caseSensitive: false).hasMatch(v),
          ),
        );
    final tick =
        isDidaHeader(original) &&
        !unknownVersion &&
        mapping['@priority'] == null;
    final issues = <String>[], rows = <TransferRow>[];
    final keys = <String, String>{};
    final seen = <String>{};
    if (all.length - header - 1 > 100000) {
      throw const FormatException('CSV 记录超过十万条');
    }
    for (final raw in all.skip(header + 1)) {
      try {
        if (raw.cells.length > names.length) {
          throw const FormatException('列数超过表头');
        }
        final data = {
          for (var i = 0; i < raw.cells.length; i++) names[i]: raw.cells[i],
        };
        if (data['schema'] == _format && data.containsKey('escaped_fields')) {
          for (final k in _list(data['escaped_fields'] ?? '')) {
            final v = data[k] ?? '';
            if (v.startsWith("'") && needsGuard(v.substring(1))) {
              data[k as String] = v.substring(1);
            }
          }
        }
        final item = _task(data, raw.line, tick, zone, mapping);
        if (!seen.add(item.task.id)) throw const FormatException('文件内编号重复');
        rows.add(item);
      } on FormatException catch (e) {
        issues.add(
          '第 ${raw.line} 行 · ${e.source == null ? e.message : "字段格式错误"}',
        );
      } on Object {
        issues.add('第 ${raw.line} 行 · 字段类型不符合要求');
      }
    }
    for (final r in rows) {
      final signature = jsonEncode([r.folder, r.project]);
      if (keys.putIfAbsent(r.task.projectId, () => signature) != signature) {
        throw FormatException('第 ${r.line} 行清单编号对应多个名称或文件夹，请检查 project_key');
      }
    }
    return CsvPreview(rows, issues, original, tick);
  }

  static List _list(String raw) =>
      raw.trim().isEmpty ? [] : jsonDecode(raw) as List;
  static TransferRow _task(
    Map<String, String> m,
    int line,
    bool dida,
    String? zone,
    Map<String, String> options,
  ) {
    String f(String k) => (m[k] ?? '').trim();
    final warnings = <String>[];
    final title = f('title');
    if (title.isEmpty || title.runes.length > 500) {
      throw const FormatException('标题为空或超过 500 个字符');
    }
    final id = f('id').isEmpty ? 'row-$line' : f('id');
    final manual = options['@zone']?.trim() ?? '';
    final tz = manual.isNotEmpty
        ? manual
        : f('timezone').isEmpty
        ? (zone ?? systemTimezoneId())
        : f('timezone');
    if (tz != 'UTC' && !isValidTimezoneId(tz)) {
      throw const FormatException('时区未识别');
    }
    bool flag(String name, {bool fallback = false}) =>
        switch (f(name).toLowerCase()) {
          '' => fallback,
          'true' || '1' || '是' || 'y' => true,
          'false' || '0' || '否' || 'n' => false,
          _ => throw const FormatException('开关值无效'),
        };
    DateTime? date(String v) {
      if (v.isEmpty) return null;
      final parts = RegExp(
        r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})$',
      ).firstMatch(v);
      if (parts != null) {
        final order = options['@date'];
        if (order != 'dmy' && order != 'mdy') {
          throw const FormatException('请在列映射中指定日月顺序');
        }
        final m = parts[order == 'dmy' ? 2 : 1]!.padLeft(2, '0'),
            d = parts[order == 'dmy' ? 1 : 2]!.padLeft(2, '0');
        v = '${parts[3]}-$m-$d';
      }
      return parseIsoDate(v.replaceAll('/', '-')) ??
          (throw const FormatException('日期无效，请检查年月日'));
    }

    int? minute(String v) {
      if (v.isEmpty) return null;
      final match = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(v);
      if (match == null) throw const FormatException('时间应为 HH:mm');
      return int.parse(match[1]!) * 60 + int.parse(match[2]!);
    }

    DateTime? timestamp(String v) {
      if (v.isEmpty) return null;
      final s = v.replaceFirstMapped(RegExp(r' ([+-]\d{4})$'), (m) => m[1]!);
      if (!RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(s)) {
        throw const FormatException('时间戳缺少时区');
      }
      date(s.substring(0, 10));
      return DateTime.parse(s).toUtc();
    }

    (DateTime?, int?) schedule(String kind) {
      final v = f('${kind}_date');
      if (v.length > 10) {
        final instant = timestamp(v)!;
        final local = tzlib.TZDateTime.from(
          instant,
          tz == 'UTC' ? tzlib.UTC : tzlib.getLocation(tz),
        );
        return (
          DateTime(local.year, local.month, local.day),
          flag('is all day') ? null : local.hour * 60 + local.minute,
        );
      }
      return (date(v), minute(f('${kind}_time')));
    }

    var (start, time) = schedule('start');
    var (end, endTime) = schedule('end');
    if (dida && start == null && end != null) {
      start = end;
      time = endTime;
      end = null;
      endTime = null;
    }
    if ((time != null && start == null) ||
        (endTime != null && end == null && start == null)) {
      throw const FormatException('有时间但缺少日期');
    }
    if (start != null &&
        ((end ?? start).isBefore(start) ||
            ((end ?? start) == start &&
                endTime != null &&
                time != null &&
                endTime < time))) {
      throw const FormatException('结束早于开始');
    }
    final status = switch (f('status').toLowerCase()) {
      '' || 'open' || '未完成' || '0' => TaskStatus.open,
      'completed' || '已完成' || '2' => TaskStatus.completed,
      'cancelled' || '已取消' || '-1' => TaskStatus.cancelled,
      _ => throw const FormatException('未知任务状态'),
    };
    final priority = switch (f('priority').toLowerCase()) {
      '' || 'none' || '无' || '0' => TaskPriority.none,
      'low' || '低' => TaskPriority.low,
      'medium' || '中' => TaskPriority.medium,
      'high' || '高' => TaskPriority.high,
      '1' when options['@priority'] == 'highFirst' => TaskPriority.high,
      '1' when options['@priority'] == 'lowFirst' => TaskPriority.low,
      '2' when const {'highFirst', 'lowFirst'}.contains(options['@priority']) =>
        TaskPriority.medium,
      '3' when options['@priority'] == 'highFirst' => TaskPriority.low,
      '3' when options['@priority'] == 'lowFirst' => TaskPriority.high,
      '1' when dida || options['@priority'] == 'dida' => TaskPriority.low,
      '3' when dida || options['@priority'] == 'dida' => TaskPriority.medium,
      '5' when dida || options['@priority'] == 'dida' => TaskPriority.high,
      _ => throw const FormatException('无法判断优先级'),
    };

    final rawKind = f('repeat_kind');
    final kind = TaskRepeatKind.fromWire(rawKind);
    if (rawKind.isNotEmpty && rawKind != kind.wireValue) {
      throw const FormatException('无法识别重复规则');
    }
    final config = f('repeat_config').isEmpty
        ? <String, dynamic>{}
        : jsonDecode(f('repeat_config')) as Map<String, dynamic>;
    if (!TaskRepeatKind.validRuleShape(config)) {
      throw const FormatException('重复规则无效');
    }
    if (kind != TaskRepeatKind.none && start == null) {
      throw const FormatException('重复任务缺少起始日');
    }
    final interval = int.tryParse(
      f('repeat_interval').isEmpty ? '1' : f('repeat_interval'),
    );
    if (interval == null || interval < 1) throw const FormatException('重复间隔无效');
    final completedDays = _list(
      f('completed_occurrences'),
    ).cast<String>().toSet();
    if (config['instances'] case final Map instances) {
      for (final e in instances.entries) {
        final item = e.value as Map;
        date(e.key as String);
        if (item['completed'] == true) completedDays.add(e.key as String);
        if (item.remove('completedTime') != null ||
            item.remove('completedAt') != null) {
          warnings.add('仅保留单次完成状态与原发生日，省略完成时刻');
          item.remove('completedAt');
        }
      }
    }
    for (final day in completedDays) {
      date(day);
      if (config['instances']?[day]?['completed'] == false) {
        throw const FormatException('单次重开与已完成日期冲突');
      }
    }
    if (f('repeat').isNotEmpty && f('repeat').toLowerCase() != 'none') {
      warnings.add('来源重复规则将省略');
    }
    if (f('reminder').isNotEmpty) warnings.add('来源提醒无法转换');
    if (f('deleted_at').isNotEmpty) warnings.add('已删除记录将恢复为活动任务');
    if (f('is check list').toLowerCase() == 'true' ||
        f('is check list') == 'Y') {
      warnings.add('检查项将保留为正文');
    }
    if (f('column name').isNotEmpty) warnings.add('看板列将省略');
    final labels = f('labels').startsWith('[')
        ? _list(f('labels')).cast<String>()
        : f('labels')
              .split(RegExp(r'[,，;]'))
              .map((l) => l.trim())
              .where((l) => l.isNotEmpty)
              .toList();
    final folder = f('folder_path');
    final folders = folder.startsWith('[')
        ? _list(folder).cast<String>()
        : <String>[if (folder.isNotEmpty) folder];
    if (folders.length > 32) throw const FormatException('文件夹层级过深');
    if (labels.length > 32 || labels.any((v) => v.trim().isEmpty)) {
      throw const FormatException('标签为空或超过 32 个');
    }
    final reminders = <TaskReminder>[];
    for (final r in _list(f('reminders'))) {
      final value = r['minuteOfDay'] as int;
      if (value < 0 || value >= 1440 || reminders.length >= 32) {
        throw const FormatException('提醒时间或数量无效');
      }
      reminders.add(
        TaskReminder(
          id: 'r${reminders.length}',
          minuteOfDay: value,
          anchor: r['anchor'] as String? ?? 'scheduled',
        ),
      );
    }
    final checks = <TaskChecklistItem>[];
    for (final c in _list(f('checklist'))) {
      if (checks.length >= 200) throw const FormatException('检查项超过 200 个');
      final name = c['title'] as String;
      if (name.trim().isEmpty) throw const FormatException('检查项为空');
      checks.add(
        TaskChecklistItem(
          id: 'c${checks.length}',
          title: name,
          completed: c['completed'] as bool? ?? false,
          sortOrder: c['sortOrder'] as int? ?? checks.length,
        ),
      );
    }
    final created =
        timestamp(f('created_at')) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final task = Task(
      id: id,
      title: title,
      note: m['note'] ?? '',
      url: f('url'),
      projectId: f('project_key').isEmpty
          ? jsonEncode([dida ? 'dida' : 'csv', folders, f('project')])
          : f('project_key'),
      parentId: f('parent_id').isEmpty ? null : f('parent_id'),
      createdAt: created,
      updatedAt: timestamp(f('updated_at')) ?? created,
      completedAt: status == TaskStatus.completed
          ? timestamp(f('completed_at'))
          : null,
      status: status,
      priority: priority,
      pinned: flag('pinned'),
      sortOrder: int.tryParse(f('sort_order')) ?? line,
      labels: labels,
      checklistItems: checks,
      scheduleReminderEnabled: flag('schedule_reminder_enabled'),
      reminders: reminders,
      dueDate: start,
      dueTimeMinutes: time,
      endDate: end,
      endTimeMinutes: endTime,
      deadlineDate: date(f('deadline')),
      timezone: tz,
      repeatKind: kind,
      repeatInterval: interval,
      repeatUntil: date(f('repeat_until')),
      repeatConfig: config,
      completedOccurrences: completedDays,
    );
    return TransferRow(
      line,
      task,
      f('project'),
      folders,
      f('category'),
      warnings,
    );
  }
}
