// Portable event data is independent of outbox retries and receipt details.
// Deletions dominate replay. Backups may only attach to newly inserted tasks.
// The caller owns transport authentication and validates its workspace fence.
part of 'task_repository.dart';

/// Transfer operations never invoke the local command recorder.
extension HistoryTransfer on TaskRepository {
  void _noteRemoteEntity(String kind, String id) {
    _db.execute(
      'INSERT OR IGNORE INTO history_remote_entities(kind,id) VALUES(?,?)',
      [kind, id],
    );
  }

  /// Keep purge mutations durable but private until the existing undo expires.
  Set<String> get heldPurges => _db
      .select(
        'SELECT task_id FROM task_history_pending_purge WHERE deadline>?',
        [_clock().millisecondsSinceEpoch],
      )
      .map((r) => r['task_id'] as String)
      .toSet();

  /// Hide the entire entity until its final soft or permanent deletion is known.
  List<Map<String, Object?>> deliverableMutations() {
    final held = heldPurges;
    return pendingMutations()
        .where((r) => !held.contains(r['entity_id']))
        .toList();
  }

  /// Envelopes are attached only after this round's server capability check.
  List<Map<String, Object?>> attachHistory(
    List<Map<String, Object?>> pending,
  ) => [
    for (final row in pending)
      {
        ...row,
        'history': [
          for (final e in _db.select(
            'SELECT body FROM task_history_events WHERE mutation_id=? AND task_id=? ORDER BY ordinal',
            [row['mutation_id'], row['entity_id']],
          ))
            jsonDecode(e['body'] as String),
        ],
      },
  ];

  int historyCursor(String target, bool text) =>
      int.tryParse(
        _historySetting('cursor:${_targetKey(target)}:$text') ?? '',
      ) ??
      0;

  /// Keep receipts per destination. A new target cannot acknowledge another one.
  Set<String> historyDelivered(String target) => _db
      .select('SELECT object_id FROM task_history_delivery WHERE target=?', [
        _targetKey(target),
      ])
      .map((r) => r['object_id'] as String)
      .toSet();

  void acknowledgeHistory(
    String target,
    Iterable<String> keys,
  ) => runInTransaction(() {
    final scope = _targetKey(target);
    for (final key in keys) {
      _db.execute(
        "INSERT OR IGNORE INTO task_history_delivery(target,object_id,state) VALUES(?,?,'done')",
        [scope, key],
      );
    }
  });

  /// Filter delivery receipts and entity ownership before reading any blobs.
  /// Page by immutable row IDs. A suspended generator can hold only one page.
  Iterable<Map<String, dynamic>> pendingHistory(
    String target,
    String kind,
  ) sync* {
    final key = _targetKey(target);
    if (kind == 'redactions') {
      for (final r in _db.select(
        """SELECT kind,target FROM task_history_redactions r
        WHERE r.kind IN ('task','text') AND NOT EXISTS(
          SELECT 1 FROM task_history_delivery d WHERE d.target=? AND d.object_id='clear:'||r.kind||':'||r.target)""",
        [key],
      )) {
        yield {'kind': r['kind'], 'target': r['target']};
      }
      return;
    }
    final text = kind == 'texts';
    if (!text && historyPolicyAllowed(target)) {
      final policy = _historySetting('retention');
      if (policy != null) {
        final e = jsonDecode(policy) as Map<String, dynamic>;
        if (_db.select(
          'SELECT 1 FROM task_history_delivery WHERE target=? AND object_id=?',
          [key, 'event:${e['eventId']}'],
        ).isEmpty) {
          yield e;
        }
      }
    }
    var cursor = 0;
    final blocked = disputedHistoryTasks;
    while (true) {
      final rows = _db.select(
        """SELECT e.rowid AS n,e.id,e.task_id,e.body FROM ${text ? 'task_history_versions v0 JOIN task_history_events e ON e.id=v0.event_id' : 'task_history_events e'}
        WHERE e.rowid>? AND NOT EXISTS (SELECT 1 FROM history_outcomes WHERE id=e.id)
        AND NOT EXISTS (SELECT 1 FROM task_history_delivery d WHERE d.target=? AND d.object_id=?||e.id)
        AND ((e.task_id IS NOT NULL AND EXISTS(SELECT 1 FROM history_remote_entities h
          WHERE h.kind='task' AND h.id=e.task_id) AND NOT EXISTS (SELECT 1 FROM sync_outbox o
          WHERE o.entity_id=e.task_id AND o.state!='done') AND EXISTS(SELECT 1 FROM tasks t WHERE t.id=e.task_id AND t.purged_at IS NULL))
          OR (e.task_id IS NULL AND (e.project_after='inbox' OR EXISTS(SELECT 1 FROM history_remote_entities h
          WHERE h.kind='project' AND h.id=e.project_after))))
        AND (?=0 OR EXISTS(SELECT 1 FROM task_history_delivery d WHERE d.target=? AND d.object_id='event:'||e.id))
        ORDER BY e.rowid LIMIT 64""",
        [cursor, key, text ? 'text:' : 'event:', text ? 1 : 0, key],
      );
      if (rows.isEmpty) return;
      for (final r in rows) {
        cursor = r['n'] as int;
        if (blocked.contains(r['task_id'])) continue;
        if (!text) {
          yield jsonDecode(r['body'] as String) as Map<String, dynamic>;
          continue;
        }
        final t = _db
            .select(
              '''SELECT b.value AS old_text,a.value AS new_text,v.expires FROM task_history_versions v
          LEFT JOIN task_history_blobs b ON b.id=v.previous LEFT JOIN task_history_blobs a ON a.id=v.current
          WHERE v.event_id=? AND (v.expires IS NULL OR v.expires>?)''',
              [r['id'], historyNow],
            )
            .firstOrNull;
        if (t != null) {
          yield {
            'id': r['id'],
            'before': t['old_text'],
            'after': t['new_text'],
            'expires': t['expires'],
          };
        }
      }
    }
  }

