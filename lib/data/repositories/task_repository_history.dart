// Immutable facts and expiring text have separate lifetimes. A database is
// permanently bound to one dataset by configureSync. Never serialize _history
// context, device consent or delivery cursors together with business events.
part of 'task_repository.dart';

class _HistoryContext {
  Object? scope;
  String operation = '';
  int ordinal = 0;
  int committed = 0;
  String source = 'manual';
  Map<String, DateTime> checkedAt = const {};
  String? undoOf;
  String? restoredFrom;
  bool undoing = false;
  DateTime? issuedAt;
}

/// A single committed change. Missing text is distinct from an empty string.
class TaskActivity {
  TaskActivity(this.data, {this.before, this.after, this.expired = false});
  final Map<String, dynamic> data;
  final String? before;
  final String? after;
  final bool expired;
  String get id => data['eventId'] as String;
  String get operation => data['operationId'] as String;
  String? get taskId => data['taskId'] as String?;
  String? get itemId => data['itemId'] as String?;
  String? get originalDate => data['originalDate'] as String?;
  String? get stepMarker => itemId == null
      ? null
      : sha256
            .convert(utf8.encode(itemId!))
            .toString()
            .substring(0, 6)
            .toUpperCase();
  String get kind => data['kind'] as String;
  String get source => data['source'] as String;
  bool get textEdit => const {'note', 'title', 'itemTitle'}.contains(kind);
  DateTime get committed =>
      DateTime.fromMillisecondsSinceEpoch(data['committedAtUtc'] as int);
  DateTime get occurred =>
      DateTime.fromMillisecondsSinceEpoch(data['occurredAtUtc'] as int);
}

/// Reads the local timeline and attaches command provenance to synchronous writes.
extension TaskHistory on TaskRepository {
  /// Annotate only the existing guarded reverse command. The command keeps
  /// ownership of rollback, including its stale-state exception handling.
  String? get committedActivityOperation =>
      _history.scope != null &&
          identical(_history.scope, _database.lastCommittedScope)
      ? _history.operation
      : null;

  T asHistoryUndo<T>(T Function() action, {String? operation}) {
    final previous = _history.undoing;
    final priorOperation = _history.undoOf;
    _history.undoOf = operation ?? priorOperation;
    _history.undoing = true;
    try {
      return action();
    } finally {
      _history.undoing = previous;
      _history.undoOf = priorOperation;
    }
  }

  /// Keeps nested writes under the outer transaction and restores provenance on errors.
  T withHistoryContext<T>(
    T Function() action, {
    String? source,
    Map<String, DateTime>? checkedAt,
    String? undoOf,
    String? restoredFrom,
    DateTime? issuedAt,
  }) {
    final old = (
      _history.source,
      _history.checkedAt,
      _history.undoOf,
      _history.restoredFrom,
      _history.issuedAt,
    );
    _history.issuedAt = issuedAt ?? old.$5;
    _history.source = source ?? old.$1;
    _history.checkedAt = checkedAt ?? old.$2;
    _history.undoOf = undoOf ?? old.$3;
    _history.restoredFrom = restoredFrom ?? old.$4;
    try {
      return runInTransaction(action);
    } finally {
      _history.source = old.$1;
      _history.checkedAt = old.$2;
      _history.undoOf = old.$3;
      _history.restoredFrom = old.$4;
      _history.issuedAt = old.$5;
    }
  }

  String? _historySetting(String name) =>
      _db.select('SELECT value FROM task_history_settings WHERE name=?', [
            name,
          ]).firstOrNull?['value']
          as String?;

  void _setHistorySetting(String name, String value) => _db.execute(
    'INSERT OR REPLACE INTO task_history_settings(name,value) VALUES(?,?)',
    [name, value],
  );

  /// Zero denotes unlimited retention for explicitly opted-in datasets.
  int get historyRetentionDays =>
      int.tryParse(_historySetting('days') ?? '') ?? 30;

