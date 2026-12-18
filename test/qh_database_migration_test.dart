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
}
