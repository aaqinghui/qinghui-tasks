// A v15 write could have reached the server without updating attempt_count.
// An upgrade must not publish those rows to the next destination or infer
// success from the pending flag. Inspect SQLite after closing the first client.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  test(
    'bound v15 pending rows are frozen without changing the old request',
    () {
      final tmp = Directory.systemTemp.createTempSync('qh-target');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final path = '${tmp.path}/old.db';
      final old = QhDatabase.open(path);
      final repo = TaskRepository(old);
      final t = repo.createTask(const TaskDraft(title: '已经提交但未收到回执'));
      repo.createProject(name: '待核对清单');
      repo.createCategory(name: '待核对分类');
      repo.saveProjectFolder(name: '待核对文件夹');
      repo.configureSync(
        serverUrl: 'https://local.example.org',
        workspaceId: 'ws_default',
      );
      final before = repo.pendingMutations().single;
      expect(before['attempt_count'], 0);
      for (final name in [
        'sync_authority',
        'sync_attempt',
        'sync_local_state',
      ]) {
        old.raw.execute('DROP TABLE IF EXISTS $name');
      }
      old.raw.execute('PRAGMA user_version=15');
      old.close();
      final db = QhDatabase.open(path);
      addTearDown(db.close);
      final target = TaskRepository(db);
      expect(target.findById(t.id)!.title, '已经提交但未收到回执');
      final state = db.raw.select('SELECT * FROM sync_authority').single;
      expect(state['phase'], 'unconfirmed');
      final attempts = db.raw.select('SELECT * FROM sync_attempt');
      expect(
        attempts.map((e) => e['queue']).toSet(),
        containsAll([
          'sync_outbox',
          'project_outbox',
          'metadata_outbox',
          'organizer_outbox',
        ]),
      );
      final task = attempts.singleWhere(
        (r) => r['request_id'] == before['mutation_id'],
      );
      expect(task['legacy'], 1);
      expect(
        jsonDecode(task['frozen'] as String)['payload'],
        before['payload'],
      );
      expect(target.pendingMutations().single, before);
      final ledger = target.ledger;
      expect(() => ledger.checkSwitch('webdav', 'different'), throwsException);
      final lease = ledger.begin(
        'http',
        'original',
        previous: ledger.lease,
        revision: ledger.revision,
      );
      expect(
        () => ledger.authorizeLegacy(lease, continuous: false),
        throwsException,
      );
      expect(ledger.hasLegacy, isTrue);
      ledger.authorizeLegacy(lease, continuous: true);
      expect(ledger.hasLegacy, isFalse);
      expect(ledger.hasUnverified, isTrue);
      ledger.beforeHttp('sync_outbox', [before['mutation_id'] as String]);
      expect(target.pendingMutations().single, before);
      expect(() => ledger.checkSwitch('s3', 'different'), throwsException);
    },
  );
  test(
    'v15 purge followed by explicit undo keeps the original id in trash',
    () {
      final raw = jsonDecode(
        File('test/fixtures/webdav/legacy_undo.json').readAsStringSync(),
      );
      final changes = List<Map<String, dynamic>>.from(raw['changes']);
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      repo.applyRemotePage(changes, 4);
      final task = repo.listTrash().single;
      expect(task.id, changes.last['entityId']);
      expect(task.purgedAt, isNull);
      expect(repo.listActive(), isEmpty);
    },
  );
}
