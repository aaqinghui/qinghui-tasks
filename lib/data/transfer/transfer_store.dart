// Transactional, additive file import. External row identifiers only address
// other rows in the same plan. Every persisted task uses the normal repository
// transaction and durable outbox. Preview and undo guard the active dataset.
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';
import '../../domain/models/task.dart';
import '../../domain/transfer/task_csv.dart';
import '../../domain/transfer/ics_codec.dart';
import '../database/qh_database.dart';
import '../database/sync_ledger.dart';
import '../repositories/task_repository.dart';
import '../sync/s3_codec.dart';

String _digest(String input) => sha256.convert(utf8.encode(input)).toString();
String _signature(Task task) {
  final data = encodeTask(task)..remove('updatedAt');
  return _digest(canonical(data));
}

/// Idempotent operation receipt, with no source path or secret.
class ImportReceipt {
  const ImportReceipt(
    this.id,
    this.kind,
    this.count,
    this.created,
    this.undone,
    this.skipped,
    this.invalid,
    this.converted,
  );
  factory ImportReceipt.read(Row row) => ImportReceipt(
    row['id'],
    row['kind'],
    row['added'],
    DateTime.fromMillisecondsSinceEpoch(row['created']),
    row['undone'] == 1,
    row['skipped'],
    row['invalid'],
    row['converted'],
  );
  final String id, kind;
  final int count, skipped, invalid, converted;
  final DateTime created;
  final bool undone;
}

/// Tied to a single dataset and a validated preview. Replays reuse the receipt.
class ImportPlan {
  ImportPlan(
    this.data,
    this.lease,
    this.revision,
    this.digest,
    this.duplicates,
    this.matched,
  );
  final CsvPreview data;
  final SyncLease lease;
  final int revision;
  final String digest;
  final Set<String> duplicates;
  final Map<String, Task> matched;
  final String id = const Uuid().v4();

  /// Count only rows that will be committed. A child may opt back into
  /// alarms even if the series itself has no scheduled or explicit alarms.
  int alarmCount({
    bool convert = false,
    bool keepDuplicates = false,
    bool mute = false,
  }) {
    if (mute) return 0;
    bool enabled(Task t) {
      if (t.isOpen &&
          (t.reminders.isNotEmpty || t.scheduleReminderEnabled && !t.allDay)) {
        return true;
      }
      final states = t.repeatConfig['instances'];
      if (states is! Map) return false;
      for (final state in states.values.whereType<Map>()) {
        if (state['deleted'] == true ||
            state['completed'] == true ||
            state['kanbanStatus'] == 'abandoned') {
          continue;
        }
        if (t.completed && state['completed'] != false) continue;
        final reminders = state['reminderTimes'] ?? t.reminders;
        if (reminders is List && reminders.isNotEmpty) return true;
        final clock = state['time'] ?? state['dueTime'] ?? t.dueTimeMinutes;
        final end = state['endTime'] ?? t.endTimeMinutes;
        if ((state['scheduleReminderEnabled'] ?? t.scheduleReminderEnabled) ==
                true &&
            (clock != null && clock != '' || end != null && end != '')) {
          return true;
        }
      }
      return false;
    }

    return selected(
      convert: convert,
      keepDuplicates: keepDuplicates,
    ).where((row) => enabled(row.task)).length;
  }

  List<TransferRow> selected({
    bool convert = false,
    bool keepDuplicates = false,
  }) => [
    for (final row in data.rows)
      if ((convert || row.warnings.isEmpty) &&
          !matched.containsKey(row.task.id) &&
          (keepDuplicates || !duplicates.contains(row.task.id)))
        row,
  ];
}

/// The source ID never doubles as an HTTP subscription key.
class CalendarFile {
  const CalendarFile(
    this.id,
    this.name,
    this.content,
    this.color,
    this.visibility,
    this.version,
  );
  factory CalendarFile.read(Row row) => CalendarFile(
    row['id'],
    row['name'],
    row['content'],
    row['color'],
    row['visibility'],
    row['version'],
  );
  final String id, name, content, color, visibility;
  final int version;
  String get code => id.replaceAll('-', '').substring(0, 10).toUpperCase();
}

typedef CalendarComparison = ({
  CalendarFile? matched,
  int same,
  int changed,
  int added,
  int absent,
  bool uncertain,
});

