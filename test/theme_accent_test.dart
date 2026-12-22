import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/system_accent.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/features/tasks/task_row.dart';
import 'package:qinghui_tasks/platform/native_surfaces.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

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

  test('platform dynamic scheme supplies complete light and dark roles', () {
    final scheme = QhPlatformColorScheme.fromMap({
      'lightPrimary': 0xFF123456,
      'lightOnPrimary': 0xFFFFFFFF,
      'lightPrimaryContainer': 0xFFDDE8FF,
      'lightOnPrimaryContainer': 0xFF001A41,
      'lightSecondary': 0xFF55606F,
      'lightOnSecondary': 0xFF101112,
      'lightSecondaryContainer': 0xFFD9E3F2,
      'lightOnSecondaryContainer': 0xFF202122,
      'lightTertiary': 0xFF705574,
      'lightOnTertiary': 0xFF303132,
      'lightTertiaryContainer': 0xFFFAD8FD,
      'lightOnTertiaryContainer': 0xFF404142,
      'lightError': 0xFFBA1A1A,
      'lightOnError': 0xFF505152,
      'lightErrorContainer': 0xFFFFDAD6,
      'lightOnErrorContainer': 0xFF606162,
      'lightSurface': 0xFFF8F9FF,
      'lightOnSurface': 0xFF191C20,
      'lightOnSurfaceVariant': 0xFF43474E,
      'lightOutline': 0xFF73777F,
      'lightOutlineVariant': 0xFFC3C7CF,
      'darkPrimary': 0xFFA8C7FA,
      'darkOnPrimary': 0xFF00315F,
      'darkPrimaryContainer': 0xFF004787,
      'darkOnPrimaryContainer': 0xFFD6E3FF,
      'darkSecondary': 0xFFBDC7DC,
      'darkOnSecondary': 0xFF707172,
      'darkSecondaryContainer': 0xFF3D4857,
      'darkOnSecondaryContainer': 0xFF808182,
      'darkTertiary': 0xFFDDBCE0,
      'darkOnTertiary': 0xFF909192,
      'darkTertiaryContainer': 0xFF573E5C,
      'darkOnTertiaryContainer': 0xFFA0A1A2,
      'darkError': 0xFFFFB4AB,
      'darkOnError': 0xFFB0B1B2,
      'darkErrorContainer': 0xFF93000A,
      'darkOnErrorContainer': 0xFFC0C1C2,
      'darkSurface': 0xFF111418,
      'darkOnSurface': 0xFFE1E2E8,
      'darkOnSurfaceVariant': 0xFFC3C6CF,
      'darkOutline': 0xFF8D9199,
      'darkOutlineVariant': 0xFF43474E,
    });
    expect(scheme, isNotNull);
    final light = QhTheme.light(
      platformColors: scheme!.forBrightness(Brightness.light),
    );
    final dark = QhTheme.dark(
      platformColors: scheme.forBrightness(Brightness.dark),
    );
    expect(light.colorScheme.primary, const Color(0xFF123456));
    expect(light.colorScheme.secondary, const Color(0xFF55606F));
    expect(light.colorScheme.onSecondary, const Color(0xFF101112));
    expect(light.colorScheme.onSecondaryContainer, const Color(0xFF202122));
    expect(light.colorScheme.onTertiary, const Color(0xFF303132));
    expect(light.colorScheme.onTertiaryContainer, const Color(0xFF404142));
    expect(light.colorScheme.onError, const Color(0xFF505152));
    expect(light.colorScheme.onErrorContainer, const Color(0xFF606162));
    expect(light.colorScheme.surface, const Color(0xFFF8F9FF));
    expect(light.colorScheme.onSurface, const Color(0xFF191C20));
    expect(dark.colorScheme.primary, const Color(0xFFA8C7FA));
    expect(dark.colorScheme.secondary, const Color(0xFFBDC7DC));
    expect(dark.colorScheme.onSecondary, const Color(0xFF707172));
    expect(dark.colorScheme.onSecondaryContainer, const Color(0xFF808182));
    expect(dark.colorScheme.onTertiary, const Color(0xFF909192));
    expect(dark.colorScheme.onTertiaryContainer, const Color(0xFFA0A1A2));
    expect(dark.colorScheme.onError, const Color(0xFFB0B1B2));
    expect(dark.colorScheme.onErrorContainer, const Color(0xFFC0C1C2));
    expect(dark.colorScheme.surface, const Color(0xFF111418));
    expect(dark.colorScheme.onSurface, const Color(0xFFE1E2E8));
    expect(QhPlatformColorScheme.fromMap({'lightPrimary': 1}), isNull);
  });

  testWidgets('resuming the app refreshes the native dynamic scheme', (
    tester,
  ) async {
    const channel = MethodChannel('qinghui/native_surfaces');
    var primary = 0xFF123456;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      return switch (call.method) {
        'systemTimezone' => 'Asia/Shanghai',
        'systemAccentColor' => primary,
        'systemDynamicScheme' => <String, int>{
          'lightPrimary': primary,
          'lightOnPrimary': 0xFFFFFFFF,
          'lightSurface': 0xFFF8F9FF,
          'lightOnSurface': 0xFF191C20,
          'darkPrimary': 0xFFA8C7FA,
          'darkOnPrimary': 0xFF00315F,
          'darkSurface': 0xFF111418,
          'darkOnSurface': 0xFFE1E2E8,
        },
        _ => null,
      };
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'appearance.dynamic_color': true});
    expect(await readSystemDynamicScheme(), isNotNull);
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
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
    var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.colorScheme.primary, const Color(0xFF123456));

    primary = 0xFF654321;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.colorScheme.primary, const Color(0xFF654321));
  });

  testWidgets(
    'task row pinned color and completed link follow the dynamic palette',
    (tester) async {
      const channel = MethodChannel('qinghui/native_surfaces');
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final scheme = QhPlatformColorScheme.fromMap({
        'lightPrimary': 0xFF123456,
        'darkPrimary': 0xFF654321,
        'lightSurface': 0xFFFFFFFF,
        'lightOnSurface': 0xFF101010,
        'lightOnSurfaceVariant': 0xFF404040,
        'lightOutlineVariant': 0xFFDDDDDD,
        'lightPrimaryContainer': 0xFFDDE8FF,
        'darkSurface': 0xFF111418,
        'darkOnSurface': 0xFFE1E2E8,
      });
      expect(scheme, isNotNull);
      final theme = QhTheme.light(
        platformColors: scheme!.forBrightness(Brightness.light),
      );
      final palette = theme.extension<QhPalette>()!;
      expect(palette.primary, const Color(0xFF123456));
      final today = DateTime(2026, 12, 22);
      final task = Task(
        id: 'dynamic-row',
        title: '动态色任务',
        status: TaskStatus.completed,
        pinned: true,
        url: 'https://example.com/report',
        dueDate: today,
        createdAt: today,
        updatedAt: today,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: TaskRow(
              task: task,
              category: const TaskCategory(
                id: 'life',
                name: '生活',
                color: '#27AE60',
                icon: '☘️',
              ),
              today: today,
              onTap: () {},
              onToggle: () {},
              onLongPress: () {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final pin = tester.widget<Icon>(find.byIcon(Symbols.push_pin_rounded));
      expect(pin.color, palette.primary);
      expect(pin.color, isNot(const Color(0xFF4D6EF5)));
      final link = tester.widget<Icon>(find.byIcon(Symbols.link_rounded));
      expect(link.color, palette.primary);
      await tester.tap(find.byIcon(Symbols.link_rounded));
      await tester.pump();
      expect(calls.single.method, 'openUrl');
      expect(calls.single.arguments, {'url': 'https://example.com/report'});
    },
  );
}
