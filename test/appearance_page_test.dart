import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Map<String, Object> initialValues = const {},
}) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(initialValues);
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
      ],
      child: const QinghuiApp(),
    ),
  );
  await tester.pumpAndSettle();
  appRouter.go('/');
  await tester.pumpAndSettle();
  await tester.tap(find.text('我的'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('外观'));
  await tester.pumpAndSettle();
  return preferences;
}

Future<void> _expandRules(WidgetTester tester) async {
  final row = find.text('主题规则');
  await tester.ensureVisible(row);
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _importRules(WidgetTester tester, String raw) async {
  final input = find.byKey(const ValueKey('appearance-rules'));
  await tester.ensureVisible(input);
  await tester.enterText(input, raw);
  final button = find.byKey(const ValueKey('appearance-import'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('imports V2 rules, previews them and applies atomically', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final preferences = await _pumpApp(tester, database);
    await _expandRules(tester);

    const rules = '''
{
  "version": 2,
  "preset": "compact",
  "style": {"accent": "#0F7C83", "rhythm": "roomy"},
  "components": {"button": {"radius": 20}},
  "pages": {
    "editor": {
      "orders": {"editor": ["checklist", "schedule", "tags"]}
    }
  }
}''';
    await _importRules(tester, rules);
    expect(find.text('规则已载入草稿。'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('appearance-preview')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('appearance-preview-page')),
      findsOneWidget,
    );
    expect(find.text('预设 compact'), findsOneWidget);
    expect(find.text('页面 任务编辑'), findsOneWidget);
    expect(find.text('圆角 20'), findsOneWidget);
    expect(find.text('间距 14'), findsOneWidget);
    expect(find.text('1. 待办'), findsOneWidget);
    expect(find.text('2. 安排与提醒'), findsOneWidget);
    expect(find.text('3. 标签及更多属性'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('appearance-preview-back')));
    await tester.pumpAndSettle();
    final apply = find.byKey(const ValueKey('appearance-apply'));
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.text('外观已应用。'), findsOneWidget);

    final stored = preferences.getString('appearance.rules_v2')!;
    expect(stored, contains('"preset": "compact"'));
    expect(stored, contains('"accent": "#0F7C83"'));
    expect(stored, contains('"button"'));
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(
      app.theme!.colorScheme.primary,
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF0F7C83),
        brightness: Brightness.light,
      ).primary,
    );
  });

  testWidgets('invalid rules fail without replacing the applied draft', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final preferences = await _pumpApp(tester, database);
    await _expandRules(tester);

    await _importRules(tester, '{"version":3}');
    expect(find.text('主题版本须为 2。'), findsOneWidget);
    expect(preferences.getString('appearance.rules_v2'), isNull);

    await _importRules(
      tester,
      ':root { --qh-accent: #123456; --qh-row-density: compact; }',
    );
    expect(find.text('规则已载入草稿。'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('appearance-apply')));
    await tester.pumpAndSettle();
    final stored = preferences.getString('appearance.rules_v2')!;
    expect(stored, contains('"version": 2'));
    expect(stored, contains('"accent": "#123456"'));
    expect(stored, contains('"rhythm": "compact"'));
  });

  testWidgets('applying draft clears dynamic color without platform support', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: const {'appearance.dynamic_color': true},
    );
    await _expandRules(tester);

    await _importRules(tester, '{"version":2,"preset":"compact"}');
    await tester.tap(find.byKey(const ValueKey('appearance-apply')));
    await tester.pumpAndSettle();

    expect(find.text('外观已应用。'), findsOneWidget);
    expect(preferences.getBool('appearance.dynamic_color'), isFalse);
  });

  testWidgets('advanced editor writes page and component exceptions', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final preferences = await _pumpApp(tester, database);
    final expand = find.text('页面与控件');
    await tester.ensureVisible(expand);
    await tester.tap(expand);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('appearance-scope')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('任务编辑').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('appearance-role')));
    await tester.tap(find.byKey(const ValueKey('appearance-role')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('操作按钮'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('appearance-radius')));
    await tester.tap(find.byKey(const ValueKey('appearance-radius')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('24'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('24').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('appearance-apply')));
    await tester.pumpAndSettle();
    final stored = preferences.getString('appearance.rules_v2')!;
    expect(stored, contains('"pages"'));
    expect(stored, contains('"editor"'));
    expect(stored, contains('"button"'));
    expect(stored, contains('"radius": 24'));
  });
}