typedef UndoSummary = ({
  int removed,
  int edited,
  int referenced,
  int conflicts,
  int missing,
  int pending,
});

extension UndoDescription on UndoSummary {
  String explain({bool preview = false}) => [
    '${preview ? "可撤销" : "本机已撤销"} $removed 项',
    if (edited > 0) '已修改 $edited 项',
    if (referenced > 0) '仍被引用 $referenced 项',
    if (conflicts > 0) '冲突 $conflicts 项',
    if (missing > 0) '已移除 $missing 项',
    if (pending > 0) '待同步核对 $pending 项',
  ].join(' · ');
}

/// A single repository owns the business writes and the SQLite connection.
class TransferStore {
  Map<String, ({String name, String color, String visibility})>
  get deviceChoices => {
    for (final row in _sql.select(
      'SELECT * FROM device_calendar_choices WHERE dataset=?',
      [_dataset],
    ))
      row['source'] as String: (
        name: row['name'] as String,
        color: row['color'] as String,
        visibility: row['visibility'] as String,
      ),
  };
  void setDevices(
    Map<String, ({String name, String color, String visibility})> sources,
  ) => db.transaction(() {
    _sql.execute('DELETE FROM device_calendar_choices WHERE dataset=?', [
      _dataset,
    ]);
    for (final entry in sources.entries) {
      final value = entry.value;
      _sql.execute(
        'INSERT INTO device_calendar_choices(dataset,source,name,color,visibility) VALUES(?,?,?,?,?)',
        [_dataset, entry.key, value.name, value.color, value.visibility],
      );
    }
  });

  TransferStore(this.db) : tasks = TaskRepository(db);
  final QhDatabase db;
  final TaskRepository tasks;
  Database get _sql => db.raw;
  String get _dataset => tasks.ledger.lease.dataset;
  int get _cutoff =>
      DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
  static const _uuid = Uuid();

  List<ImportReceipt> get history => _sql
      .select(
        'SELECT * FROM transfer_batches WHERE dataset=? AND created>=? ORDER BY created DESC',
        [_dataset, _cutoff],
      )
      .map(ImportReceipt.read)
      .toList();
  List<CalendarFile> get files => _sql
      .select(
        'SELECT * FROM file_calendars WHERE dataset=? AND deleted=0 ORDER BY name,id',
        [_dataset],
      )
      .map(CalendarFile.read)
      .toList();

  List<Task> members(String batch) {
    final keys = _sql
        .select(
          'SELECT entity FROM transfer_members m JOIN transfer_batches b ON m.batch=b.id WHERE b.dataset=? AND b.id=?',
          [_dataset, batch],
        )
        .map((r) => r['entity'])
        .toSet();
    return tasks
        .listAllForBackup()
        .where((t) => keys.contains(t.id) && !t.purged)
        .toList();
  }

  ImportReceipt? _receipt(String id) {
    final r = _sql.select(
      'SELECT * FROM transfer_batches WHERE dataset=? AND id=?',
      [_dataset, id],
    ).firstOrNull;
    return r == null ? null : ImportReceipt.read(r);
  }

  ImportReceipt _record(
    String id,
    String kind,
    String digest,
    int count, {
    int skipped = 0,
    int invalid = 0,
    int converted = 0,
  }) {
    _sql.execute('DELETE FROM transfer_batches WHERE dataset=? AND created<?', [
      _dataset,
      _cutoff,
    ]);
    _sql.execute(
      'INSERT INTO transfer_batches(dataset,id,kind,created,digest,added,skipped,invalid,converted) VALUES(?,?,?,?,?,?,?,?,?)',
      [
        _dataset,
        id,
        kind,
        DateTime.now().millisecondsSinceEpoch,
        digest,
        count,
        skipped,
        invalid,
        converted,
      ],
    );
    return _receipt(id)!;
  }

