// The SQLite database is the boundary of a portable data set. Only opaque
// target fingerprints are stored here. Scope changes revoke stale work even
// across isolates; secrets live in the platform credential store.
import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

const httpQueues = [
  'sync_outbox',
  'project_outbox',
  'metadata_outbox',
  'organizer_outbox',
];

/// Installs the ledger in the same transaction as the SQLite schema version.
void migrateSyncLedger(Database db, {required bool upgrade}) {
  db.execute('''CREATE TABLE IF NOT EXISTS sync_authority (
 id INTEGER PRIMARY KEY CHECK(id=1), dataset TEXT NOT NULL, channel TEXT NOT NULL DEFAULT '',
 source TEXT NOT NULL DEFAULT '', phase TEXT NOT NULL, epoch INTEGER NOT NULL DEFAULT 0,
 revision INTEGER NOT NULL DEFAULT 0, http_source TEXT NOT NULL DEFAULT ''
 )''');
  db.execute('''CREATE TABLE IF NOT EXISTS sync_local_state (
 source TEXT NOT NULL, name TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY(source,name)
 )''');
  db.execute('''CREATE TABLE IF NOT EXISTS sync_attempt (
 queue TEXT NOT NULL, request_id TEXT NOT NULL, source TEXT NOT NULL, frozen TEXT NOT NULL,
 legacy INTEGER NOT NULL, PRIMARY KEY(queue,request_id)
 )''');
  final fresh = db.select('SELECT 1 FROM sync_authority').isEmpty;
  if (fresh) {
    db.execute('INSERT INTO sync_authority(id,dataset,phase) VALUES(1,?,?)', [
      const Uuid().v4(),
      upgrade ? 'unconfirmed' : 'new',
    ]);
  }
  final bound = db
      .select(
        "SELECT 1 FROM sync_state WHERE workspace_id!='' OR server_url!=''",
      )
      .isNotEmpty;
  for (final queue in httpQueues) {
    if (fresh && upgrade && bound) {
      for (final row in db.select(
        "SELECT * FROM $queue WHERE state IN ('pending','inflight')",
      )) {
        db.execute("INSERT OR IGNORE INTO sync_attempt VALUES(?,?,'',?,1)", [
          queue,
          row['mutation_id'],
          jsonEncode(Map<String, Object?>.from(row)),
        ]);
      }
    }
    // Only a terminal, local acknowledgement releases an immutable request.
    db.execute(
      """CREATE TRIGGER IF NOT EXISTS ${queue}_acked AFTER UPDATE OF state ON $queue
     WHEN NEW.state IN ('done','conflict') BEGIN
     DELETE FROM sync_attempt WHERE queue='$queue' AND request_id=NEW.mutation_id AND legacy=0;
     END""",
    );
  }
  for (final table in const [
    'tasks',
    'projects',
    'categories',
    'project_folders',
    'organizer_documents',
    'saved_task_filters',
    'task_occurrence_completions',
    'task_repeat_configs',
    'task_extras',
    'checklist_items',
    'task_tags',
    'reminders',
  ]) {
    for (final op in const ['INSERT', 'UPDATE', 'DELETE']) {
      db.execute(
        '''CREATE TRIGGER IF NOT EXISTS sync_revision_${table}_$op AFTER $op ON $table BEGIN
       UPDATE sync_authority SET revision=revision+1 WHERE id=1;
       END''',
      );
    }
  }
}

/// A lease holds the original database and destination, never just a channel.
typedef SyncLease = ({
  String dataset,
  String channel,
  String source,
  int epoch,
});

class SyncScopeException implements Exception {
  const SyncScopeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Durable, source-scoped state shared by foreground sync and the merge isolate.
class SyncLedger {
  const SyncLedger(this.db);
  final Database db;
  Row get _row => db.select('SELECT * FROM sync_authority WHERE id=1').single;
  SyncLease get lease {
    final r = _row;
    return (
      dataset: r['dataset'] as String,
      channel: r['channel'] as String,
      source: r['source'] as String,
      epoch: r['epoch'] as int,
    );
  }

  int get revision => _row['revision'] as int;
  String get phase => _row['phase'] as String;
  String get httpSource => _row['http_source'] as String;
  bool get active => phase == 'active';
  bool get fresh => phase == 'new';

  /// Expiry is recorded in the same database as the operation, including
  /// across restarts. A manual transfer must not advertise a revocable purge.
  int get undoWait {
    var wait = 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final r in db.select(
      "SELECT name,value FROM sync_local_state WHERE source='undo'",
    )) {
      final id = r['name'] as String;
      final delta = (jsonDecode(r['value'] as String)['until'] as int) - now;
      if (delta > wait) wait = delta;
      if (delta <= 0) {
        put('purge', id, 'final');
        put('undo', id, null);
      }
    }
    return wait;
  }

