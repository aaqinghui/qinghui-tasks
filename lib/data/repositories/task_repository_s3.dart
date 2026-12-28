// Atomic bridge from a validated file merge into the task aggregate.
// Pending work for a bound HTTP account stays isolated until a confirmed
// return with fresh, verified server versions (task_repository_http_target).
part of 'task_repository.dart';

/// Calls which change rows run inside the merge transaction on this connection.
extension S3Repository on TaskRepository {
  String get s3Location => _database.location;

  /// Copy the chosen live payload under a stable new ID, never its tombstoned
  /// key. Repeating a resolution on another device yields the same child IDs.
  String copyFileCandidate(S3Entity candidate) {
    if (candidate.key.$1 != 'task' || candidate.deleted) {
      throw const S3Error('只能另存有效任务');
    }
    final p = Map<String, dynamic>.from(candidate.payload);
    const namespace = '29aa9f3c-56a8-478e-941b-64ac89c72342';
    final signature = s3Hash(canonical({...p}..remove('updatedAt')));
    final id = _uuid.v5(namespace, '${candidate.key.$2}:$signature');
    p['id'] = id;
    for (final kind in ['reminders', 'checklistItems']) {
      p[kind] = [
        for (final row in p[kind] as List)
          {
            ...Map<String, dynamic>.from(row),
            'id': _uuid.v5(id, '$kind:${row['id']}'),
          },
      ];
    }
    final marker = ledger.get('conflict-copy', id);
    final existing = findById(id);
    if (existing != null) {
      if (marker != signature &&
          s3Hash(canonical(encodeTask(existing))) != s3Hash(canonical(p))) {
        throw const S3Error('另存任务的标识冲突，请先核对');
      }
      return id;
    }
    validatePayload(('task', id), p);
    applyS3Rows([S3Entity(('task', id), p, const {})]);
    ledger.put('conflict-copy', id, signature);
    return id;
  }

  String? readS3State(String source) =>
      _db.select('SELECT state_json FROM s3_state WHERE source=?', [
            source,
          ]).firstOrNull?['state_json']
          as String?;
  bool hasS3State(String source) =>
      _db.select('SELECT 1 FROM s3_state WHERE source=?', [source]).isNotEmpty;

  // The settings page must not deserialize the entire task history to show
  // a conflict count when it starts up.
  List<dynamic> readS3Conflicts(String source) {
    final rows = _db.select(
      'SELECT conflicts_json FROM s3_state WHERE source=?',
      [source],
    );
    return rows.isEmpty
        ? []
        : jsonDecode(rows.single['conflicts_json'] as String) as List;
  }

  void clearS3State(String source) => runInTransaction(() {
    _db.execute('DELETE FROM s3_state WHERE source=?', [source]);
    _db.execute('DELETE FROM s3_decisions WHERE source=?', [source]);
  });
  void writeS3State(
    String source,
    Json value,
    List<Json> conflicts,
  ) => _db.execute(
    'INSERT OR REPLACE INTO s3_state(source,state_json,conflicts_json) VALUES (?,?,?)',
    [source, jsonEncode(value), jsonEncode(conflicts)],
  );

  /// Multiple decisions on a recurring conflict must not replace history.
  void recordS3Decision(
    String source,
    Json conflict,
    Json resolution,
  ) => _db.execute(
    'INSERT INTO s3_decisions(source,resolved_at,conflict_json,resolution_json) VALUES (?,?,?,?)',
    [
      source,
      _clock().millisecondsSinceEpoch,
      jsonEncode(conflict),
      jsonEncode(resolution),
    ],
  );
  int s3DecisionCount(String source) =>
      _db.select('SELECT count(*) AS total FROM s3_decisions WHERE source=?', [
            source,
          ]).single['total']
          as int;

  Set<KeyId> get httpLocked => {
    for (final row in _db.select(
      'SELECT entity_type,entity_id FROM sync_conflicts',
    ))
      (
        row['entity_type'] == 'filter'
            ? 'taskFilter'
            : row['entity_type'] as String,
        row['entity_id'] as String,
      ),
  };