  ImportPlan preview(CsvPreview data, String text) {
    final digest = _digest(text);
    final priorRows = _sql
        .select(
          '''SELECT original,entity FROM transfer_members m JOIN transfer_batches b ON b.id=m.batch
      WHERE b.dataset=? AND b.digest=? AND b.undone=0 AND b.created>=?''',
          [_dataset, digest, _cutoff],
        )
        .toList();
    final active = {for (final t in tasks.listActive()) t.id: t};
    final previous = {
      for (final r in priorRows)
        if (active.containsKey(r['entity']))
          r['original']: active[r['entity']]!,
    };
    final matched = {
      for (final r in data.rows)
        if (previous[_digest(r.task.id)] case final Task task) r.task.id: task,
    };
    final projects = {
      for (final p in tasks.listProjects(includeArchived: true)) p.id: p.name,
    };
    String compare(Task t, String name) => _digest(
      jsonEncode([
        name,
        t.title,
        t.note,
        t.dueDate?.toIso8601String(),
        t.dueTimeMinutes,
        t.timezone,
        t.status.name,
        t.repeatKind.name,
      ]),
    );
    final existing = {
      for (final t in active.values) compare(t, projects[t.projectId] ?? ''),
    };
    return ImportPlan(data, tasks.ledger.lease, tasks.ledger.revision, digest, {
      for (final row in data.rows)
        if (matched.containsKey(row.task.id) ||
            existing.contains(compare(row.task, row.project)))
          row.task.id,
    }, matched);
  }

