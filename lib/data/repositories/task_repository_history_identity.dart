// History order is causal. Arrival order and a device clock can both differ
// across replicas. A discarded branch remains readable but cannot be promoted
// to an accepted change by an outbox replay or later restore.
part of 'task_repository.dart';

extension HistoryIdentity on TaskRepository {
  /// Local epochs also invalidate data already serialized in a pending request.
  ({int epoch, int? expiry}) historyFence() =>
      (epoch: historyEpoch, expiry: nextHistoryExpiry);
  bool validHistoryFence(({int epoch, int? expiry}) f) =>
      f.epoch == historyEpoch && (f.expiry == null || historyNow < f.expiry!);
  int? historyExpiresAt(String event) =>
      _db.select('SELECT expires FROM task_history_versions WHERE event_id=?', [
            event,
          ]).firstOrNull?['expires']
          as int?;
  Stream<void> get historyChanges => _db.commits.map<void>((_) {});

  /// Persist candidate garbage before a PUT. A failed or ambiguous response
  /// cannot lose the only copy of the old block key. Only a verified current
  /// writer manifest can release these records.
  void trackHistoryBlocks(
    String source,
    String writer,
    Iterable<String> digests,
  ) => runInTransaction(() {
    for (final id in digests) {
      _db.execute('INSERT OR IGNORE INTO history_s3_gc VALUES(?,?,?)', [
        source,
        writer,
        id,
      ]);
    }
  });
  List<String> pendingHistoryBlocks(String source, String writer) => _db
      .select('SELECT digest FROM history_s3_gc WHERE source=? AND writer=?', [
        source,
        writer,
      ])
      .map((r) => r['digest'] as String)
      .toList();
  void confirmHistoryBlock(String source, String writer, String digest) =>
      _db.execute(
        'DELETE FROM history_s3_gc WHERE source=? AND writer=? AND digest=?',
        [source, writer, digest],
      );
  bool get historyGcPending =>
      _db.select('SELECT 1 FROM history_s3_gc LIMIT 1').isNotEmpty ||
      _db
          .select(
            "SELECT 1 FROM task_history_settings WHERE name LIKE 'held-pages:%' AND value='1' LIMIT 1",
          )
          .isNotEmpty;
  bool historyGcPendingFor(String source, String writer) =>
      _historySetting('held-pages:$source:$writer') == '1' ||
      _db.select(
        'SELECT 1 FROM history_s3_gc WHERE source=? AND writer=? LIMIT 1',
        [source, writer],
      ).isNotEmpty;

  /// Old local profiles might no longer hold the binding of this writer.
  /// Never use a database hint to claim ownership of a remote device.
  String? otherHistoryCleanupWriter(String source, String current) {
    final prefix = 'held-pages:$source:';
    final rows = _db.select(
      """
      SELECT writer FROM history_s3_gc WHERE source=? AND writer<>?
      UNION SELECT substr(name,?) AS writer FROM task_history_settings
        WHERE name LIKE ? AND name<>? AND value='1' ORDER BY writer LIMIT 1
    """,
      [source, current, prefix.length + 1, '$prefix%', '$prefix$current'],
    );
    final writer = rows.firstOrNull?['writer'] as String?;
    return writer != null && s3Uuid.hasMatch(writer) ? writer : null;
  }

  void finishRemovedHistoryWriter(String source, String writer) =>
      runInTransaction(() {
        _db.execute('DELETE FROM task_history_settings WHERE name IN (?,?)', [
          'held-pages:$source:$writer',
          'verified-replica:$source:$writer',
        ]);
        _db.execute('DELETE FROM history_s3_gc WHERE source=? AND writer=?', [
          source,
          writer,
        ]);
      });

  void holdHistoryPages(
    String source,
    String writer,
    bool pending, {
    required bool inspectedLegacy,
  }) {
    final key = 'held-pages:$source:$writer';
    // Old builds could only store the source. Replace that hint once its
    // owner's pages have been inspected, never while syncing another bucket.
    if (inspectedLegacy && _historySetting('held-pages:$source') == '1') {
      _setHistorySetting('held-pages:$source', '0');
    }
    if ((_historySetting(key) == '1') != pending) {
      _setHistorySetting(key, pending ? '1' : '0');
    }
  }

  /// Only hashes of completely verified groups survive restarts. The commit
  /// that installs the texts also advances their receipt set.
  Set<String> verifiedHistoryPages(String source) => _db
      .select('SELECT fingerprint FROM history_verified_pages WHERE source=?', [
        source,
      ])
      .map((r) => r['fingerprint'] as String)
      .toSet();
  void acceptHistoryPages(String source, Set<String> keys) {
    for (final key in keys) {
      _db.execute('INSERT OR IGNORE INTO history_verified_pages VALUES(?,?)', [
        source,
        key,
      ]);
    }
  }

