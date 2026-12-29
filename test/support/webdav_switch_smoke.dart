// Started by the isolated Go httptest harness only. This uses two real file
// databases, the production HTTP client and in-process object transports.
// Every switch runs through the controller or the same confirmation contract.
import 'dart:io';
import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';
import '../../tool/calendar_exchange_smoke.dart';
import 'package:qinghui_tasks/data/transfer/calendar_ports.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'dart:convert';
import 'package:http/io_client.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import '../s3_sync_test.dart' as s3;
import '../webdav_roundtrip_test.dart' as dav;
import '../webdav_transport_test.dart' as wire;

class _Loopback extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'six directed switches retain the confirmed task and reject stale destinations',
    () async {
      final url = Platform.environment['QH_TEST_URL']!;
      expect(Uri.parse(url).host, '127.0.0.1');
      await HttpOverrides.runWithHttpOverrides(() async {
        final dir = await Directory.systemTemp.createTemp('switch-test-');
        final cloud = dav.DavCloud();
        final a = dav.DavDevice('${dir.path}/a.db', cloud);
        final b = dav.DavDevice('${dir.path}/b.db', cloud);
        await a.open();
        await b.open();
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final bucket = s3.Bucket();
        final minio = Platform.environment['QH_TEST_MINIO'];
        final real = minio != null;
        final key = real ? Platform.environment['QH_TEST_ACCESS']! : 'fixture';
        final secret = real
            ? Platform.environment['QH_TEST_SECRET']!
            : 'fixture';
        var c = wire.config();
        var target = s3.config;
        if (real) {
          expect(Uri.parse(minio).host, '127.0.0.1');
          target = S3Config(
            endpoint: minio,
            bucket: 'qh-fixture',
            key: '清辉/测试.json',
            region: 'us-east-1',
            allowInsecure: true,
            style: S3Style.path,
          );
          final server = await Process.start(
            Platform.environment['QH_DAV_TEST_SERVER']!,
            [],
          );
          addTearDown(() async {
            await server.stdin.close();
            expect(await server.exitCode, 0);
          });
          final info = jsonDecode(
            await utf8.decoder
                .bind(server.stdout)
                .transform(const LineSplitter())
                .first,
          );
          final root = info['url'] as String;
          expect(Uri.parse(root).host, '127.0.0.1');
          final trust = SecurityContext(withTrustedRoots: false)
            ..setTrustedCertificatesBytes(utf8.encode(info['certificate']));
          c = WebDavConfig(
            address: root,
            username: 'fixture',
            directory: '清辉 + 100%/往返',
          );
          for (final d in [a, b]) {
            d.service = WebDavService(
              d.repo,
              d.store,
              connect: () => IOClient(HttpClient(context: trust)),
            );
          }
        }
        final object = S3Service(
          a.repo,
          a.store,
          factory: real ? null : (_, _, _) => bucket,
        );
        final container = ProviderContainer(
          overrides: [
            qhDatabaseProvider.overrideWithValue(a.db),
            agentCredentialStoreProvider.overrideWithValue(a.store),
            sharedPreferencesProvider.overrideWithValue(prefs),
            webDavServiceProvider.overrideWithValue(a.service),
            s3ServiceProvider.overrideWithValue(object),
          ],
        );
        addTearDown(() {
          container.dispose();
          a.db.close();
          b.db.close();
          dir.deleteSync(recursive: true);
        });
        final http = container.read(syncControllerProvider.notifier);
        final cancelled = <String>{};
        Future<void> cancelFirst(
          String channel,
          Future<void> Function() decline,
        ) async {
          if (!real || a.repo.ledger.lease.channel.isEmpty) return;
          final old = a.repo.ledger.lease;
          final before = a.repo.habits.revision;
          await decline();
          expect(a.repo.ledger.lease, old);
          expect(a.repo.habits.revision, before);
          cancelled.add('${old.channel}-$channel');
        }

        Future<void> enterHttp() async {
          await cancelFirst('http', () async {
            bool shown = false;
            await http.selectHttp((p) async {
              shown = true;
              expect(p.habitSummary, contains('习惯'));
              return false;
            });
            expect(shown, isTrue);
          });
          await http.authenticate(
            serverUrl: url,
            email: 'test@example.com',
            password: 'secret123',
            confirm: (plan) async {
              if (real && a.repo.habits.load().isNotEmpty) {
                expect(plan.habitSummary, contains('习惯和打卡'));
              }
              expect(
                plan.conflicts,
                isEmpty,
                reason: 'unexpected HTTP conflict ${plan.conflicts}',
              );
              return true;
            },
          );
          final state = container.read(syncControllerProvider);
          expect(state.error, isEmpty, reason: 'HTTP: ${state.message}');
          expect(a.repo.ledger.lease.channel, 'http');
        }

        Future<void> enterDav(dav.DavDevice d) async {
          if (!real) {
            await d.confirm(c);
            return;
          }
          if (d == a) {
            await cancelFirst('webdav', () async {
              final result = await d.service.saveAndSync(
                c,
                c.username,
                'test only',
                confirm: (p) async {
                  expect(p.habitSummary, contains('习惯'));
                  return false;
                },
              );
              expect(result, isNull);
            });
          }
          await d.service.saveAndSync(
            c,
            c.username,
            'test only',
            confirm: (plan) async {
              if (d == a && a.repo.habits.load().isNotEmpty) {
                expect(plan.habitSummary, contains('习惯'));
              }
              return true;
            },
          );
          expect(d.repo.ledger.lease.channel, 'webdav');
        }

        Future<void> enterS3() async {
          await cancelFirst('s3', () async {
            final result = await object.saveAndSync(
              target,
              key,
              secret,
              confirm: (p) async {
                expect(p.habitSummary, contains('习惯'));
                return false;
              },
            );
            expect(result, isNull);
          });
          await object.saveAndSync(
            target,
            key,
            secret,
            confirm: (plan) async {
              if (real) expect(plan.habitSummary, contains('习惯'));
              return true;
            },
          );
          expect(a.repo.ledger.lease.channel, 's3');
        }

        await enterHttp();
        final firstName = NicknameRepository(a.repo);
        final taskSource = a.repo.ledger.lease.source;
        firstName.edit('春');
        firstName.grant(taskSource, true);
        await http.syncNickname(a.repo.ledger.lease);
        final dbB = QhDatabase.open('${dir.path}/profile-b.db');
        final second = ProviderContainer(
          overrides: [
            qhDatabaseProvider.overrideWithValue(dbB),
            agentCredentialStoreProvider.overrideWithValue(
              MemoryAgentCredentialStore(),
            ),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
        );
        try {
          final peer = second.read(syncControllerProvider.notifier);
          await peer.authenticate(
            serverUrl: url,
            email: 'test@example.com',
            password: 'secret123',
            confirm: (_) async => true,
          );
          final name = NicknameRepository(second.read(taskRepositoryProvider));
          name.grant(name.repo.ledger.lease.source, true);
          await peer.syncNow();
          expect(
            name.value,
            '春',
            reason: second.read(syncControllerProvider).error,
          );
          name.edit('夏');
          await peer.syncNow();
          await http.syncNow();
          expect(firstName.value, '夏');
        } finally {
          second.dispose();
          dbB.close();
        }
        void allow(dav.DavDevice d) {
          final source = d.repo.ledger.lease.source;
          if (!HabitExchange.enabled(d.repo.habits, source, 'core')) {
            HabitExchange.authorize(d.repo.habits, source, 'core', true);
          }
        }

        final habit = real
            ? a.repo.habits.create(
                const HabitDraft(
                  name: '六向习惯',
                  kind: HabitKind.quantity,
                  target: 8,
                ),
              )
            : null;
        if (real) allow(a);
        final other = QhDatabase.inMemory();
        try {
          other.raw.execute(
            "UPDATE sync_authority SET phase='active',channel='http', source='loopback-fixture'",
          );
          final auth = container.read(syncControllerProvider);
          final client = container.read(syncClientProvider);
          await checkCalendarExchange(
            a.db,
            other,
            HttpCalendarPort(client, url, auth.token!, auth.deviceId, (_) {}),
            HttpCalendarPort(client, url, auth.token!, auth.deviceId, (_) {}),
          );
        } finally {
          other.close();
        }
        // Exercise history and schedule opt-outs in the same slot. A title
        // edit and a target switch must not silently enable an alarm.
        final task = a.repo.createTask(
          TaskDraft(
            title: '服务器任务',
            dueDate: DateTime(2027, 1, 1),
            dueTimeMinutes: 540,
            scheduleReminderEnabled: false,
          ),
        );
        await http.syncNow();
        expect(a.repo.pendingMutations(), isEmpty);
        // Activity uses the active destination, even when HTTP credentials
        // remain installed. Do not carry the DAV text grant over to S3.
        for (final d in [a, b]) {
          d.repo.allowHistoryText(c.source, true);
        }
        await enterDav(a); // HTTP to DAV
        await enterDav(b);
        expect(firstName.enabled(c.source), false);
        final davName = NicknameRepository(b.repo);
        firstName.grant(c.source, true);
        davName.grant(c.source, true);
        await a.service.syncNickname(a.repo.ledger.lease);
        await b.service.syncNickname(b.repo.ledger.lease);
        expect(davName.value, '夏');
        davName.edit('秋');
        await b.service.sync();
        await a.service.sync();
        expect(firstName.value, '秋');
        if (habit != null) {
          allow(a);
          allow(b);
          await a.service.sync();
          await b.service.sync();
          expect(b.repo.habits.one(habit).habit.name, '六向习惯');
          b.repo.habits.record(habit, b.repo.habits.today, amount: 2);
        }
        expect(b.repo.listActive().single.title, '服务器任务');
        expect(b.repo.findById(task.id)!.scheduleReminderEnabled, isFalse);
        expect(
          b.repo
              .activities(taskId: task.id, kinds: {'create'}, includeText: true)
              .single
              .after,
          '服务器任务',
        );
        b.repo.saveTask(b.repo.findById(task.id)!.copyWith(title: '来自网盘'));
        await b.service.sync();
        await a.service.sync();
        await enterS3(); // DAV to S3
        expect(
          a.repo
              .activities(taskId: task.id, kinds: {'title'}, includeText: true)
              .single
              .before,
          '服务器任务',
        );
        expect(a.repo.historyTextAllowed(target.source), isFalse);
        if (real) {
          allow(a);
          await object.sync();
          expect(a.repo.habits.one(habit!).day(DateTime.now()).amount, 2);
          final probe = S3Wire(target, key, secret);
          try {
            expect(
              await probe.read((await probe.list()).single),
              contains('来自网盘'),
            );
          } finally {
            probe.close();
          }
          final empty = QhDatabase.inMemory();
          try {
            final other = S3Service(
              TaskRepository(empty),
              MemoryAgentCredentialStore(),
            );
            await other.save(target, key, secret);
            final peerName = NicknameRepository(other.repo);
            expect(firstName.enabled(target.source), false);
            firstName.grant(target.source, true);
            peerName.grant(target.source, true);
            await object.syncNickname(object.ledger.lease);
            await other.syncNickname(other.ledger.lease);
            expect(peerName.value, '秋');
            peerName.edit('冬');
            await other.sync();
            await object.sync();
            expect(firstName.value, '冬');
            peerName.edit('');
            await other.sync();
            await object.sync();
            expect(firstName.value, '');
            HabitExchange.authorize(
              other.repo.habits,
              target.source,
              'core',
              true,
            );
            await other.sync();
            expect(
              other.repo.findById(task.id)!.scheduleReminderEnabled,
              isFalse,
            );
            expect(other.repo.habits.one(habit).day(DateTime.now()).amount, 2);
            other.repo.habits.record(habit, other.repo.habits.today);
            await other.sync();
            await object.sync();
            expect(a.repo.habits.one(habit).day(DateTime.now()).amount, 3);
            // Use a fresh replica so the HTTP calendar identities above
            // cannot grant permission or supply a cached body on MinIO.
            final sending = QhDatabase.inMemory();
            try {
              final sender = S3Service(
                TaskRepository(sending),
                MemoryAgentCredentialStore(),
              );
              await sender.save(target, key, secret);
              await sender.sync();
              await sender.withCalendarWire(
                (left) => other.withCalendarWire(
                  (right) => checkCalendarExchange(
                    sending,
                    empty,
                    FileCalendarPort(left, (_) {}),
                    FileCalendarPort(right, (_) {}),
                  ),
                ),
              );
            } finally {
              sending.close();
            }
          } finally {
            empty.close();
          }
        } else {
          expect(bucket.objects.values.single, contains('来自网盘'));
        }
        await enterHttp(); // S3 to HTTP
        expect(a.repo.findById(task.id)!.title, '来自网盘');
        expect(a.repo.pendingMutations(), isEmpty);
        if (habit != null) {
          allow(a);
          await http.syncNow();
          expect(container.read(syncControllerProvider).error, isEmpty);
          a.repo.habits.record(habit, a.repo.habits.today);
          await http.syncNow();
        }
        await enterS3(); // HTTP to S3
        a.repo.saveTask(a.repo.findById(task.id)!.copyWith(title: '来自对象存储'));
        await object.sync();
        await enterDav(a); // S3 to DAV
        if (habit != null) {
          allow(a);
          await a.service.sync();
        }
        await b.service.sync();
        if (habit != null) {
          expect(b.repo.habits.one(habit).day(DateTime.now()).amount, 4);
        }
        expect(b.repo.findById(task.id)!.title, '来自对象存储');
        await enterHttp(); // DAV to HTTP
        if (habit != null) {
          allow(a);
          await http.syncNow();
          expect(a.repo.habits.one(habit).day(DateTime.now()).amount, 4);
          expect(container.read(syncControllerProvider).error, isEmpty);
        }
        expect(a.repo.findById(task.id)!.title, '来自对象存储');
        for (final d in [a, b]) {
          expect(d.repo.findById(task.id)!.scheduleReminderEnabled, isFalse);
          expect(d.repo.findById(task.id)!.dueTimeMinutes, 540);
          expect(
            d.repo.activities(taskId: task.id, kinds: {'create'}),
            hasLength(1),
          );
          expect(
            d.repo.activities(taskId: task.id, kinds: {'title'}),
            hasLength(2),
          );
        }
        expect(a.repo.historyTextAllowed(a.repo.ledger.lease.source), isFalse);
        expect(a.repo.pendingMutations(), isEmpty);
        expect(a.repo.listConflicts(), isEmpty);
        if (real) {
          expect(cancelled, hasLength(6));
        }
      }, _Loopback());
    },
  );
}
