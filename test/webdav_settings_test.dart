import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/features/settings/webdav_page.dart';
import 'webdav_roundtrip_test.dart' show DavCloud;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

void main() {
  for (final delta in [false, true]) {
    testWidgets(
      'large dark DAV form previews and cancels, then confirms without replaying a password delta=$delta',
      (tester) async {
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final secure = MemoryAgentCredentialStore(), cloud = DavCloud();
        final service = WebDavService(
          TaskRepository(db),
          secure,
          connect: cloud.connect,
        );
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        tester.view.physicalSize = const Size(360, 780);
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
              agentCredentialStoreProvider.overrideWithValue(secure),
              webDavServiceProvider.overrideWithValue(service),
            ],
            child: MaterialApp(theme: QhTheme.dark(), home: const WebDavPage()),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> press(String label) async {
          final node = find.text(label).last;
          await tester.ensureVisible(node);
          await tester.pumpAndSettle();
          await tester.tap(node);
          await tester.pumpAndSettle();
        }

        for (final (index, value) in [
          'https://dav.example.org:5006/proxy/data/',
          'fixture@example.org',
          'test password',
        ].indexed) {
          final field = find.byType(TextField).at(index);
          await tester.ensureVisible(field);
          await tester.enterText(field, value);
          await tester.pumpAndSettle();
        }
        if (delta) await press('增量同步');
        await press('测试连接');
        expect(find.text('创建同步目录？'), findsOneWidget);
        expect(cloud.dirs, {'/proxy/data/'});
        await press('取消');
        final directory = find.byType(TextField).at(3);
        await tester.ensureVisible(directory);
        await tester.enterText(directory, '/Private/Notes/');
        await tester.pumpAndSettle();
        bool retained() =>
            tester
                .widget<TextField>(find.byType(TextField).at(2))
                .controller!
                .text ==
            'test password';
        expect(retained(), isTrue);
        await press('测试连接');
        await press('创建并复测');
        expect(cloud.dirs, {
          '/proxy/data/',
          '/proxy/data/Private/',
          '/proxy/data/Private/Notes/',
        });
        expect(service.config, isNull);
        expect(retained(), isTrue);
        expect(cloud.uploads, 0);
        await press('保存并同步');
        expect(find.text('确认同步位置？'), findsOneWidget);
        await press('取消');
        expect(service.config, isNull);
        expect(cloud.uploads, 0);
        await press('保存并同步');
        await press('确认并同步');
        expect(service.enabled, isTrue);
        if (delta) {
          expect(cloud.uploads, greaterThan(1));
          expect(service.incremental, isTrue);
        } else {
          expect(cloud.uploads, 1);
        }
        expect(find.byType(TextField), findsNothing);
        await press('编辑配置');
        expect(
          tester
              .widget<TextField>(find.byType(TextField).at(2))
              .controller!
              .text,
          isEmpty,
        );
        if (delta) {
          expect(
            tester.widget<TextField>(find.byType(TextField).at(2)).obscureText,
            isTrue,
          );
          await press('前台自动同步');
          expect(service.automatic, isTrue);
        }
        await press('暂停同步');
        expect(service.enabled, isFalse);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'settings offers WebDAV and leaves an unconfirmed draft inactive',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final secure = MemoryAgentCredentialStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            qhDatabaseProvider.overrideWithValue(db),
            agentCredentialStoreProvider.overrideWithValue(secure),
          ],
          child: const QinghuiApp(),
        ),
      );
      await tester.pumpAndSettle();
      appRouter.go('/sync');
      await tester.pumpAndSettle();
      expect(find.text('WebDAV'), findsOneWidget);
      await tester.ensureVisible(find.text('WebDAV'));
      await tester.tap(find.text('WebDAV'));
      await tester.pumpAndSettle();
      expect(find.text('WebDAV 同步'), findsOneWidget);
      expect(find.text('https://dav.jianguoyun.com/dav/'), findsOneWidget);
      expect(find.text('测试连接'), findsOneWidget);
      expect(find.text('保存并同步'), findsOneWidget);
      expect(await secure.read('webdav.profile.v1'), isNull);
      appRouter.go('/');
      await tester.pumpAndSettle();
    },
  );
}
