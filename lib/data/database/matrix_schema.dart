// One SQLite dataset is locked to its verified HTTP principal by SyncLedger.
// The local undo preimage and independently verified fallback never leave it.
// Triggers invalidate comparisons across Flutter and file-merge isolates.
import 'package:sqlite3/sqlite3.dart';

void migrateMatrix(Database db) {
  db.execute('''CREATE TABLE IF NOT EXISTS matrix_rule_sets(
 dataset TEXT PRIMARY KEY, revision INTEGER NOT NULL,
 document TEXT, verified TEXT, digest TEXT, previous TEXT,
 undo_revision INTEGER, mutation TEXT, exposed INTEGER NOT NULL DEFAULT 0)''');
  db.execute('''CREATE TABLE IF NOT EXISTS matrix_rule_commands(
 dataset TEXT NOT NULL, command TEXT NOT NULL, intent TEXT NOT NULL, revision INTEGER NOT NULL,
 PRIMARY KEY(dataset, command))''');
  for (final op in ['INSERT', 'UPDATE', 'DELETE']) {
    db.execute(
      '''CREATE TRIGGER IF NOT EXISTS matrix_revision_$op AFTER $op ON matrix_rule_sets
 BEGIN UPDATE sync_authority SET revision=revision+1 WHERE id=1; END''',
    );
  }
}