  String _historyHttpScope() {
    if (ledger.httpSource.isNotEmpty) return ledger.httpSource;
    final sync = readSyncState();
    return jsonEncode([
      sync.serverUrl.replaceFirst(RegExp(r'/+$'), ''),
      sync.workspaceId,
    ]);
  }

  /// Older servers may split policy changes across pages. Keep their winner
  /// durable until the end of the stream. New servers report it on every page.
  HistoryBundle _policyPage(
    String target,
    bool text,
    HistoryBundle data,
    bool more,
    Map<String, dynamic>? effective,
  ) {
    if (!historyPolicyAllowed(target)) return data;
    final key = 'pending-policy:${_targetKey(target)}:$text';
    final raw = _historySetting(key);
    var winner = raw == null || raw.isEmpty
        ? null
        : jsonDecode(raw) as Map<String, dynamic>;
    if (effective != null) {
      if (effective['kind'] != 'retention') {
        throw const FormatException('历史策略无效');
      }
      winner = effective;
    } else {
      for (final e in data.events.where((r) => r['kind'] == 'retention')) {
        final stamp = e['committedAtUtc'] as int;
        final old = winner?['committedAtUtc'] as int? ?? -1;
        final d = e['to'] as int;
        if (stamp > old ||
            stamp == old &&
                d > 0 &&
                (winner?['to'] == 0 || d < (winner!['to'] as int))) {
          winner = e;
        }
      }
    }
    final apply = effective != null || !more;
    if (winner != null || raw != null) {
      _setHistorySetting(key, apply ? '' : jsonEncode(winner));
    }
    return HistoryBundle(
      events: [
        if (apply && winner != null) winner,
        ...data.events.where((e) => e['kind'] != 'retention'),
      ],
      texts: data.texts,
      redactions: data.redactions,
    );
  }

  /// Cursor and portable history become durable together, never on HTTP receipt alone.
  void commitHistoryPage(
    String target,
    bool text,
    int cursor,
    HistoryBundle page,
    Iterable<String> keys, {
    bool more = false,
    Map<String, dynamic>? effectiveRetention,
    Map<String, int> confirmedVersions = const {},
  }) => runInTransaction(() {
    page = _policyPage(target, text, page, more, effectiveRetention);
    // Replaying the common ancestor after text consent must not discard it.
    for (final row in _db.select(
      "SELECT entity_id,local_version,server_json FROM sync_conflicts WHERE entity_type='task'",
    )) {
      if (target != _historyHttpScope()) continue;
      final owner = jsonDecode(row['server_json'] as String);
      final through = owner is Map ? owner['version'] : null;
      final base = row['local_version'] as int? ?? 0;
      final task = row['entity_id'] as String;
      final existing = activeHistoryIds(task);
      markHistoryCandidate(
        'http',
        task,
        'local',
        _db
            .select(
              """SELECT e.id FROM task_history_events e
        JOIN sync_outbox o ON o.mutation_id=e.mutation_id WHERE e.task_id=? AND o.state IN ('pending','conflict')""",
              [task],
            )
            .map((r) => r['id'] as String),
      );
      markHistoryCandidate(
        'http',
        task,
        'server',
        page.events
            .where((e) {
              final version = confirmedVersions[e['eventId']];
              return version != null &&
                  through is int &&
                  version > base &&
                  version <= through &&
                  e['taskId'] == task &&
                  !existing.contains(e['eventId']);
            })
            .map((e) => e['eventId'] as String),
      );
    }
    mergeHistory(
      page,
      target: target,
      httpReceipts: target == _historyHttpScope()
          ? confirmedVersions
          : const {},
    );
    acknowledgeHistory(target, keys);
    _setHistorySetting('cursor:${_targetKey(target)}:$text', cursor.toString());
  });

