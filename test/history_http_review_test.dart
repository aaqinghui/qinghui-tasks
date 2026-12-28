// Synthetic HTTP fault injection at the real transport boundary.
// Keep history and business receipts independent across interrupted rounds.
// Large payload checks measure the serialized body, not Dart characters.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  const base = 'https://fixture.invalid';
  const target = 'fixture';
  late QhDatabase db;
  late TaskRepository repo;
  late List<Map<String, dynamic>> writes;
  void Function()? firstText;
  void accepted(String id) {
    db.raw.execute("UPDATE sync_outbox SET state='done' WHERE entity_id=?", [
      id,
    ]);
    repo.applyRemotePage(
      [
        {
          'entityType': 'task',
          'entityId': id,
          'operation': 'upsert',
          'entity': {
            'id': id,
            'projectId': 'inbox',
            'categoryId': 'life',
            'title': '已接收',
            'version': 800,
          },
        },
      ],
      800,
      deviceId: 'remote',
    );
  }

  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
    writes = [];
    firstText = null;
  });
  tearDown(() => db.close());
  Future<void> round() async {
    final client = QinghuiSyncClient(
      client: MockClient((req) async {
        if (req.url.path.endsWith('pull')) {
          return http.Response(
            jsonEncode({
              'events': [],
              'texts': [],
              'redactions': [],
              'cursor': 0,
              'hasMore': false,
              'version': 1,
            }),
            200,
          );
        }
        final map = jsonDecode(req.body) as Map<String, dynamic>;
        writes.add(map);
        if (map.containsKey('texts') && firstText != null) {
          final f = firstText;
          firstText = null;
          f!();
        }
        return http.Response(
          jsonEncode({'accepted': (map.values.first as List).length}),
          200,
        );
      }),
    );
    await client.exchangeHistory(
      repo,
      serverUrl: base,
      token: 't',
      deviceId: 'd',
      target: target,
      allowText: true,
      checkSession: () {},
    );
  }

  test('20 an acknowledged version is not read on idle history sync', () async {
    final t = repo.createTask(const TaskDraft(title: '旧标题'));
    accepted(t.id);
    repo.allowHistoryText(target, true);
    await round();
    expect(writes.any((m) => m.containsKey('texts')), isTrue);
    writes.clear();
    // A value of the wrong SQLite type makes accidental eager decoding fail.
    db.raw.execute("UPDATE task_history_blobs SET value=X'80'");
    await round();
    expect(writes, isEmpty);
  });
  test(
    '06 history extension cannot tip a valid single request over 4 MiB',
    () async {
      const cap = 4 * 1024 * 1024;
      final t = repo.createTask(const TaskDraft(title: '安全传输'));
      final row = repo.attachHistory(repo.pendingMutations()).single;
      row['payload'] = jsonEncode({
        'id': t.id,
        'title': 'A',
        'note': 'x' * (cap - 400),
      });
      var staged = false;
      final client = QinghuiSyncClient(
        client: MockClient((req) async {
          if (req.url.path.endsWith('/stage')) {
            staged = true;
            return http.Response('{"accepted":true}', 200);
          }
          expect(req.bodyBytes.length, lessThanOrEqualTo(cap));
          expect(req.headers['X-Qinghui-History-Stage'], isNotEmpty);
          return http.Response(
            jsonEncode({
              'accepted': [row['mutation_id']],
              'revision': 1,
              'duplicates': [],
              'entities': [
                {'id': t.id, 'version': 1, 'title': 'A'},
              ],
            }),
            200,
          );
        }),
      );
      await client.push(
        serverUrl: base,
        token: 't',
        deviceId: 'd',
        baseRevision: 0,
        mutations: [row],
      );
      expect(staged, isTrue);
    },
  );
  test(
    '07 clear while a batch is pending prevents any further text upload',
    () async {
      var t = repo.createTask(const TaskDraft(title: '原稿'));
      for (var n = 0; n < 110; n++) {
        t = repo.saveTask(t.copyWith(note: '第$n版'));
      }
      accepted(t.id);
      repo.allowHistoryText(target, true);
      firstText = () => repo.cleanHistory(clearText: true);
      await expectLater(round(), throwsA(isA<SyncApiException>()));
      expect(writes.where((m) => m.containsKey('texts')), hasLength(1));
      await round();
      expect(writes.where((m) => m.containsKey('texts')), hasLength(1));
    },
  );
  test('12 soft-deleted import cannot poison accepted task history', () async {
    final d = QhDatabase.inMemory();
    addTearDown(d.close);
    final source = TaskRepository(d);
    final deleted = source.createTask(const TaskDraft(title: '已删除'));
    source.moveToTrash(deleted.id);
    final valid = source.createTask(const TaskDraft(title: '已接收'));
    BackupService(
      repo,
    ).importJson(BackupService(source).exportJson(includeHistory: true));
    accepted(valid.id);
    await round();
    final ids = writes
        .expand((m) => m['events'] as List? ?? const [])
        .map((e) => e['taskId']);
    expect(ids, contains(valid.id));
    expect(ids, isNot(contains(deleted.id)));
    expect(repo.activities(taskId: deleted.id), isNotEmpty);
  });
}
