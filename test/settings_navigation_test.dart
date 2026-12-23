import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';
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
  return preferences;
}

Finder _bottomTab(String label) =>
    find.descendant(of: find.byType(QhBottomBar), matching: find.text(label));

void main() {
  testWidgets('冷启动后从我的查看绑定工作区的只读订阅与子日历', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    const server = 'https://tasks.example.com';
    TaskRepository(
      database,
    ).configureSync(serverUrl: server, workspaceId: 'ws1');
    ExternalCalendarRepository(database).replaceCache(
      subscriptions: const [
        ExternalCalendarSubscription(
          id: 'parent',
          kind: 'caldav',
          name: '团队订阅',
          color: '#5479D4',
          enabled: true,
          calendars: [
            ExternalCalendarSource(id: 's1', name: '工作', enabled: true),
            ExternalCalendarSource(id: 's2', name: '家庭', enabled: false),
          ],
        ),
      ],
      events: const [],
    );
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'sync.server_url': server,
        'sync.email': 'user@example.com',
      },
    );
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('外部日历订阅'));
    await tester.pumpAndSettle();
    expect(find.text('团队订阅'), findsOneWidget);
    expect(find.text('工作'), findsOneWidget);
    expect(find.text('家庭'), findsOneWidget);
    expect(find.text('已隐藏'), findsOneWidget);
    expect(find.byTooltip('删除日历'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    // The router is shared by the test process; leave it at the root route.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(_bottomTab('我的'), findsOneWidget);
  });

  testWidgets('任务切换到助手时旧指示器立即清除', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'shell.main_tabs': ['tasks', 'matrix', 'calendar', 'mine', 'assistant'],
      },
    );
    await tester.tap(_bottomTab('助手'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      tester
          .widgetList<NavigationIndicator>(find.byType(NavigationIndicator))
          .map((indicator) => indicator.animation.value),
      [0, 0, 0, 0, 1],
    );
    await tester.pumpAndSettle();
  });

  testWidgets('隐藏当前我的 tab 后回退到可见根页并清理返回状态', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);

    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('底栏页面'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('隐藏我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(profileRootProvider).settingsMode, isFalse);
    expect(container.read(profileRootProvider).returnTab, MainTab.tasks);
    expect(_bottomTab('我的'), findsNothing);
    expect(find.byTooltip('搜索任务'), findsOneWidget);
  });

  testWidgets('隐藏我的 tab 时抽屉设置仍可打开并返回原根页', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'shell.main_tabs': ['tasks', 'matrix', 'calendar', 'assistant'],
      },
    );

    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(find.byTooltip('返回'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(container.read(profileRootProvider).settingsMode, isTrue);
    expect(container.read(profileRootProvider).returnTab, MainTab.tasks);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(profileRootProvider).settingsMode, isFalse);
    expect(container.read(profileRootProvider).returnTab, MainTab.tasks);
    expect(find.byTooltip('搜索任务'), findsOneWidget);
  });

  testWidgets('从我 tab 打开抽屉设置后隐藏我的会退出设置回根页', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);

    await tester.tap(find.text('底栏页面'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('隐藏我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(profileRootProvider).settingsMode, isFalse);
    expect(container.read(profileRootProvider).returnTab, MainTab.tasks);
    expect(find.byTooltip('搜索任务'), findsOneWidget);
    expect(find.text('设置'), findsNothing);
  });

  testWidgets('身份行打开账号设置，独立同步入口保留个人备份', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-identity-row')));
    await tester.pumpAndSettle();
    expect(find.text('账号设置'), findsOneWidget);
    expect(find.text('同步与备份'), findsNothing);
    expect(find.text('个人备份'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text('同步与备份'));
    await tester.pumpAndSettle();
    expect(find.text('同步与备份'), findsOneWidget);
    expect(find.text('个人备份'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  });

  testWidgets('设置子页以不透明画布滑入且连点只入栈一次', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    final shortcut = find.byKey(const ValueKey('settings-shortcut-calendar'));
    await tester.tap(shortcut);
    await tester.tap(shortcut);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    final surface = find.byKey(
      const ValueKey('settings-route-/settings/calendar'),
    );
    expect(
      tester.getTopLeft(surface).dx,
      inExclusiveRange(0, tester.getSize(surface).width),
    );
    expect(tester.widget<ColoredBox>(surface).color.a, 1);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(surface).dx, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shortcut, findsOneWidget);
  });

  testWidgets('设置子页返回后焦点恢复到入口', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: const {
        'shell.main_tabs': ['tasks', 'matrix', 'calendar', 'mine', 'assistant'],
      },
    );
    expect(preferences.getStringList('shell.main_tabs'), [
      'tasks',
      'matrix',
      'calendar',
      'mine',
      'assistant',
    ]);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(appPreferencesProvider).mainTabs, [
      MainTab.tasks,
      MainTab.matrix,
      MainTab.calendar,
      MainTab.mine,
      MainTab.assistant,
    ]);
    expect(find.byType(QhBottomBar), findsOneWidget);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();

    final shortcut = find.byKey(const ValueKey('settings-shortcut-appearance'));
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final inkWell = tester.widget<InkWell>(
      find.byKey(const ValueKey('settings-shortcut-appearance')),
    );
    expect(inkWell.focusNode?.hasFocus, isTrue);
  });
}
