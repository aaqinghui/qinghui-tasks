// Runs only from the isolated filesync Go harness on loopback services.
// Separate file-backed databases and credential stores exercise the production
// HTTP controller and both file services. No normal user account is used.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/navigation_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/domain/models/main_navigation.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

class _Local extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (channel, incremental) in [
    ('http', false),
    ('s3', false),
    ('webdav', false),
    ('s3', true),
    ('webdav', true),
  ]) {
    test('导航独立授权与两端往返 $channel incremental=$incremental', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final env = Platform.environment;
        final dir = await Directory.systemTemp.createTemp('navigation-pair-');
        addTearDown(() => dir.delete(recursive: true));
        String local(String root) {
          expect(Uri.parse(root).host, '127.0.0.1');
          return root;
        }

        late WebDavConfig web;
        late SecurityContext trust;
        if (channel == 'webdav') {
          final fixture = await Process.start(env['QH_DAV_TEST_SERVER']!, []);
          addTearDown(() async {
            await fixture.stdin.close();
            expect(await fixture.exitCode, 0);
          });
          final info = jsonDecode(
            await utf8.decoder
                .bind(fixture.stdout)
                .transform(const LineSplitter())
                .first,
          );
          trust = SecurityContext(withTrustedRoots: false)
            ..setTrustedCertificatesBytes(
              utf8.encode(info['certificate'] as String),
            );
          web = WebDavConfig(
            address: local(info['url']),
            username: 'fixture',
            directory: '清辉/导航',
          );
        }
        Future<
          ({
            NavigationRepository store,
            Future<void> Function() run,
            AppPreferencesController ui,
          })
        >
        device(String name) async {
          final db = QhDatabase.open('${dir.path}/$name.sqlite');
          addTearDown(db.close);
          final repo = TaskRepository(db), creds = MemoryAgentCredentialStore();
          final nav = NavigationRepository(db);
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          initializeNavigation(nav, prefs, fresh: false);
          final box = ProviderContainer(
            overrides: [
              qhDatabaseProvider.overrideWithValue(db),
              agentCredentialStoreProvider.overrideWithValue(creds),
              sharedPreferencesProvider.overrideWithValue(prefs),
              navigationRepositoryProvider.overrideWithValue(nav),
            ],
          );
          addTearDown(box.dispose);
          late Future<void> Function() sync;
          if (channel == 'http') {
            final client = box.read(syncControllerProvider.notifier);
            await client.authenticate(
              serverUrl: local(env['QH_TEST_URL']!),
              email: 'test@example.com',
              password: 'secret123',
              confirm: (_) async => true,
            );
            expect(box.read(syncControllerProvider).error, isEmpty);
            sync = () async {
              await client.syncNow();
              expect(box.read(syncControllerProvider).error, isEmpty);
            };
          } else if (channel == 's3') {
            final svc = S3Service(repo, creds);
            final c = S3Config(
              endpoint: local(env['QH_TEST_MINIO']!),
              bucket: 'qh-fixture',
              key: incremental ? '导航/增量.json' : '导航/清辉.json',
              region: 'us-east-1',
              allowInsecure: true,
              style: S3Style.path,
            );
            await svc.saveAndSync(
              c,
              env['QH_TEST_ACCESS']!,
              env['QH_TEST_SECRET']!,
              incremental: incremental,
              confirm: (_) async => true,
            );
            sync = () async {
              await svc.sync();
            };
          } else {
            final svc = WebDavService(
              repo,
              creds,
              connect: () => IOClient(HttpClient(context: trust)),
            );
            await svc.saveAndSync(
              web,
              web.username,
              'test only',
              incremental: incremental,
              confirm: (_) async => true,
            );
            sync = () async {
              await svc.sync();
            };
          }
          expect(nav.book.lease.channel, channel);
          nav.authorize(true);
          final ui = box.read(appPreferencesProvider.notifier);
          return (
            store: nav,
            run: () async {
              await sync();
              ui.refreshNavigation();
            },
            ui: ui,
          );
        }

        final a = await device('a'), b = await device('b');
        await a.run();
        await b.run();
        expect(a.store.book.get(a.store.target, 'navigation:base'), isNotNull);
        a.ui.saveNavigation(
          NavigationLayout(MainTab.defaults, BottomMode.more),
        );
        await a.run();
        await b.run();
        expect(b.store.current!.mode, BottomMode.more);
        b.ui.saveNavigation(
          NavigationLayout(MainTab.defaults.reversed.toList(), BottomMode.more),
        );
        await b.run();
        await a.run();
        expect(a.store.current!.tabs, MainTab.defaults.reversed.toList());
        expect(a.store.habits.revision, 0);
        expect(b.store.habits.revision, 0);
        b.store.authorize(false);
        a.ui.saveNavigation(
          NavigationLayout([MainTab.mine, MainTab.tasks], BottomMode.scroll),
        );
        await a.run();
        await b.run();
        expect(b.store.current!.mode, BottomMode.more);
        b.store.authorize(true);
        await b.run();
        expect(b.store.candidates, isNotEmpty);
        b.store.choose(
          b.store.candidates.firstWhere(
            (v) => v.tabs.length == 2 && v.mode == BottomMode.scroll,
          ),
        );
        await b.run();
        await a.run();
        expect(a.store.current!.toJson(), b.store.current!.toJson());
        final reopened = QhDatabase.open('${dir.path}/b.sqlite');
        try {
          expect(NavigationRepository(reopened).current!.tabs, [
            MainTab.mine,
            MainTab.tasks,
          ]);
        } finally {
          reopened.close();
        }
      }, _Local());
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