  bool get hasUnverified =>
      db.select('SELECT 1 FROM sync_attempt LIMIT 1').isNotEmpty;
  bool get hasLegacy =>
      db.select('SELECT 1 FROM sync_attempt WHERE legacy=1 LIMIT 1').isNotEmpty;
  bool get hasConflict =>
      db.select('SELECT 1 FROM sync_conflicts LIMIT 1').isNotEmpty ||
      db
          .select("SELECT 1 FROM s3_state WHERE conflicts_json!='[]' LIMIT 1")
          .isNotEmpty;
  bool get hasUpload => db
      .select("SELECT 1 FROM sync_local_state WHERE name='upload' LIMIT 1")
      .isNotEmpty;
  int get pending => httpQueues.fold<int>(
    0,
    (n, q) =>
        n +
        (db
                .select("SELECT COUNT(*) AS n FROM $q WHERE state='pending'")
                .single['n']
            as int),
  );
  String? get(String source, String name) =>
      db.select(
            'SELECT value FROM sync_local_state WHERE source=? AND name=?',
            [source, name],
          ).firstOrNull?['value']
          as String?;
  void put(String source, String name, String? value) {
    if (value == null) {
      db.execute('DELETE FROM sync_local_state WHERE source=? AND name=?', [
        source,
        name,
      ]);
    } else {
      db.execute(
        'INSERT OR REPLACE INTO sync_local_state(source,name,value) VALUES(?,?,?)',
        [source, name, value],
      );
    }
  }

  void clearPrefix(String source, String prefix) => db.execute(
    'DELETE FROM sync_local_state WHERE source=? AND substr(name,1,?)=?',
    [source, prefix.length, prefix],
  );
  bool permits(String channel, String source) =>
      active && lease.channel == channel && lease.source == source;
  void guard(SyncLease ticket) {
    if (lease != ticket || !(active || phase == 'installing')) {
      throw const SyncScopeException('同步目标已变化，请重新确认');
    }
  }

  /// A change of authority must never carry profile consent to a new target.
  void revokeNickname(String source) {
    if (source.isEmpty) return;
    for (final k in [
      'grant',
      'first',
      'pending',
      'choice',
      'conflict',
      'flight',
      'issue',
    ]) {
      put(source, 'nick.$k', null);
    }
  }

  void checkSwitch(String channel, String source, {String? renewing}) {
    if (channel == 'http' && httpSource.isNotEmpty && httpSource != source) {
      throw const SyncScopeException('服务器实例、账号或工作区已变化，旧数据已隔离');
    }
    if (lease.channel == channel && lease.source == source) return;
    final previous = lease.source;
    if (get(previous, 'nick.grant') != null &&
        (get(previous, 'nick.flight') != null ||
            get(previous, 'nick.conflict') != null)) {
      throw const SyncScopeException('请先核对昵称同步或关闭昵称授权');
    }
    if (get(previous, 'matrix:sealed') == null &&
        (get(previous, 'matrix:flight') != null ||
            get(previous, 'matrix:conflict') != null)) {
      throw const SyncScopeException('请先核对原位置的矩阵方案或未确认上传');
    }
    if (db.select("SELECT 1 FROM habit_conflicts WHERE target=? LIMIT 1", [
          previous,
        ]).isNotEmpty ||
        db.select(
          "SELECT 1 FROM habit_sync_state WHERE target=? AND name IN ('flight','httpFlight') LIMIT 1",
          [previous],
        ).isNotEmpty) {
      throw const SyncScopeException('请先核对原位置的习惯冲突或未确认上传');
    }
    if (hasUnverified &&
        !(channel == 'http' && (httpSource.isEmpty || httpSource == source))) {
      throw const SyncScopeException('请先核对原服务器的待确认请求');
    }
    // Renewal is allowed to reconcile only this exact file scope. Foreign
    // pending uploads, HTTP conflicts and independent grants still block it.
    if (renewing != null &&
        renewing == previous &&
        lease.channel == channel &&
        get(previous, 'delta:enabled') != null &&
        db.select(
          "SELECT 1 FROM sync_local_state WHERE name='upload' AND source!=? LIMIT 1",
          [previous],
        ).isEmpty &&
        db.select(
          "SELECT 1 FROM s3_state WHERE conflicts_json!='[]' AND source!=? LIMIT 1",
          [previous],
        ).isEmpty &&
        db.select('SELECT 1 FROM sync_conflicts LIMIT 1').isEmpty) {
      return;
    }
    if (hasUpload || hasConflict) {
      throw const SyncScopeException('请先核对原目标的上传或冲突');
    }
  }

