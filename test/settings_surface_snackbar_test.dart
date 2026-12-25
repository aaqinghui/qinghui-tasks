import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/settings/appearance_page.dart';
import 'package:qinghui_tasks/features/settings/settings_home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Map<String, Object> initialValues = const {},
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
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
  return preferences;
}

void main() {
  test('snack bar theme follows the themed surface contract', () {
    final light = QhTheme.light();
    final lightPalette = light.extension<QhPalette>()!;
    final lightSnack = light.snackBarTheme;
    final lightShape = lightSnack.shape! as RoundedRectangleBorder;

    expect(lightSnack.behavior, SnackBarBehavior.floating);
    expect(lightSnack.backgroundColor, lightPalette.surface);
    expect(lightSnack.backgroundColor, isNot(lightPalette.ink));
    expect(lightSnack.contentTextStyle?.color, lightPalette.ink);
    expect(lightSnack.actionTextColor, lightPalette.primary);
    expect(lightSnack.disabledActionTextColor, lightPalette.muted);
    expect(lightSnack.actionBackgroundColor, Colors.transparent);
    expect(lightSnack.elevation, 4);
    expect(lightShape.side.color, lightPalette.line);
    expect(lightShape.borderRadius, BorderRadius.circular(QhRadii.md));

    final dark = QhTheme.dark();
    final darkPalette = dark.extension<QhPalette>()!;
    final darkSnack = dark.snackBarTheme;
    final darkShape = darkSnack.shape! as RoundedRectangleBorder;

    expect(darkSnack.backgroundColor, darkPalette.surface);
    expect(darkSnack.contentTextStyle?.color, darkPalette.ink);
    expect(darkSnack.actionTextColor, darkPalette.primary);
    expect(darkSnack.disabledActionTextColor, darkPalette.muted);
    expect(darkShape.side.color, darkPalette.line);
    expect(darkShape.borderRadius, BorderRadius.circular(QhRadii.md));
    expect(darkShape.side.color, isNot(lightShape.side.color));
  });

  testWidgets(
    'snack bar renders surface, outline and brand action above bars',
    (tester) async {
      final theme = QhTheme.light();
      final palette = theme.extension<QhPalette>()!;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            bottomNavigationBar: const SizedBox(
              key: ValueKey('test-bottom-bar'),
              height: 56,
            ),
            floatingActionButton: FloatingActionButton(
              onPressed: () {},
              child: const Icon(Icons.add),
            ),
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showQhMessage(
                    ScaffoldMessenger.of(context),
                    '已更新任务',
                    actionLabel: '撤销',
                    onAction: () {},
                  ),
                  child: const Text('显示提示'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('显示提示'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final snackFinder = find.byType(SnackBar);
      expect(snackFinder, findsOneWidget);
      final material = tester.widget<Material>(
        find.descendant(of: snackFinder, matching: find.byType(Material)).first,
      );
      expect(material.color, palette.surface);
      expect(material.elevation, 4);
      final shape = material.shape! as RoundedRectangleBorder;
      expect(shape.side.color, palette.line);
      expect(shape.borderRadius, BorderRadius.circular(QhRadii.md));

      final action = tester.widget<TextButton>(
        find.descendant(of: snackFinder, matching: find.byType(TextButton)),
      );
      expect(action.style?.foregroundColor?.resolve({}), palette.primary);
      expect(action.style?.backgroundColor?.resolve({}), Colors.transparent);
      expect(
        tester
            .getSize(
              find.descendant(
                of: snackFinder,
                matching: find.byType(TextButton),
              ),
            )
            .height,
        greaterThanOrEqualTo(QhControl.minTouch),
      );

      final snackRect = tester.getRect(snackFinder);
      expect(
        snackRect.bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(const ValueKey('test-bottom-bar'))).top,
        ),
      );
      expect(
        snackRect.bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byType(FloatingActionButton)).top,
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'settings home cards follow compact card radius without overflow',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      await _pumpApp(
        tester,
        database,
        initialValues: const {
          'appearance.rules_v2': '{"version":2,"preset":"compact"}',
        },
        textScale: 2,
      );
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      final cardTheme = app.theme!.cardTheme;
      final cardShape = cardTheme.shape! as RoundedRectangleBorder;
      expect(cardTheme.margin, EdgeInsets.zero);
      expect(cardShape.borderRadius, BorderRadius.circular(10));
      final cardFinder = find.descendant(
        of: find.byType(SettingsHomePage),
        matching: find.byType(Card),
      );
      expect(cardFinder, findsNWidgets(2));
      for (var index = 0; index < 2; index++) {
        final card = tester.widget<Card>(cardFinder.at(index));
        expect(card.clipBehavior, Clip.antiAlias);
        expect(card.semanticContainer, isFalse);
        final material = tester.widget<Material>(
          find
              .descendant(
                of: cardFinder.at(index),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, app.theme!.colorScheme.surface);
        expect(material.elevation, 0);
        expect(material.shape, cardShape);
      }
      expect(tester.takeException(), isNull);
      appRouter.go('/');
      await tester.pumpAndSettle();
    },
  );

  testWidgets('appearance page cards use Card with the page card role', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final cardShape = app.theme!.cardTheme.shape! as RoundedRectangleBorder;
    expect(cardShape.borderRadius, BorderRadius.circular(18));
    final cardFinder = find.descendant(
      of: find.byType(AppearancePage),
      matching: find.byType(Card),
    );
    expect(cardFinder, findsNWidgets(3));
    for (var index = 0; index < 3; index++) {
      final card = tester.widget<Card>(cardFinder.at(index));
      expect(card.clipBehavior, Clip.antiAlias);
      expect(card.semanticContainer, isFalse);
      final material = tester.widget<Material>(
        find
            .descendant(
              of: cardFinder.at(index),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.shape, cardShape);
    }
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    appRouter.go('/');
    await tester.pumpAndSettle();
  });
}
