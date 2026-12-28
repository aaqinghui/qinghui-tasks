// Started by the isolated Go httptest harness only. This uses two real file
// databases, the production HTTP client and in-process object transports.
// Every switch runs through the controller or the same confirmation contract.
import 'dart:io';
import 'dart:convert';
import 'package:http/io_client.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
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
        Future<void> enterHttp() async {
          await http.authenticate(
            serverUrl: url,
            email: 'test@example.com',
            password: 'secret123',
            confirm: (plan) async {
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
          await d.service.saveAndSync(
            c,
            c.username,
            'test only',
            confirm: (_) async => true,
          );
          expect(d.repo.ledger.lease.channel, 'webdav');
        }

        Future<void> enterS3() async {
          await object.saveAndSync(
            target,
            key,
            secret,
            confirm: (_) async => true,
          );
          expect(a.repo.ledger.lease.channel, 's3');
        }

        await enterHttp();
        final task = a.repo.createTask(const TaskDraft(title: '服务器任务'));
        await http.syncNow();
        expect(a.repo.pendingMutations(), isEmpty);
        // Activity uses the active destination, even when HTTP credentials
        // remain installed. Do not carry the DAV text grant over to S3.
        for (final d in [a, b]) {
          d.repo.allowHistoryText(c.source, true);
        }
        await enterDav(a); // HTTP to DAV
        await enterDav(b);
        expect(b.repo.listActive().single.title, '服务器任务');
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
          final probe = S3Wire(target, key, secret);
          try {
            expect(
              await probe.read((await probe.list()).single),
              contains('来自网盘'),
            );
          } finally {
            probe.close();
          }
        } else {
          expect(bucket.objects.values.single, contains('来自网盘'));
        }
        await enterHttp(); // S3 to HTTP
        expect(a.repo.findById(task.id)!.title, '来自网盘');
        expect(a.repo.pendingMutations(), isEmpty);
        await enterS3(); // HTTP to S3
        a.repo.saveTask(a.repo.findById(task.id)!.copyWith(title: '来自对象存储'));
        await object.sync();
        await enterDav(a); // S3 to DAV
        await b.service.sync();
        expect(b.repo.findById(task.id)!.title, '来自对象存储');
        await enterHttp(); // DAV to HTTP
        expect(a.repo.findById(task.id)!.title, '来自对象存储');
        for (final d in [a, b]) {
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
      }, _Loopback());
    },
  );
}
