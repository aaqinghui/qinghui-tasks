// S3 history directories and reusable receipts must not grow the device
// slot in proportion to every short edit, or replay the entire text archive.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/history_bundle.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 's3_sync_test.dart' show Bucket, config;

String seed(TaskRepository r, int count) {
  final t = r.createTask(const TaskDraft(title: '原任务'));
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final ids = [
    for (var i = 0; i < count; i++)
      '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
  ];
  r.mergeHistory(
    HistoryBundle(
      events: [
        for (final id in ids)
          {
            'eventId': id,
            'mutationId': id,
            'operationId': id,
            'taskId': t.id,
            'source': 'manual',
            'actorRef': 'self',
            'kind': 'note',
            'ordinal': 0,
            'schema': 1,
            'projectAfter': 'inbox',
            'committedAtUtc': stamp,
            'occurredAtUtc': stamp,
            'text': true,
          },
      ],
      texts: [
        for (final id in ids)
          {'id': id, 'before': '旧稿$id', 'after': '新稿', 'expires': null},
      ],
    ),
  );
  return t.id;
}

void main() {
  late Bucket bucket;
  late TaskRepository a, b;
  late S3Service first, second;
  late MemoryAgentCredentialStore profile;
  late String path;
  S3Service service(TaskRepository r, MemoryAgentCredentialStore store) =>
      S3Service(r, store, factory: (_, _, _) => bucket);
  setUp(() async {
    final dir = Directory.systemTemp.createTempSync('qh-activity-index-');
    addTearDown(() => dir.deleteSync(recursive: true));
    path = '${dir.path}/data.sqlite';
    final left = QhDatabase.open(path), right = QhDatabase.inMemory();
    addTearDown(left.close);
    addTearDown(right.close);
    a = TaskRepository(left);
    b = TaskRepository(right);
    bucket = Bucket();
    profile = MemoryAgentCredentialStore();
    first = service(a, profile);
    second = service(b, MemoryAgentCredentialStore());
    for (final s in [first, second]) {
      await s.save(config, 'test', 'test');
      s.repo.allowHistoryText(config.source, true);
    }
  });
  test(
    '10 a paged directory stays small, round trips, then collects its own objects',
    () async {
      final task = seed(a, 300);
      await first.sync();
      final key = (await bucket.list()).single;
      final root = jsonDecode(bucket.objects[key]!)['history'];
      expect(utf8.encode(jsonEncode(root)).length, lessThan(4096));
      final index = (root['textIndex'] as List).cast<String>();
      expect(index, isNotEmpty);
      expect(root['textPages'], isNull);
      final directory = bucket.objects.entries.singleWhere(
        (entry) => entry.key.endsWith('/${index.single}.json'),
      );
      final leafKeys = (jsonDecode(directory.value) as List)
          .expand((page) => page['parts'] as List)
          .map((id) => '$id.json')
          .toSet();
      var oldReads = 0;
      bucket.beforeRead = (key) {
        if (leafKeys.contains(key.split('/').last)) oldReads++;
      };
      a.setCompleted(task, true);
      await first.sync();
      expect(oldReads, lessThan(16));
      expect(directory.key, contains('/index/'));
      bucket.beforeRead = null;
      await second.sync();
      expect(b.findById(task)!.completed, isTrue);
      expect(b.historyStorage.count, 301);
      b.saveTask(b.findById(task)!.copyWith(title: '来自另一端'));
      await second.sync();
      await first.sync();
      expect(a.findById(task)!.title, '来自另一端');
      a.allowHistoryText(config.source, false);
      a.cleanHistory(clearText: true);
      var privateReads = 0;
      bucket.beforeRead = (key) {
        if (leafKeys.contains(key.split('/').last) &&
            bucket.objects.containsKey(key)) {
          privateReads++;
        }
      };
      await first.sync();
      expect(privateReads, 0);
      final writer = jsonDecode(bucket.objects[key]!)['writerId'];
      for (final id in index) {
        expect(
          bucket.objects.keys.where((k) => k.endsWith('/$writer/$id.json')),
          isEmpty,
        );
      }
      expect(a.historyGcPending, isFalse);
    },
  );
  test(
    '10 a missing directory cannot delete leaves or block a task upload',
    () async {
      final id = seed(a, 150);
      await first.sync();
      final own = (await bucket.list()).single;
      final previous = jsonDecode(bucket.objects[own]!)['history'];
      final hash = previous['textIndex'].single;
      final key = bucket.objects.keys.singleWhere(
        (k) => k.endsWith('/$hash.json'),
      );
      final directory = bucket.objects.remove(key)!;
      final leaves = (jsonDecode(directory) as List)
          .expand((p) => p['parts'] as List)
          .toSet();
      a.saveTask(a.findById(id)!.copyWith(title: '资料尚未齐全时的改动'));
      await expectLater(first.sync(), throwsA(isA<S3HistoryWarning>()));
      await expectLater(second.sync(), throwsA(isA<S3HistoryWarning>()));
      expect(b.findById(id)!.title, '资料尚未齐全时的改动');
      expect(
        jsonDecode(bucket.objects[own]!)['history']['textIndex'],
        previous['textIndex'],
      );
      for (final leaf in leaves) {
        expect(
          bucket.objects.keys.any((k) => k.endsWith('/$leaf.json')),
          isTrue,
        );
      }
      bucket.objects[key] = directory;
      await first.sync();
      await second.sync();
      expect(b.historyStorage.count, 152);
      expect(a.historyGcPending, isFalse);
    },
  );
  test(
    '10 identical snapshots avoid text GETs across restart and permit foreground saves',
    () async {
      final task = seed(a, 48);
      await first.sync();
      final writes = bucket.writes;
      final reads = <String>[];
      bucket.beforeRead = (k) {
        if (k.contains('/blocks/')) reads.add(k);
      };
      final db = QhDatabase.open(path);
      addTearDown(db.close);
      final reopened = service(TaskRepository(db), profile);
      await reopened.load();
      await reopened.sync();
      expect(reads, isEmpty);
      expect(bucket.writes, writes);
      var saved = false;
      await reopened.sync(
        progress: (phase) {
          if (!saved && phase.contains('正在合并')) {
            saved = true;
            a.saveTask(a.findById(task)!.copyWith(title: '同步期间保存'));
          }
        },
      );
      expect(saved, isTrue);
      await second.sync();
      expect(b.findById(task)!.title, '同步期间保存');
      expect(
        b.activities(kinds: {'title'}, includeText: true).single.before,
        '原任务',
      );
      expect(b.historyStorage.count, 50);
    },
  );
}
