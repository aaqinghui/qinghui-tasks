// Materialize a confirmed three-way comparison without treating a file clock
// as a server version. Preserve the superseded intent before rebuilding the
// unsent queue. Any ambiguous or in-flight request precludes this transaction.
part of 'task_repository.dart';

const _tables = <String, String>{
  'task': 'tasks',
  'project': 'projects',
  'category': 'categories',
  'projectFolder': 'project_folders',
  'taskFilter': 'saved_task_filters',
};

extension HttpTargetRepository on TaskRepository {
  Map<KeyId, int> entityVersions() {
    final result = <KeyId, int>{};
    for (final t in _tables.entries) {
      for (final row in _db.select('SELECT id,version FROM ${t.value}')) {
        result[(t.key, row['id'] as String)] = row['version'] as int;
      }
    }
    for (final row in _db.select(
      'SELECT kind,id,version FROM organizer_documents',
    )) {
      result[(row['kind'] as String, row['id'] as String)] =
          row['version'] as int;
    }
    return result;
  }

  void _setHttpVersion(KeyId k, int version, bool sending) {
    final table = _tables[k.$1] ?? 'organizer_documents';
    final byKind = table == 'organizer_documents';
    _db.execute(
      "UPDATE $table SET version=?,dirty=?${table == 'projects' ? ',folder_dirty=?' : ''} WHERE id=?${byKind ? ' AND kind=?' : ''}",
      [
        version,
        sending ? 1 : 0,
        if (table == 'projects') sending ? 1 : 0,
        k.$2,
        if (byKind) k.$1,
      ],
    );
  }

  /// Executes only after a second verified read and explicit destination consent.
  void rebaseHttp({
    required Payloads local,
    required Payloads remote,
    required Map<KeyId, int> versions,
    required Set<KeyId> outbound,
    required Set<KeyId> inbound,
  }) {
    runInTransaction(() {
      final book = ledger;
      if (book.lease.channel != 'http' ||
          book.hasUnverified ||
          book.hasConflict) {
        throw const SyncScopeException('请先处理旧同步请求与冲突');
      }
      for (final table in httpQueues) {
        final rows = _db.select("SELECT * FROM $table WHERE state!='done'");
        if (rows.any((r) => r['state'] != 'pending')) {
          throw const SyncScopeException('请先核对未完成的服务器请求');
        }
        for (final r in rows) {
          book.put(
            book.httpSource,
            'superseded:${r['mutation_id']}',
            jsonEncode(Map<String, Object?>.from(r)),
          );
        }
        _db.execute("DELETE FROM $table WHERE state='pending'");
      }
      _db.execute('PRAGMA defer_foreign_keys=ON');
      // Metadata first. A task can reference a category or folder from this page.
      for (final k in {
        ...remote.keys,
        ...local.keys,
      }.where((k) => k.$1 != 'task')) {
        final send = outbound.contains(k);
        final p = send ? local[k] : remote[k];
        final base = versions[k] ?? 0;
        if (p == null) continue;
        final e = S3Entity(k, p, const {});
        if (send || inbound.contains(k)) {
          _s3Metadata(e, send: send, httpBase: base);
        }
        _setHttpVersion(k, send ? base + 1 : base.clamp(1, 0x7fffffff), send);
      }
      for (final k in {
        ...local.keys,
        ...remote.keys,
      }.where((k) => k.$1 == 'task')) {
        final base = versions[k] ?? 0;
        final r = remote[k];
        if (inbound.contains(k) && r != null) {
          // Apply a portable snapshot without scheduling an echo.
          final t = decodeTask(r, version: base);
          _s3Upsert(
            'tasks',
            'id title note project_id category_id parent_id status priority pinned due_date due_time end_date end_time timezone sort_order created_at updated_at completed_at deleted_at purged_at version dirty url repeat_kind repeat_interval repeat_until kanban_column_id',
            _taskParameters(t),
          );
          _replaceRelations(t);
          _db.execute(
            'DELETE FROM task_occurrence_completions WHERE task_id=?',
            [t.id],
          );
          for (final day in t.completedOccurrences) {
            _db.execute(
              'INSERT INTO task_occurrence_completions(task_id,occurrence_date,completed_at) VALUES(?,?,?)',
              [t.id, day, t.updatedAt.millisecondsSinceEpoch],
            );
          }
        }
        if (!outbound.contains(k)) {
          if (r != null) _setHttpVersion(k, base, false);
          continue;
        }
        final task = findById(k.$2)!;
        if (r?['purgedAt'] != null && !task.purged) {
          throw const SyncScopeException('任务已彻底清除，请另存新任务');
        }
        if (task.deleted && base == 0) {
          throw const SyncScopeException('不能在未知服务器版本上执行删除');
        }
        var version = base;
        if (!task.deleted && r?['deletedAt'] != null) {
          _enqueue(task, operation: 'restore', baseVersion: version++);
        }
        if (task.purged && r?['deletedAt'] == null) {
          _enqueue(
            task.copyWith(purgedAt: null),
            operation: 'delete',
            baseVersion: version++,
          );
        }
        _enqueue(
          task,
          operation: task.deleted ? 'delete' : 'upsert',
          baseVersion: version++,
        );
        _setHttpVersion(k, version, true);
      }
      if (_db.select('PRAGMA foreign_key_check').isNotEmpty) {
        throw const SyncApiException('同步数据存在无效关联，请先处理冲突');
      }
    });
  }
}
