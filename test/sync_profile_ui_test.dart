// Real settings routes with an isolated DAV transport, a separate task
// account, and an empty database. No secret goes into the widget tree.
// Exercise the profile-only write trigger as well as opt-in cancellation.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/sync_overview.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/settings/sync_page.dart';
import 'package:qinghui_tasks/features/settings/profile_header.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'webdav_roundtrip_test.dart' show DavCloud;

class _Account extends SyncController {
  @override
  SyncViewState build() => SyncViewState(
    serverUrl: 'https://other.example.org',
    email: 'private@example.org',
    deviceId: 'local',
    token: 'sample',
    workspaceId: 'other',
    syncing: false,
    message: '',
    error: '',
    syncState: ref.read(taskRepositoryProvider).readSyncState(),
    conflicts: const [],
  );
  @override
  Future<bool> withFileWriter(
    Future<void> Function() action, {
    required bool switching,
    required bool fileEnabled,
  }) async {
    await action();
    return true;
  }
}

void main() {
  testWidgets(
    'R5 repeated save in a stale profile sheet cannot replace a synced edit',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance(), focus = FocusNode();
      addTearDown(focus.dispose);
      final names = NicknameRepository(TaskRepository(db));
      names.edit('初始昵称');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            qhDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            agentCredentialStoreProvider.overrideWithValue(
              MemoryAgentCredentialStore(),
            ),
          ],
          child: MaterialApp(
            theme: QhTheme.light(),
            home: Scaffold(
              body: ProfileHeader(onSync: () {}, focus: focus),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('初始昵称'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('nickname-input')),
        '我的草稿',
      );
      names.edit('来自另一端');
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
      }
      expect(names.value, '来自另一端');
      expect(find.text('我的草稿'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'file target wins over account, opt-in is cancellable and a nickname alone triggers a round',
    (tester) async {
      final db = QhDatabase.inMemory(),
          store = MemoryAgentCredentialStore(),
          cloud = DavCloud();
      addTearDown(db.close);
      final repo = TaskRepository(db),
          dav = WebDavService(repo, store, connect: cloud.connect);
      final cfg = WebDavConfig(
        address: 'https://dav.example.org/proxy/data/',
        username: 'sample',
      );
      await dav.saveAndSync(
        cfg,
        'sample',
        'test only',
        confirm: (_) async => true,
      );
      final names = NicknameRepository(repo);
      names.edit('昵称🌙');
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            qhDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            agentCredentialStoreProvider.overrideWithValue(store),
            webDavServiceProvider.overrideWithValue(dav),
            syncControllerProvider.overrideWith(_Account.new),
          ],
          child: MaterialApp(theme: QhTheme.dark(), home: const SyncPage()),
        ),
      );
      await tester.pumpAndSettle();
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(SyncPage)),
      );
      expect(scope.read(syncOverviewProvider).summary, startsWith('WebDAV'));
      expect(find.text('使用中'), findsOneWidget);
      expect(find.text('private@example.org'), findsNothing);
      Future<void> tap(String title) async {
        final target = find.text(title).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('前台自动同步');
      expect(dav.automatic, isTrue);
      await tap('同步内容');
      final initial = cloud.requests.length;
      await tap('昵称');
      await tap('取消');
      expect(names.enabled(cfg.source), isFalse);
      expect(cloud.requests.length, initial);
      await tap('昵称');
      await tap('开启');
      expect(names.enabled(cfg.source), isTrue);
      expect(cloud.files.values.join(), contains('昵称🌙'));
      names.edit('只有昵称变化');
      await tester.pump();
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(cloud.files.values.join(), contains('只有昵称变化'));
      await tap('昵称');
      expect(names.enabled(cfg.source), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
