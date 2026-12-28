// Import history is local and scoped to the active dataset. File calendars
// have their own content and revision independent of the task sync queues.
// Tables are installed in the same migration as the schedule reminder flag.
import 'package:sqlite3/sqlite3.dart';

/// Retain rollback evidence and identifiers, never raw source documents.
void migrateTransferTables(Database db) {
  db.execute(
    '''CREATE TABLE IF NOT EXISTS transfer_batches(
    dataset TEXT NOT NULL, id TEXT PRIMARY KEY, kind TEXT NOT NULL, created INTEGER NOT NULL,
    digest TEXT NOT NULL, added INTEGER NOT NULL, skipped INTEGER NOT NULL DEFAULT 0,
    invalid INTEGER NOT NULL DEFAULT 0, converted INTEGER NOT NULL DEFAULT 0, undone INTEGER NOT NULL DEFAULT 0)''',
  );
  db.execute('''CREATE TABLE IF NOT EXISTS transfer_members(
    batch TEXT NOT NULL REFERENCES transfer_batches(id) ON DELETE CASCADE,
    entity TEXT NOT NULL, original TEXT NOT NULL, signature TEXT NOT NULL,
    PRIMARY KEY(batch,entity))''');
  db.execute(
    'CREATE INDEX IF NOT EXISTS transfer_source ON transfer_members(original)',
  );
  db.execute(
    'CREATE INDEX IF NOT EXISTS transfer_entity ON transfer_members(entity)',
  );
  db.execute('''CREATE TABLE IF NOT EXISTS file_calendars(
    dataset TEXT NOT NULL, id TEXT PRIMARY KEY, name TEXT NOT NULL,
    content TEXT NOT NULL, color TEXT NOT NULL, visibility TEXT NOT NULL,
    version INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)''');
  db.execute('''CREATE TABLE IF NOT EXISTS device_calendar_choices(
    dataset TEXT NOT NULL, source TEXT NOT NULL, name TEXT NOT NULL, color TEXT NOT NULL,
    visibility TEXT NOT NULL, PRIMARY KEY(dataset,source))''');
  for (final op in ['INSERT', 'UPDATE', 'DELETE']) {
    db.execute(
      '''CREATE TRIGGER IF NOT EXISTS sync_revision_file_calendars_$op AFTER $op ON file_calendars
     BEGIN UPDATE sync_authority SET revision=revision+1 WHERE id=1; END''',
    );
  }
}

/// Group membership survives the 30-day history window and is retained
/// until all guarded requests have a terminal receipt. No task body is copied.
void migrateTransferReview(Database db) {
  db.execute(
    '''CREATE TABLE IF NOT EXISTS transfer_undo(
    request TEXT PRIMARY KEY, group_id TEXT NOT NULL, batch TEXT NOT NULL,
    entity TEXT NOT NULL, parent TEXT, original_version INTEGER NOT NULL,
    channel TEXT NOT NULL, target TEXT NOT NULL, confirmed INTEGER NOT NULL DEFAULT 0)''',
  );
  db.execute(
    'CREATE INDEX IF NOT EXISTS transfer_undo_group ON transfer_undo(group_id)',
  );
  db.execute(
    'CREATE INDEX IF NOT EXISTS transfer_undo_entity ON transfer_undo(entity)',
  );
  db.execute(
    '''CREATE TABLE IF NOT EXISTS transfer_undo_result(
    batch TEXT PRIMARY KEY,removed INTEGER NOT NULL,edited INTEGER NOT NULL,
    referenced INTEGER NOT NULL,conflicts INTEGER NOT NULL,missing INTEGER NOT NULL)''',
  );
  db.execute('''CREATE TABLE IF NOT EXISTS calendar_match_keys(
    dataset TEXT NOT NULL,calendar TEXT NOT NULL,slot TEXT NOT NULL,digest TEXT NOT NULL,
    PRIMARY KEY(dataset,calendar,slot))''');
  db.execute(
    '''CREATE TRIGGER IF NOT EXISTS forget_calendar_keys AFTER UPDATE OF deleted ON file_calendars
   WHEN NEW.deleted=1 BEGIN DELETE FROM calendar_match_keys WHERE dataset=NEW.dataset AND calendar=NEW.id; END''',
  );
}
