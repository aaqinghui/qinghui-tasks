// Compatibility with mixed text pages emitted by earlier development builds.
// Receiver and sender use independent SQLite stores against synthetic S3.
// Revoking text access must never require a read just to calculate garbage.
import 'dart:convert';
import 'package:qinghui_tasks/data/sync/history_bundle.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 's3_sync_test.dart' show Bucket, config;

void main() {
  test(
    'legacy mixed page is protected on opt-out, then safely split upon reauthorization',
    () async {
      var now = DateTime.utc(2026, 1, 1);
      final bucket = Bucket();
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final r = TaskRepository(db, clock: () => now);
      final s = S3Service(
        r,
        MemoryAgentCredentialStore(),
        factory: (_, _, _) => bucket,
      );
      await s.save(config, 'local', 'test');
      r.allowHistoryText(config.source, true);
      final x = r.createTask(const TaskDraft(title: 'X'));
      now = now.add(const Duration(days: 10));
      final y = r.createTask(const TaskDraft(title: 'Y', note: '有效旧稿'));
      r.saveTask(y.copyWith(note: '改后'));
      await s.sync();
      final key = (await bucket.list()).single;
      final raw = jsonDecode(bucket.objects[key]!);
      final root = raw['history'];
      final text = r.historyBundle(includeText: true).texts;
      final old = HistoryBundle(texts: text).pack().single;
      final hash = s3Hash(old);
      final oldKey =
          '${config.key}.sync/history/v1/blocks/${raw['writerId']}/$hash.json';
      bucket.objects.removeWhere((k, v) => k.contains('/blocks/'));
      bucket.objects[oldKey] = old;
      root['textPages'] = [
        {
          'ids': [for (final row in text) row['id']],
          'parts': [hash],
        },
      ];
      bucket.objects[key] = jsonEncode(raw);
      r.allowHistoryText(config.source, false);
      now = now.add(const Duration(days: 21));
      var fetched = 0;
      bucket.beforeRead = (k) {
        if (k == oldKey) fetched++;
      };
      await expectLater(s.sync(), throwsA(isA<S3HistoryWarning>()));
      expect(fetched, 0);
      expect(r.historyGcPending, isTrue);
      expect(bucket.objects[oldKey], old);
      // The same database may point at a different bucket or writer. Neither
      // has authority to split the mixed page in the previous namespace.
      for (final otherLocation in [true, false]) {
        final otherBucket = Bucket();
        final otherService = S3Service(
          r,
          MemoryAgentCredentialStore(),
          factory: (_, _, _) => otherBucket,
        );
        final location = otherLocation
            ? S3Config(
                endpoint: 'cos.ap-shanghai.myqcloud.com',
                region: 'ap-shanghai',
                bucket: 'other-123456',
                key: config.key,
              )
            : config;
        await otherService.saveAndSync(
          location,
          'local',
          'test',
          confirm: (_) async => true,
        );
        await otherService.sync();
        expect(r.historyTextAllowed(location.source), isFalse);
        expect(
          otherBucket.objects.keys.where((k) => k.contains('/blocks/')),
          isEmpty,
        );
        expect(r.historyGcPending, isTrue);
      }
      expect(
        r.activities(taskId: x.id, includeText: true).single.expired,
        isTrue,
      );
      expect(
        r
            .activities(taskId: y.id, kinds: {'note'}, includeText: true)
            .single
            .before,
        '有效旧稿',
      );
      r.allowHistoryText(config.source, true);
      await s.sync();
      expect(r.historyGcPending, isFalse);
      expect(bucket.objects.containsKey(oldKey), isFalse);
      final other = QhDatabase.inMemory();
      addTearDown(other.close);
      final b = TaskRepository(other, clock: () => now);
      b.allowHistoryText(config.source, true);
      final peer = S3Service(
        b,
        MemoryAgentCredentialStore(),
        factory: (_, _, _) => bucket,
      );
      await peer.save(config, 'local', 'test');
      await peer.sync();
      expect(
        b
            .activities(taskId: y.id, kinds: {'note'}, includeText: true)
            .single
            .before,
        '有效旧稿',
      );
      expect(
        b.activities(taskId: x.id, includeText: true).single.after,
        isNull,
      );
    },
  );
  for (final bindingChanged in [false, true]) {
    test(
      '09 return to A after reloading B, binding changed=$bindingChanged',
      () async {
        var now = DateTime.utc(2026, 1, 1);
        final bucket = Bucket();
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final r = TaskRepository(db, clock: () => now);
        final store = MemoryAgentCredentialStore(), other = Bucket();
        S3Service open() => S3Service(
          r,
          store,
          factory: (c, _, _) => c.source == config.source ? bucket : other,
        );
        final s = open();
        await s.save(config, 'local', 'test');
        r.allowHistoryText(config.source, true);
        final x = r.createTask(const TaskDraft(title: 'X'));
        now = now.add(const Duration(days: 10));
        final y = r.createTask(const TaskDraft(title: 'Y', note: '有效旧稿'));
        r.saveTask(y.copyWith(note: '改后'));
        await s.sync();
        final key = (await bucket.list()).single;
        final raw = jsonDecode(bucket.objects[key]!);
        final root = raw['history'];
        final text = r.historyBundle(includeText: true).texts;
        final old = HistoryBundle(texts: text).pack().single;
        final hash = s3Hash(old);
        final oldKey =
            '${config.key}.sync/history/v1/blocks/${raw['writerId']}/$hash.json';
        bucket.objects.removeWhere((k, v) => k.contains('/blocks/'));
        bucket.objects[oldKey] = old;
        root['textPages'] = [
          {
            'ids': [for (final row in text) row['id']],
            'parts': [hash],
          },
        ];
        bucket.objects[key] = jsonEncode(raw);
        r.allowHistoryText(config.source, false);
        now = now.add(const Duration(days: 21));
        var fetched = 0;
        bucket.beforeRead = (k) {
          if (k == oldKey) fetched++;
        };
        await expectLater(s.sync(), throwsA(isA<S3HistoryWarning>()));
        expect(fetched, 0);
        expect(r.historyGcPending, isTrue);
        expect(bucket.objects[oldKey], old);
        expect(s.pendingHistoryCleanup, isTrue);
        final saved = Map.of(bucket.objects);
        final otherConfig = S3Config(
          endpoint: 'cos.ap-shanghai.myqcloud.com',
          region: 'ap-shanghai',
          bucket: 'other-123456',
          key: config.key,
        );
        int confirmations = 0;
        await s.saveAndSync(
          otherConfig,
          'test',
          'test',
          confirm: (_) async {
            confirmations++;
            return true;
          },
        );
        expect(confirmations, 1);
        expect(s.config!.source, otherConfig.source);
        expect(s.pendingHistoryCleanup, isFalse);
        expect(r.historyGcPending, isTrue);
        expect(r.historyTextAllowed(otherConfig.source), isFalse);
        final newService = open();
        await newService.load();
        await newService.sync();
        expect(newService.config!.source, otherConfig.source);
        expect(newService.pendingHistoryCleanup, isFalse);
        expect(r.historyGcPendingFor(config.source, raw['writerId']), isTrue);
        expect(r.historyTextAllowed(otherConfig.source), isFalse);
        expect(
          other.objects.keys.where(
            (k) => k.contains('/blocks/') || k.contains('/index/'),
          ),
          isEmpty,
        );
        expect(other.objects.values.any((v) => v.contains('有效旧稿')), isFalse);
        expect(bucket.objects, saved);
        expect(fetched, 0);
        expect(
          r.activities(taskId: x.id, includeText: true).single.expired,
          isTrue,
        );
        if (bindingChanged) {
          final replaced = jsonDecode(bucket.objects[key]!);
          replaced['deviceBindingId'] = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
          bucket.objects[key] = jsonEncode(replaced);
          final cloudBefore = Map.of(bucket.objects);
          await newService.saveAndSync(
            config,
            'local',
            'test',
            confirm: (_) async => true,
          );
          expect(newService.otherCleanupWriter, raw['writerId']);
          expect(newService.pendingHistoryCleanup, isFalse);
          expect(r.historyTextAllowed(config.source), isFalse);
          expect(fetched, 0);
          for (final e in cloudBefore.entries) {
            expect(bucket.objects[e.key], e.value);
          }
          expect(
            (await newService.devices()).singleWhere((d) => d.mine).writer,
            isNot(raw['writerId']),
          );
          return;
        }
        await expectLater(
          newService.saveAndSync(
            config,
            'local',
            'test',
            confirm: (_) async => true,
          ),
          throwsA(isA<S3HistoryWarning>()),
        );
        expect(newService.pendingHistoryCleanup, isTrue);
        expect(
          (await newService.devices()).singleWhere((d) => d.mine).writer,
          raw['writerId'],
        );
        expect(r.historyTextAllowed(config.source), isFalse);
        expect(fetched, 0);
        expect(bucket.objects[oldKey], old);
        r.allowHistoryText(config.source, true);
        await newService.sync();
        expect(bucket.objects[oldKey], isNull);
        expect(r.historyGcPending, isFalse);
        expect(
          r
              .activities(taskId: y.id, kinds: {'note'}, includeText: true)
              .single
              .before,
          '有效旧稿',
        );
        expect((await newService.devices()).length, 1);
        expect(r.historyTextAllowed(otherConfig.source), isFalse);
      },
    );
  }
}