  String _storeText(String scope, String text) {
    final id = sha256
        .convert(utf8.encode(jsonEncode([scope, text])))
        .toString();
    _db.execute(
      'INSERT OR IGNORE INTO task_history_blobs(id,value) VALUES(?,?)',
      [id, text],
    );
    return id;
  }

  void _insertFact(Map<String, dynamic> e) {
    _db.execute(
      '''INSERT INTO task_history_events(
      id,operation_id,ordinal,task_id,original_day,item_id,kind,project_before,
      project_after,committed,occurred,source,body,mutation_id) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',
      [
        e['eventId'],
        e['operationId'],
        e['ordinal'],
        e['taskId'],
        e['originalDate'],
        e['itemId'],
        e['kind'],
        e['projectBefore'],
        e['projectAfter'],
        e['committedAtUtc'],
        e['occurredAtUtc'],
        e['source'],
        jsonEncode(e),
        e['mutationId'],
      ],
    );
    for (final id in (e['parents'] as List? ?? const []).whereType<String>()) {
      _db.execute(
        'INSERT OR IGNORE INTO history_parents(parent,child) VALUES(?,?)',
        [id, e['eventId']],
      );
    }
  }

  void _insertText(
    Map<String, dynamic> e,
    String? before,
    String? after,
    int? expires,
  ) {
    final scope = jsonEncode([
      e['taskId'],
      e['originalDate'],
      e['itemId'],
      e['projectAfter'],
    ]);
    _db.execute(
      '''INSERT INTO task_history_versions(event_id,previous,current,expires)
      VALUES(?,?,?,?)''',
      [
        e['eventId'],
        if (before != null) _storeText(scope, before) else null,
        if (after != null) _storeText(scope, after) else null,
        expires,
      ],
    );
  }

  String _record(
    String kind,
    String mutation, {
    String? taskId,
    String? day,
    String? item,
    String? projectBefore,
    String? projectAfter,
    String? before,
    String? after,
    int? version,
    DateTime? at,
    Object? from,
    Object? to,
    String? cause,
    String? members,
  }) {
    final ctx = _history;
    final scope = _database.transactionScope;
    if (scope == null) throw StateError('History requires a transaction');
    if (!identical(ctx.scope, scope)) {
      ctx.scope = scope;
      // Millisecond ties are common for a command followed by immediate undo.
      // Keep their commit order stable on other devices as well as after paging.
      final position = _db
          .select('SELECT IFNULL(MAX(rowid),0)+1 AS n FROM task_history_events')
          .single['n'];
      ctx.operation = '${position.toString().padLeft(16, '0')}-${_uuid.v4()}';
      ctx.ordinal = 0;
      ctx.committed = _clock().millisecondsSinceEpoch;
    }
    final time =
        at ??
        ctx.issuedAt ??
        DateTime.fromMillisecondsSinceEpoch(ctx.committed);
    final id = _uuid.v4();
    final previous = taskId == null
        ? null
        : _db
              .select(
                '''SELECT e.id FROM task_history_events e
      WHERE task_id=? AND original_day IS ? AND kind!='seriesBaseline'
      AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=e.id)
      AND NOT EXISTS(SELECT 1 FROM history_local_candidates lc WHERE lc.task_id=e.task_id
        AND EXISTS(SELECT 1 FROM history_candidates c WHERE c.source=lc.source AND c.task_id=lc.task_id AND c.event_id=e.id)
        AND NOT EXISTS(SELECT 1 FROM history_candidates c WHERE c.source=lc.source AND c.task_id=lc.task_id AND c.digest=lc.digest AND c.event_id=e.id))
      AND NOT EXISTS(SELECT 1 FROM history_parents p WHERE p.parent=e.id
        AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=p.child))
      ORDER BY e.rowid DESC LIMIT 1''',
                [taskId, day],
              )
              .firstOrNull;
    final generation = day == null || taskId == null
        ? null
        : _baseline(taskId, series: true);
    final itemGeneration = kind == 'itemTitle' && item != null && taskId != null
        ? _itemIdentity(taskId, day, item)
        : null;
    final reverse = !ctx.undoing || taskId == null
        ? null
        : _db
              .select(
                """SELECT operation_id FROM task_history_events
      WHERE task_id=? AND original_day IS ? AND item_id IS ? AND kind=? AND operation_id<>?
      ORDER BY rowid DESC LIMIT 1""",
                [
                  taskId,
                  day,
                  item,
                  switch (kind) {
                    'reopen' => from == 'cancelled' ? 'cancel' : 'complete',
                    'complete' || 'cancel' =>
                      from == 'open'
                          ? 'reopen'
                          : from == 'completed'
                          ? 'complete'
                          : 'cancel',
                    'unskip' => 'skip',
                    _ => kind,
                  },
                  ctx.operation,
                ],
              )
              .firstOrNull?['operation_id'];
    String? observed;
    if (day == null &&
        projectAfter != null &&
        const {
          'create',
          'project',
          'restore',
          'projectComplete',
        }.contains(kind)) {
      observed =
          _db
                  .select(
                    """SELECT id FROM task_history_events WHERE project_after=? AND kind='projectComplete'
        ORDER BY rowid DESC LIMIT 1""",
                    [projectAfter],
                  )
                  .firstOrNull?['id']
              as String?;
    }
    // A move has two scopes. observedComplete refers to the destination,
    // while the departure must be ordered against its own source milestone.
    if (day == null &&
        projectBefore != null &&
        cause == null &&
        (kind == 'trash' ||
            kind == 'project' && projectBefore != projectAfter)) {
      cause =
          _db
                  .select(
                    """SELECT e.id FROM task_history_events e
        WHERE project_after=? AND kind='projectComplete'
        AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=e.id)
        ORDER BY rowid DESC LIMIT 1""",
                    [projectBefore],
                  )
                  .firstOrNull?['id']
              as String?;
    }
    final e = <String, dynamic>{
      'observedComplete': ?observed,
      'schema': 1,
      'eventId': id,
      'operationId': ctx.operation,
      'ordinal': ctx.ordinal++,
      'mutationId': mutation,
      'source': ctx.source,
      'actorRef': 'self',
      'kind': kind,
      'committedAtUtc': ctx.committed,
      'occurredAtUtc': time.millisecondsSinceEpoch,
      'localDay': isoDate(time),
      'offsetMinutes': time.toLocal().timeZoneOffset.inMinutes,
      'taskId': ?taskId,
      'resultVersion': ?version,
      'originalDate': ?day,
      'itemId': ?item,
      'projectBefore': ?projectBefore,
      'projectAfter': ?projectAfter,
      if (from != null || to != null) ...{'from': from, 'to': to},
      if (before != null || after != null) 'text': true,
      'undoOf': ?(ctx.undoOf ?? reverse),
      if (previous != null) 'parents': [previous['id']],
      'seriesGeneration': ?generation,
      'itemGeneration': ?itemGeneration,
      if (ctx.restoredFrom != null) 'restoreFrom': ctx.restoredFrom,
      'cause': ?cause,
      'members': ?members,
    };
    _insertFact(e);
    if (before != null || after != null) {
      final days = historyRetentionDays;
      _insertText(
        e,
        before,
        after,
        days == 0 ? null : ctx.committed + Duration(days: days).inMilliseconds,
      );
    }
    return id;
  }

  /// Returns complete operation groups, newest first. Every scope is applied
  /// before grouping. The cursor is the last group from the preceding page.
  List<TaskActivity> activities({
    String? taskId,
    String? projectId,
    String? originalDate,
    String? eventId,
    String? operation,
    String? source,
    Set<String> kinds = const {},
    DateTime? start,
    DateTime? end,
    TaskActivity? cursor,
    TaskActivity? through,
    int limit = 30,
    bool includeText = false,
  }) {
    final sql = <String>[
      "e.kind!='seriesBaseline'",
      '''((e.task_id IS NULL AND EXISTS(SELECT 1 FROM projects WHERE id=e.project_after))
        OR EXISTS (SELECT 1 FROM tasks t WHERE t.id=e.task_id AND t.purged_at IS NULL))''',
      "NOT EXISTS(SELECT 1 FROM task_history_redactions r WHERE r.kind='task' AND r.target=e.task_id)",
    ];
    final args = <Object?>[];
    void match(String field, Object? value) {
      if (value == null) return;
      sql.add('e.$field=?');
      args.add(value);
    }

    match('task_id', taskId);
    match('original_day', originalDate);
    match('id', eventId);
    match('operation_id', operation);
    match('source', source);
    if (projectId != null) {
      sql.add('(e.project_before=? OR e.project_after=?)');
      args.addAll([projectId, projectId]);
    }
    if (kinds.isNotEmpty) {
      sql.add('e.kind IN (${List.filled(kinds.length, '?').join(',')})');
      args.addAll(kinds);
    }
    if (start != null || end != null) {
      final a = start?.millisecondsSinceEpoch ?? -8640000000000000;
      final b = end?.millisecondsSinceEpoch ?? 8640000000000000;
      sql.add(
        '((e.committed>=? AND e.committed<?) OR (e.occurred>=? AND e.occurred<?))',
      );
      args.addAll([a, b, a, b]);
    }
    if (through != null) {
      sql.add('(e.committed,e.operation_id)<=(?,?)');
      args.addAll([
        through.committed.millisecondsSinceEpoch,
        through.operation,
      ]);
    }
    if (cursor != null) {
      sql.add('(e.committed,e.operation_id)<(?,?)');
      args.addAll([cursor.committed.millisecondsSinceEpoch, cursor.operation]);
    }
    final now = _clock().millisecondsSinceEpoch;
    final joins = includeText
        ? '''LEFT JOIN task_history_versions v ON v.event_id=f.id
        AND (v.expires IS NULL OR v.expires>?)
      LEFT JOIN task_history_blobs b ON b.id=v.previous
      LEFT JOIN task_history_blobs a ON a.id=v.current'''
        : '';
    final rows = _db.select(
      '''WITH filtered AS (SELECT e.* FROM task_history_events e
      WHERE ${sql.join(' AND ')}), groups_page AS (
      SELECT DISTINCT committed, operation_id FROM filtered
      ORDER BY committed DESC,operation_id DESC LIMIT ?)
      SELECT f.body,${includeText ? 'b.value AS old_text,a.value AS new_text,' : ''}
       EXISTS(SELECT 1 FROM history_outcomes WHERE id=f.id) AS superseded,
       (EXISTS(SELECT 1 FROM task_history_redactions WHERE kind IN ('text','expired') AND target=f.id)
        OR EXISTS(SELECT 1 FROM task_history_versions WHERE event_id=f.id AND expires<=?)) AS expired
      FROM filtered f JOIN groups_page g ON g.operation_id=f.operation_id AND g.committed=f.committed
      $joins ORDER BY f.committed DESC,f.operation_id DESC,f.ordinal''',
      [...args, limit.clamp(1, 100), now, if (includeText) now],
    );
    return rows
        .map(
          (r) => TaskActivity(
            _projectHistory(r['body'] as String, r['superseded'] == 1),
            before: includeText ? r['old_text'] as String? : null,
            after: includeText ? r['new_text'] as String? : null,
            expired: r['expired'] == 1,
          ),
        )
        .toList();
  }

  /// Previews the impact without touching any text.
  int historyExpiring(int days) => days == 0
      ? 0
      : _db
                .select(
                  '''SELECT COUNT(*) AS n
     FROM task_history_versions v JOIN task_history_events e ON e.id=v.event_id
     WHERE e.committed<=?''',
                  [
                    _clock()
                        .subtract(Duration(days: days))
                        .millisecondsSinceEpoch,
                  ],
                )
                .single['n']
            as int;

  /// Setting a shorter term only touches surviving references, never revoked data.
  void setHistoryRetention(int days) => _applyRetention(days, null);

  void _applyRetention(int days, Map<String, dynamic>? incoming) {
    if (!const {0, 7, 30, 90}.contains(days)) {
      throw const TaskValidationException('无效的保留期限');
    }
    runInTransaction(() {
      cleanHistory();
      _invalidateHistoryIO();
      _setHistorySetting('days', days.toString());
      final timestamp = _clock().millisecondsSinceEpoch;
      final id = _uuid.v4();
      _setHistorySetting(
        'retention',
        jsonEncode(
          incoming ??
              {
                'schema': 1,
                'eventId': id,
                'operationId': id,
                'mutationId': id,
                'ordinal': 0,
                'kind': 'retention',
                'projectAfter': 'inbox',
                'source': 'manual',
                'actorRef': 'self',
                'committedAtUtc': timestamp,
                'occurredAtUtc': timestamp,
                'to': days,
              },
        ),
      );
      _db.execute(
        '''UPDATE task_history_versions SET expires=CASE WHEN ?=0 THEN NULL
        ELSE (SELECT committed FROM task_history_events WHERE id=event_id)+? END''',
        [days, Duration(days: days).inMilliseconds],
      );
      cleanHistory();
    });
  }

  /// Deletes expired text and orphaned blobs. Metadata survives until final purge.
  void cleanHistory({bool clearText = false, bool afterRestart = false}) =>
      runInTransaction(() {
        final now = _clock().millisecondsSinceEpoch;
        final pending = _db.select(
          'SELECT task_id FROM task_history_pending_purge WHERE deadline<=?',
          [now],
        );
        for (final row in pending) {
          _purgeHistory(row['task_id'] as String);
        }
        _db.execute(
          '''INSERT OR IGNORE INTO task_history_redactions(kind,target)
      SELECT CASE WHEN ?=1 THEN 'text' ELSE 'expired' END,event_id
      FROM task_history_versions WHERE expires<=? OR ?=1''',
          [clearText ? 1 : 0, now, clearText ? 1 : 0],
        );
        if (clearText) {
          _setHistorySetting('explicitClear', _uuid.v4());
          _db.execute(
            """INSERT OR IGNORE INTO task_history_redactions(kind,target)
        SELECT 'text',event_id FROM history_deferred_text""",
          );
          _invalidateHistoryIO();
        }
        _db.execute(
          """DELETE FROM history_deferred_text WHERE expires<=? OR event_id IN
      (SELECT target FROM task_history_redactions WHERE kind IN ('text','expired'))""",
          [now],
        );
        _db.execute(
          """DELETE FROM task_history_versions WHERE event_id IN
      (SELECT target FROM task_history_redactions WHERE kind IN ('text','expired'))""",
        );
        _sweepHistoryBlobs();
      });

  void _sweepHistoryBlobs() => _db.execute(
    '''DELETE FROM task_history_blobs
    WHERE NOT EXISTS(SELECT 1 FROM task_history_versions WHERE previous=task_history_blobs.id)
      AND NOT EXISTS(SELECT 1 FROM task_history_versions WHERE current=task_history_blobs.id)''',
  );

  void _purgeHistory(String taskId) {
    _db.execute(
      """INSERT OR IGNORE INTO task_history_redactions(kind,target)
      SELECT 'text',id FROM task_history_events WHERE task_id=?""",
      [taskId],
    );
    _db.execute('DELETE FROM history_http_boundaries WHERE task_id=?', [
      taskId,
    ]);
    _db.execute('DELETE FROM history_verified_candidates WHERE task_id=?', [
      taskId,
    ]);
    _db.execute('DELETE FROM history_local_candidates WHERE task_id=?', [
      taskId,
    ]);
    _db.execute('DELETE FROM history_outcomes WHERE task_id=?', [taskId]);
    _db.execute('DELETE FROM history_candidates WHERE task_id=?', [taskId]);
    _db.execute(
      'DELETE FROM history_deferred_text WHERE event_id IN (SELECT id FROM task_history_events WHERE task_id=?)',
      [taskId],
    );
    _invalidateHistoryIO();
    _db.execute(
      "INSERT OR IGNORE INTO task_history_redactions(kind,target) VALUES('task',?)",
      [taskId],
    );
    _db.execute('DELETE FROM task_history_events WHERE task_id=?', [taskId]);
    _db.execute('DELETE FROM task_history_pending_purge WHERE task_id=?', [
      taskId,
    ]);
  }
}
