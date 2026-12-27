// SQLite regressions for folder receipts, placement and delayed deletion.
// Assert persisted references as well as visible results on both conflict paths.
// HTTP round trips are exercised separately by tool/sync_smoke.dart.
import 'dart:convert';

import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
  });
  tearDown(() => db.close());
  test('offline folder edits coalesce without mutating attempted payloads', () {
    final f = repo.saveProjectFolder(name: 'A');
    repo.toggleProjectFolderCollapsed(f.id, true);
    repo.toggleProjectFolderCollapsed(f.id, true);
    final row = db.raw
        .select("SELECT * FROM organizer_outbox WHERE kind='projectFolder'")
        .single;
    expect(row['base_version'], 0);
    expect(jsonDecode(row['payload'] as String)['collapsed'], true);
    expect(repo.findProjectFolder(f.id)!.version, 2);
    db.raw.execute("UPDATE organizer_outbox SET attempt_count=1");
    repo.saveProjectFolder(id: f.id, name: 'B');
    final rows = db.raw.select("SELECT * FROM organizer_outbox ORDER BY rowid");
    expect(rows, hasLength(2));
    expect(rows.first['payload'], row['payload']);
    expect(rows.last['mutation_id'], isNot(row['mutation_id']));
  });
  test('unacknowledged deletion hides references without destroying them', () {
    final f = repo.saveProjectFolder(name: 'A');
    final c = repo.saveProjectFolder(name: 'C', parentId: f.id);
    final p = repo.createProject(name: 'P', folderId: f.id);
    repo.deleteProjectFolder(f.id);
    expect(repo.findProjectFolder(f.id), isNull);
    expect(repo.findProjectFolder(f.id, includeDeleted: true), isNotNull);
    expect(
      db.raw.select('SELECT parent_id FROM project_folders WHERE id=?', [
        c.id,
      ]).single['parent_id'],
      f.id,
    );
    expect(
      db.raw.select('SELECT folder_id FROM projects WHERE id=?', [
        p.id,
      ]).single['folder_id'],
      f.id,
    );
    expect(
      repo.listProjects().singleWhere((v) => v.id == p.id).folderId,
      isEmpty,
    );
  });

  Map<String, dynamic> folder(
    String id,
    int version, {
    String name = '工作',
    bool deleted = false,
  }) => {
    'kind': 'projectFolder',
    'id': id,
    'version': version,
    'data': {'name': name, 'deleted': deleted},
  };
  Map<String, dynamic> metadata(
    int version,
    String? placement, {
    bool capable = true,
  }) => {
    if (capable) 'capabilities': ['project-folder-sync'],
    'folders': [
      {'id': 'a', 'name': 'A', 'version': 4},
      {'id': 'b', 'name': 'B', 'version': 2},
    ],
    'projects': [
      {
        'id': 'p',
        'name': 'P',
        'color': '#4772FA',
        'version': version,
        'folderId': placement,
        'sort': 10,
        'modifiedAt': 1,
      },
    ],
  };
  String key() => repo.pendingFolderMutations().first['mutation_id'] as String;
  test('a clean folder from another device edits from its server version', () {
    repo.applyRemoteMetadata(metadata(1, 'a'));
    repo.saveProjectFolder(id: 'a', name: '重命名');
    expect(repo.pendingFolderMutations().single['base_version'], 4);
    final first = key();
    repo.beginFolderPush(first);
    repo.saveProjectFolder(id: 'a', name: '继续编辑');
    repo.acceptFolderPush(first, folder('a', 4, name: '重命名'));
    expect(repo.findProjectFolder('a')!.name, '继续编辑');
    expect(repo.pendingFolderMutations().single['base_version'], 4);
    repo.acceptFolderPush(key(), folder('a', 5, name: '继续编辑'));
    expect(repo.findProjectFolder('a')!.dirty, isFalse);
    expect(repo.pendingFolderMutations(), isEmpty);
  });
  test(
    'validation rejection collapses only this document onto latest content',
    () {
      final f = repo.saveProjectFolder(name: '初始');
      final first = key();
      repo.beginFolderPush(first);
      repo.saveProjectFolder(id: f.id, name: '最新');
      repo.rejectFolderPush(first);
      final row = repo.pendingFolderMutations().single;
      expect(row['base_version'], 0);
      expect(row['attempt_count'], 0);
      expect(jsonDecode(row['payload'] as String)['name'], '最新');
      expect(repo.pendingOrganizerMutations(), isEmpty);
    },
  );
  test(
    'server choice after two deletion conflicts restores all references',
    () {
      repo.applyRemoteMetadata(metadata(1, 'a'));
      final c = repo.saveProjectFolder(name: 'child', parentId: 'a');
      repo.deleteProjectFolder('a');
      String deletionKey() =>
          repo.pendingFolderMutations().singleWhere(
                (r) => r['document_id'] == 'a',
              )['mutation_id']
              as String;
      repo.markOrganizerConflict(deletionKey(), folder('a', 5));
      repo.resolveConflictKeepingLocal(repo.listConflicts().single.id);
      expect(
        db.raw
            .select("SELECT folder_id FROM projects WHERE id='p'")
            .single['folder_id'],
        'a',
      );
      repo.markOrganizerConflict(deletionKey(), folder('a', 6));
      repo.resolveConflictWithServer(repo.listConflicts().single.id);
      expect(repo.findProjectFolder(c.id)!.parentId, 'a');
      expect(repo.listProjects().singleWhere((e) => e.id == 'p').folderId, 'a');
      expect(
        jsonDecode(
          repo.pendingFolderMutations().single['payload'] as String,
        )['parentId'],
        'a',
      );
      repo.deleteProjectFolder('a');
      expect(repo.pendingFolderMutations().last['base_version'], 6);
    },
  );
  test(
    'tombstone detaches only unsent children and is transactionally atomic',
    () {
      repo.applyRemoteMetadata(metadata(1, 'a'));
      repo.saveProjectFolder(name: 'sent', parentId: 'a');
      repo.beginFolderPush(key());
      repo.saveProjectFolder(name: 'unsent', parentId: 'a');
      repo.updateProject(id: 'p', name: 'renamed');
      final original = repo.pendingProjectMutations().single['payload'];
      repo.deleteProjectFolder('a');
      final deletion =
          repo.pendingFolderMutations().last['mutation_id'] as String;
      db.raw.execute(
        "CREATE TRIGGER fail_detach BEFORE UPDATE OF folder_id ON projects BEGIN SELECT RAISE(ABORT, 'test rollback'); END",
      );
      expect(
        () => repo.acceptFolderPush(deletion, folder('a', 5, deleted: true)),
        throwsA(isA<Exception>()),
      );
      expect(repo.pendingFolderMutations(), hasLength(3));
      expect(
        db.raw.select("SELECT * FROM project_folders WHERE parent_id='a'"),
        hasLength(2),
      );
      db.raw.execute('DROP TRIGGER fail_detach');
      repo.acceptFolderPush(deletion, folder('a', 5, deleted: true));
      final pending = repo.pendingFolderMutations();
      expect(jsonDecode(pending.first['payload'] as String)['parentId'], 'a');
      expect(jsonDecode(pending.last['payload'] as String)['parentId'], isNull);
      expect(repo.pendingProjectMutations().single['payload'], original);
      expect(
        db.raw.select("SELECT * FROM project_folders WHERE parent_id='a'"),
        isEmpty,
      );
    },
  );
  test(
    'offline move survives old metadata and same-version echo, then clears once',
    () {
      repo.applyRemoteMetadata(metadata(1, 'a'));
      repo.updateProject(id: 'p', folderId: 'b');
      repo.applyRemoteMetadata(metadata(3, null, capable: false));
      final local = repo.listProjects().singleWhere((e) => e.id == 'p');
      expect(local.folderId, 'b');
      expect(local.folderDirty, isTrue);
      expect(local.version, 3);
      expect(repo.listConflicts(), isEmpty);
      repo.applyRemoteMetadata(metadata(3, null));
      repo.prepareProjectPlacements();
      final sent =
          jsonDecode(repo.pendingProjectMutations().single['payload'] as String)
              as Map<String, dynamic>;
      expect(sent['baseVersion'], 3);
      repo.updateProject(id: 'p', folderId: '');
      repo.acceptProjectPush(sent, {
        ...sent,
        'version': 4,
      }, placementSent: true);
      expect(
        repo.listProjects().singleWhere((e) => e.id == 'p').folderDirty,
        isTrue,
      );
      repo.prepareProjectPlacements();
      final clear =
          jsonDecode(repo.pendingProjectMutations().single['payload'] as String)
              as Map<String, dynamic>;
      expect(clear['folderId'], isNull);
      expect(clear['baseVersion'], 4);
      repo.acceptProjectPush(clear, {
        ...clear,
        'version': 5,
      }, placementSent: true);
      repo.prepareProjectPlacements();
      expect(repo.pendingProjectMutations(), isEmpty);
    },
  );
  test('placement conflict supports both choices and keeps later edits', () {
    repo.applyRemoteMetadata(metadata(1, 'a'));
    repo.updateProject(id: 'p', folderId: 'b');
    repo.applyRemoteMetadata(metadata(2, null));
    repo.prepareProjectPlacements();
    expect(repo.pendingProjectMutations(), isEmpty);
    expect(repo.listConflicts().single.mutationId, '');
    repo.updateProject(id: 'p', name: '离线名字');
    repo.resolveConflictKeepingLocal(repo.listConflicts().single.id);
    final row = repo.pendingProjectMutations().single;
    expect(row['base_version'], 2);
    expect(jsonDecode(row['payload'] as String)['name'], '离线名字');
    expect(jsonDecode(row['payload'] as String)['folderId'], 'b');
    repo.markProjectMutationConflict(row['mutation_id'] as String, {
      'id': 'p',
      'name': '服务端',
      'folderId': null,
      'version': 3,
    });
    repo.resolveConflictWithServer(repo.listConflicts().single.id);
    final project = repo.listProjects().singleWhere((e) => e.id == 'p');
    expect(project.name, '服务端');
    expect(project.folderDirty, isFalse);
    expect(project.folderId, isEmpty);
    expect(repo.listConflicts(), isEmpty);
  });
  test(
    'backup queues new folders and placements and does not revive tombstones',
    () {
      repo.applyRemoteMetadata(metadata(1, 'a'));
      final backup = BackupService(repo).exportJson();
      final other = QhDatabase.inMemory();
      addTearDown(other.close);
      final restored = TaskRepository(other);
      BackupService(restored).importJson(backup);
      restored.prepareFolderSync();
      expect(restored.pendingFolderMutations().map((e) => e['base_version']), [
        0,
        0,
      ]);
      expect(
        restored.listProjects().singleWhere((p) => p.id == 'p').folderDirty,
        isTrue,
      );
      repo.applyRemoteOrganizerEntity(folder('a', 5, deleted: true));
      BackupService(repo).importJson(backup);
      expect(repo.findProjectFolder('a'), isNull);
      expect(
        repo.listProjects().singleWhere((p) => p.id == 'p').folderId,
        isEmpty,
      );
      expect(repo.pendingFolderMutations(), isEmpty);
    },
  );
  test(
    'remote tombstone without prior folder cleans up dangling references',
    () {
      repo.applyRemoteMetadata(metadata(1, 'unseen'));
      repo.applyRemoteOrganizerEntity(folder('unseen', 2, deleted: true));
      expect(
        db.raw
            .select("SELECT folder_id FROM projects WHERE id='p'")
            .single['folder_id'],
        '',
      );
      repo.applyRemoteOrganizerEntity(folder('unseen', 1));
      expect(repo.findProjectFolder('unseen'), isNull);
      repo.applyRemoteOrganizerEntity(folder('unseen', 3));
      expect(repo.findProjectFolder('unseen')!.version, 3);
    },
  );

  test(
    'placement-only conflict keeps the new remote name when keeping local placement',
    () {
      repo.applyRemoteMetadata(metadata(1, 'a'));
      repo.updateProject(id: 'p', folderId: 'b');
      final snapshot = metadata(2, null);
      (snapshot['projects'] as List).single['name'] = '服务端改名';
      repo.applyRemoteMetadata(snapshot);
      repo.resolveConflictKeepingLocal(repo.listConflicts().single.id);
      final data = jsonDecode(
        repo.pendingProjectMutations().single['payload'] as String,
      );
      expect(data['folderId'], 'b');
      expect(data['name'], '服务端改名');
      expect(data['baseVersion'], 2);
    },
  );
  test('malformed receipt cannot retire a pending mutation', () {
    final f = repo.saveProjectFolder(name: '本地');
    final m = key();
    repo.beginFolderPush(m);
    expect(
      () => repo.acceptFolderPush(m, {
        'kind': 'projectFolder',
        'id': f.id,
        'version': 1,
        'data': {},
      }),
      throwsA(isA<TaskValidationException>()),
    );
    expect(repo.pendingFolderMutations(), hasLength(1));
  });

  test('a deleted move target cannot leave a stale placement conflict', () {
    repo.applyRemoteMetadata(metadata(1, 'a'));
    repo.updateProject(id: 'p', folderId: 'b');
    repo.applyRemoteMetadata(metadata(2, 'a'));
    expect(repo.listConflicts(), hasLength(1));
    repo.applyRemoteOrganizerEntity(folder('b', 3, deleted: true));
    repo.applyRemoteMetadata(metadata(2, 'a'));
    expect(repo.listConflicts(), isEmpty);
    repo.updateProject(id: 'p', name: '后续编辑');
    expect(repo.pendingProjectMutations(), hasLength(1));
  });
}
