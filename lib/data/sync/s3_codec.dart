// Portable v1 payloads. Local revision caches and HTTP queue metadata must
// never enter a digest. Validate even losing candidates before any database
// write so a future schema or a damaged slot cannot be silently propagated.
import 'dart:convert';
import '../../domain/models/task.dart';
import '../../domain/models/organizer.dart';
import '../../domain/services/local_date.dart';
import '../repositories/task_repository.dart';
import '../backup/backup_service.dart';
import 's3_wire.dart';

typedef Json = Map<String, dynamic>;
typedef KeyId = (String, String);
typedef Clock = Map<String, int>;
typedef Payloads = Map<KeyId, Json>;

Object? _sorted(Object? v) {
  if (v is Map) {
    final keys = v.keys.cast<String>().toList()..sort();
    return {for (final k in keys) k: _sorted(v[k])};
  }
  if (v is List) return v.map(_sorted).toList();
  return v;
}

String canonical(Object? v) => jsonEncode(_sorted(v));
void checkS3(bool ok) {
  if (!ok) throw const S3Error('设备快照格式或摘要异常，请检查同步路径和应用版本');
}

String? _day(DateTime? d) => d == null ? null : isoDate(d);
DateTime? _time(int? v) =>
    v == null ? null : DateTime.fromMillisecondsSinceEpoch(v, isUtc: true);

/// Task labels and occurrence sets have no order. Checklist order is explicit.
Json encodeTask(Task t) => {
  'id': t.id,
  'title': t.title,
  'note': t.note,
  'projectId': t.projectId,
  'categoryId': t.categoryId,
  'parentId': t.parentId,
  'pinned': t.pinned,
  'dueTimeMinutes': t.dueTimeMinutes,
  'endTimeMinutes': t.endTimeMinutes,
  'timezone': t.timezone,
  'sortOrder': t.sortOrder,
  'kanbanColumnId': t.kanbanColumnId,
  'repeatInterval': t.repeatInterval,
  'repeatConfig': t.repeatConfig,
  'url': t.url,
  'dueDate': _day(t.dueDate),
  'endDate': _day(t.endDate),
  'deadlineDate': _day(t.deadlineDate),
  'repeatUntil': _day(t.repeatUntil),
  'createdAt': t.createdAt.millisecondsSinceEpoch,
  'updatedAt': t.updatedAt.millisecondsSinceEpoch,
  'completedAt': t.completedAt?.millisecondsSinceEpoch,
  'deletedAt': t.deletedAt?.millisecondsSinceEpoch,
  'purgedAt': t.purgedAt?.millisecondsSinceEpoch,
  'priority': t.priority.wireValue,
  'repeatKind': t.repeatKind.wireValue,
  'status': t.status.wireValue,
  'labels': t.labels.toList()..sort(),
  'completedOccurrences': t.completedOccurrences.toList()..sort(),
  'checklistItems':
      [
        for (final i in t.checklistItems)
          {
            'id': i.id,
            'title': i.title,
            'completed': i.completed,
            'sortOrder': i.sortOrder,
          },
      ]..sort((a, b) {
        final n = (a['sortOrder'] as int).compareTo(b['sortOrder'] as int);
        return n != 0 ? n : (a['id'] as String).compareTo(b['id'] as String);
      }),
  if (!t.scheduleReminderEnabled) 'scheduleReminderEnabled': false,
  'reminders':
      [
        for (final r in t.reminders)
          {'id': r.id, 'minuteOfDay': r.minuteOfDay, 'anchor': r.anchor},
      ]..sort((a, b) {
        final n = (a['minuteOfDay'] as int).compareTo(b['minuteOfDay'] as int);
        if (n != 0) return n;
        final m = (a['anchor'] as String).compareTo(b['anchor'] as String);
        return m != 0 ? m : (a['id'] as String).compareTo(b['id'] as String);
      }),
};