  /// Topological order lets the HTTP queue see parent creates before children.
  ImportReceipt commit(
    ImportPlan plan, {
    bool convert = false,
    bool keepDuplicates = false,
    bool mute = false,
    String? projectId,
  }) => db.transaction(() {
    if (tasks.ledger.lease != plan.lease) {
      throw const FormatException('同步目标已变化，请重新预览');
    }
    final replay = _receipt(plan.id);
    if (replay != null) return replay;
    if (tasks.ledger.revision != plan.revision) {
      throw const FormatException('数据已更新，请重新预览');
    }
    final input = plan.selected(
      convert: convert,
      keepDuplicates: keepDuplicates,
    );
    if (input.isEmpty) throw const FormatException('没有可导入的任务');
    final source = {for (final r in input) r.task.id: r};
    final ids = {
      for (final e in plan.matched.entries) e.key: e.value.id,
      for (final k in source.keys) k: _uuid.v4(),
    };
    final sorted = <TransferRow>[], seen = <String>{}, chain = <String>{};
    void visit(String key) {
      if (seen.contains(key) || plan.matched.containsKey(key)) return;
      if (!chain.add(key) || chain.length > 128) {
        throw const FormatException('父子关系循环或过深');
      }
      final r = source[key];
      if (r == null) throw const FormatException('缺少父任务，请检查跳过或未选中的记录');
      if (r.task.parentId != null) visit(r.task.parentId!);
      sorted.add(r);
      seen.add(key);
      chain.remove(key);
    }

    for (final key in source.keys) {
      visit(key);
    }
    final existing = tasks.listProjects(includeArchived: true);
    if (projectId != null &&
        !existing.any((e) => e.id == projectId && !e.archived)) {
      throw const FormatException('目标清单不可用');
    }
    final names = existing.map((e) => e.name.toLowerCase()).toSet();
    final projects = <String, String>{},
        folders = <String, String>{},
        labels = <String>{};
    final folderNames = tasks
        .listProjectFolders()
        .map((f) => f.name.toLowerCase())
        .toSet();
    String unique(String name, Set<String> used) {
      var result = name;
      for (var n = 2; !used.add(result.toLowerCase()); n++) {
        result = '$name ($n)';
      }
      if (result.trim().isEmpty || result.runes.length > 120) {
        throw const FormatException('清单或文件夹名称无效');
      }
      return result;
    }

    final cats = {for (final c in tasks.listCategories()) c.name: c.id};
    final catIds = cats.values.toSet();
    String category(String name) {
      if (name.isEmpty) return 'life';
      if (catIds.contains(name)) return name;
      return cats.putIfAbsent(name, () => tasks.createCategory(name: name).id);
    }

    String dest(String key, String name, List<String> path) {
      if (projectId != null) return projectId;
      return projects.putIfAbsent(key, () {
        var parent = '';
        for (final part in path) {
          final parentId = parent;
          parent = folders.putIfAbsent(
            jsonEncode([parentId, part]),
            () => tasks
                .saveProjectFolder(
                  name: unique(part, folderNames),
                  parentId: parentId,
                )
                .id,
          );
        }
        return tasks
            .createProject(
              name: unique(name.isEmpty ? '导入的任务' : name, names),
              folderId: parent,
            )
            .id;
      });
    }

    if (projectId == null) {
      for (final r in plan.data.rows) {
        final prior = plan.matched[r.task.id];
        if (prior != null &&
            existing.any((p) => p.id == prior.projectId && !p.archived)) {
          projects.putIfAbsent(r.task.projectId, () => prior.projectId);
        }
      }
    }
    for (final r in sorted) {
      dest(r.task.projectId, r.project, r.folder);
    }
    for (final tag in tasks.listTags()) {
      labels.add('${tag.projectId}/${tag.name.toLowerCase()}');
    }
    final converted = <Task>[];
    final originals = <String, String>{};
    for (final r in sorted) {
      final t = r.task, pid = projects[t.projectId] ?? projectId!;
      final payload = encodeTask(t);
      payload['id'] = ids[t.id];
      payload['projectId'] = pid;
      payload['parentId'] = ids[t.parentId];
      payload['categoryId'] = category(r.category);
      for (final label in t.labels) {
        if (labels.add('$pid/${label.toLowerCase()}')) {
          tasks.saveTag(projectId: pid, name: label);
        }
      }
      for (final row in [
        ...payload['checklistItems'],
        ...payload['reminders'],
      ]) {
        row['id'] = _uuid.v4();
      }
      if (mute) {
        payload['scheduleReminderEnabled'] = false;
        payload['reminders'] = [];
      }
      final config = jsonDecode(jsonEncode(t.repeatConfig)) as Map;
      final instances = config['instances'];
      if (instances is Map) {
        for (final state in instances.values.cast<Map>()) {
          final target = state['projectId'];
          if (target is String && target.isNotEmpty) {
            final key = state.remove('projectKey') as String?;
            final path =
                (state.remove('projectFolderPath') as List?)?.cast<String>() ??
                const <String>[];
            final matching = sorted
                .where((r) => r.project == target)
                .map((r) => r.task.projectId)
                .toSet();
            if (key == null && matching.length > 1) {
              throw const FormatException('单次清单名称不唯一，缺少清单编号');
            }
            state['projectId'] = dest(
              key ?? matching.firstOrNull ?? 'extra:$target',
              target,
              path,
            );
          }
          if (state['categoryId'] is String) {
            state['categoryId'] = category(state['categoryId']);
          }
          if (mute) {
            state.remove('scheduleReminderEnabled');
            state['reminderTimes'] = <String>[];
          }
          final tagProject = state['projectId'] as String? ?? pid;
          final names = (state.remove('tagIds') ?? state['tagNames']) as List?;
          if (names != null) {
            state['tagNames'] = names.cast<String>().toList();
            for (final name in names.cast<String>()) {
              if (labels.add('$tagProject/${name.toLowerCase()}')) {
                tasks.saveTag(projectId: tagProject, name: name);
              }
            }
          }
          if (state['checklistItems'] case final List items) {
            for (final c in items) {
              c['id'] = _uuid.v4();
            }
          }
        }
      }
      payload['repeatConfig'] = config;
      final normalized = decodeTask(payload);
      originals[normalized.id] = _digest(t.id);
      converted.add(normalized);
    }
    final result = tasks.importTasks(converted);
    if (result.imported != converted.length) {
      throw const FormatException('任务数量已变化，请重试');
    }
    final receipt = _record(
      plan.id,
      plan.data.dida ? '滴答清单' : 'CSV',
      plan.digest,
      result.imported,
      skipped: plan.data.rows.length - result.imported,
      invalid: plan.data.issues.length,
      converted: input.where((r) => r.warnings.isNotEmpty).length,
    );
    for (final t in tasks.listActive().where(
      (t) => originals.containsKey(t.id),
    )) {
      _sql.execute(
        'INSERT INTO transfer_members(batch,entity,original,signature) VALUES(?,?,?,?)',
        [plan.id, t.id, originals[t.id], _signature(t)],
      );
    }
    return receipt;
  });

