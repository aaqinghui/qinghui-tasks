import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('migrates a version 4 database to current schema without losing data', () {
    final directory = Directory.systemTemp.createTempSync('qinghui_migration_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = p.join(directory.path, 'tasks.db');

    final before = QhDatabase.open(path);
    final created = TaskRepository(
      before,
    ).createTask(const TaskDraft(title: '升级前任务'));
    before.close();

    final raw = sqlite3.open(path);
    raw.execute('DROP TABLE task_repeat_configs');
    raw.execute('DROP TABLE task_extras');
    raw.execute('DROP TABLE backup_extras');
    raw.execute('DROP TABLE task_occurrence_revisions');
    raw.execute('DROP TABLE external_calendar_subscriptions');
    raw.execute('DROP TABLE external_events_cache');
    raw.execute('DROP TABLE organizer_documents');
    raw.execute('DROP TABLE organizer_outbox');
    raw.execute('DROP TABLE project_folders');
    raw.execute('DROP TABLE saved_task_filters');
    raw.execute('DROP TABLE metadata_outbox');
    raw.execute('DROP TABLE agent_conversations');
    raw.execute('ALTER TABLE tasks DROP COLUMN kanban_column_id');
    raw.execute('ALTER TABLE projects DROP COLUMN folder_id');
    raw.execute('ALTER TABLE projects DROP COLUMN folder_dirty');
    raw.execute('ALTER TABLE categories DROP COLUMN version');
    raw.execute('ALTER TABLE categories DROP COLUMN updated_at');
    raw.execute('ALTER TABLE categories DROP COLUMN deleted_at');
    raw.execute('ALTER TABLE categories DROP COLUMN dirty');
    raw.execute('ALTER TABLE sync_state DROP COLUMN organizer_cursor');
    raw.execute('PRAGMA user_version = 4');
    raw.dispose();

    final upgraded = QhDatabase.open(path);
    addTearDown(upgraded.close);

    expect(upgraded.userVersion, QhDatabase.schemaVersion);
    final tables = upgraded.raw
        .select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name IN ('task_repeat_configs', 'task_extras', 'backup_extras', "
          "'task_occurrence_revisions', 'organizer_documents', 'organizer_outbox', "
          "'external_calendar_subscriptions', 'external_events_cache') "
          'ORDER BY name',
        )
        .map((row) => row['name'] as String)
        .toList();
    expect(tables, [
      'backup_extras',
      'external_calendar_subscriptions',
      'external_events_cache',
      'organizer_documents',
      'organizer_outbox',
      'task_extras',
      'task_occurrence_revisions',
      'task_repeat_configs',
    ]);
    final repository = TaskRepository(upgraded);
    expect(repository.findById(created.id)!.title, '升级前任务');

    final updated = repository.saveTask(
      repository
          .findById(created.id)!
          .copyWith(
            deadlineDate: DateTime(2026, 12, 31),
            updatedAt: DateTime.utc(2026, 12, 19),
          ),
    );
    expect(updated.deadlineDate, DateTime(2026, 12, 31));
    expect(upgraded.integrityCheck(), 'ok');
  });

  test('migrates v10 agent conversations to workspace-composite keys', () {
    final directory = Directory.systemTemp.createTempSync('qinghui_migration_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = p.join(directory.path, 'agent.db');
    final current = QhDatabase.open(path);
    TaskRepository(current).saveAgentConversation(
      id: '1',
      workspaceKey: 'workspace-a',
      title: '已有会话',
      snapshotJson: '{"messages":[]}',
      updatedAt: 10,
    );
    current.close();

    final raw = sqlite3.open(path);
    raw.execute('DROP INDEX IF EXISTS agent_conversations_workspace_idx');
    raw.execute(
      'ALTER TABLE agent_conversations RENAME TO agent_conversations_v11',
    );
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
    raw.execute('''
      INSERT INTO agent_conversations(
        id, workspace_key, title, updated_at, deleted, snapshot_json
      )
      SELECT id, workspace_key, title, updated_at, deleted, snapshot_json
      FROM agent_conversations_v11
    ''');
    raw.execute('DROP TABLE agent_conversations_v11');
    raw.execute(
      'CREATE INDEX agent_conversations_workspace_idx '
      'ON agent_conversations(workspace_key, deleted, updated_at)',
    );
    raw.execute('PRAGMA user_version = 10');
    raw.dispose();

    final upgraded = QhDatabase.open(path);
    addTearDown(upgraded.close);
    final repository = TaskRepository(upgraded);
    expect(upgraded.userVersion, QhDatabase.schemaVersion);
    expect(
      repository.listAgentConversations('workspace-a').single.title,
      '已有会话',
    );
    repository.saveAgentConversation(
      id: '1',
      workspaceKey: 'workspace-b',
      title: '另一空间',
      snapshotJson: '{"messages":[]}',
      updatedAt: 20,
    );
    expect(
      repository.listAgentConversations('workspace-a').single.title,
      '已有会话',
    );
    expect(
      repository.listAgentConversations('workspace-b').single.title,
      '另一空间',
    );
  });
}
