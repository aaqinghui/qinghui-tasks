import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

void main() {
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
