// Exercises real SQLite repositories against a shared, replaceable object store.
// Clients only own their own device slot. Mutations during I/O stay local until
// a subsequent upload, and failed transfers never roll back committed edits.
import 'dart:convert';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'dart:math' as math;
import '../tool/statistics_roundtrip.dart';
import '../tool/desktop_roundtrip.dart';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/sync_session_store.dart';
import 'package:qinghui_tasks/features/settings/s3_page.dart';

import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:qinghui_tasks/domain/models/task.dart';

import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

import '../tool/task_interaction_roundtrip.dart';

class Bucket implements S3Objects {
  final objects = <String, String>{};
  int writes = 0;
  bool fail = false;
  bool loseResponse = false;
  bool failDelete = false;
  void Function(String key)? afterPut;
  void Function(String key)? beforeRead;
  String? readOverride;
  int slotReads = 0;
  void Function()? onList;
  void Function()? onPut;
  @override
  Future<List<String>> list() async {
    onList?.call();
    return objects.keys.where((k) => k.startsWith(config.prefix)).toList();
  }

  @override
  Future<String?> read(String key) async {
    beforeRead?.call(key);
    if (key.startsWith(config.prefix)) {
      slotReads++;
      if (readOverride != null) return readOverride;
    }
    return objects[key];
  }

  @override
  Future<void> put(String key, String data) async {
    onPut?.call();
    if (fail) throw const S3Error('连接失败');
    objects[key] = data;
    afterPut?.call(key);
    writes++;
    if (loseResponse) throw const SocketException('response lost');
  }

  @override
  Future<void> remove(String key) async {
    if (failDelete) throw const S3Error('模拟删除失败');
    objects.remove(key);
  }

  @override
  void close() {}
}

final config = S3Config(
  endpoint: 'cos.ap-shanghai.myqcloud.com',
  region: 'ap-shanghai',
  bucket: 'tasks-123456',
  key: '清辉/tasks.json',
);