  Set<String> get historyPendingTasks => _db
      .select("""SELECT DISTINCT entity_id FROM sync_outbox
    WHERE state!='done' UNION SELECT entity_id FROM sync_conflicts WHERE entity_type='task'""")
      .map((r) => r['entity_id'] as String)
      .toSet();

  /// Consent is stored under a hash of the actual destination, not a provider label.
  bool historyTextAllowed(String target) =>
      target.isNotEmpty &&
      _historySetting('consent:${_targetKey(target)}') == 'yes';
  String _targetKey(String target) =>
      sha256.convert(utf8.encode(target)).toString();

  /// Keep preference consent local and distinct from sharing old text.
  bool historyPolicyAllowed(String target) =>
      target.isNotEmpty &&
      _historySetting('policy:${_targetKey(target)}') == 'yes';

  void allowHistoryPolicy(String target, bool enabled) => runInTransaction(() {
    if (target.isEmpty) throw const TaskValidationException('请先配置同步目的地');
    final scope = _targetKey(target);
    _invalidateHistoryIO();
    _setHistorySetting('policy:$scope', enabled ? 'yes' : 'no');
    if (enabled) {
      for (final text in [true, false]) {
        _setHistorySetting('cursor:$scope:$text', '0');
      }
    }
  });

  void _readRetention(Map<String, dynamic> e) {
    final raw = _historySetting('retention');
    final prior = raw == null ? null : jsonDecode(raw) as Map;
    if (prior != null) {
      final order = (e['committedAtUtc'] as int).compareTo(
        prior['committedAtUtc'] as int,
      );
      if (order < 0) return;
      if (order == 0) {
        final days = e['to'] as int;
        if (days == 0 ||
            historyRetentionDays != 0 && days >= historyRetentionDays) {
          return;
        }
      }
    }
    _applyRetention(e['to'] as int, e);
  }

  void allowHistoryText(String target, bool enabled) {
    if (target.isEmpty) throw const TaskValidationException('请先配置同步目的地');
    runInTransaction(() {
      _invalidateHistoryIO();
      _setHistorySetting(
        'consent:${_targetKey(target)}',
        enabled ? 'yes' : 'no',
      );
    });
  }

  /// Storage totals describe referenced payload bytes, not SQLite file size.
  ({int bytes, int count}) get historyStorage {
    final row = _db.select(
      '''SELECT IFNULL(SUM(length(CAST(value AS BLOB))),0) AS size,
      (SELECT COUNT(*) FROM task_history_versions) AS n FROM task_history_blobs''',
    ).single;
    return (bytes: row['size'] as int, count: row['n'] as int);
  }

  /// Stream only live event references. A large text archive must never be
  /// materialized or compressed as one giant JSON array during S3 sync.
  Iterable<Map<String, dynamic>> historyTextRows(Set<String> allowed) sync* {
    var n = 0;
    while (true) {
      final rows = _db.select(
        'SELECT rowid AS n,event_id FROM task_history_versions WHERE rowid>? ORDER BY rowid LIMIT 128',
        [n],
      );
      if (rows.isEmpty) return;
      for (final row in rows) {
        n = row['n'] as int;
        if (!allowed.contains(row['event_id'])) continue;
        final t = _db
            .select(
              """SELECT v.expires,p.value AS prior,c.value AS current
          FROM task_history_versions v LEFT JOIN task_history_blobs p ON p.id=v.previous
          LEFT JOIN task_history_blobs c ON c.id=v.current
          WHERE v.event_id=? AND (v.expires IS NULL OR v.expires>?)""",
              [row['event_id'], historyNow],
            )
            .firstOrNull;
        if (t != null) {
          yield {
            'id': row['event_id'],
            'before': t['prior'],
            'after': t['current'],
            'expires': t['expires'],
          };
        }
      }
    }
  }

