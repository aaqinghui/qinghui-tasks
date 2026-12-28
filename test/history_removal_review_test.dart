// Removal must recheck every private version, including a previously verified
// last page that no longer exists on the device requesting deletion.
// A simulated bucket supplies valid padded chunks without a 128 MiB fixture.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/history_bundle.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 's3_sync_test.dart' show Bucket, config;

void main() {
  late Bucket bucket;
  late TaskRepository a, b;
  late S3Service left, right;
  late DateTime now;
  S3Service device(TaskRepository r) =>
      S3Service(r, MemoryAgentCredentialStore(), factory: (_, _, _) => bucket);
  setUp(() async {
    bucket = Bucket();
    now = DateTime.utc(2026, 5, 16);
    final da = QhDatabase.inMemory(), db = QhDatabase.inMemory();
    addTearDown(da.close);
    addTearDown(db.close);
    a = TaskRepository(da, clock: () => now);
    b = TaskRepository(db, clock: () => now);
    left = device(a);
    right = device(b);
    for (final d in [left, right]) {
      await d.save(config, 'test', 'test');
      d.repo.allowHistoryText(config.source, true);
    }
  });
  test(
    '10 removal checks a locally expired verified tail beyond 128 MiB',
    () async {
      a.createTask(const TaskDraft(title: '仍在两端'));
      now = now.subtract(const Duration(days: 8));
      final tail = a.createTask(const TaskDraft(title: 'A 唯一保留的文字'));
      now = now.add(const Duration(days: 8));
      await left.sync();
      final key = (await bucket.list()).single;
      final root = jsonDecode(bucket.objects[key]!);
      final writer = root['writerId'];
      final groups = root['history']['textPages'] as List;
      final tailId = a.activities(taskId: tail.id).single.id;
      expect(groups.last['ids'], [tailId]);
      String path(String id) =>
          '${config.key}.sync/history/v1/blocks/$writer/$id.json';
      final tailKey = path(groups.last['parts'].single);
      await right.sync();
      expect(b.historyStorage.count, 2);
      expect(b.historyPolicyAllowed(config.source), isFalse);
      b.setHistoryRetention(7);
      await right.sync();
      expect(b.historyStorage.count, 1);
      expect(
        b.activities(eventId: tailId, includeText: true).single.expired,
        isTrue,
      );
      expect(
        a.activities(eventId: tailId, includeText: true).single.after,
        tail.title,
      );
      expect(b.historyBundle().redactions, isEmpty);

      // Re-encode the first page only. Each chunk independently decodes to
      // whitespace or valid JSON, together exactly one normal transfer budget.
      const size = HistoryBundle.partBytes * 2;
      String block(String data) {
        final padded = data.padRight(size);
        final id = s3Hash(padded);
        bucket.objects[path(id)] = padded;
        return id;
      }

      final space = block(
        jsonEncode({
          'digest': s3Hash(' '),
          'size': 1,
          'body': base64Encode(gzip.encode([32])),
        }),
      );
      final first = block(
        bucket.objects.remove(path(groups.first['parts'].single))!,
      );
      groups.first['parts'] = [
        ...List.filled(HistoryBundle.maxTotal ~/ size - 1, space),
        first,
      ];
      root['sequence']++;
      bucket.objects[key] = jsonEncode(root);
      final victim = (await right.devices()).singleWhere((d) => !d.mine);
      final before = Map.of(bucket.objects);
      var tailReads = 0;
      bucket.beforeRead = (k) {
        if (k == tailKey) tailReads++;
      };
      await expectLater(
        right.remove(victim),
        throwsA(
          isA<S3Error>().having(
            (e) => e.message,
            'message',
            contains('未合并的历史版本'),
          ),
        ),
      );
      expect(tailReads, 1);
      expect(bucket.objects, before);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    '10 recheck a foreign slot that changes during removal, before any DELETE',
    () async {
      a.createTask(const TaskDraft(title: '第一版'));
      await left.sync();
      await right.sync();
      final victim = (await right.devices()).singleWhere((s) => !s.mine);
      final key = config.slotKey(victim.writer);
      final keys = bucket.objects.keys.toSet();
      var changed = false;
      bucket.beforeRead = (k) {
        if (!changed && k.contains('/blocks/')) {
          changed = true;
          final root = jsonDecode(bucket.objects[key]!);
          root['sequence']++;
          bucket.objects[key] = jsonEncode(root);
        }
      };
      await expectLater(right.remove(victim), throwsA(isA<S3Error>()));
      expect(changed, isTrue);
      expect(bucket.objects.keys.toSet(), keys);
    },
  );
  test('10 verified removal still permits identical live copies', () async {
    a.createTask(const TaskDraft(title: '两端一致'));
    await left.sync();
    await right.sync();
    final victim = (await right.devices()).singleWhere((s) => !s.mine);
    await right.remove(victim);
    expect((await right.devices()).single.mine, isTrue);
    expect(
      bucket.objects.keys.where((k) => k.contains(victim.writer)),
      isEmpty,
    );
  });

  test(
    '10 explicit shared clearing can release an older remote page',
    () async {
      a.createTask(const TaskDraft(title: '主动清除'));
      await left.sync();
      await right.sync();
      b.cleanHistory(clearText: true);
      await right.sync();
      expect(b.historyStorage.count, 0);
      final victim = (await right.devices()).singleWhere((s) => !s.mine);
      await right.remove(victim);
      expect(
        bucket.objects.keys.where((k) => k.contains(victim.writer)),
        isEmpty,
      );
    },
  );
  test(
    '10 deleting a slot cannot accept different text with the same event id',
    () async {
      final t = a.createTask(const TaskDraft(title: '甲'));
      await left.sync();
      await right.sync();
      final victim = (await right.devices()).singleWhere((s) => !s.mine);
      final key = config.slotKey(victim.writer);
      final root = jsonDecode(bucket.objects[key]!);
      final text = a.historyBundle(includeText: true).texts.single;
      text['after'] = '不同的同编号文字';
      final chunk = HistoryBundle(texts: [text]).pack().single;
      final hash = s3Hash(chunk);
      bucket.objects['${config.key}.sync/history/v1/blocks/${victim.writer}/$hash.json'] =
          chunk;
      root['history']['textPages'][0]['parts'] = [hash];
      bucket.objects[key] = jsonEncode(root);
      final saved = Map.of(bucket.objects);
      await expectLater(right.remove(victim), throwsA(isA<S3Error>()));
      expect(bucket.objects, saved);
      expect(b.findById(t.id)!.title, '甲');
    },
  );

  test(
    '09 removing an old writer checks its pending garbage before clearing the hint',
    () async {
      a.createTask(const TaskDraft(title: '切回前的设备'));
      await left.sync();
      await right.sync();
      final victim = (await right.devices()).singleWhere((s) => !s.mine);
      final hash = s3Hash('已替换的旧分块');
      final key =
          '${config.key}.sync/history/v1/blocks/${victim.writer}/$hash.json';
      bucket.objects[key] = '已替换的旧分块';
      b.trackHistoryBlocks(config.source, victim.writer, [hash]);
      expect(right.otherCleanupWriter, victim.writer);
      await right.remove(victim);
      expect(bucket.objects[key], isNull);
      expect(right.otherCleanupWriter, isNull);
    },
  );
}