  /// Only locally imported calendars have a reliable source index.
  CalendarComparison compareCalendar(FileCalendar file) {
    final current = file.matchSlots(_dataset);
    CalendarFile? best;
    var same = 0, changed = 0, absent = 0;
    bool uncertain = false;
    for (final candidate in files) {
      final keys = _sql.select(
        'SELECT slot,digest FROM calendar_match_keys WHERE dataset=? AND calendar=?',
        [_dataset, candidate.id],
      );
      if (keys.isEmpty) {
        uncertain = true;
        continue;
      }
      int equal = 0, modified = 0;
      for (final row in keys) {
        final digest = current[row['slot']];
        if (digest == null) continue;
        if (row['digest'] == digest) {
          equal++;
        } else {
          modified++;
        }
      }
      if (equal + modified > same + changed ||
          (equal + modified == same + changed && equal > same)) {
        best = candidate;
        same = equal;
        changed = modified;
        absent = keys.length - equal - modified;
      }
    }
    return (
      matched: best,
      same: same,
      changed: changed,
      added: current.length - same - changed,
      absent: absent,
      uncertain: uncertain && best == null,
    );
  }

  ImportReceipt addFile(
    FileCalendar file,
    String name,
    String operation, {
    bool separate = false,
  }) => db.transaction(() {
    final replay = _receipt(operation);
    if (replay != null) return replay;
    final digest = _digest(
      file.content.replaceAll(RegExp(r'^DTSTAMP:.*$', multiLine: true), ''),
    );
    if (!separate) {
      final old = _sql.select(
        'SELECT * FROM transfer_batches WHERE dataset=? AND digest=? AND kind=? AND undone=0',
        [_dataset, digest, 'ICS'],
      ).firstOrNull;
      if (old != null && files.any((f) => f.id == old['id'])) {
        return ImportReceipt.read(old);
      }
      final diff = compareCalendar(file);
      if (diff.matched != null || diff.uncertain) {
        throw const FormatException('日历可能重叠，请确认另存为新日历');
      }
    }
    if (name.trim().isEmpty || name.runes.length > 120) {
      throw const FormatException('请输入日历名称');
    }
    _sql.execute(
      '''INSERT INTO file_calendars(dataset,id,name,content,color,visibility,version)
      VALUES(?,?,?,?,?,?,1)''',
      [_dataset, operation, name.trim(), file.content, '#5574D6', 'calendar'],
    );
    for (final e in file.matchSlots(_dataset).entries) {
      _sql.execute(
        'INSERT INTO calendar_match_keys(dataset,calendar,slot,digest) VALUES(?,?,?,?)',
        [_dataset, operation, e.key, e.value],
      );
    }
    return _record(
      operation,
      'ICS',
      digest,
      file.count,
      invalid: file.issues.length,
    );
  });

  void changeFile(
    CalendarFile file, {
    String? name,
    String? color,
    String? visibility,
    bool remove = false,
  }) => db.transaction(() {
    _sql.execute(
      '''UPDATE file_calendars SET name=?,color=?,visibility=?,content=?,deleted=?,version=version+1
      WHERE dataset=? AND id=? AND version=? AND deleted=0''',
      [
        name ?? file.name,
        color ?? file.color,
        visibility ?? file.visibility,
        remove ? '' : file.content,
        remove ? 1 : 0,
        _dataset,
        file.id,
        file.version,
      ],
    );
    if (_sql.updatedRows != 1) throw const FormatException('日历已变更，请重新打开');
  });

  /// Preview and commit use the same relation closure. Never equate local
  /// removal with delivery on a second device.
  UndoSummary undoSummary(String batch) {
    final r = _receipt(batch);
    final saved = _sql.select(
      'SELECT * FROM transfer_undo_result WHERE batch=?',
      [batch],
    ).firstOrNull;
    if (r != null && saved != null) {
      final flags = _sql.select(
        '''SELECT COALESCE(o.state,'pending') AS state FROM transfer_undo u LEFT JOIN sync_outbox o ON o.mutation_id=u.request
        WHERE u.batch=? AND u.confirmed=0 AND (u.channel!='http' OR o.state!='done') ''',
        [batch],
      );
      final network = tasks.ledger.lease.channel.isNotEmpty;
      return (
        removed: saved['removed'] as int,
        edited: saved['edited'] as int,
        referenced: saved['referenced'] as int,
        conflicts:
            (saved['conflicts'] as int) +
            flags.where((e) => e['state'] == 'conflict').length,
        missing: saved['missing'] as int,
        pending: network
            ? flags.where((e) => e['state'] == 'pending').length
            : 0,
      );
    }
    return _undoPlan(batch).summary;
  }