Task decodeTask(Json p, {int version = 1}) => Task(
  version: version,
  id: p['id'],
  title: p['title'],
  note: p['note'],
  projectId: p['projectId'],
  categoryId: p['categoryId'],
  parentId: p['parentId'],
  pinned: p['pinned'],
  dueTimeMinutes: p['dueTimeMinutes'],
  endTimeMinutes: p['endTimeMinutes'],
  timezone: p['timezone'],
  sortOrder: p['sortOrder'],
  kanbanColumnId: p['kanbanColumnId'],
  repeatInterval: p['repeatInterval'],
  repeatConfig: p['repeatConfig'],
  url: p['url'],
  dueDate: parseIsoDate(p['dueDate']),
  endDate: parseIsoDate(p['endDate']),
  deadlineDate: parseIsoDate(p['deadlineDate']),
  repeatUntil: parseIsoDate(p['repeatUntil']),
  createdAt: _time(p['createdAt'])!,
  updatedAt: _time(p['updatedAt'])!,
  completedAt: _time(p['completedAt']),
  deletedAt: _time(p['deletedAt']),
  purgedAt: _time(p['purgedAt']),
  priority: TaskPriority.fromWire(p['priority']),
  status: TaskStatus.fromWire(p['status']),
  repeatKind: TaskRepeatKind.fromWire(p['repeatKind']),
  completedOccurrences: Set<String>.from(p['completedOccurrences']),
  labels: List<String>.from(p['labels']),
  checklistItems: [
    for (final i in p['checklistItems'])
      TaskChecklistItem(
        id: i['id'],
        title: i['title'],
        completed: i['completed'],
        sortOrder: i['sortOrder'],
      ),
  ],
  scheduleReminderEnabled: p['scheduleReminderEnabled'] as bool? ?? true,
  reminders: [
    for (final i in p['reminders'])
      TaskReminder(
        id: i['id'],
        minuteOfDay: i['minuteOfDay'],
        anchor: i['anchor'],
      ),
  ],
);

/// Permanent deletion never needs the original title, notes or relations.
/// A deterministic, valid local placeholder can cross the existing merge API.
Json deltaTerminal(Json p) {
  final instant = _time(p['purgedAt'])!;
  return encodeTask(
    Task(
      id: p['id'],
      title: '已清除',
      createdAt: instant,
      updatedAt: instant,
      deletedAt: _time(p['deletedAt']) ?? instant,
      purgedAt: instant,
    ),
  );
}

/// Decode legacy backups without invoking additive import or writing extras.
Payloads snapshotRows(
  TaskRepository repo, {
  BackupDecodeResult? legacy,
  bool delta = false,
}) {
  final m = legacy?.metadata;
  final result = <KeyId, Json>{};
  void add(String kind, Json p) {
    final k = (kind, p['id'] as String);
    checkS3(!result.containsKey(k));
    result[k] = p;
  }

  for (final t in legacy?.tasks ?? repo.listAllForBackup()) {
    if (t.hasUnsupportedRule) throw const S3Error('重复规则暂不支持，请先修正或升级');
    final row = encodeTask(t);
    add('task', delta && t.purged ? deltaTerminal(row) : row);
  }
  for (final c in m?.categories ?? repo.listCategories(includeDeleted: true)) {
    add('category', {
      'id': c.id,
      'name': c.name,
      'color': c.color,
      'icon': c.icon,
      'sortOrder': c.sortOrder,
      'updatedAt': c.updatedAt,
      'deletedAt': c.deletedAt,
    });
  }
  for (final p in m?.projects ?? repo.listProjects(includeArchived: true)) {
    add('project', {
      'id': p.id,
      'name': p.name,
      'color': p.color,
      'icon': p.icon,
      'sortOrder': p.sortOrder,
      'folderId': p.folderId,
      'archived': p.archived,
      'updatedAt': p.updatedAt,
    });
  }
  if (legacy == null) {
    for (final r in repo.ledger.db.select(
      'SELECT id,deleted_at FROM project_folders WHERE deleted_at IS NOT NULL',
    )) {
      add('projectFolder', {
        'id': r['id'],
        'deleted': true,
        'deletedAt': r['deleted_at'],
      });
    }
  }
  for (final f in m?.folders ?? repo.listProjectFolders()) {
    add('projectFolder', {
      'id': f.id,
      'name': f.name,
      'icon': f.icon,
      'parentId': f.parentId,
      'sortOrder': f.sortOrder,
      'collapsed': f.collapsed,
      'updatedAt': f.updatedAt,
    });
  }
  for (final f in m?.filters ?? repo.listSavedFilters(includeDeleted: true)) {
    add('taskFilter', {
      'id': f.id,
      'name': f.name,
      'criteria': f.criteria.toJson(),
      'updatedAt': f.updatedAt,
      'deleted': f.deleted,
    });
  }
  if (legacy != null) {
    for (final t in m!.tags) {
      add('tag', {
        'id': t.id,
        'name': t.name,
        'color': t.color,
        'projectId': t.projectId,
        'updatedAt': 0,
        'deleted': t.deleted,
      });
    }
    for (final d in legacy.organizer) {
      if (TaskRepository.organizerKinds.contains(d.kind)) {
        add(d.kind, {
          'id': d.id,
          'data': d.data,
          'updatedAt': d.updatedAt,
          'deleted': d.data['deleted'] == true,
        });
      }
    }
  } else {
    for (final kind in TaskRepository.organizerStoredKinds) {
      for (final d in repo.listOrganizerDocuments(kind, includeDeleted: true)) {
        final data = d.data;
        add(kind, {
          'id': d.id,
          if (kind == 'tag') ...{
            'projectId': data['projectId'],
            'color': data['color'] ?? '#4D6EF5',
            'name': data['name'],
          } else
            'data': data,
          'updatedAt': d.updatedAt.millisecondsSinceEpoch,
          'deleted': d.deleted || data['deleted'] == true,
        });
      }
    }
  }
  return result;
}

