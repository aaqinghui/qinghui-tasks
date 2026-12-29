// Exercise real editor focus and credentials with isolated DAV responses.
// Assertions only compare booleans to avoid logging the draft contents.
// Changing a directory never changes the service or the login identity.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/data/sync/webdav_service.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/features/settings/webdav_page.dart';
import 'webdav_roundtrip_test.dart' show DavCloud;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

void main() {
  for (final scenario in [
    'missing-internal',
    'unauthorized',
    'missing-base',
    'denied-create',
  ]) {
    testWidgets('DAV draft survives $scenario', (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final secure = MemoryAgentCredentialStore(), cloud = DavCloud();
      if (scenario == 'missing-base') cloud.dirs.clear();
      if (scenario == 'missing-internal') {
        cloud.dirs.add('/proxy/data/Qinghui/');
      }
      final service = WebDavService(
        TaskRepository(db),
        secure,
        connect: () => MockClient((req) async {
          if (scenario == 'unauthorized') return http.Response('', 401);
          if (scenario == 'denied-create' && req.method == 'MKCOL') {
            return http.Response('', 403);
          }
          return cloud
              .connect()
              .send(
                http.Request(req.method, req.url)..headers.addAll(req.headers),
              )
              .then(http.Response.fromStream);
        }),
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

      final pass = find.byType(TextField).at(2);
      bool retained() =>
          tester.widget<TextField>(pass).controller!.text == 'test password';
      await press('测试连接');
      if (scenario == 'denied-create') {
        await press('取消');
      } else {
        expect(find.byType(AlertDialog), findsNothing);
      }
      expect(cloud.uploads, 0);
      expect(cloud.requests.any((r) => r.method == 'MKCOL'), false);
      expect(retained(), isTrue);
      if (scenario == 'unauthorized') {
        expect(find.textContaining('请检查用户名和应用密码'), findsOneWidget);
        await press('保存并同步');
        expect(retained(), isTrue);
        expect(service.config, isNull);
      } else if (scenario == 'missing-base') {
        expect(find.textContaining('未找到 WebDAV 服务目录'), findsOneWidget);
      } else {
        if (scenario == 'missing-internal') {
          expect(find.text('连接成功'), findsOneWidget);
        }
        await press('保存并同步');
        await press('取消');
        expect(retained(), isTrue);
        expect(cloud.uploads, 0);
        expect(cloud.requests.any((r) => r.method == 'MKCOL'), false);
      }
      if (scenario == 'denied-create') {
        await press('保存并同步');
        await press('创建并同步');
        expect(find.textContaining('没有写入权限'), findsOneWidget);
        expect(retained(), isTrue);
        expect(service.config, isNull);
        expect(service.repo.ledger.phase, 'new');
        expect(cloud.uploads, 0);
      } else {
        await tester.enterText(find.byType(TextField).at(3), '/Edited/');
        await tester.pumpAndSettle();
        expect(retained(), isTrue);
      }
    });
  }
}
