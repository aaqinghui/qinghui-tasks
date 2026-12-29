// Keep the pending keys in the existing per-target SQLite ledger.
// TEMP triggers collect the old and new owners on each connection. The outer
// business transaction persists one intent before COMMIT, never a network body.
import 'dart:convert';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';
import 'sync_ledger.dart';

class DeltaQueue {
  static final _installed = Expando<bool>();

  static void resume(Database db) {
    if (db
        .select(
          "SELECT 1 FROM sync_local_state WHERE name='delta:enabled' LIMIT 1",
        )
        .isNotEmpty) {
      attach(db);
    }
  }

  static void attach(Database db) {
    if (_installed[db] == true) return;
    db.execute(
      'CREATE TEMP TABLE IF NOT EXISTS delta_keys(kind TEXT,id TEXT,PRIMARY KEY(kind,id)) WITHOUT ROWID',
    );
    for (final entry in const {
      'tasks': 'task',
      'projects': 'project',
      'categories': 'category',
      'project_folders': 'projectFolder',
      'saved_task_filters': 'taskFilter',
      'organizer_documents': '',
      'task_tags': 'child',
      'reminders': 'child',
      'checklist_items': 'child',
      'task_extras': 'child',
      'task_repeat_configs': 'child',
      'task_occurrence_completions': 'child',
    }.entries) {
      for (final op in ['INSERT', 'UPDATE', 'DELETE']) {
        final sql = StringBuffer();
        for (final row in [
          if (op != 'INSERT') 'OLD',
          if (op != 'DELETE') 'NEW',
        ]) {
          final child = entry.value == 'child';
          final kind = entry.value.isEmpty
              ? '$row.kind'
              : "'${child ? 'task' : entry.value}'";
          final id = child ? '$row.task_id' : '$row.id';
          sql.write(
            'INSERT INTO delta_keys SELECT $kind,$id WHERE NOT EXISTS(SELECT 1 FROM delta_keys WHERE kind=$kind AND id=$id);',
          );
        }
        db.execute(
          '''CREATE TEMP TRIGGER IF NOT EXISTS qh_delta_${entry.key}_$op AFTER $op ON main.${entry.key}
          WHEN EXISTS (SELECT 1 FROM sync_authority a JOIN sync_local_state s ON a.source=s.source WHERE s.name='delta:enabled')
          BEGIN $sql END''',
        );
      }
    }
    _installed[db] = true;
  }

  static void finish(Database db) {
    if (_installed[db] != true) return;
    final rows = db.select('SELECT kind,id FROM delta_keys ORDER BY kind,id');
    if (rows.isEmpty) return;
    db.execute('DELETE FROM delta_keys');
    final ledger = SyncLedger(db);
    final source = ledger.lease.source;
    if (ledger.get(source, 'delta:enabled') == null) return;
    ledger.put(
      source,
      'delta:q:${const Uuid().v4()}',
      jsonEncode([
        for (final row in rows) jsonEncode([row['kind'], row['id']]),
      ]),
    );
  }

  static void discardReceiveKeys(Database db) {
    if (_installed[db] == true) db.execute('DELETE FROM delta_keys');
  }

  static Map<String, List<String>> pending(SyncLedger book, String source) => {
    for (final row in book.db.select(
      "SELECT name,value FROM sync_local_state WHERE source=? AND name GLOB 'delta:q:*'",
      [source],
    ))
      row['name'] as String: List<String>.from(
        jsonDecode(row['value'] as String),
      ),
  };

  static void confirm(SyncLedger book, String source, Iterable<String> ids) {
    for (final id in ids) {
      if (id.startsWith('delta:q:')) book.put(source, id, null);
    }
  }
}