  String? get historyClearStamp => _historySetting('explicitClear');

  /// Facts, versions and decisions are immutable inserts. Purges, retention,
  /// consent and clears advance the fence. Include removals at natural expiry
  /// and delayed text arriving without a new fact in the same read snapshot.
  String get historyReplicaRevision => s3Hash(
    jsonEncode(
      _db
          .select('''
    SELECT (SELECT epoch FROM history_fence WHERE id=1),
      (SELECT id FROM task_history_events ORDER BY rowid DESC LIMIT 1),
      (SELECT event_id FROM task_history_versions ORDER BY rowid DESC LIMIT 1),
      (SELECT COUNT(*) FROM task_history_versions),
      (SELECT event_id FROM history_deferred_text ORDER BY rowid DESC LIMIT 1),
      (SELECT COUNT(*) FROM history_deferred_text),
      (SELECT id FROM history_outcomes ORDER BY rowid DESC LIMIT 1),
      (SELECT COUNT(*) FROM task_history_redactions)
  ''')
          .single
          .values
          .toList(),
    ),
  );

  String? historyReplicaReceipt(String source, String writer) =>
      _historySetting('verified-replica:$source:$writer');

  void confirmHistoryReplica(String source, String writer, String receipt) {
    if (historyReplicaReceipt(source, writer) != receipt) {
      _setHistorySetting('verified-replica:$source:$writer', receipt);
    }
  }

  Set<String> activeHistoryIds(String task) => _db
      .select(
        '''SELECT id FROM task_history_events e
    WHERE task_id=? AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=e.id)''',
        [task],
      )
      .map((r) => r['id'] as String)
      .toSet();
  bool hasHistoryCandidate(String source, String task) => _db.select(
    'SELECT 1 FROM history_candidates WHERE source=? AND task_id=? LIMIT 1',
    [source, task],
  ).isNotEmpty;
  void _invalidateHistoryIO() =>
      _db.execute('UPDATE history_fence SET epoch=epoch+1 WHERE id=1');
  int get historyEpoch =>
      _db.select('SELECT epoch FROM history_fence WHERE id=1').single['epoch']
          as int;
  int get historyNow => _clock().millisecondsSinceEpoch;
  int? get nextHistoryExpiry =>
      _db
              .select(
                'SELECT MIN(expires) AS expiry FROM task_history_versions',
              )
              .single['expiry']
          as int?;

  /// Read both conflict stores. Do not treat a failed conflict decode as consent.
  Set<String> get disputedHistoryTasks {
    final ids = <String>{
      for (final row in _db.select(
        "SELECT entity_id FROM sync_conflicts WHERE entity_type='task'",
      ))
        row['entity_id'] as String,
    };
    for (final row in _db.select('SELECT conflicts_json FROM s3_state')) {
      for (final c in jsonDecode(row['conflicts_json'] as String) as List) {
        for (final e in [c['local'], ...c['others'] as List]) {
          if (e is Map && e['kind'] == 'task' && e['id'] is String) {
            ids.add(e['id'] as String);
          }
        }
      }
    }
    return ids;
  }

