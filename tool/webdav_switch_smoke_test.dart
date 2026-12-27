// Started by the isolated Go httptest harness only. This uses two real file
// databases, the production HTTP client and in-process object transports.
// Every switch runs through the controller or the same confirmation contract.
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import '../test/s3_sync_test.dart' as s3;
import '../test/webdav_roundtrip_test.dart' as dav;
import '../test/webdav_transport_test.dart' as wire;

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
        final object = S3Service(a.repo, a.store, factory: (_, _, _) => bucket);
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

        final c = wire.config();
        Future<void> enterS3() async {
          await object.saveAndSync(
            s3.config,
            'fixture',
            'fixture',
            confirm: (_) async => true,
          );
          expect(a.repo.ledger.lease.channel, 's3');
        }

        await enterHttp();
        final task = a.repo.createTask(const TaskDraft(title: '服务器任务'));
        await http.syncNow();
        expect(a.repo.pendingMutations(), isEmpty);
        await a.confirm(c); // HTTP to DAV
        await b.confirm(c);
        expect(b.repo.listActive().single.title, '服务器任务');
        b.repo.saveTask(b.repo.findById(task.id)!.copyWith(title: '来自网盘'));
        await b.service.sync();
        await a.service.sync();
        await enterS3(); // DAV to S3
        expect(bucket.objects.values.single, contains('来自网盘'));
        await enterHttp(); // S3 to HTTP
        expect(a.repo.findById(task.id)!.title, '来自网盘');
        expect(a.repo.pendingMutations(), isEmpty);
        await enterS3(); // HTTP to S3
        a.repo.saveTask(a.repo.findById(task.id)!.copyWith(title: '来自对象存储'));
        await object.sync();
        await a.confirm(c); // S3 to DAV
        await b.service.sync();
        expect(b.repo.findById(task.id)!.title, '来自对象存储');
        await enterHttp(); // DAV to HTTP
        expect(a.repo.findById(task.id)!.title, '来自对象存储');
        expect(a.repo.pendingMutations(), isEmpty);
        expect(a.repo.listConflicts(), isEmpty);
      }, _Loopback());
    },
  );
}