  /// Parents and children may be transmitted in arbitrary order. SQLite
  /// validates the final graph at commit, after relation replacement.
  void applyS3Rows(List<S3Entity> changes) {
    if (changes.isEmpty) return;
    _db.execute('PRAGMA defer_foreign_keys = ON');
    final tasks = <Task>[];
    final detached =
        ledger.httpSource.isNotEmpty && ledger.lease.channel != 'http';
    for (final e in changes.where((e) => e.key.$1 != 'task')) {
      _s3Metadata(e, send: !detached);
    }
    for (final e in changes.where((e) => e.key.$1 == 'task')) {
      final old = findById(e.key.$2);
      final base = detached ? 0 : _s3Base(e.key);
      final task = decodeTask(e.payload, version: (old?.version ?? 0) + 1);
      if (task.purged) {
        _purgeHistory(task.id);
        _sweepHistoryBlobs();
      }
      const columns =
          'id title note project_id category_id parent_id status priority pinned due_date due_time end_date end_time timezone sort_order created_at updated_at completed_at deleted_at purged_at version dirty url repeat_kind repeat_interval repeat_until kanban_column_id';
      _s3Upsert('tasks', columns, _taskParameters(task));
      for (final day in _changedOccurrenceDates(old, task)) {
        _bumpOccurrenceRevision(task.id, day);
      }
      _replaceRelations(task);
      _db.execute('DELETE FROM task_occurrence_completions WHERE task_id=?', [
        task.id,
      ]);
      for (final day in task.completedOccurrences) {
        _db.execute(
          'INSERT INTO task_occurrence_completions(task_id,occurrence_date,completed_at) VALUES (?,?,?)',
          [task.id, day, task.updatedAt.millisecondsSinceEpoch],
        );
      }
      if (detached) {
        if (!e.deleted) tasks.add(task);
        continue;
      }
      final restore = old?.deleted == true && !e.deleted && base > 0;
      _enqueue(
        task,
        operation: e.deleted
            ? 'delete'
            : restore
            ? 'restore'
            : 'upsert',
        baseVersion: base,
      );
      if (restore) _enqueue(task, operation: 'upsert', baseVersion: base + 1);
      if (!e.deleted) tasks.add(task);
    }
    for (final t in tasks) {
      _validateRelations(t, allowArchivedProject: true);
    }
  }

  void _s3Upsert(
    String table,
    String fields,
    List<Object?> values, {
    String conflict = 'id',
  }) {
    final columns = fields.split(' ');
    final update = columns
        .where((c) => !conflict.split(',').contains(c))
        .map((c) => '$c=excluded.$c')
        .join(',');
    final names = columns.join(',');
    final marks = List.filled(values.length, '?').join(',');
    _db.execute(
      'INSERT INTO $table ($names) VALUES ($marks) ON CONFLICT($conflict) DO UPDATE SET $update',
      values,
    );
  }

  int _s3Base(KeyId k) {
    final (kind, id) = k;
    final (table, where, params) = switch (kind) {
      'task' => ('sync_outbox', 'entity_id=?', [id]),
      'project' => ('project_outbox', 'project_id=?', [id]),
      'category' || 'taskFilter' => (
        'metadata_outbox',
        'entity_type=? AND entity_id=?',
        [kind == 'taskFilter' ? 'filter' : kind, id],
      ),
      _ => ('organizer_outbox', 'kind=? AND document_id=?', [kind, id]),
    };
    final rows = _db.select(
      "SELECT base_version,state FROM $table WHERE $where AND state IN ('pending','inflight','conflict') ORDER BY rowid",
      params,
    );
    if (rows.any((r) => r['state'] != 'pending')) {
      throw const S3Error('请先处理服务器同步中的冲突或未完成请求');
    }
    _db.execute("DELETE FROM $table WHERE $where AND state='pending'", params);
    return rows.firstOrNull?['base_version'] as int? ?? 0;
  }