  Set<String> get invalidHistoryTextIds => _db
      .select("""SELECT target FROM task_history_redactions
    WHERE kind IN ('text','expired')""")
      .map((r) => r['target'] as String)
      .toSet();

  HistoryBundle historyBundle({
    bool includeText = false,
    String? target,
  }) => runInTransaction(() {
    cleanHistory();
    final events = <Map<String, dynamic>>[], texts = <Map<String, dynamic>>[];
    final setting = _historySetting('retention');
    if (target != null && historyPolicyAllowed(target) && setting != null) {
      events.add(jsonDecode(setting) as Map<String, dynamic>);
    }
    final rows = _db.select(
      '''SELECT e.id,e.body ${includeText ? ',b.value AS old_text,a.value AS new_text,v.expires' : ''}
       FROM task_history_events e
       ${includeText ? """LEFT JOIN task_history_versions v ON v.event_id=e.id
       LEFT JOIN task_history_blobs b ON b.id=v.previous
       LEFT JOIN task_history_blobs a ON a.id=v.current""" : ''}
       WHERE ((e.task_id IS NULL AND EXISTS(SELECT 1 FROM projects WHERE id=e.project_after))
       OR EXISTS(SELECT 1 FROM tasks t WHERE t.id=e.task_id AND t.purged_at IS NULL))
       AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=e.id)
       AND NOT EXISTS(SELECT 1 FROM task_history_redactions d WHERE d.kind='task' AND d.target=e.task_id)
       ORDER BY e.committed,e.operation_id,e.ordinal''',
    );
    for (final row in rows) {
      events.add(jsonDecode(row['body'] as String) as Map<String, dynamic>);
      if (includeText && (row['old_text'] != null || row['new_text'] != null)) {
        texts.add({
          'id': row['id'],
          'before': row['old_text'],
          'after': row['new_text'],
          'expires': row['expires'],
        });
      }
    }
    return HistoryBundle(
      events: events,
      texts: texts,
      redactions: [
        for (final r in _db.select(
          "SELECT kind,target FROM task_history_redactions WHERE kind!='expired' ORDER BY kind,target",
        ))
          {'kind': r['kind'], 'target': r['target']},
      ],
    );
  });

  /// A local retention cutoff is not a shared deletion. Only a readable,
  /// identical copy can substitute for an unredacted remote version.
  bool retainsHistoryText(Map<String, dynamic> text) {
    final row = _db
        .select(
          '''SELECT b.value AS prior,a.value AS current
      FROM task_history_versions v
      LEFT JOIN task_history_blobs b ON b.id=v.previous
      LEFT JOIN task_history_blobs a ON a.id=v.current
      WHERE v.event_id=? AND (v.expires IS NULL OR v.expires>?)
        AND NOT EXISTS(SELECT 1 FROM history_outcomes WHERE id=v.event_id)''',
          [text['id'], historyNow],
        )
        .firstOrNull;
    return row != null &&
        row['prior'] == text['before'] &&
        row['current'] == text['after'];
  }

