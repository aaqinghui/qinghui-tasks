// All habit facts share a stable row envelope but live in separate tables.
// The operation journal and the visible rows are committed by the same writer.
// Target-specific cursors and local privacy grants must never enter backups.
import 'package:sqlite3/sqlite3.dart';

const habitTables = {
  'habit': 'habits',
  'rule': 'habit_rules',
  'break': 'habit_breaks',
  'day': 'habit_days',
  'entry': 'habit_entries',
  'note': 'habit_notes',
  'setting': 'habit_settings',
};

/// Install the habit store in the existing application's transaction.
void migrateHabits(Database db) {
  for (final table in habitTables.values) {
    db.execute('''CREATE TABLE IF NOT EXISTS $table(
 id TEXT PRIMARY KEY, habit_id TEXT NOT NULL, day TEXT NOT NULL,
 value TEXT NOT NULL, stamp TEXT NOT NULL)''');
    db.execute(
      'CREATE INDEX IF NOT EXISTS ${table}_by_day ON $table(day, habit_id)',
    );
    db.execute(
      'CREATE INDEX IF NOT EXISTS ${table}_by_habit ON $table(habit_id, day)',
    );
  }
  db.execute('''CREATE TABLE IF NOT EXISTS habit_operations(
 seq INTEGER PRIMARY KEY AUTOINCREMENT,id TEXT NOT NULL UNIQUE,
 scope TEXT NOT NULL,request TEXT NOT NULL,changes TEXT NOT NULL,
 origin TEXT NOT NULL, receipt TEXT NOT NULL)''');
  db.execute(
    'CREATE INDEX IF NOT EXISTS habit_ops_scope ON habit_operations(scope,seq)',
  );
  db.execute('''CREATE TABLE IF NOT EXISTS habit_sync_state(
 target TEXT NOT NULL,scope TEXT NOT NULL,name TEXT NOT NULL,
 value TEXT NOT NULL, PRIMARY KEY(target,scope,name))''');
  db.execute('''CREATE TABLE IF NOT EXISTS habit_note_scope(
 id TEXT PRIMARY KEY,batch TEXT NOT NULL)''');
  db.execute('''CREATE TABLE IF NOT EXISTS habit_note_grants(
 target TEXT NOT NULL,batch TEXT NOT NULL,PRIMARY KEY(target,batch))''');
  db.execute('''CREATE TABLE IF NOT EXISTS habit_conflicts(
 target TEXT NOT NULL, scope TEXT NOT NULL, id TEXT NOT NULL,
 candidate TEXT NOT NULL, PRIMARY KEY(target,scope,id))''');
}