  SyncLease begin(
    String channel,
    String source, {
    required SyncLease previous,
    required int revision,
    String? renewing,
  }) {
    if (previous != lease || revision != this.revision) {
      throw const SyncScopeException('同步内容已变化，请重新确认');
    }
    checkSwitch(channel, source, renewing: renewing);
    if (previous.source != source) {
      revokeNickname(previous.source);
      revokeNickname(source);
      // Reconfirm navigation before adopting a different destination's order.
      put(source, 'navigation:grant', null);
      put(source, 'matrix:grant', null);
      put(source, 'matrix:epoch', const Uuid().v4());
      final grant = get(source, 'habitGrant:journal');
      if (grant != null) {
        db.execute('DELETE FROM habit_note_grants WHERE target=?', [grant]);
        put(source, 'habitGrant:journal', null);
      }
    }
    db.execute(
      """UPDATE sync_authority SET channel=?,source=?,phase='installing',epoch=epoch+1,
     http_source=CASE WHEN ?='http' THEN ? ELSE http_source END WHERE id=1 AND epoch=? AND revision=?""",
      [channel, source, channel, source, previous.epoch, revision],
    );
    if (db.updatedRows != 1) throw const SyncScopeException('同步内容已变化，请重新确认');
    return lease;
  }

  void complete(SyncLease ticket) {
    guard(ticket);
    db.execute(
      "UPDATE sync_authority SET phase='active' WHERE id=1 AND epoch=?",
      [ticket.epoch],
    );
  }

  void pause({SyncLease? expected}) {
    if (expected != null && expected != lease) return;
    db.execute(
      "UPDATE sync_authority SET phase='paused',epoch=epoch+1 WHERE id=1",
    );
  }

  /// Requires an authenticated surviving session and explicit user approval.
  /// Re-arm original intents only after every frozen row passed the comparison.
  void authorizeLegacy(SyncLease ticket, {required bool continuous}) {
    guard(ticket);
    if (ticket.channel != 'http' ||
        !continuous ||
        httpSource != ticket.source) {
      throw const SyncScopeException('无法确认原服务器身份，请保留备份并恢复原会话');
    }
    final rows = db.select('SELECT * FROM sync_attempt WHERE legacy=1');
    for (final row in rows) {
      final table = row['queue'] as String;
      if (!httpQueues.contains(table)) {
        throw const SyncScopeException('旧版队列类型无效');
      }
      final frozen = jsonDecode(row['frozen'] as String) as Map;
      final current = db.select("SELECT * FROM $table WHERE mutation_id=?", [
        row['request_id'],
      ]).firstOrNull;
      if (current == null ||
          current['state'] != 'pending' ||
          frozen.entries.any((e) => e.value != current[e.key])) {
        throw const SyncScopeException('原请求内容无法核实，已保留旧队列');
      }
    }
    db.execute('UPDATE sync_attempt SET source=?,legacy=0 WHERE legacy=1', [
      ticket.source,
    ]);
  }

  void rejectAttempt(String table, String id) {
    db.execute(
      'DELETE FROM sync_attempt WHERE queue=? AND request_id=? AND legacy=0',
      [table, id],
    );
  }

  /// Never infer that legacy pending rows have not reached their server.
  void beforeHttp(String table, Iterable<String> ids) {
    if (!httpQueues.contains(table)) throw ArgumentError.value(table);
    final ticket = lease;
    if (ticket.channel != 'http') throw const SyncScopeException('清辉服务器同步已暂停');
    guard(ticket);
    for (final id in ids) {
      final row = db.select(
        "SELECT * FROM $table WHERE mutation_id=? AND state='pending'",
        [id],
      ).firstOrNull;
      if (row == null) throw const SyncScopeException('请求已变化，请重新同步');
      final old = db.select(
        'SELECT * FROM sync_attempt WHERE queue=? AND request_id=?',
        [table, id],
      ).firstOrNull;
      if (old != null) {
        final prev = jsonDecode(old['frozen'] as String) as Map;
        if (old['legacy'] == 1 ||
            old['source'] != ticket.source ||
            prev['payload'] != row['payload'] ||
            prev['base_version'] != row['base_version']) {
          throw const SyncScopeException('旧请求待核实，请先检查原同步目标');
        }
        continue;
      }
      db.execute('INSERT INTO sync_attempt VALUES(?,?,?,?,0)', [
        table,
        id,
        ticket.source,
        jsonEncode(Map<String, Object?>.from(row)),
      ]);
    }
  }
}
