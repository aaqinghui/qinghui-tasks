import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/system_accent.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const systemAccent = Color(0xFF006A6A);

  test('dynamic accent drives the generated Material color scheme', () {
    final base = QhTheme.light();
    final dynamicTheme = QhTheme.light(accentColor: systemAccent);
    final expected = ColorScheme.fromSeed(
      seedColor: systemAccent,
      brightness: Brightness.light,
    );

    expect(dynamicTheme.colorScheme.primary, isNot(base.colorScheme.primary));
    expect(dynamicTheme.colorScheme.primary, expected.primary);
  });

  testWidgets('appearance toggle applies the platform accent', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
          systemAccentColorValueProvider.overrideWithValue(
            systemAccent.toARGB32(),
          ),
        ],
        child: const QinghuiApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('appearance-dynamic-color')));
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final expected = ColorScheme.fromSeed(
      seedColor: systemAccent,
      brightness: Brightness.light,
    );
    expect(preferences.getBool('appearance.dynamic_color'), isTrue);
    expect(app.theme!.colorScheme.primary, expected.primary);
  });
}