  // Store one digest of the active members and one of every membership
  // interval known at completion. A later return cannot certify an earlier
  // unseen entry. Conversely an already closed interval is legitimate.
  ({String active, String entries, String? reconstructed, String withoutNew})
  _memberScope(String project, {String? asOf}) {
    final later = <String>{}, earlier = <String>{};
    final entries = <String>[];
    final net = <String, int>{};
    final joins = _db.select(
      """WITH RECURSIVE observed(id) AS (
          SELECT ? WHERE ? IS NOT NULL UNION
          SELECT h.id FROM task_history_events h JOIN observed x
            ON json_extract(h.body,'\$.observedComplete')=x.id
          WHERE h.project_after=? AND h.kind='projectComplete'
            AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=h.id)
        )
        , joins AS (SELECT e.id, e.task_id,
          CASE WHEN ? IS NOT NULL AND (
            json_extract(e.body,'\$.observedComplete') IN (SELECT id FROM observed) OR EXISTS(
              SELECT 1 FROM task_history_events r WHERE r.kind='projectReopen'
              AND r.project_after=e.project_after AND r.mutation_id=e.mutation_id
              AND json_extract(r.body,'\$.cause') IN (SELECT id FROM observed)
              AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=r.id))
          ) THEN 1 ELSE 0 END AS later
        FROM task_history_events e
        WHERE e.project_after=? AND e.kind IN ('create','project','restore')
          AND e.task_id IS NOT NULL AND e.original_day IS NULL
          AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=e.id)
        ), after_milestone(id) AS (
          SELECT id FROM joins WHERE later=1
          UNION SELECT action.id FROM task_history_events m
            JOIN task_history_events action ON action.mutation_id=m.mutation_id
            WHERE m.id IN (SELECT id FROM observed) AND action.kind='complete'
          UNION SELECT p.child FROM history_parents p
            JOIN after_milestone prior ON p.parent=prior.id
        )
        SELECT id,task_id,later,0 AS departure FROM joins
        UNION ALL SELECT e.id,e.task_id,1,1 FROM task_history_events e
          WHERE ? IS NOT NULL AND e.project_before=? AND e.original_day IS NULL
          AND e.kind IN ('project','trash') AND e.task_id IS NOT NULL
          AND (json_extract(e.body,'\$.cause') IN (SELECT id FROM observed)
            OR e.id IN (SELECT id FROM after_milestone))
          AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=e.id)
        ORDER BY id""",
      [asOf, asOf, project, asOf, project, asOf, project],
    );
    for (final row in joins) {
      final task = row['task_id'] as String;
      if (row['departure'] == 1) {
        net[task] = (net[task] ?? 0) + 1;
      } else if (row['later'] == 1) {
        net[task] = (net[task] ?? 0) - 1;
        later.add(task);
      } else {
        earlier.add(task);
        entries.add(row['id'] as String);
      }
    }
    final current = _db
        .select(
          """SELECT id FROM tasks WHERE project_id=? AND status!='cancelled'
      AND deleted_at IS NULL AND purged_at IS NULL ORDER BY id""",
          [project],
        )
        .map((r) => r['id'] as String)
        .toList();
    String digest(Iterable<String> ids) => s3Hash(jsonEncode(ids.toList()));
    final active = digest(current);
    // Reverse only this member's later transitions. An old member leaving
    // and returning nets zero, while a new arrival must be subtracted.
    final atCompletion = current.toSet();
    var complete = true;
    for (final change in net.entries) {
      final count = (atCompletion.contains(change.key) ? 1 : 0) + change.value;
      if (count == 1) {
        atCompletion.add(change.key);
      } else if (count == 0) {
        atCompletion.remove(change.key);
      } else {
        complete = false;
      }
    }
    return (
      active: active,
      entries: digest(entries),
      reconstructed: net.isEmpty
          ? active
          : complete
          ? digest(atCompletion.toList()..sort())
          : null,
      withoutNew: later.isEmpty
          ? active
          : digest(
              current.where(
                (id) => !later.contains(id) || earlier.contains(id),
              ),
            ),
    );
  }

  String _memberSignature(String project) {
    final scope = _memberScope(project);
    return '${scope.active}.${scope.entries}';
  }

  bool _matchesMembers(String project, String id, Object? marker) {
    if (marker is! String) return false;
    final scope = _memberScope(project, asOf: id);
    final parts = marker.split('.');
    // Legacy milestones lack an interval receipt: a return alone cannot be
    // used to discard a member whose earlier entry is still in dispute.
    if (parts.length == 1) {
      return marker == scope.active || marker == scope.withoutNew;
    }
    return parts.length == 2 &&
        parts.last == scope.entries &&
        {
          scope.active,
          scope.withoutNew,
          scope.reconstructed,
        }.contains(parts.first);
  }

  Map<String, dynamic> _projectHistory(String raw, bool superseded) {
    final e = jsonDecode(raw) as Map<String, dynamic>;
    if (superseded) e['superseded'] = true;
    if (e['kind'] == 'projectComplete') {
      final reopened = _db
          .select(
            """SELECT 1 FROM task_history_events r WHERE kind='projectReopen'
        AND project_after=? AND json_extract(body,'\$.cause')=?
        AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=r.id) LIMIT 1""",
            [e['projectAfter'], e['eventId']],
          )
          .isNotEmpty;
      if (e['members'] != null &&
          !_matchesMembers(
            e['projectAfter'] as String,
            e['eventId'] as String,
            e['members'],
          )) {
        e['disputed'] = true;
      }
      if (!reopened &&
          _db
              .select(
                """SELECT 1 FROM tasks WHERE project_id=? AND status='open'
        AND deleted_at IS NULL AND purged_at IS NULL LIMIT 1""",
                [e['projectAfter']],
              )
              .isNotEmpty) {
        e['disputed'] = true;
      }
    }
    return e;
  }

