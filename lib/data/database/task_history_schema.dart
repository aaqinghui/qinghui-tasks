// Local task history shares the dataset boundary of tasks and sync_state.
// Event bodies contain no user text. Text can expire independently of metadata.
// A device may bind this database to a single server workspace only.
import 'package:sqlite3/sqlite3.dart';

/// Creates the history store without manufacturing events for pre-upgrade rows.
void createTaskHistorySchema(Database db) {
  db.execute('''
    CREATE TABLE IF NOT EXISTS task_history_events(
      id TEXT PRIMARY KEY, operation_id TEXT NOT NULL, ordinal INTEGER NOT NULL,
      mutation_id TEXT NOT NULL,
      task_id TEXT, original_day TEXT, item_id TEXT, kind TEXT NOT NULL,
      project_before TEXT, project_after TEXT, committed INTEGER NOT NULL,
      occurred INTEGER NOT NULL, source TEXT NOT NULL, body TEXT NOT NULL,
      UNIQUE(operation_id,ordinal)
    );
    CREATE INDEX IF NOT EXISTS history_task ON task_history_events(task_id,original_day,committed DESC);
    CREATE INDEX IF NOT EXISTS history_mutation ON task_history_events(mutation_id, task_id);
    CREATE INDEX IF NOT EXISTS history_time ON task_history_events(committed DESC,operation_id DESC);
    CREATE INDEX IF NOT EXISTS history_before ON task_history_events(project_before,committed DESC);
    CREATE INDEX IF NOT EXISTS history_after ON task_history_events(project_after,committed DESC);
    CREATE INDEX IF NOT EXISTS history_complete_lookup ON task_history_events(project_after) WHERE kind='projectComplete';
    CREATE INDEX IF NOT EXISTS history_milestones ON task_history_events(project_after)
      WHERE kind IN ('projectComplete','projectReopen');
    CREATE INDEX IF NOT EXISTS history_identity ON task_history_events(task_id,item_id,kind,original_day);
    CREATE INDEX IF NOT EXISTS history_pending_entity ON sync_outbox(entity_id) WHERE state!='done';
    CREATE TABLE IF NOT EXISTS history_http_choices(
      task_id TEXT NOT NULL, base INTEGER NOT NULL, through INTEGER NOT NULL, decision TEXT NOT NULL,
      PRIMARY KEY(task_id,base,through)
    );
    CREATE TABLE IF NOT EXISTS history_http_boundaries(
      scope TEXT NOT NULL,task_id TEXT NOT NULL,base INTEGER NOT NULL,
      through INTEGER NOT NULL,decision TEXT NOT NULL,
      PRIMARY KEY(scope,task_id,base,through)
    );
    INSERT OR IGNORE INTO history_http_boundaries
      SELECT json_array(rtrim(s.server_url,'/'),s.workspace_id),c.task_id,c.base,c.through,c.decision
      FROM history_http_choices c JOIN sync_state s ON s.id=1
      WHERE s.server_url!='' AND s.workspace_id!='';
    DELETE FROM history_http_choices;
    CREATE TABLE IF NOT EXISTS history_verified_candidates(
      source TEXT NOT NULL,task_id TEXT NOT NULL,digest TEXT NOT NULL,
      PRIMARY KEY(source,task_id,digest)
    );
    CREATE TABLE IF NOT EXISTS history_verified_pages(
      source TEXT NOT NULL, fingerprint TEXT NOT NULL,
      PRIMARY KEY(source,fingerprint)
    );
    CREATE TABLE IF NOT EXISTS history_local_candidates(
      source TEXT NOT NULL,task_id TEXT NOT NULL,digest TEXT NOT NULL,
      PRIMARY KEY(source,task_id)
    );
    CREATE TABLE IF NOT EXISTS history_parents(
      parent TEXT NOT NULL,child TEXT NOT NULL REFERENCES task_history_events(id) ON DELETE CASCADE,
      PRIMARY KEY(parent,child)
    );
    CREATE INDEX IF NOT EXISTS history_child ON history_parents(child);
    INSERT OR IGNORE INTO history_parents(parent,child)
      SELECT j.value,e.id FROM task_history_events e, json_each(e.body,'\$.parents') j WHERE j.type='text';
    CREATE TABLE IF NOT EXISTS history_deferred_text(
      event_id TEXT PRIMARY KEY, body TEXT NOT NULL, expires INTEGER
    );
    CREATE TABLE IF NOT EXISTS history_outcomes(
      id TEXT PRIMARY KEY, task_id TEXT NOT NULL, reason TEXT NOT NULL, decision TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS history_candidates(
      source TEXT NOT NULL,task_id TEXT NOT NULL,digest TEXT NOT NULL,event_id TEXT NOT NULL,
      PRIMARY KEY(source,task_id,digest,event_id)
    );
    INSERT OR IGNORE INTO history_verified_candidates SELECT DISTINCT source,task_id,digest FROM history_candidates;
    CREATE TABLE IF NOT EXISTS history_remote_entities(
      kind TEXT NOT NULL, id TEXT NOT NULL,PRIMARY KEY(kind,id)
    );
    CREATE TABLE IF NOT EXISTS history_s3_gc(
      source TEXT NOT NULL, writer TEXT NOT NULL, digest TEXT NOT NULL,
      PRIMARY KEY(source,writer,digest)
    );
    CREATE TABLE IF NOT EXISTS history_fence(
      id INTEGER PRIMARY KEY CHECK(id=1), epoch INTEGER NOT NULL
    );
    INSERT OR IGNORE INTO history_fence VALUES(1,0);
    CREATE TABLE IF NOT EXISTS task_history_blobs(
      id TEXT PRIMARY KEY, value TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS task_history_versions(
      event_id TEXT PRIMARY KEY REFERENCES task_history_events(id) ON DELETE CASCADE,
      previous TEXT REFERENCES task_history_blobs(id),
      current TEXT REFERENCES task_history_blobs(id),
      expires INTEGER
    );
    CREATE INDEX IF NOT EXISTS history_expiry ON task_history_versions(expires);
    CREATE INDEX IF NOT EXISTS history_previous ON task_history_versions(previous);
    CREATE INDEX IF NOT EXISTS history_current ON task_history_versions(current);
    CREATE TABLE IF NOT EXISTS task_history_redactions(
      kind TEXT NOT NULL,target TEXT NOT NULL, PRIMARY KEY(kind,target)
    );
    CREATE TABLE IF NOT EXISTS task_history_pending_purge(
      task_id TEXT PRIMARY KEY, purge_at INTEGER NOT NULL, deadline INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS task_history_settings(
      name TEXT PRIMARY KEY, value TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS task_history_delivery(
      target TEXT NOT NULL, object_id TEXT NOT NULL, state TEXT NOT NULL,
      PRIMARY KEY(target,object_id)
    );
  ''');
}