  void _s3Metadata(S3Entity e, {bool send = true, int? httpBase}) {
    final (kind, id) = e.key;
    final p = e.payload;
    if (kind == 'projectFolder') {
      if (e.deleted) {
        _db.execute(
          """INSERT INTO project_folders(id,name,updated_at,deleted_at,dirty)
          VALUES(?,?,?,?,1) ON CONFLICT(id) DO UPDATE SET updated_at=excluded.updated_at,
          deleted_at=excluded.deleted_at,dirty=1""",
          [id, '已删除文件夹', p['deletedAt'], p['deletedAt']],
        );
      } else {
        _s3Upsert(
          'project_folders',
          'id name parent_id icon sort_order collapsed updated_at dirty deleted_at',
          [
            id,
            p['name'],
            p['parentId'],
            p['icon'],
            p['sortOrder'],
            p['collapsed'] ? 1 : 0,
            p['updatedAt'],
            1,
            null,
          ],
        );
      }
      if (send && httpBase != null) _queueFolder(id, httpBase);
      return;
    }
    final base = httpBase ?? (send ? _s3Base(e.key) : 0);
    final version = base + 1;
    final mutation = _uuid.v4();
    final now = _clock().millisecondsSinceEpoch;
    switch (kind) {
      case 'category':
        _s3Upsert(
          'categories',
          'id name color icon sort_order updated_at deleted_at version dirty',
          [
            id,
            p['name'],
            p['color'],
            p['icon'],
            p['sortOrder'],
            p['updatedAt'],
            p['deletedAt'],
            version,
            1,
          ],
        );
        if (!send) return;
        _enqueueCategoryMutation(
          TaskCategory(
            id: id,
            name: p['name'],
            color: p['color'],
            icon: p['icon'],
            sortOrder: p['sortOrder'],
            version: version,
            updatedAt: p['updatedAt'],
            deletedAt: p['deletedAt'],
          ),
          deleted: e.deleted,
        );
      case 'taskFilter':
        _s3Upsert(
          'saved_task_filters',
          'id name criteria_json updated_at deleted version dirty',
          [
            id,
            p['name'],
            jsonEncode(p['criteria']),
            p['updatedAt'],
            e.deleted ? 1 : 0,
            version,
            1,
          ],
        );
        if (!send) return;
        _enqueueFilterMutation(
          SavedTaskFilter(
            id: id,
            name: p['name'],
            criteria: TaskFilterCriteria.fromJson(p['criteria']),
            updatedAt: p['updatedAt'],
            version: version,
            deleted: e.deleted,
          ),
        );
      case 'project':
        _s3Upsert(
          'projects',
          'id name color icon sort_order archived folder_id folder_dirty updated_at version dirty',
          [
            id,
            p['name'],
            p['color'],
            p['icon'],
            p['sortOrder'],
            p['archived'] ? 1 : 0,
            p['folderId'],
            1,
            p['updatedAt'],
            version,
            1,
          ],
        );
        if (!send || id == 'inbox') return;
        final payload = {
          'id': id,
          'name': p['name'],
          'color': p['color'],
          'archived': p['archived'],
          'folderId': p['folderId'],
          'sort': p['sortOrder'],
          'mutationId': mutation,
          'baseVersion': base,
          'updatedAt': p['updatedAt'],
        };
        _db.execute(
          'INSERT INTO project_outbox(mutation_id,project_id,operation,base_version,payload,created_at) VALUES(?,?,?,?,?,?)',
          [
            mutation,
            id,
            base == 0 ? 'create' : 'update',
            base,
            jsonEncode(payload),
            now,
          ],
        );
      default:
        _requireOrganizerKind(kind);
        final data = kind == 'tag'
            ? {
                'projectId': p['projectId'],
                'name': p['name'],
                'color': p['color'],
                'deleted': e.deleted,
              }
            : p['data'] as Json;
        _s3Upsert(
          'organizer_documents',
          'kind id data_json updated_at deleted version dirty',
          [
            kind,
            id,
            jsonEncode(data),
            p['updatedAt'],
            e.deleted ? 1 : 0,
            version,
            1,
          ],
          conflict: 'kind,id',
        );
        if (!send) return;
        _db.execute(
          "INSERT INTO organizer_outbox(mutation_id,kind,document_id,base_version,payload,created_at,state) VALUES(?,?,?,?,?,?,'pending')",
          [
            mutation,
            kind,
            id,
            base,
            jsonEncode({...data, if (e.deleted) 'deleted': true}),
            now,
          ],
        );
    }
  }
}