  /// Pick only a provable tip. Missing links, cycles and competing tips prevent
  /// cross-generation writes rather than binding to the last downloaded row.
  String? _lineageTip(
    String id,
    String? day,
    Set<String> kinds, {
    String? item,
  }) {
    final parents = <String, List<String>>{};
    final candidates = <String>{};
    for (final row in _db.select(
      '''SELECT id,body,kind,item_id FROM task_history_events e
      WHERE task_id=? AND original_day IS ? AND NOT EXISTS(SELECT 1 FROM history_outcomes o WHERE o.id=e.id)''',
      [id, day],
    )) {
      final key = row['id'] as String;
      final data = jsonDecode(row['body'] as String) as Map;
      parents[key] = (data['parents'] as List? ?? const [])
          .whereType<String>()
          .toList();
      if (kinds.contains(row['kind']) &&
          (item == null || row['item_id'] == item)) {
        candidates.add(key);
      }
    }
    if (candidates.isEmpty) return null;
    final seen = <String>{};
    final stack = [for (final k in candidates) ...parents[k]!];
    while (stack.isNotEmpty) {
      final k = stack.removeLast();
      if (!seen.add(k)) continue;
      candidates.remove(k);
      final chain = parents[k];
      if (chain == null) {
        if (_db.select(
          'SELECT 1 FROM history_outcomes WHERE id=? AND task_id=?',
          [k, id],
        ).isNotEmpty) {
          continue;
        }
        return null;
      }
      stack.addAll(chain);
    }
    return candidates.length == 1 ? candidates.single : null;
  }

  // Old backups have no creation event. A stable root binds new edits to the
  // inherited identity without backdating or synthesizing a user action.
  String? _baseline(String id, {bool series = false, Object? expected}) {
    final kinds = {'create', if (series) 'repeat'};
    final head = _lineageTip(id, null, kinds);
    if (head != null) return head;
    if (_db
        .select(
          """SELECT 1 FROM task_history_events WHERE task_id=?
      AND (kind='create' OR (?=1 AND kind='repeat')) LIMIT 1""",
          [id, series ? 1 : 0],
        )
        .isNotEmpty) {
      return null;
    }
    final task = findById(id);
    if (task == null) return null;
    // HTTP taskMap uses whole RFC3339 seconds. Only the inherited baseline
    // uses this common precision; preserve action and creation timestamps.
    final millis = task.createdAt.millisecondsSinceEpoch;
    final root = <Object?>[
      id,
      millis - millis.remainder(1000),
      if (series) ...[
        task.repeatKind.wireValue,
        task.repeatInterval,
        task.dueDate == null ? null : isoDate(task.dueDate!),
        _canonicalJson(
          Map.of(taskRepeatPayload(task) ?? const <String, dynamic>{})
            ..remove('instances'),
        ),
      ],
    ];
    String identity() =>
        'baseline-${sha256.convert(utf8.encode(jsonEncode(root)))}';
    final canonical = identity();
    if (expected is String &&
        expected != canonical &&
        expected.startsWith('baseline-')) {
      // Old development builds wrote full precision. Only compare with the
      // known timestamp; do not infer missing digits or relax rule checks.
      root[1] = millis;
      if (identity() == expected) return expected;
      if (series) {
        // v18 used the unexpanded stored rule. A matching digest still
        // requires this exact task, creation instant, schedule and rule,
        // and the absence of any creation or rule-change event above.
        root.last = _canonicalJson(
          Map.of(task.repeatConfig)..remove('instances'),
        );
        if (identity() == expected) return expected;
        if (_hasLegacySeriesProof(task, expected, canonical)) return expected;
      }
    }
    return canonical;
  }

  String? _itemIdentity(
    String task,
    String? day,
    String item, {
    Object? expected,
  }) {
    final tip = _lineageTip(task, day, {'itemAdd', 'itemRemove'}, item: item);
    if (tip != null) return tip;
    if (_db
        .select(
          """SELECT 1 FROM task_history_events WHERE task_id=? AND original_day IS ?
        AND item_id=? AND kind IN ('itemAdd','itemRemove') LIMIT 1""",
          [task, day, item],
        )
        .isNotEmpty) {
      return null;
    }
    if (day != null) return _itemIdentity(task, null, item, expected: expected);
    return _baseline(task, expected: expected);
  }

  void _discardPendingBranch(String task, String reason) {
    final decision = _uuid.v4();
    _db.execute(
      """INSERT OR IGNORE INTO history_outcomes(id,task_id,reason,decision)
      SELECT e.id, e.task_id, ?, ? FROM task_history_events e JOIN sync_outbox o
      ON e.mutation_id=o.mutation_id WHERE e.task_id=? AND o.state IN ('pending','conflict')""",
      [reason, decision, task],
    );
  }

