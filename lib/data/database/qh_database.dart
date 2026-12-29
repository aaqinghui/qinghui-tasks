// Direct SQLite storage and ordered schema migrations.
// Every version upgrade must be repeatable, transaction-safe and preserve data;
// the pinned sqlite3 2.x native library boundary is recorded in ADR 0001.
import 'package:sqlite3/sqlite3.dart';
import 'sync_ledger.dart';
import 'delta_queue.dart';
import 'matrix_schema.dart';
import 'task_history_schema.dart';
import 'habit_schema.dart';
import 'transfer_tables.dart';

class NewerTaskDatabase extends StateError {
  NewerTaskDatabase(this.version)
    : super(
        'Database schema $version is newer than supported ${QhDatabase.schemaVersion}',
      );

  final int version;
}

class QhDatabase {
  QhDatabase._(this.raw, this.location);

  factory QhDatabase.open(String path) {
    final database = sqlite3.open(path);
    try {
      database.execute('PRAGMA journal_mode = WAL');
      database.execute('PRAGMA synchronous = NORMAL');
      database.execute('PRAGMA foreign_keys = ON');
      database.execute('PRAGMA busy_timeout = 5000');
      final result = QhDatabase._(database, path);
      result._migrate();
      DeltaQueue.resume(database);
      return result;
    } catch (_) {
      database.dispose();
      rethrow;
    }
  }