  /// Returns accepted records. A missing task is never created by its history.
  int mergeHistory(
    HistoryBundle bundle, {
    Set<String>? importedIds,
    Set<String> importedProjects = const {},
    String? target,
    Map<String, int> httpReceipts = const {},
    bool cleanAfter = true,
  }) => runInTransaction(() {
    bundle.validate();
    var changed = 0;
    final importedMutations = {
      if (importedIds != null)
        for (final event in bundle.events)
          if (importedIds.contains(event['taskId'])) event['mutationId'],
    };
    final existingIds = importedIds == null
        ? null
        : {
            for (final e in bundle.events)
              if (e['taskId'] == null
                  ? (importedProjects.contains(e['projectAfter']) ||
                        e['projectAfter'] == 'inbox' &&
                            importedMutations.contains(e['mutationId']))
                  : importedIds.contains(e['taskId']))
                e['eventId'],
          };
    for (final r in bundle.redactions) {
      final id = r['target'] as String;
      if (r['kind'] == 'task') {
        if (importedIds != null && !importedIds.contains(id)) continue;
        if (_db.select(
          "SELECT 1 FROM task_history_redactions WHERE kind='task' AND target=?",
          [id],
        ).isEmpty) {
          _purgeHistory(id);
        }
      } else {
        if (existingIds != null && !existingIds.contains(id)) continue;
        _db.execute(
          "INSERT OR IGNORE INTO task_history_redactions(kind,target) VALUES('text',?)",
          [id],
        );
        if (_db.updatedRows > 0) _invalidateHistoryIO();
      }
    }
    for (final e in bundle.events) {
      final id = e['eventId'] as String, task = e['taskId'] as String?;
      if (e['kind'] == 'retention') {
        if (target != null && historyPolicyAllowed(target)) _readRetention(e);
        continue;
      }
      if (existingIds != null && !existingIds.contains(id)) continue;
      // Persist out-of-order facts before advancing the cursor. Until the
      // matching entity arrives they cannot appear in reads or exports.
      if (task != null &&
          _db.select(
            "SELECT 1 FROM task_history_redactions WHERE kind='task' AND target=?",
            [task],
          ).isNotEmpty) {
        _db.execute(
          "INSERT OR IGNORE INTO task_history_redactions(kind,target) VALUES('text',?)",
          [id],
        );
        _db.execute("DELETE FROM history_deferred_text WHERE event_id=?", [id]);
        continue;
      }
      final previous = _db.select(
        'SELECT body FROM task_history_events WHERE id=?',
        [id],
      ).firstOrNull;
      if (previous != null) {
        if (_canonicalJson(jsonDecode(previous['body'] as String)) !=
            _canonicalJson(e)) {
          throw const FormatException('历史记录标识冲突');
        }
        continue;
      }
      _insertFact(e);
      if (task != null &&
          target != null &&
          httpReceipts.containsKey(id) &&
          e['kind'] != 'resolve' &&
          e['kind'] != 'seriesBaseline' &&
          e['kind'] != 'create') {
        final version = httpReceipts[id]!;
        final choice = _db.select(
          'SELECT decision FROM history_http_boundaries WHERE scope=? AND task_id=? AND base<? AND through>=? LIMIT 1',
          [target, task, version, version],
        ).firstOrNull;
        if (choice != null) {
          _db.execute(
            "INSERT OR IGNORE INTO history_outcomes(id,task_id,reason,decision) VALUES(?,?,'http-late',?)",
            [id, task, choice['decision']],
          );
          _publishChoice(task, [id]);
        }
      }
      _receiveChoice(e);
      changed++;
    }
    final waiting = _db.select(
      """SELECT d.body FROM history_deferred_text d JOIN task_history_events e ON d.event_id=e.id""",
    );
    for (final t in [
      ...waiting.map(
        (r) => jsonDecode(r['body'] as String) as Map<String, dynamic>,
      ),
      ...bundle.texts,
    ]) {
      final id = t['id'] as String;
      if (existingIds != null && !existingIds.contains(id)) continue;
      final row = _db
          .select(
            """SELECT e.body,v.expires,v.event_id,b.value AS old_text,a.value AS new_text
        FROM task_history_events e LEFT JOIN task_history_versions v ON e.id=v.event_id
        LEFT JOIN task_history_blobs b ON b.id=v.previous
        LEFT JOIN task_history_blobs a ON a.id=v.current
        WHERE e.id=? AND NOT EXISTS(SELECT 1 FROM task_history_redactions WHERE kind IN ('text','expired') AND target=e.id)""",
            [id],
          )
          .firstOrNull;
      if (row == null) {
        if (importedIds == null &&
            _db.select('SELECT 1 FROM task_history_redactions WHERE target=?', [
              id,
            ]).isEmpty) {
          _db.execute(
            'INSERT OR IGNORE INTO history_deferred_text(event_id,body,expires) VALUES(?,?,?)',
            [id, jsonEncode(t), t['expires']],
          );
        }
        continue;
      }
      _db.execute('DELETE FROM history_deferred_text WHERE event_id=?', [id]);
      final e = jsonDecode(row['body'] as String) as Map<String, dynamic>;
      if (e['text'] != true) throw const FormatException('历史文字缺少对应变更');
      // A peer default is not an instruction to shorten the source version.
      var expiry = t['expires'] as int?;
      final raw = target != null && historyPolicyAllowed(target)
          ? _historySetting('retention')
          : null;
      if (raw != null) {
        final policy = jsonDecode(raw) as Map;
        final changed = policy['committedAtUtc'] as int,
            created = e['committedAtUtc'] as int;
        if (created <= changed && (expiry == null || changed < expiry)) {
          final days = policy['to'] as int;
          expiry = days == 0
              ? null
              : created + Duration(days: days).inMilliseconds;
        }
      }
      if (row['event_id'] != null) {
        if (row['old_text'] != t['before'] || row['new_text'] != t['after']) {
          throw const FormatException('同一版本文字不一致');
        }
        continue;
      }
      _insertText(e, t['before'] as String?, t['after'] as String?, expiry);
      changed++;
    }
    if (cleanAfter) cleanHistory();
    return changed;
  });
}