  /// Associates each candidate snapshot with the operations it actually carries.
  void markHistoryCandidate(
    String source,
    String task,
    String digest,
    Iterable<String> ids,
  ) {
    _db.execute(
      'INSERT OR IGNORE INTO history_verified_candidates VALUES(?,?,?)',
      [source, task, digest],
    );
    for (final id in ids) {
      _db.execute('INSERT OR IGNORE INTO history_candidates VALUES(?,?,?,?)', [
        source,
        task,
        digest,
        id,
      ]);
    }
  }

  Set<String> localHistoryCandidate(String source, String task) {
    for (final c in readS3Conflicts(source)) {
      final local = c['local'];
      if (local is Map && local['kind'] == 'task' && local['id'] == task) {
        return _db
            .select(
              'SELECT event_id FROM history_candidates WHERE source=? AND task_id=? AND digest=?',
              [source, task, local['digest']],
            )
            .map((r) => r['event_id'] as String)
            .toSet();
      }
    }
    return {};
  }

  // Preserve the common base when a local edit changes the digest while the
  // conflict dialog is open. Never attribute a remote-only event to that edit.
  void refreshLocalCandidate(String source, String task, String digest) {
    final old = _db.select(
      'SELECT digest FROM history_local_candidates WHERE source=? AND task_id=?',
      [source, task],
    ).firstOrNull?['digest'];
    if (old == digest) return;
    final ids = activeHistoryIds(task);
    if (old != null) {
      final foreign = _db.select(
        """SELECT event_id FROM history_candidates WHERE source=? AND task_id=?
        AND event_id NOT IN (SELECT event_id FROM history_candidates WHERE source=? AND task_id=? AND digest=?)""",
        [source, task, source, task, old],
      );
      ids.removeAll(foreign.map((row) => row['event_id']));
    }
    markHistoryCandidate(source, task, digest, ids);
    _db.execute(
      'INSERT OR REPLACE INTO history_local_candidates VALUES(?,?,?)',
      [source, task, digest],
    );
  }

  void chooseHistoryBranch(String source, String task, String digest) {
    if (!hasHistoryCandidate(source, task)) return;
    if (source != 'http' &&
        _db.select(
          'SELECT 1 FROM history_verified_candidates WHERE source=? AND task_id=? AND digest=? LIMIT 1',
          [source, task, digest],
        ).isEmpty) {
      throw const S3Error('候选版本历史尚未核对，请重新同步');
    }
    _db.execute(
      'DELETE FROM history_local_candidates WHERE source=? AND task_id=?',
      [source, task],
    );
    _db.execute(
      '''INSERT OR IGNORE INTO history_outcomes(id,task_id,reason,decision)
      SELECT event_id,task_id,source,? FROM history_candidates WHERE source=? AND task_id=?
      AND NOT EXISTS(SELECT 1 FROM task_history_events e WHERE e.id=event_id AND e.kind IN ('create','seriesBaseline'))
      AND event_id NOT IN (SELECT event_id FROM history_candidates WHERE source=? AND task_id=? AND digest=?)''',
      [digest, source, task, source, task, digest],
    );
    final losers = _db
        .select(
          'SELECT id FROM history_outcomes WHERE task_id=? AND decision=?',
          [task, digest],
        )
        .map((r) => r['id'] as String)
        .toList();
    _publishChoice(task, losers);
    _db.execute(
      'DELETE FROM history_verified_candidates WHERE source=? AND task_id=?',
      [source, task],
    );
    _db.execute('DELETE FROM history_candidates WHERE source=? AND task_id=?', [
      source,
      task,
    ]);
  }

  void _publishChoice(String task, List<String> losers) {
    if (losers.isEmpty) return;
    final row = findById(task);
    if (row == null || row.purged) return;
    final mutation = _uuid.v4();
    for (int i = 0; i < losers.length; i += 100) {
      _record(
        'resolve',
        mutation,
        taskId: task,
        projectAfter: row.projectId,
        from: losers.skip(i).take(100).toList(),
        version: row.version,
      );
    }
  }

  void _receiveChoice(Map<String, dynamic> event) {
    if (event['kind'] != 'resolve') return;
    final ids = event['from'];
    if (ids is! List || ids.length > 100 || ids.any((id) => id is! String)) {
      throw const FormatException('历史冲突关联无效');
    }
    for (final id in ids) {
      _db.execute(
        """INSERT OR IGNORE INTO history_outcomes(id,task_id,reason,decision)
        VALUES(?,?,'peer',?)""",
        [id, event['taskId'], event['eventId']],
      );
    }
  }
}