  ({Map<String, Task> live, Set<String> remove, UndoSummary summary}) _undoPlan(
    String batch,
  ) {
    final r = _receipt(batch);
    final remove = <String>{};
    final live = <String, Task>{};
    int missing = 0, edited = 0, conflicts = 0, referenced = 0;
    if (r != null && !r.undone && r.created.millisecondsSinceEpoch >= _cutoff) {
      if (r.kind == 'ICS') {
        final file = files.where((f) => f.id == batch).firstOrNull;
        if (file == null) {
          missing++;
        } else if (file.version == 1) {
          remove.add(batch);
        } else {
          edited++;
        }
      } else {
        live.addEntries(tasks.listActive().map((t) => MapEntry(t.id, t)));
        final protected = tasks.listConflicts().map((e) => e.entityId).toSet();
        for (final m in _sql.select(
          'SELECT entity,signature FROM transfer_members WHERE batch=?',
          [batch],
        )) {
          final key = m['entity'] as String;
          final t = live[key];
          if (t == null) {
            missing++;
          } else if (protected.contains(key)) {
            conflicts++;
          } else if (m['signature'] != _signature(t)) {
            edited++;
          } else {
            remove.add(key);
          }
        }
        for (final key in live.keys.where((id) => !remove.contains(id))) {
          var parent = live[key]?.parentId;
          while (parent != null && remove.remove(parent)) {
            referenced++;
            parent = live[parent]?.parentId;
          }
        }
      }
    }
    return (
      live: live,
      remove: remove,
      summary: (
        removed: remove.length,
        edited: edited,
        referenced: referenced,
        conflicts: conflicts,
        missing: missing,
        pending: tasks.ledger.lease.channel.isEmpty ? 0 : remove.length,
      ),
    );
  }

  int undo(String batch, {UndoSummary? expected}) => db.transaction(() {
    final r = _receipt(batch);
    if (r == null || r.undone || r.created.millisecondsSinceEpoch < _cutoff) {
      return 0;
    }
    final plan = _undoPlan(batch);
    final summary = plan.summary;
    if (expected != null && expected != summary) {
      throw const FormatException('任务已变化，请重新确认撤销范围');
    }
    final remove = plan.remove, live = plan.live;
    var count = 0;
    if (r.kind == 'ICS') {
      if (remove.isNotEmpty) {
        changeFile(files.singleWhere((f) => f.id == batch), remove: true);
        count++;
      }
    } else {
      final removed = <String>{};
      final children = <String, List<String>>{};
      for (final t in live.values) {
        if (t.parentId != null) (children[t.parentId!] ??= []).add(t.id);
      }
      void drop(String id, String group) {
        if (!removed.add(id)) return;
        for (final child in children[id] ?? const <String>[]) {
          if (remove.contains(child)) drop(child, group);
        }
        tasks.moveToTrash(id);
        // The original create may still be pending. Keep its immutable
        // request and mark only this newly-enqueued delete as a group.
        final write = _sql.select(
          "SELECT mutation_id,payload FROM sync_outbox WHERE entity_id=? AND operation='delete' AND state='pending' ORDER BY rowid DESC LIMIT 1",
          [id],
        ).single;
        final payload = jsonDecode(write['payload'] as String) as Map;
        payload['importUndo'] = group;
        _sql.execute(
          "INSERT INTO transfer_undo(request,group_id,batch,entity,parent,original_version,channel,target,confirmed) VALUES(?,?,?,?,?,?,?,?,?)",
          [
            write['mutation_id'],
            group,
            batch,
            id,
            live[id]!.parentId,
            live[id]!.version,
            tasks.ledger.lease.channel,
            tasks.ledger.lease.source,
            tasks.ledger.lease.channel.isEmpty ? 1 : 0,
          ],
        );
        _sql.execute('UPDATE sync_outbox SET payload=? WHERE mutation_id=?', [
          jsonEncode(payload),
          write['mutation_id'],
        ]);
        count++;
      }

      for (final id in remove) {
        if (!remove.contains(live[id]?.parentId)) drop(id, _uuid.v4());
      }
    }
    _sql.execute(
      'INSERT OR REPLACE INTO transfer_undo_result(batch,removed,edited,referenced,conflicts,missing) VALUES(?,?,?,?,?,?)',
      [
        batch,
        count,
        summary.edited,
        summary.referenced,
        summary.conflicts,
        summary.missing,
      ],
    );
    _sql.execute(
      'UPDATE transfer_batches SET undone=1 WHERE id=? AND dataset=?',
      [batch, _dataset],
    );
    return count;
  });
}