void validatePayload(KeyId k, Json p) {
  checkS3(k.$2.isNotEmpty && p['id'] == k.$2);
  if (k.$1 == 'task') {
    final t = decodeTask(p);
    checkS3(
      !t.hasUnsupportedRule &&
          t.title.trim().isNotEmpty &&
          t.repeatInterval > 0 &&
          t.reminders.every(
            (r) => r.minuteOfDay >= 0 && r.minuteOfDay < 1440,
          ) &&
          t.completedOccurrences.every((s) => _day(parseIsoDate(s)) == s) &&
          canonical(encodeTask(t)) == canonical(p),
    );
    return;
  }
  final fields = switch (k.$1) {
    'category' => 'name color icon sortOrder updatedAt deletedAt',
    'project' => 'name color icon sortOrder archived folderId updatedAt',
    'projectFolder' =>
      p['deleted'] == true
          ? 'deleted deletedAt'
          : 'name icon parentId sortOrder collapsed updatedAt',
    'tag' => 'name color projectId updatedAt deleted',
    'taskFilter' => 'name criteria updatedAt deleted',
    'dayPlan' || 'listTemplate' || 'boardColumns' => 'data updatedAt deleted',
    _ => throw const S3Error('设备包含未知数据类型，请先升级应用'),
  };
  final names = fields.split(' ');
  checkS3(p.length == names.length + 1 && names.every(p.containsKey));
  for (final name in names) {
    final value = p[name];
    checkS3(switch (name) {
      'updatedAt' || 'sortOrder' => value is int,
      'deletedAt' => value is int || k.$1 == 'category' && value == null,
      'deleted' || 'archived' || 'collapsed' => value is bool,
      'data' => value is Json,
      'criteria' =>
        value is Json &&
            canonical(TaskFilterCriteria.fromJson(value).toJson()) ==
                canonical(value),
      'name' => value is String && value.trim().isNotEmpty,
      _ => value is String,
    });
  }
}

Clock joined(Iterable<Clock> clocks) {
  final result = <String, int>{};
  for (final c in clocks) {
    for (final e in c.entries) {
      if (e.value > (result[e.key] ?? 0)) result[e.key] = e.value;
    }
  }
  return result;
}

Clock increment(Clock c, String writer) => {...c, writer: (c[writer] ?? 0) + 1};
bool dominates(Clock a, Clock b) =>
    b.entries.every((e) => (a[e.key] ?? 0) >= e.value) &&
    a.entries.any((e) => e.value > (b[e.key] ?? 0));

/// Versions are compared by causal order, never by wall-clock timestamps.
class S3Entity {
  S3Entity(this.key, this.payload, this.vector)
    : digest = s3Hash(canonical(payload));
  final KeyId key;
  final Json payload;
  final Clock vector;
  final String digest;
  bool get deleted =>
      payload['deleted'] == true ||
      payload['deletedAt'] != null ||
      payload['purgedAt'] != null;
  String get title => payload['title'] ?? payload['name'] ?? key.$2;
  Json toJson() => {
    'kind': key.$1,
    'id': key.$2,
    'vector': vector,
    'digest': digest,
    'payload': payload,
  };
  factory S3Entity.parse(Json j) {
    final e = S3Entity(
      (j['kind'] as String, j['id'] as String),
      j['payload'],
      Map<String, int>.from(j['vector']),
    );
    checkS3(
      j.length == 5 &&
          e.vector.isNotEmpty &&
          e.vector.length <= 512 &&
          e.vector.entries.every(
            (v) =>
                (s3Uuid.hasMatch(v.key) || v.key == 'legacy') &&
                v.value > 0 &&
                v.value < 9007199254740991,
          ) &&
          e.digest == j['digest'],
    );
    validatePayload(e.key, e.payload);
    return e;
  }
}