void main() {
  test(
    'R5 saved S3 keys never cross bucket, path, provider or an explicit clear',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      var clients = 0;
      final s = S3Service(
        TaskRepository(db),
        MemoryAgentCredentialStore(),
        factory: (_, _, _) {
          clients++;
          return Bucket();
        },
      );
      S3Config setup({
        String bucket = 'private-bucket',
        String key = 'tasks.json',
        S3Provider provider = S3Provider.custom,
      }) => S3Config(
        endpoint: 'https://files.example.org',
        region: 'us-east-1',
        bucket: bucket,
        key: key,
        provider: provider,
      );
      final original = setup();
      await s.save(original, 'fixture-access', 'fixture-value');
      for (final next in [
        setup(bucket: 'another-bucket'),
        setup(key: 'elsewhere.json'),
        setup(provider: S3Provider.minio),
        original,
      ]) {
        final reuse = !identical(next, original);
        await expectLater(
          s.test(next, '', '', reuseSaved: reuse),
          throwsA(isA<S3Error>()),
        );
        await expectLater(
          s.saveAndSync(
            next,
            '',
            '',
            reuseSaved: reuse,
            confirm: (_) async => true,
          ),
          throwsA(isA<S3Error>()),
        );
      }
      await expectLater(
        s.test(original, '', 'new-secret', reuseSaved: false),
        throwsA(isA<S3Error>()),
      );
      expect(clients, 0);
      await s.test(original, '', '');
      expect(clients, 1);
    },
  );
  test(
    'A08 and F01/F03/F04/F09 reopen real SQLite replicas after S3 sync and personal backup',
    () async {
      final storage = Bucket();
      final stores = [
        MemoryAgentCredentialStore(),
        MemoryAgentCredentialStore(),
      ];
      await verifyStatisticsRoundTrip((repo, i) async {
        final service = S3Service(
          repo,
          stores[i],
          factory: (_, _, _) => storage,
        );
        if (await service.load() == null) {
          await service.save(config, 'access', 'secret');
        }
        await service.sync();
        expect(service.conflicts, isEmpty);
      });
    },
  );
  test(
    'S3 commits and invalidates the visible snapshot before pending PUT',
    () async {
      final storage = Bucket();
      final left = QhDatabase.inMemory(), right = QhDatabase.inMemory();
      addTearDown(left.close);
      addTearDown(right.close);
      final source = TaskRepository(left), target = TaskRepository(right);
      final one = S3Service(
        source,
        MemoryAgentCredentialStore(),
        factory: (_, _, _) => storage,
      );
      final two = S3Service(
        target,
        MemoryAgentCredentialStore(),
        factory: (_, _, _) => storage,
      );
      await one.save(config, 'a', 'b');
      await two.save(config, 'c', 'd');
      final task = source.createTask(const TaskDraft(title: '旧条目'));
      await one.sync();
      await two.sync();
      source.moveToTrash(task.id);
      await one.sync();
      var refreshed = false, checked = false;
      storage.onPut = () {
        checked = true;
        expect(refreshed, isTrue);
      };
      await two.sync(
        onCommitted: () {
          expect(target.listActive(), isEmpty);
          refreshed = true;
        },
      );
      expect(checked, isTrue);
    },
  );
  late Bucket bucket;
  late TaskRepository a, b;
  late S3Service first, second;
  S3Service device(TaskRepository repo) => S3Service(
    repo,
    MemoryAgentCredentialStore(),
    factory: (_, _, _) => bucket,
  );
  setUp(() async {
    bucket = Bucket();
    final left = QhDatabase.inMemory(), right = QhDatabase.inMemory();
    addTearDown(left.close);
    addTearDown(right.close);
    a = TaskRepository(left);
    b = TaskRepository(right);
    first = device(a);
    second = device(b);
    for (final s in [first, second]) {
      await s.save(config, 'access', 'secret');
    }
  });
  for (final childFirst in [true, false]) {
    test(
      'a concurrent child never loses its deleted parent link (child first = $childFirst)',
      () async {
        final parent = a.createTask(const TaskDraft(title: '父任务'));
        await first.sync();
        await second.sync();
        final child = b.createTask(
          TaskDraft(title: '他端新增', parentId: parent.id),
        );
        a.moveToTrash(parent.id);
        if (childFirst) {
          await second.sync();
          await first.sync();
          expect(first.conflicts, isNotEmpty);
          expect(a.findById(child.id)?.parentId, anyOf(isNull, parent.id));
          expect(
            first.conflicts.any(
              (c) => c.others.any((e) => e.payload['parentId'] == parent.id),
            ),
            true,
          );
        } else {
          await first.sync();
          await second.sync();
          expect(second.conflicts, isNotEmpty);
          expect(b.findById(child.id)!.parentId, parent.id);
          expect(b.findById(parent.id)!.deleted, isFalse);
        }
      },
    );
  }
  test(
    'an offline older backup does not publish over an unresolved deletion',
    () async {
      final task = a.createTask(const TaskDraft(title: '待清除'));
      await first.sync();
      final raw = BackupService(a).exportJson();
      a.moveToTrash(task.id);
      a.purgeFromTrash(task.id);
      await first.sync();
      BackupService(b).importJson(raw);
      final before = bucket.writes;
      await second.sync();
      expect(second.conflicts.any((c) => c.key.$2 == task.id), isTrue);
      expect(bucket.writes, before);
      final conflict = second.conflicts.singleWhere((c) => c.key.$2 == task.id);
      // The shared engine retains the final tombstone as the local winner.
      expect(conflict.finalPurge, isTrue);
      expect(conflict.local!.deleted, isTrue);
      expect(b.listActive(), isEmpty);
      final oldCopy = conflict.others.singleWhere((e) => !e.deleted);
      await expectLater(
        second.resolve(conflict, oldCopy),
        throwsA(isA<S3Error>()),
      );
      await second.resolve(conflict, null);
      await second.sync();
      expect(b.findById(task.id)!.purged, isTrue);
    },
  );

  test('S3 重用同名标签后清理旧实例 ID，保留新 ID', () async {
    final tag = a.saveTag(projectId: 'inbox', name: '校对');
    final day = DateTime(2026, 12, 20);
    final it = a.createTask(
      TaskDraft(
        title: 'S3 实例',
        labels: [tag.id],
        repeatKind: TaskRepeatKind.daily,
        dueDate: day,
      ),
    );
    a.setOccurrenceOverride(it.id, '2026-12-20', {
      'tagIds': [tag.id],
    });
    await first.sync();
    await second.sync();
    b.deleteTag(tag.id);
    final active = b.saveTag(projectId: 'inbox', name: '校对');
    final added = b.createTask(TaskDraft(title: '新标签', labels: [active.id]));
    await second.sync();
    await first.sync();
    for (final repo in [a, b]) {
      final row = repo.findById(it.id)!;
      expect(row.labels, isEmpty);
      expect(RecurrenceProjector.occurrenceAt(row, day)!.labels, isEmpty);
      expect(repo.findById(added.id)!.labels, [active.id]);
    }
  });
  test('收集箱看板、标签及筛选 S3 双向与个人备份', () async {
    await checkInteractionRoundTrip(
      a,
      b,
      () async {
        await first.sync();
      },
      () async {
        await second.sync();
      },
    );
  });
  test(
    '07 clearing while private chunk PUT is pending must not publish that root',
    () async {
      a.allowHistoryText(config.source, true);
      a.createTask(const TaskDraft(title: '敏感文字'));
      var cleared = false;
      bucket.afterPut = (key) {
        if (!cleared && key.contains('/blocks/')) {
          cleared = true;
          a.cleanHistory(clearText: true);
        }
      };
      await expectLater(first.sync(), throwsA(isA<S3Error>()));
      expect(await bucket.list(), isEmpty);
      await first.sync();
      expect(bucket.objects.keys.where((k) => k.contains('/blocks/')), isEmpty);
    },
  );
  test(
    '05 modified local S3 choice requires a fresh conflict and preserves its ancestors',
    () async {
      for (final r in [a, b]) {
        r.allowHistoryText(config.source, true);
      }
      final t = a.createTask(const TaskDraft(title: '初始', note: '共同'));
      await first.sync();
      await second.sync();
      a.saveTask(a.findById(t.id)!.copyWith(note: 'A'));
      b.saveTask(b.findById(t.id)!.copyWith(note: 'B'));
      await first.sync();
      await second.sync();
      final stale = second.conflicts.single;
      b.saveTask(b.findById(t.id)!.copyWith(note: 'B2'));
      await expectLater(second.resolve(stale, null), throwsA(isA<S3Error>()));
      await second.sync();
      await second.resolve(second.conflicts.single, null);
      await second.sync();
      await first.sync();
      expect(b.activities(kinds: {'create'}).single.data['superseded'], isNull);
      expect(
        b.historyBundle().events.where((e) => e['kind'] == 'note'),
        hasLength(2),
      );
      final latest = b
          .activities(kinds: {'note'}, includeText: true)
          .firstWhere((e) => e.after == 'B2');
      expect(b.previewHistory(latest.id).target, 'B');
    },
  );
  test(
    '07 pending purge invalidates a live S3 upload before root publication',
    () async {
      a.allowHistoryText(config.source, true);
      final t = a.createTask(const TaskDraft(title: '旧文'));
      a.moveToTrash(t.id);
      List<Task> undo = [];
      bucket.afterPut = (k) {
        if (k.contains('/blocks/') && undo.isEmpty) {
          undo = a.purgeTasksFromTrash([t.id]);
        }
      };
      await expectLater(first.sync(), throwsA(isA<S3Error>()));
      expect(await bucket.list(), isEmpty);
      bucket.afterPut = null;
      a.restorePurgedTasks(undo);
      await first.sync();
      expect(a.activities(taskId: t.id), isNotEmpty);
    },
  );
  test(
    '09 a peer that opted out removes its own stale blocks on explicit remote clear',
    () async {
      for (final r in [a, b]) {
        r.allowHistoryText(config.source, true);
      }
      a.createTask(const TaskDraft(title: '私有内容'));
      await first.sync();
      await second.sync();
      final old = bucket.objects.keys
          .where((k) => k.contains('/blocks/'))
          .toSet();
      expect(old.length, greaterThanOrEqualTo(2));
      b.allowHistoryText(config.source, false);
      a.cleanHistory(clearText: true);
      await first.sync();
      await second.sync();
      expect(bucket.objects.keys.toSet().intersection(old), isEmpty);
      expect(b.historyTextAllowed(config.source), isFalse);
    },
  );
  test(
    '10 one unavailable text page does not block unrelated new versions',
    () async {
      for (final r in [a, b]) {
        r.allowHistoryText(config.source, true);
      }
      a.createTask(const TaskDraft(title: '缺块任务'));
      await first.sync();
      final missing = bucket.objects.keys.firstWhere(
        (k) => k.contains('/blocks/'),
      );
      bucket.objects.remove(missing);
      final t = b.createTask(const TaskDraft(title: '第二任务', note: '需同步的旧稿'));
      b.saveTask(t.copyWith(note: '第二稿'));
      await expectLater(second.sync(), throwsA(isA<S3HistoryWarning>()));
      await expectLater(first.sync(), throwsA(isA<S3HistoryWarning>()));
      expect(
        a
            .activities(taskId: t.id, kinds: {'note'}, includeText: true)
            .single
            .before,
        '需同步的旧稿',
      );
    },
  );
  for (final local in [true, false]) {
    test(
      '05 verified legacy no-history candidate remains selectable: local=$local',
      () async {
        final t = a.createTask(const TaskDraft(title: '相同基线', note: '旧值'));
        await first.sync();
        await second.sync();
        final firstKey = config.slotKey(
          (await first.devices()).singleWhere((e) => e.mine).writer,
        );
        b.saveTask(b.findById(t.id)!.copyWith(note: '本地改稿'));
        a.saveTask(a.findById(t.id)!.copyWith(note: '无历史远端'));
        await first.sync();
        final slot =
            jsonDecode(bucket.objects[firstKey]!) as Map<String, dynamic>;
        slot.remove('history');
        slot['version'] = 1;
        bucket.objects[firstKey] = jsonEncode(slot);
        await second.sync();
        final choice = second.conflicts.single;
        await second.resolve(choice, local ? null : choice.others.single);
        await second.sync();
        expect(second.conflicts, isEmpty);
        expect(b.findById(t.id)!.note, local ? '本地改稿' : '无历史远端');
        expect(
          b.activities(kinds: {'create'}).single.data['superseded'],
          isNull,
        );
      },
    );
  }
  test(
    '09 local expiry while consent is off preserves another live cloud version',
    () async {
      var now = DateTime.utc(2026, 1, 1);
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final r = TaskRepository(db, clock: () => now);
      final writer = device(r);
      await writer.save(config, 'access', 'secret');
      r.allowHistoryText(config.source, true);
      r.createTask(const TaskDraft(title: 'X'));
      now = now.add(const Duration(days: 10));
      final t = r.createTask(const TaskDraft(title: 'Y', note: '应保留的旧稿'));
      r.saveTask(t.copyWith(note: '当前内容'));
      await writer.sync();
      r.allowHistoryText(config.source, false);
      now = now.add(const Duration(days: 21));
      await writer.sync();
      final dest = QhDatabase.inMemory();
      addTearDown(dest.close);
      final receiver = TaskRepository(dest, clock: () => now);
      final endpoint = device(receiver);
      await endpoint.save(config, 'access', 'secret');
      receiver.allowHistoryText(config.source, true);
      await endpoint.sync();
      expect(
        receiver
            .activities(taskId: t.id, kinds: {'note'}, includeText: true)
            .single
            .before,
        '应保留的旧稿',
      );
    },
  );
  test(
    '10 bounded receiver resumes at unverified pages across reopen',
    () async {
      final dir = Directory.systemTemp.createTempSync('qh-budget-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/replica.db';
      final profile = MemoryAgentCredentialStore();
      final random = math.Random(377);
      String randomText() =>
          base64Encode(List.generate(49152, (_) => random.nextInt(256)));
      final ids = <String>[], values = <String>[];
      for (final r in [a, b]) {
        r.allowHistoryText(config.source, true);
        final old = randomText();
        final t = r.createTask(TaskDraft(title: '样本${ids.length}', note: old));
        r.saveTask(t.copyWith(note: '新稿'));
        ids.add(t.id);
        values.add(old);
      }
      await first.sync();
      await second.sync();
      final reads = <String>[];
      bucket.beforeRead = (key) {
        if (key.contains('/blocks/')) reads.add(key);
      };
      for (var i = 0; i < 3; i++) {
        final db = QhDatabase.open(path);
        try {
          final r = TaskRepository(db);
          final s = S3Service(
            r,
            profile,
            factory: (_, _, _) => bucket,
            historyReadBudget: 80000,
          );
          if (await s.load() == null) {
            await s.save(config, 'sample', 'sample');
            r.allowHistoryText(config.source, true);
          }
          try {
            await s.sync();
          } on S3HistoryWarning catch (w) {
            expect(w.message, contains('分批'));
          }
          expect(r.listActive(), hasLength(2));
          if (i == 2) {
            for (var j = 0; j < 2; j++) {
              expect(
                r
                    .activities(
                      taskId: ids[j],
                      kinds: {'note'},
                      includeText: true,
                    )
                    .single
                    .before,
                values[j],
              );
            }
          }
        } finally {
          db.close();
        }
      }
      expect(reads, isNotEmpty);
    },
  );
  test('08 unrelated conflict cannot block a remote text redaction', () async {
    for (final r in [a, b]) {
      r.allowHistoryText(config.source, true);
    }
    final x = a.createTask(const TaskDraft(title: '甲'));
    final y = a.createTask(const TaskDraft(title: '乙', note: '旧版'));
    a.saveTask(y.copyWith(note: '新版'));
    await first.sync();
    await second.sync();
    a.saveTask(a.findById(x.id)!.copyWith(note: 'A'));
    b.saveTask(b.findById(x.id)!.copyWith(note: 'B'));
    a.cleanHistory(clearText: true);
    await first.sync();
    await second.sync();
    expect(second.conflicts, isNotEmpty);
    expect(b.activities(taskId: y.id, includeText: true).first.expired, isTrue);
    final decision = second.conflicts.single;
    await second.resolve(decision, decision.others.first);
    await second.sync();
    expect(
      b.activities(taskId: x.id).any((e) => e.data['superseded'] == true),
      isTrue,
    );
  });
  test(
    '09 delete retry survives a root acknowledgement failure with text consent off',
    () async {
      a.allowHistoryText(config.source, true);
      a.createTask(const TaskDraft(title: '清理前'));
      await first.sync();
      final old = bucket.objects.keys
          .where((k) => k.contains('/blocks/'))
          .toSet();
      expect(old, isNotEmpty);
      a.allowHistoryText(config.source, false);
      a.cleanHistory(clearText: true);
      bucket.loseResponse = true;
      await expectLater(first.sync(), throwsA(isA<S3Error>()));
      bucket.loseResponse = false;
      bucket.failDelete = true;
      await expectLater(first.sync(), throwsA(isA<S3Error>()));
      bucket.failDelete = false;
      await first.sync();
      expect(bucket.objects.keys.toSet().intersection(old), isEmpty);
    },
  );
  test(
    'history manifests round-trip both ways, gate old text and reject missing blocks',
    () async {
      final task = a.createTask(const TaskDraft(title: '布展', note: '未授权的原文'));
      a.saveTask(task.copyWith(note: '改后'));
      await first.sync();
      await second.sync();
      expect(b.activities(taskId: task.id), hasLength(2));
      expect(
        b.activities(taskId: task.id, includeText: true).first.before,
        isNull,
      );
      a.allowHistoryText(config.source, true);
      b.allowHistoryText(config.source, true);
      await first.sync();
      await second.sync();
      expect(
        b.activities(taskId: task.id, includeText: true).first.before,
        '未授权的原文',
      );
      b.setCompleted(task.id, true);
      await second.sync();
      await first.sync();
      expect(a.activities(taskId: task.id, kinds: {'complete'}), hasLength(1));
      await second.sync();
      final writes = bucket.writes;
      await first.sync();
      await second.sync();
      expect(bucket.writes, writes);
      final chunk = bucket.objects.keys.firstWhere(
        (k) => k.contains('/blocks/'),
      );
      bucket.objects.remove(chunk);
      b.saveTask(b.findById(task.id)!.copyWith(title: '仅旧稿缺块，任务仍能写'));
      await expectLater(second.sync(), throwsA(isA<S3Error>()));
      await expectLater(first.sync(), throwsA(isA<S3Error>()));
      expect(a.findById(task.id)!.completed, isTrue);
      expect(a.findById(task.id)!.title, '仅旧稿缺块，任务仍能写');
    },
  );

  test(
    'desktop tasks, instance completion and backup survive an S3 round trip',
    () async {
      await desktopRoundTrip(
        a,
        b,
        () async {
          await first.sync();
        },
        () async {
          await second.sync();
        },
      );
      expect(
        bucket.objects.values.join(),
        isNot(contains('desktop.scopeEpoch')),
      );
    },
  );
  testWidgets(
    'provider drafts update endpoints, clear secrets and cancel without activation',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final store = MemoryAgentCredentialStore();
      final service = S3Service(
        TaskRepository(db),
        store,
        factory: (_, _, _) => bucket,
      );
      await service.save(config, 'fixture-id', 'fixture-private');
      var listings = 0;
      bucket.onList = () => listings++;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            qhDatabaseProvider.overrideWithValue(db),
            agentCredentialStoreProvider.overrideWithValue(store),
            s3ServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(theme: QhTheme.light(), home: const S3Page()),
        ),
      );
      await tester.pumpAndSettle();
      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      String value(String label) =>
          tester.widget<TextField>(field(label)).controller!.text;
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> select(S3Provider p) async {
        await tap(find.byType(QhChoiceField<S3Provider>));
        await tap(find.text(p.label).last);
      }

      await tap(find.text('编辑配置'));
      await tester.enterText(field('Secret Access Key'), 'temporary');
      await tester.enterText(field('Secret Access Key'), '');
      await tap(find.text('测试连接'));
      expect(listings, 0);
      expect(find.textContaining('请完整填写'), findsOneWidget);
      await tester.enterText(field('Endpoint'), 'https://manual.example.org');
      await tester.enterText(field('Secret Access Key'), 'draft-secret');
      await select(S3Provider.oss);
      expect(value('Secret Access Key'), isEmpty);
      expect(value('Endpoint'), 'https://s3.oss-cn-hangzhou.aliyuncs.com');
      expect(tester.widget<TextField>(field('Endpoint')).readOnly, isTrue);
      await tester.enterText(field('Region'), 'cn-beijing');
      await tester.pumpAndSettle();
      expect(value('Endpoint'), 'https://s3.oss-cn-beijing.aliyuncs.com');
      await select(S3Provider.kodo);
      expect(field('S3 空间名'), findsOneWidget);
      await select(S3Provider.cos);
      expect(value('Endpoint'), 'https://cos.ap-shanghai.myqcloud.com');
      await select(S3Provider.aws);
      await tap(find.byTooltip('选择常用地域'));
      await tap(find.text('cn-north-1').last);
      expect(value('Endpoint'), 'https://s3.cn-north-1.amazonaws.com.cn');
      await select(S3Provider.minio);
      expect(value('Endpoint'), isEmpty);
      await select(S3Provider.custom);
      expect(value('Endpoint'), 'https://manual.example.org');
      expect(value('Secret Access Key'), isEmpty);
      await tester.enterText(field('Access Key ID'), 'other-id');
      await tester.enterText(field('Secret Access Key'), 'other-value');
      Future<void> preview(String action) async {
        final save = find.text('保存并同步');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        // The in-flight sync indicator keeps animating behind the dialog.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('切换同步位置？'), findsOneWidget);
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }

      await preview('取消');
      expect(service.config!.source, config.source);
      expect(bucket.writes, 0);
      expect(listings, 1);
      await preview('切换并同步');
      expect(
        listings,
        3,
        reason: 'Merge the revalidated snapshot without a third download',
      );
      expect(service.config!.origin.host, 'manual.example.org');
      expect(bucket.writes, 1);
      await tap(find.text('编辑配置'));
      expect(value('Secret Access Key'), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test('switch preview detects edits while the confirmation is open', () async {
    final target = S3Config(
      endpoint: 'new.example.org',
      region: 'dev',
      bucket: 'new-tasks',
      key: config.key,
    );
    await expectLater(
      first.saveAndSync(
        target,
        'fixture',
        'fixture',
        confirm: (counts) async {
          a.createTask(const TaskDraft(title: '不在预览里'));
          return true;
        },
      ),
      throwsA(
        isA<S3Error>().having((e) => e.message, 'reconfirm', contains('重新确认')),
      ),
    );
    expect(first.config!.source, config.source);
    expect(bucket.writes, 0);
    expect(a.listActive().single.title, '不在预览里');
  });
  test('COS uses the bucket host once, IP uses path addressing', () {
    expect(
      config.uri(config.key).toString(),
      'https://tasks-123456.cos.ap-shanghai.myqcloud.com/%E6%B8%85%E8%BE%89/tasks.json',
    );
    expect(
      S3Config(
        endpoint: 'tasks-123456.cos.ap-shanghai.myqcloud.com',
        region: config.region,
        bucket: config.bucket,
        key: config.key,
      ).uri(config.key),
      config.uri(config.key),
    );
    expect(
      S3Config(
        endpoint: '127.0.0.1:9000',
        region: 'local',
        bucket: 'test',
        key: 'tasks',
      ).uri('tasks').path,
      '/test/tasks',
    );
    expect(
      () => S3Config(
        endpoint: 'http://example.com',
        region: 'us',
        bucket: 'test',
        key: 'tasks',
      ),
      throwsA(isA<S3Error>()),
    );
  });
  test(
    'path-style keeps the complete host and isolates saved credentials',
    () async {
      S3Config local(String host) => S3Config(
        endpoint: host,
        region: 'local',
        bucket: 'storage',
        key: config.key,
        style: S3Style.path,
      );
      final instance = local('storage.example.org:9000');
      final other = local('example.org:9000');
      expect(
        instance.uri('data').toString(),
        'https://storage.example.org:9000/storage/data',
      );
      expect(instance.source, isNot(other.source));
      expect(S3Config.fromJson(instance.toJson()).service, instance.service);
      final client = device(a);
      await client.save(instance, 'fixture', 'fixture');
      await expectLater(client.test(other, '', ''), throwsA(isA<S3Error>()));
    },
  );
  test('custom OSS rejects path style and a mismatching signing region', () {
    for (final pair in [
      (S3Style.path, 'cn-hangzhou'),
      (S3Style.virtual, 'cn-beijing'),
    ]) {
      expect(
        () => S3Config(
          endpoint: 's3.oss-cn-hangzhou.aliyuncs.com',
          region: pair.$2,
          bucket: 'tasks',
          key: 'data',
          style: pair.$1,
        ),
        throwsA(isA<S3Error>()),
      );
    }
  });
  test('device key limit includes the UTF-8 suffix, before URL encoding', () {
    S3Config at(String key) => S3Config(
      endpoint: 's3.us-east-1.amazonaws.com',
      region: 'us-east-1',
      bucket: 'tasks',
      key: key,
    );
    final key = List.filled(323, '中').join();
    final c = at(key);
    expect(
      utf8.encode('${c.prefix}aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa.json'),
      hasLength(1024),
    );
    expect(
      () => at('${key}a'),
      throwsA(
        isA<S3Error>().having((e) => e.message, 'limit', contains('969')),
      ),
    );
  });
  test(
    'first PUT needs matching read-back, restart reuses the accepted object',
    () async {
      final store = MemoryAgentCredentialStore();
      S3Service open() => S3Service(a, store, factory: (_, _, _) => bucket);
      final client = open();
      await client.save(config, 'fixture', 'fixture');
      final task = a.createTask(const TaskDraft(title: '首次回读'));
      await client.test(config, '', '');
      expect(bucket.slotReads, 0);
      expect(bucket.writes, 0);
      bucket.readOverride = 'unexpected content';
      await expectLater(
        client.sync(),
        throwsA(
          isA<S3Error>().having(
            (e) => e.message,
            'pending',
            contains('上传结果待确认'),
          ),
        ),
      );
      expect(client.last, isNull);
      expect(bucket.writes, 1);
      expect(a.findById(task.id)!.title, '首次回读');
      bucket.readOverride = null;
      final retry = open();
      await retry.load();
      await retry.sync();
      expect(retry.last, isNotNull);
      expect(bucket.writes, 1);
      await second.sync();
      expect(b.findById(task.id)!.title, '首次回读');
    },
  );
  test(
    'lost PUT response keeps last success and does not duplicate the edit',
    () async {
      await first.sync();
      final last = first.last;
      final task = a.createTask(const TaskDraft(title: '断线后重试'));
      bucket.loseResponse = true;
      await expectLater(
        first.sync(),
        throwsA(
          isA<S3Error>().having(
            (e) => e.message,
            'pending',
            contains('上传结果待确认'),
          ),
        ),
      );
      expect(first.last, last);
      bucket.loseResponse = false;
      await first.sync();
      expect(bucket.writes, 2);
      await second.sync();
      expect(b.findById(task.id)!.title, '断线后重试');
    },
  );
  test(
    'another endpoint for the same bucket is a source mismatch, never a reset',
    () async {
      await first.sync();
      final alias = S3Config(
        endpoint: 'alias.example.org',
        region: config.region,
        bucket: config.bucket,
        key: config.key,
      );
      final before = a.readS3State(config.source);
      await expectLater(
        first.saveAndSync(
          alias,
          'fixture',
          'fixture',
          confirm: (_) async =>
              fail('invalid source must stop before confirmation'),
        ),
        throwsA(
          isA<S3Error>().having((e) => e.message, 'source', contains('来源')),
        ),
      );
      expect(first.config!.source, config.source);
      expect(a.readS3State(config.source), before);
      expect(bucket.writes, 1);
    },
  );
  test(
    'two devices merge, retain deletes and stop uploading unchanged folders',
    () async {
      final f = a.saveProjectFolder(name: '旅行');
      final p = a.createProject(name: '路线', folderId: f.id);
      final t = a.createTask(TaskDraft(title: '准备', projectId: p.id));
      await first.sync();
      await second.sync();
      expect(b.findById(t.id)!.title, '准备');
      expect(b.listProjects().singleWhere((x) => x.id == p.id).folderId, f.id);
      expect(bucket.objects.length, 2);
      b.deleteProjectFolder(f.id);
      b.moveToTrash(t.id);
      await second.sync();
      await first.sync();
      expect(a.findById(t.id)!.deleted, isTrue);
      expect(a.findProjectFolder(f.id), isNull);
      final count = bucket.writes;
      await first.sync();
      await second.sync();
      expect(bucket.writes, count);
      expect(
        a
            .pendingMutations()
            .where((m) => m['entity_id'] == t.id)
            .single['operation'],
        'delete',
      );
    },
  );
  test(
    'concurrent writes lock the local row, survive retry, and resolve causally',
    () async {
      final t = a.createTask(const TaskDraft(title: '起点'));
      await first.sync();
      await second.sync();
      a.saveTask(a.findById(t.id)!.copyWith(title: '甲'));
      b.saveTask(b.findById(t.id)!.copyWith(title: '乙'));
      await first.sync();
      await second.sync();
      await first.sync();
      expect(first.conflicts.single.local!.payload['title'], '甲');
      expect(b.findById(t.id)!.title, '乙');
      await first.resolve(first.conflicts.single, null);
      await first.sync();
      await second.sync();
      expect(second.conflicts, hasLength(1));
      final conflict = second.conflicts.single;
      await second.resolve(conflict, conflict.others.single);
      await second.sync();
      await first.sync();
      expect(b.findById(t.id)!.title, '甲');
      expect(first.conflicts, isEmpty);
      expect(second.conflicts, isEmpty);
    },
  );
  test(
    'edits during list and PUT, failed upload, retry, safe removal and clear',
    () async {
      bucket.onList = () {
        a.createTask(const TaskDraft(title: '下载中'));
        bucket.onList = null;
      };
      bucket.onPut = () {
        a.createTask(const TaskDraft(title: '上传中'));
        bucket.onPut = null;
      };
      bucket.fail = true;
      await expectLater(first.sync(), throwsA(isA<S3Error>()));
      bucket.fail = false;
      await first.sync();
      await second.sync();
      expect(
        b.listActive().map((t) => t.title),
        unorderedEquals(['下载中', '上传中']),
      );
      final slots = await first.devices();
      await expectLater(
        first.remove(slots.singleWhere((s) => s.mine)),
        throwsA(isA<S3Error>()),
      );
      await first.remove(slots.singleWhere((s) => !s.mine));
      expect(bucket.objects, hasLength(1));
      await first.clear();
      expect(a.listActive(), hasLength(2));
      expect(bucket.objects, hasLength(1));
      expect(await first.load(), isNull);
    },
  );
  test(
    'read-only legacy migration, invalid snapshot aborts before any PUT',
    () async {
      a.createTask(const TaskDraft(title: '旧任务'));
      final original = BackupService(a).exportJson();
      bucket.objects[config.key] = original;
      await second.sync();
      expect(b.listActive().single.title, '旧任务');
      expect(bucket.objects[config.key], original);
      final key = bucket.objects.keys.singleWhere((k) => k != config.key);
      bucket.objects[key] = jsonEncode({
        ...jsonDecode(bucket.objects[key]!) as Map,
        'version': 99,
      });
      await expectLater(second.sync(), throwsA(isA<S3Error>()));
      expect(bucket.writes, 1);
      expect(b.listActive().single.title, '旧任务');
    },
  );
  test('signed COS pagination, redirects, XML errors and UTF-8 PUT', () async {
    final requests = <http.Request>[];
    const id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    final wire = S3Wire(
      config,
      'test-access',
      'test-secret',
      client: MockClient((req) async {
        requests.add(req);
        if (req.method == 'PUT') return http.Response('', 200);
        if (req.url.queryParameters['list-type'] == '2') {
          final more = requests.length == 1;
          return http.Response.bytes(
            utf8.encode(
              '<ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><IsTruncated>$more</IsTruncated><Contents><Key>${config.prefix}$id.json</Key></Contents><NextContinuationToken>a+/=</NextContinuationToken></ListBucketResult>',
            ),
            200,
          );
        }
        if (req.url.path.endsWith('moved')) {
          return http.Response('test-secret', 301);
        }
        return http.Response(
          '<Error><Code>PathStyleDomainForbidden</Code><Message>test-secret</Message></Error>',
          403,
        );
      }),
    );
    addTearDown(wire.close);
    expect(await wire.list(), ['${config.prefix}$id.json']);
    expect(requests.last.url.queryParameters['continuation-token'], 'a+/=');
    expect(
      requests.first.url.host,
      'tasks-123456.cos.ap-shanghai.myqcloud.com',
    );
    expect(requests.first.url.path, '/');
    expect(
      requests.first.headers['authorization'],
      contains('/ap-shanghai/s3/aws4_request'),
    );
    await wire.put('${config.prefix}$id.json', '测试');
    expect(utf8.decode(requests.last.bodyBytes), '测试');
    expect(requests.last.url.path, startsWith('/%E6%B8%85%E8%BE%89/'));
    await expectLater(
      wire.read('moved'),
      throwsA(
        isA<S3Error>().having(
          (e) => e.message,
          'safe message',
          isNot(contains('test-secret')),
        ),
      ),
    );
    await expectLater(
      wire.read('denied'),
      throwsA(
        isA<S3Error>().having((e) => e.message, 'action', contains('虚拟主机')),
      ),
    );
    expect(requests.every((r) => !r.followRedirects), isTrue);
  });
  test(
    'file-backed database and secure profile resume after restart',
    () async {
      final dir = await Directory.systemTemp.createTemp('qh-s3-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/tasks.db';
      final store = MemoryAgentCredentialStore();
      S3Service open(QhDatabase db) =>
          S3Service(TaskRepository(db), store, factory: (_, _, _) => bucket);
      final db = QhDatabase.open(path);
      final s = open(db);
      await s.save(config, 'fixture-id', 'fixture-secret');
      s.repo.createTask(const TaskDraft(title: '文件库'));
      await s.sync();
      await s.setAutomatic(true);
      expect(
        BackupService(s.repo).exportJson(),
        isNot(contains('fixture-secret')),
      );
      expect(bucket.objects.values.single, isNot(contains('fixture-id')));
      db.close();
      final reopened = QhDatabase.open(path);
      addTearDown(reopened.close);
      final resumed = open(reopened);
      await resumed.load();
      expect(resumed.automatic, isTrue);
      await resumed.sync();
      expect(bucket.writes, 1);
      expect(resumed.repo.listActive().single.title, '文件库');
      final other = S3Config(
        endpoint: 'elsewhere.example.com',
        region: config.region,
        bucket: config.bucket,
        key: config.key,
      );
      await expectLater(resumed.test(other, '', ''), throwsA(isA<S3Error>()));
      await expectLater(
        resumed.save(config, 'another-id', ''),
        throwsA(isA<S3Error>()),
      );
      expect(resumed.config!.source, config.source);
    },
  );
  test(
    'catalog, organizer documents, task relations and purge round trip',
    () async {
      final category = a.createCategory(name: '购物');
      final tag = a.saveTag(projectId: 'inbox', name: '超市');
      final filter = a.saveSavedFilter(
        name: '计划',
        criteria: TaskFilterCriteria(categoryId: category.id),
      );
      for (final kind in TaskRepository.organizerKinds) {
        a.saveOrganizerDocument(
          kind: kind,
          id: 'sample',
          data: {'title': '可同步'},
        );
      }
      final parent = a.createTask(const TaskDraft(title: '父任务'));
      final task = a.createTask(
        TaskDraft(
          title: '买菜',
          parentId: parent.id,
          categoryId: category.id,
          labels: [tag.name],
          note: '多行\n描述',
          deadlineDate: DateTime(2027, 1, 1),
          checklistItems: const [TaskChecklistItem(id: 'step', title: '蔬菜')],
          reminders: const [TaskReminder(id: 'morning', minuteOfDay: 480)],
        ),
      );
      await first.sync();
      await second.sync();
      final copy = b.findById(task.id)!;
      expect(copy.checklistItems.single.title, '蔬菜');
      expect(copy.reminders.single.minuteOfDay, 480);
      expect(copy.parentId, parent.id);
      expect(copy.labels, [tag.name]);
      expect(copy.deadlineDate, DateTime(2027, 1, 1));
      expect(b.listSavedFilters().single.id, filter.id);
      for (final kind in TaskRepository.organizerKinds) {
        expect(b.findOrganizerDocument(kind, 'sample')!.data['title'], '可同步');
      }
      b.deleteTag(tag.id);
      b.deleteSavedFilter(filter.id);
      await second.sync();
      await first.sync();
      expect(a.findById(task.id)!.labels, isEmpty);
      expect(a.listSavedFilters(), isEmpty);
      b.moveToTrash(task.id);
      b.purgeFromTrash(task.id);
      await second.sync();
      await first.sync();
      expect(a.findById(task.id)!.purged, isTrue);
    },
  );
  test('foreign device with unseen changes cannot be removed', () async {
    await first.sync();
    await second.sync();
    final slot = (await first.devices()).singleWhere((s) => !s.mine);
    b.createTask(const TaskDraft(title: '仅旧设备有的任务'));
    await second.sync();
    await expectLater(first.remove(slot), throwsA(isA<S3Error>()));
    final fresh = (await first.devices()).singleWhere((s) => !s.mine);
    await expectLater(first.remove(fresh), throwsA(isA<S3Error>()));
    expect(bucket.objects.length, 2);
  });
  test(
    'binding mismatch rotates identity without overwriting copied slot',
    () async {
      await first.sync();
      final original = bucket.objects.keys.single;
      final j = jsonDecode(bucket.objects[original]!);
      j['deviceBindingId'] = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      final replaced = jsonEncode(j);
      bucket.objects[original] = replaced;
      await first.sync();
      expect(bucket.objects.keys, hasLength(2));
      expect(bucket.objects[original], replaced);
    },
  );
  test(
    'pending conflict refuses stale remote choice and retains newer local edits',
    () async {
      final t = a.createTask(const TaskDraft(title: '初稿'));
      await first.sync();
      await second.sync();
      a.saveTask(a.findById(t.id)!.copyWith(title: '甲'));
      b.saveTask(b.findById(t.id)!.copyWith(title: '乙'));
      await first.sync();
      await second.sync();
      final conflict = second.conflicts.single;
      b.saveTask(b.findById(t.id)!.copyWith(title: '丙'));
      await expectLater(
        second.resolve(conflict, conflict.others.single),
        throwsA(isA<S3Error>()),
      );
      expect(b.findById(t.id)!.title, '丙');
      expect(second.conflicts, hasLength(1));
    },
  );
  testWidgets(
    'foreground scheduling debounces edits, enforces one minute, cancels on pause',
    (tester) async {
      var runs = 0;
      final schedule = S3Schedule(() async {
        runs++;
      }, clock: () => tester.binding.clock.now());
      schedule.request(edit: true);
      await tester.pump(const Duration(seconds: 4));
      schedule.request(edit: true);
      await tester.pump(const Duration(seconds: 4));
      expect(runs, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(runs, 1);
      schedule.last = tester.binding.clock.now();
      schedule.request();
      await tester.pump(const Duration(seconds: 59));
      expect(runs, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(runs, 2);
      schedule.request(edit: true);
      schedule.pause();
      await tester.pump(const Duration(seconds: 6));
      expect(runs, 2);
    },
  );
  test(
    'first download cannot resurrect a folder deleted while listing',
    () async {
      final f = a.saveProjectFolder(name: '初次连接');
      b.importProjectFolder(f);
      await first.sync();
      bucket.onList = () {
        b.deleteProjectFolder(f.id);
        bucket.onList = null;
      };
      await second.sync();
      expect(b.findProjectFolder(f.id), isNull);
      expect(second.conflicts.single.local!.deleted, isTrue);
    },
  );
  test('a new tag with a previously deleted name remains usable', () async {
    final old = a.saveTag(projectId: 'inbox', name: '以后');
    a.deleteTag(old.id);
    a.saveTag(projectId: 'inbox', name: '以后');
    final t = a.createTask(const TaskDraft(title: '处理', labels: ['以后']));
    await first.sync();
    await second.sync();
    expect(b.findById(t.id)!.labels, ['以后']);
  });
  test(
    'invalid remote data rolls back unrelated changes and every queue',
    () async {
      a.createTask(const TaskDraft(title: '新任务'));
      await first.sync();
      final slot = bucket.objects.keys.single;
      final data = jsonDecode(bucket.objects[slot]!);
      final row = (data['entities'] as List).firstWhere(
        (e) => e['kind'] == 'task',
      );
      row['payload']['title'] = '篡改';
      bucket.objects[slot] = jsonEncode(data);
      await expectLater(second.sync(), throwsA(isA<S3Error>()));
      expect(b.listActive(), isEmpty);
      expect(b.pendingMutations(), isEmpty);
      expect(bucket.writes, 1);
    },
  );
  testWidgets(
    'settings restore, large text, automatic commit, pause and cancel clear',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final store = MemoryAgentCredentialStore();
      final repo = TaskRepository(db);
      final service = S3Service(repo, store, factory: (_, _, _) => bucket);
      await service.save(config, 'fixture-access', 'fixture-value');
      await service.sync();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            qhDatabaseProvider.overrideWithValue(db),
            agentCredentialStoreProvider.overrideWithValue(store),
            s3ServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(theme: QhTheme.dark(), home: const S3Page()),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(S3Page)),
      );
      final controller = container.read(s3ControllerProvider.notifier);
      expect(find.text('fixture-value'), findsNothing);
      expect(find.text('编辑配置'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('前台自动同步'), findsOneWidget);
      await tester.ensureVisible(find.text('前台自动同步'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('前台自动同步'));
      await tester.pumpAndSettle();
      expect(service.automatic, isTrue);
      repo.createTask(const TaskDraft(title: '自动推送'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(bucket.writes, 2);
      controller.foreground(false);
      repo.createTask(const TaskDraft(title: '暂停'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 61));
      expect(bucket.writes, 2);
      controller.foreground(true);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(bucket.writes, 3);
      await tester.ensureVisible(find.text('清除配置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清除配置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(service.config, isNotNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test(
    'restored HTTP session blocks S3 writes, permits read-only connection test',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final store = MemoryAgentCredentialStore();
      final repo = TaskRepository(db);
      const server = 'https://tasks.example.com';
      repo.configureSync(serverUrl: server, workspaceId: 'w');
      await SyncSessionStore(
        store,
      ).write(token: 'fixture', workspaceId: 'w', serverUrl: server, email: '');
      final service = S3Service(repo, store, factory: (_, _, _) => bucket);
      await service.save(config, 'fixture', 'fixture');
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
          agentCredentialStoreProvider.overrideWithValue(store),
          s3ServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(s3ControllerProvider.notifier);
      await controller.sync();
      expect(bucket.writes, 0);
      expect(container.read(s3ControllerProvider).message, contains('已暂停'));
      await controller.test(config, '', '');
      expect(container.read(s3ControllerProvider).message, contains('连接成功'));
      expect(bucket.objects, isEmpty);
    },
  );
  test(
    'resolution keeps its prior decision across a second conflict and clears locally',
    () async {
      final task = a.createTask(const TaskDraft(title: '原文'));
      await first.sync();
      await second.sync();
      for (final suffix in ['一', '二']) {
        a.saveTask(a.findById(task.id)!.copyWith(title: '甲$suffix'));
        b.saveTask(b.findById(task.id)!.copyWith(title: '乙$suffix'));
        await first.sync();
        await second.sync();
        final c = second.conflicts.single;
        await second.resolve(c, c.others.single);
        await second.sync();
        await first.sync();
      }
      expect(b.s3DecisionCount(config.source), 2);
      await second.clear();
      expect(b.s3DecisionCount(config.source), 0);
      expect(b.findById(task.id)!.title, '甲二');
    },
  );
  test(
    'an edit made while a successful upload is pending is sent next round',
    () async {
      final t = a.createTask(const TaskDraft(title: '上传前'));
      bucket.onPut = () {
        a.saveTask(a.findById(t.id)!.copyWith(title: '上传后'));
        bucket.onPut = null;
      };
      await first.sync();
      await second.sync();
      expect(b.findById(t.id)!.title, '上传前');
      await first.sync();
      await second.sync();
      expect(b.findById(t.id)!.title, '上传后');
    },
  );
  test(
    'losing a second pending mutation rolls the entire merge back',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final target = TaskRepository(db);
      final other = device(target);
      await other.save(config, 'fixture', 'fixture');
      final t = a.createTask(const TaskDraft(title: '原版'));
      await first.sync();
      await other.sync();
      final original = target.readS3State(config.source);
      db.raw.execute(
        "UPDATE sync_outbox SET state='inflight' WHERE entity_id=?",
        [t.id],
      );
      a.createCategory(name: '本轮新增');
      a.saveTask(a.findById(t.id)!.copyWith(title: '改动'));
      await first.sync();
      await expectLater(other.sync(), throwsA(isA<S3Error>()));
      expect(target.findById(t.id)!.title, '原版');
      expect(target.listCategories().any((e) => e.name == '本轮新增'), isFalse);
      expect(target.readS3State(config.source), original);
      expect(db.integrityCheck(), 'ok');
    },
  );
}