  /// Read-only report connection. It never migrates or seeds a database.
  factory QhDatabase.snapshot(String path) {
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      db.execute('PRAGMA busy_timeout = 5000');
      db.execute('BEGIN');
      final snapshot = QhDatabase._(db, path);
      if (snapshot.userVersion != schemaVersion) throw StateError('数据库版本已变化');
      return snapshot;
    } catch (_) {
      db.dispose();
      rethrow;
    }
  }

  factory QhDatabase.inMemory() {
    final database = sqlite3.openInMemory();
    database.execute('PRAGMA foreign_keys = ON');
    final result = QhDatabase._(database, ':memory:');
    result._migrate();
    return result;
  }

  static const schemaVersion = 23;

  /// Opaque identity shared by nested commands until commit or rollback.
  Object? get transactionScope => _transactionScope;
  Object? _transactionScope;
  Object? _lastCommittedScope;

  /// Identifies the most recent successful local transaction for immediate undo.
  Object? get lastCommittedScope => _lastCommittedScope;

  final Database raw;
  final String location;
  bool _inTransaction = false;

  void _migrate() {
    final current =
        raw.select('PRAGMA user_version').single.values.first! as int;
    if (current > schemaVersion) {
      throw NewerTaskDatabase(current);
    }
    if (current == schemaVersion) {
      _seedDefaults();
      return;
    }

    transaction(() {
      if (current < 1) {
        _createVersionOne();
      }
      if (current < 2) {
        _migrateToVersionTwo();
      }
      if (current < 3) {
        _migrateToVersionThree();
      }
      if (current < 4) {
        _migrateToVersionFour();
      }
      if (current < 5) {
        _migrateToVersionFive();
      }
      if (current < 6) {
        _migrateToVersionSix();
      }
      if (current < 7) {
        _migrateToVersionSeven();
      }
      if (current < 8) {
        _migrateToVersionEight();
      }
      if (current < 9) {
        _migrateToVersionNine();
      }
      if (current < 10) {
        _migrateToVersionTen();
      }
      if (current < 11) {
        _migrateToVersionEleven();
      }
      if (current < 12) {
        _migrateToVersionTwelve();
      }
      if (current < 13) {
        _migrateToVersionThirteen();
      }
      if (current < 14) {
        // v13 keeps the parent only. A feed may have zero children, including
        // while offline before its first successful metadata refresh.
        _ensureColumn(
          'external_calendar_subscriptions',
          'sync_failed',
          'INTEGER NOT NULL DEFAULT 0',
        );
        _ensureColumn(
          'external_calendar_subscriptions',
          'calendars_json',
          "TEXT NOT NULL DEFAULT '[]'",
        );
      }
      if (current < 15) {
        // One active source. Business rows and causal baselines commit together.
        raw.execute('''CREATE TABLE IF NOT EXISTS s3_state (
          source TEXT PRIMARY KEY, state_json TEXT NOT NULL,
          conflicts_json TEXT NOT NULL
        )''');
        raw.execute('''CREATE TABLE IF NOT EXISTS s3_decisions (
          id INTEGER PRIMARY KEY, source TEXT NOT NULL, resolved_at INTEGER NOT NULL,
          conflict_json TEXT NOT NULL, resolution_json TEXT NOT NULL
        )''');
      }
      // The v17–v21 development builds introduced transfer, history and
      // habits independently. Inspect the physical schema and keep the
      // current authority. Reinstall ledger triggers after rebuilding rows.
      if (current < 22) {
        _ensureColumn(
          'task_extras',
          'schedule_reminder_enabled',
          'INTEGER NOT NULL DEFAULT 1',
        );
        // Received occurrences carry an original date but no completion instant.
        // Keep historical values for audit without treating them as verified.
        final columns = raw.select(
          'PRAGMA table_info(task_occurrence_completions)',
        );
        if (columns.any(
          (c) => c['name'] == 'completed_at' && c['notnull'] == 1,
        )) {
          raw.execute(
            'ALTER TABLE task_occurrence_completions RENAME TO old_occurrence_completions',
          );
          raw.execute('''CREATE TABLE task_occurrence_completions(
             task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
             occurrence_date TEXT NOT NULL, completed_at INTEGER,
             historical_time INTEGER, PRIMARY KEY(task_id,occurrence_date))''');
          raw.execute(
            '''INSERT INTO task_occurrence_completions(task_id,occurrence_date,historical_time)
            SELECT task_id,occurrence_date,completed_at FROM old_occurrence_completions''',
          );
          raw.execute('DROP TABLE old_occurrence_completions');
        }
        migrateSyncLedger(raw, upgrade: current > 0);
        createTaskHistorySchema(raw);
        migrateHabits(raw);
        migrateTransferTables(raw);
        migrateTransferReview(raw);
        _ensureColumn(
          'external_calendar_subscriptions',
          'source_sync_at',
          'TEXT',
        );
        _ensureColumn('external_events_cache', 'start_utc', 'TEXT');
        _ensureColumn('external_events_cache', 'end_utc', 'TEXT');
      }
      if (current < 23) migrateMatrix(raw);
      raw.execute('PRAGMA user_version = $schemaVersion');
    });
    _seedDefaults();
  }

  void _createVersionOne() {
    raw.execute('''
      CREATE TABLE tasks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL CHECK(length(trim(title)) > 0),
        note TEXT NOT NULL DEFAULT '',
        project_id TEXT NOT NULL DEFAULT 'inbox',
        category_id TEXT NOT NULL DEFAULT 'life',
        parent_id TEXT,
        status TEXT NOT NULL DEFAULT 'open'
          CHECK(status IN ('open', 'completed', 'cancelled')),
        priority TEXT NOT NULL DEFAULT 'none'
          CHECK(priority IN ('none', 'low', 'medium', 'high')),
        pinned INTEGER NOT NULL DEFAULT 0 CHECK(pinned IN (0, 1)),
        due_date TEXT,
        due_time INTEGER CHECK(due_time IS NULL OR due_time BETWEEN 0 AND 1439),
        end_date TEXT,
        end_time INTEGER CHECK(end_time IS NULL OR end_time BETWEEN 0 AND 1439),
        timezone TEXT NOT NULL DEFAULT 'Asia/Shanghai',
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        completed_at INTEGER,
        deleted_at INTEGER,
        purged_at INTEGER,
        version INTEGER NOT NULL DEFAULT 1 CHECK(version > 0),
        dirty INTEGER NOT NULL DEFAULT 1 CHECK(dirty IN (0, 1)),
        url TEXT NOT NULL DEFAULT '',
        FOREIGN KEY(parent_id) REFERENCES tasks(id)
      )
    ''');
    raw.execute(
      'CREATE INDEX tasks_schedule_idx ON tasks(deleted_at, purged_at, status, due_date)',
    );
    raw.execute(
      'CREATE INDEX tasks_project_idx ON tasks(project_id, deleted_at, purged_at)',
    );
    raw.execute('''
      CREATE TABLE checklist_items (
        id TEXT PRIMARY KEY,
        task_id TEXT NOT NULL,
        title TEXT NOT NULL,
        completed INTEGER NOT NULL DEFAULT 0 CHECK(completed IN (0, 1)),
        sort_order INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
      )
    ''');
    raw.execute(
      'CREATE INDEX checklist_task_idx ON checklist_items(task_id, sort_order)',
    );
    raw.execute('''
      CREATE TABLE reminders (
        id TEXT PRIMARY KEY,
        task_id TEXT NOT NULL,
        minute_of_day INTEGER NOT NULL CHECK(minute_of_day BETWEEN 0 AND 1439),
        anchor TEXT NOT NULL DEFAULT 'scheduled',
        FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
      )
    ''');
    raw.execute(
      'CREATE INDEX reminders_task_idx ON reminders(task_id, minute_of_day)',
    );
    raw.execute('''
      CREATE TABLE task_tags (
        task_id TEXT NOT NULL,
        tag_name TEXT NOT NULL,
        PRIMARY KEY(task_id, tag_name),
        FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
      )
    ''');
    raw.execute('''
      CREATE TABLE projects (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color TEXT NOT NULL,
        icon TEXT NOT NULL DEFAULT '',
        sort_order INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        version INTEGER NOT NULL DEFAULT 1
      )
    ''');
    raw.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color TEXT NOT NULL,
        icon TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');
    raw.execute('''
      CREATE TABLE sync_outbox (
        mutation_id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL CHECK(operation IN ('upsert', 'delete')),
        base_version INTEGER NOT NULL,
        workspace_id TEXT NOT NULL DEFAULT 'local',
        payload TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        state TEXT NOT NULL DEFAULT 'pending'
          CHECK(state IN ('pending', 'inflight', 'done')),
        attempt_count INTEGER NOT NULL DEFAULT 0
      )
    ''');
    raw.execute(
      'CREATE INDEX outbox_pending_idx ON sync_outbox(state, created_at)',
    );
    raw.execute('''
      CREATE TABLE command_receipts (
        command_id TEXT PRIMARY KEY,
        payload_hash TEXT NOT NULL,
        result_json TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE agent_operations (
        operation_id TEXT PRIMARY KEY,
        payload_hash TEXT NOT NULL,
        result_json TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
  }

  void _migrateToVersionTwo() {
    raw.execute('DROP INDEX IF EXISTS outbox_pending_idx');
    raw.execute('ALTER TABLE sync_outbox RENAME TO sync_outbox_v1');
    raw.execute('''
      CREATE TABLE sync_outbox (
        mutation_id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL
          CHECK(operation IN ('upsert', 'delete', 'restore')),
        base_version INTEGER NOT NULL,
        workspace_id TEXT NOT NULL DEFAULT 'local',
        payload TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        state TEXT NOT NULL DEFAULT 'pending'
          CHECK(state IN ('pending', 'inflight', 'done', 'conflict')),
        attempt_count INTEGER NOT NULL DEFAULT 0
      )
    ''');
    raw.execute('''
      INSERT INTO sync_outbox(
        mutation_id, entity_type, entity_id, operation, base_version,
        workspace_id, payload, created_at, state, attempt_count
      )
      SELECT
        mutation_id, entity_type, entity_id, operation, base_version,
        workspace_id, payload, created_at, state, attempt_count
      FROM sync_outbox_v1
    ''');
    raw.execute('DROP TABLE sync_outbox_v1');
    raw.execute(
      'CREATE INDEX outbox_pending_idx ON sync_outbox(state, created_at)',
    );
    raw.execute('''
      CREATE TABLE sync_state (
        id INTEGER PRIMARY KEY CHECK(id = 1),
        server_url TEXT NOT NULL DEFAULT '',
        workspace_id TEXT NOT NULL DEFAULT '',
        last_revision INTEGER NOT NULL DEFAULT 0,
        last_sync_at INTEGER,
        last_error TEXT NOT NULL DEFAULT ''
      )
    ''');
    raw.execute('INSERT OR IGNORE INTO sync_state(id) VALUES (1)');
    raw.execute('''
      CREATE TABLE sync_conflicts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        mutation_id TEXT NOT NULL DEFAULT '',
        local_version INTEGER NOT NULL DEFAULT 0,
        server_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        UNIQUE(entity_type, entity_id, mutation_id)
      )
    ''');
  }

  void _migrateToVersionThree() {
    raw.execute(
      "ALTER TABLE tasks ADD COLUMN repeat_kind TEXT NOT NULL DEFAULT 'none'",
    );
    raw.execute(
      'ALTER TABLE tasks ADD COLUMN repeat_interval INTEGER NOT NULL DEFAULT 1',
    );
    raw.execute('ALTER TABLE tasks ADD COLUMN repeat_until TEXT');
    raw.execute('''
      CREATE TABLE task_occurrence_completions (
        task_id TEXT NOT NULL,
        occurrence_date TEXT NOT NULL,
        completed_at INTEGER NOT NULL,
        PRIMARY KEY(task_id, occurrence_date),
        FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
      )
    ''');
  }

  void _migrateToVersionFour() {
    raw.execute(
      'ALTER TABLE projects ADD COLUMN dirty INTEGER NOT NULL DEFAULT 0',
    );
    raw.execute(
      'ALTER TABLE projects ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
    );
    raw.execute('''
      CREATE TABLE project_outbox (
        mutation_id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        operation TEXT NOT NULL CHECK(operation IN ('create', 'update')),
        base_version INTEGER NOT NULL,
        payload TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        state TEXT NOT NULL DEFAULT 'pending'
          CHECK(state IN ('pending', 'done', 'conflict'))
      )
    ''');
  }

  void _migrateToVersionFive() {
    raw.execute('''
      CREATE TABLE task_repeat_configs (
        task_id TEXT PRIMARY KEY,
        config_json TEXT NOT NULL,
        FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
      )
    ''');
    raw.execute('''
      CREATE TABLE task_extras (
        task_id TEXT PRIMARY KEY,
        deadline_date TEXT,
        FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
      )
    ''');
    raw.execute('''
      CREATE TABLE backup_extras (
        key TEXT PRIMARY KEY,
        value_json TEXT NOT NULL
      )
    ''');
  }

  void _migrateToVersionSix() {
    raw.execute(
      "ALTER TABLE tasks ADD COLUMN kanban_column_id TEXT NOT NULL DEFAULT ''",
    );
    raw.execute('''
      CREATE TABLE organizer_documents (
        kind TEXT NOT NULL,
        id TEXT NOT NULL,
        data_json TEXT NOT NULL,
        version INTEGER NOT NULL DEFAULT 1,
        updated_at INTEGER NOT NULL,
        dirty INTEGER NOT NULL DEFAULT 0 CHECK(dirty IN (0, 1)),
        deleted INTEGER NOT NULL DEFAULT 0 CHECK(deleted IN (0, 1)),
        PRIMARY KEY(kind, id)
      )
    ''');
    raw.execute('''
      CREATE TABLE organizer_outbox (
        mutation_id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        document_id TEXT NOT NULL,
        base_version INTEGER NOT NULL,
        payload TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        state TEXT NOT NULL DEFAULT 'pending'
          CHECK(state IN ('pending', 'done', 'conflict')),
        attempt_count INTEGER NOT NULL DEFAULT 0
      )
    ''');
    raw.execute(
      'CREATE INDEX organizer_outbox_pending_idx ON organizer_outbox(state, created_at)',
    );
    raw.execute(
      'ALTER TABLE sync_state ADD COLUMN organizer_cursor INTEGER NOT NULL DEFAULT 0',
    );
  }

  void _migrateToVersionSeven() {
    raw.execute('''
      CREATE TABLE task_occurrence_revisions (
        task_id TEXT NOT NULL,
        occurrence_date TEXT NOT NULL,
        revision INTEGER NOT NULL DEFAULT 0 CHECK(revision >= 0),
        PRIMARY KEY(task_id, occurrence_date),
        FOREIGN KEY(task_id) REFERENCES tasks(id) ON DELETE CASCADE
      )
    ''');
  }

  void _migrateToVersionEight() {
    raw.execute('''
      CREATE TABLE external_calendar_subscriptions (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL DEFAULT 'ics',
        name TEXT NOT NULL,
        color TEXT NOT NULL DEFAULT '#7B6DD8',
        enabled INTEGER NOT NULL DEFAULT 1 CHECK(enabled IN (0, 1)),
        updated_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE external_events_cache (
        id TEXT PRIMARY KEY,
        subscription_id TEXT NOT NULL,
        calendar_name TEXT NOT NULL,
        title TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        start_time INTEGER,
        end_time INTEGER,
        all_day INTEGER NOT NULL DEFAULT 1 CHECK(all_day IN (0, 1)),
        color TEXT NOT NULL DEFAULT '#7B6DD8',
        location TEXT NOT NULL DEFAULT '',
        description TEXT NOT NULL DEFAULT '',
        fetched_at INTEGER NOT NULL
      )
    ''');
    raw.execute(
      'CREATE INDEX external_events_time_idx ON external_events_cache(start_date, end_date)',
    );
  }

  void _migrateToVersionNine() {
    raw.execute(
      "ALTER TABLE projects ADD COLUMN folder_id TEXT NOT NULL DEFAULT ''",
    );
    raw.execute(
      'ALTER TABLE projects ADD COLUMN folder_dirty INTEGER NOT NULL DEFAULT 0 CHECK(folder_dirty IN (0, 1))',
    );
    raw.execute(
      'ALTER TABLE categories ADD COLUMN version INTEGER NOT NULL DEFAULT 1 CHECK(version > 0)',
    );
    raw.execute(
      'ALTER TABLE categories ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
    );
    raw.execute('ALTER TABLE categories ADD COLUMN deleted_at INTEGER');
    raw.execute(
      'ALTER TABLE categories ADD COLUMN dirty INTEGER NOT NULL DEFAULT 0 CHECK(dirty IN (0, 1))',
    );
    raw.execute('''
      CREATE TABLE project_folders (
        id TEXT PRIMARY KEY,
        parent_id TEXT NOT NULL DEFAULT '',
        name TEXT NOT NULL,
        icon TEXT NOT NULL DEFAULT '📂',
        sort_order INTEGER NOT NULL DEFAULT 0,
        collapsed INTEGER NOT NULL DEFAULT 0 CHECK(collapsed IN (0, 1)),
        version INTEGER NOT NULL DEFAULT 1 CHECK(version > 0),
        updated_at INTEGER NOT NULL DEFAULT 0,
        dirty INTEGER NOT NULL DEFAULT 0 CHECK(dirty IN (0, 1)),
        deleted_at INTEGER
      )
    ''');
    raw.execute('''
      CREATE TABLE saved_task_filters (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        criteria_json TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        version INTEGER NOT NULL DEFAULT 1 CHECK(version > 0),
        deleted INTEGER NOT NULL DEFAULT 0 CHECK(deleted IN (0, 1)),
        dirty INTEGER NOT NULL DEFAULT 0 CHECK(dirty IN (0, 1))
      )
    ''');
    raw.execute('''
      CREATE TABLE metadata_outbox (
        mutation_id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL CHECK(entity_type IN ('category', 'filter')),
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL CHECK(operation IN ('upsert', 'delete')),
        base_version INTEGER NOT NULL,
        payload TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        state TEXT NOT NULL DEFAULT 'pending'
          CHECK(state IN ('pending', 'done', 'conflict')),
        attempt_count INTEGER NOT NULL DEFAULT 0
      )
    ''');
    raw.execute(
      'CREATE INDEX metadata_outbox_pending_idx ON metadata_outbox(state, created_at)',
    );
  }

  void _migrateToVersionTen() {
    raw.execute('''
      CREATE TABLE agent_conversations (
        id TEXT PRIMARY KEY,
        workspace_key TEXT NOT NULL DEFAULT 'local',
        title TEXT NOT NULL DEFAULT '新会话',
        updated_at INTEGER NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0 CHECK(deleted IN (0, 1)),
        snapshot_json TEXT NOT NULL DEFAULT ''
      )
    ''');
    raw.execute(
      'CREATE INDEX agent_conversations_workspace_idx ON agent_conversations(workspace_key, deleted, updated_at)',
    );
  }

  void _migrateToVersionEleven() {
    raw.execute('DROP INDEX IF EXISTS agent_conversations_workspace_idx');
    raw.execute(
      'ALTER TABLE agent_conversations RENAME TO agent_conversations_v10',
    );
    raw.execute('''
      CREATE TABLE agent_conversations (
        id TEXT NOT NULL,
        workspace_key TEXT NOT NULL DEFAULT 'local',
        title TEXT NOT NULL DEFAULT '新会话',
        updated_at INTEGER NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0 CHECK(deleted IN (0, 1)),
        snapshot_json TEXT NOT NULL DEFAULT '',
        PRIMARY KEY(workspace_key, id)
      )
    ''');
    raw.execute('''
      INSERT OR REPLACE INTO agent_conversations(
        id, workspace_key, title, updated_at, deleted, snapshot_json
      )
      SELECT id, workspace_key, title, updated_at, deleted, snapshot_json
      FROM agent_conversations_v10
    ''');
    raw.execute('DROP TABLE agent_conversations_v10');
    raw.execute(
      'CREATE INDEX agent_conversations_workspace_idx ON agent_conversations(workspace_key, deleted, updated_at)',
    );
  }

  void _migrateToVersionTwelve() {
    // Tracks the window a successful external-calendar fetch covered so an
    // empty year is distinguishable from a cache miss.
    raw.execute('''
      CREATE TABLE IF NOT EXISTS external_calendar_coverage (
        id INTEGER PRIMARY KEY CHECK(id = 1),
        from_date TEXT NOT NULL,
        to_date TEXT NOT NULL,
        fetched_at INTEGER NOT NULL
      )
    ''');
  }

  void _migrateToVersionThirteen() {
    // External-event detail needs the source fields already returned by the
    // Go `/v1/external-events` contract. Defaults keep cached v12 rows valid.
    for (final entry in const <(String, String)>[
      ('calendar_id', "TEXT NOT NULL DEFAULT ''"),
      ('uid', "TEXT NOT NULL DEFAULT ''"),
      ('recurrence_id', "TEXT NOT NULL DEFAULT ''"),
      ('timezone', "TEXT NOT NULL DEFAULT ''"),
      ('status', "TEXT NOT NULL DEFAULT ''"),
      ('url', "TEXT NOT NULL DEFAULT ''"),
      ('source_name', "TEXT NOT NULL DEFAULT ''"),
      ('recurring', 'INTEGER NOT NULL DEFAULT 0 CHECK(recurring IN (0, 1))'),
    ]) {
      _ensureColumn('external_events_cache', entry.$1, entry.$2);
    }
  }

  void _seedDefaults() {
    final categoryCount =
        raw.select('SELECT count(*) AS total FROM categories').single['total']
            as int;
    if (categoryCount == 0) {
      transaction(() {
        raw.execute(
          'INSERT INTO categories(id, name, color, icon, sort_order) VALUES (?, ?, ?, ?, ?)',
          ['work', '工作', '#E74C3C', '🎯', 0],
        );
        raw.execute(
          'INSERT INTO categories(id, name, color, icon, sort_order) VALUES (?, ?, ?, ?, ?)',
          ['study', '学习', '#3498DB', '📖', 1],
        );
        raw.execute(
          'INSERT INTO categories(id, name, color, icon, sort_order) VALUES (?, ?, ?, ?, ?)',
          ['life', '生活', '#27AE60', '☘️', 2],
        );
      });
    }
    raw.execute(
      'INSERT OR IGNORE INTO projects(id, name, color, icon, sort_order) VALUES (?, ?, ?, ?, ?)',
      ['inbox', '收集箱', '#4772FA', '', -2147483648],
    );
  }

  T transaction<T>(T Function() action) {
    if (_inTransaction) return action();
    raw.execute('BEGIN IMMEDIATE');
    _inTransaction = true;
    _transactionScope = Object();
    try {
      final result = action();
      DeltaQueue.finish(raw);
      raw.execute('COMMIT');
      _lastCommittedScope = _transactionScope;
      return result;
    } catch (_) {
      raw.execute('ROLLBACK');
      rethrow;
    } finally {
      _transactionScope = null;
      _inTransaction = false;
    }
  }

  int get userVersion =>
      raw.select('PRAGMA user_version').single.values.first! as int;

  void _ensureColumn(String table, String column, String definition) {
    final exists = raw
        .select('PRAGMA table_info($table)')
        .any((row) => row['name'] == column);
    if (!exists) {
      raw.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  String integrityCheck() =>
      raw.select('PRAGMA integrity_check').single.values.first.toString();

  void close() => raw.dispose();
}
