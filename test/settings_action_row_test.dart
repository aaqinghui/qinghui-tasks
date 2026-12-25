import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/settings/appearance_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('settings action row renders as Material ListTile contract', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: Card(
              clipBehavior: Clip.antiAlias,
              semanticContainer: false,
              child: QhSettingsActionRow(
                icon: Symbols.settings_suggest_rounded,
                title: '页面与控件',
                value: '收起',
                onTap: () => taps++,
              ),
            ),
          ),
        ),
      ),
    );

    final tileFinder = find.byType(ListTile);
    expect(tileFinder, findsOneWidget);
    final tile = tester.widget<ListTile>(tileFinder);
    expect(
      tile.contentPadding,
      const EdgeInsets.symmetric(horizontal: QhSpacing.md),
    );
    expect(tile.horizontalTitleGap, QhSpacing.sm);
    expect(tile.minLeadingWidth, QhControl.settingsIconTile);
    expect(find.text('页面与控件'), findsOneWidget);
    expect(find.text('收起'), findsOneWidget);
    expect(tester.getSize(find.byWidget(tile.leading!)).width, 34);
    expect(tester.getSize(find.byWidget(tile.leading!)).height, 34);
    final trailing = tester.widget<Icon>(find.byWidget(tile.trailing!));
    expect(trailing.size, 16);
    expect(
      tester.getSize(tileFinder).height,
      greaterThanOrEqualTo(QhControl.minTouch),
    );

    await tester.tap(find.text('页面与控件'));
    expect(taps, 1);
  });

  testWidgets('appearance page action rows use ListTile at 200% text size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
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

    expect(
      find.descendant(
        of: find.byType(AppearancePage),
        matching: find.byType(QhSettingsActionRow),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byType(AppearancePage),
        matching: find.byType(ListTile),
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    appRouter.go('/');
    await tester.pumpAndSettle();
  });
}
