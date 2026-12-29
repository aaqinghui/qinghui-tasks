import 'package:flutter_test/flutter_test.dart';
import '../tool/ui_gallery.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/navigation_repository.dart';

const _names = ['tasks', 'matrix', 'calendar', 'mine', 'assistant', 'habits'];
Finder _tab(String title) =>
    find.descendant(of: find.byType(QhBottomBar), matching: find.text(title));
Future<SharedPreferences> _show(
  WidgetTester t, {
  String start = 'tasks',
  bool more = false,
  bool fresh = false,
  List<String> names = _names,
}) async {
  final db = QhDatabase.inMemory();
  addTearDown(db.close);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(360, 800);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(
    fresh
        ? {}
        : {
            'shell.main_tabs': names,
            'shell.main_tab': start,
            'shell.main_tabs_mode': more ? 'more' : 'scroll',
          },
  );
  final prefs = await SharedPreferences.getInstance();
  final nav = NavigationRepository(db);
  initializeNavigation(nav, prefs, fresh: fresh);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        navigationRepositoryProvider.overrideWithValue(nav),
        qhDatabaseProvider.overrideWithValue(db),
      ],
      child: const QinghuiApp(),
    ),
  );
  await t.pumpAndSettle();
  return prefs;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('任务未过半与反向取消回到初态', (t) async {
    await _show(t);
    for (final reverse in [false, true]) {
      final g = await t.startGesture(const Offset(135, 520));
      await g.moveBy(const Offset(28, 0));
      await t.pump();
      await g.moveBy(Offset(reverse ? 241 : 96, 0));
      await t.pump();
      expect(find.byType(Drawer), findsOneWidget);
      if (reverse) {
        await g.moveBy(const Offset(-200, 0));
        await t.pump();
      }
      await g.cancel();
      await t.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
    }
  });

  testWidgets('展示页保留原入口，可滚动到主导航并切换更多页面', (t) async {
    await t.pumpWidget(const UiGallery());
    await t.pumpAndSettle();
    await _tap(t, find.text('反馈'));
    final entry = find.byKey(const ValueKey('gallery-navigation-samples'));
    await t.ensureVisible(entry);
    await t.pumpAndSettle();
    await _tap(t, entry);
    await _tap(t, _tab('更多'));
    final menu = find.byType(MainMorePanel);
    await _tap(t, find.descendant(of: menu, matching: find.text('助手')));
    expect(menu, findsNothing);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('助手')),
      findsOneWidget,
    );
  });
  testWidgets('新装 320 窄屏大字首屏和更多，键盘与遮罩返回', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _show(t, fresh: true);
    t.view.physicalSize = const Size(320, 780);
    await t.pumpAndSettle();
    expect(_tab('助手'), findsNothing);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await _tap(t, _tab('更多'));
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('助手'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tapAt(const Offset(130, 100));
    await t.pumpAndSettle();
    expect(find.text('编辑'), findsNothing);
    await _tap(t, _tab('更多'));
    await _tap(t, find.text('助手'));
    await _tap(t, find.byTooltip('助手更多操作'));
    await _tap(t, find.text('打开清单导航'));
    expect(find.byType(Drawer), findsOneWidget);
  });
  testWidgets('只有习惯时可打开侧栏，隐藏任务不改位置', (t) async {
    final prefs = await _show(t, start: 'habits', names: ['habits']);
    expect(find.byType(QhBottomBar), findsNothing);
    await _tap(t, find.byTooltip('打开清单导航'));
    await _tap(
      t,
      find.descendant(of: find.byType(Drawer), matching: find.text('收集箱')),
    );
    expect(prefs.getString('tasks.location'), isNull);
    expect(find.byType(Drawer), findsOneWidget);
    await _tap(t, find.text('设置'));
    expect(find.text('底栏页面'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byTooltip('打开清单导航'), findsOneWidget);
  });
  testWidgets('四项不折叠，五项只折叠一项，隐藏后回退', (t) async {
    final prefs = await _show(
      t,
      start: 'mine',
      more: true,
      names: _names.take(5).toList(),
    );
    await _tap(t, _tab('更多'));
    await _tap(t, find.text('编辑'));
    await _tap(t, find.byTooltip('隐藏我的'));
    await _tap(t, find.byType(BackButton));
    expect(_tab('更多'), findsNothing);
    expect(_tab('助手'), findsOneWidget);
    expect(prefs.getString('shell.main_tab'), 'tasks');
  });
  for (final page in ['matrix', 'mine', 'habits', 'assistant']) {
    testWidgets('一级页中部右滑打开再返回 $page', (t) async {
      await _show(t, start: page);
      await t.dragFrom(const Offset(100, 350), const Offset(228, 0));
      await t.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
    });
  }
  testWidgets('抽屉过半系统取消不提交', (t) async {
    await _show(t);
    final g = await t.startGesture(const Offset(65, 300));
    await g.moveBy(const Offset(30, 0));
    await t.pump();
    await g.moveBy(const Offset(210, 0));
    await t.pump();
    expect(find.byType(Drawer), findsOneWidget);
    await g.cancel();
    await t.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
  });
  testWidgets('更多显示四个常用项，选择习惯后返回、编辑和跨组移动', (t) async {
    final prefs = await _show(t, more: true);
    expect(_tab('更多'), findsOneWidget);
    expect(_tab('助手'), findsNothing);
    await _tap(t, _tab('更多'));
    expect(find.text('编辑'), findsOneWidget);
    expect(prefs.getString('shell.main_tab'), 'tasks');
    await _tap(t, find.text('习惯').last);
    expect(prefs.getString('shell.main_tab'), 'habits');
    expect(
      t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      4,
    );
    expect(find.byTooltip('打开清单导航'), findsOneWidget);
    await _tap(t, _tab('更多'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('编辑'), findsNothing);
    expect(prefs.getString('shell.main_tab'), 'habits');
    await _tap(t, _tab('更多'));
    await _tap(t, find.text('编辑'));
    expect(find.text('更多模式'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      final f = find.byTooltip('上移习惯');
      await t.ensureVisible(f);
      await _tap(t, f);
    }
    await _tap(t, find.byType(BackButton));
    expect(_tab('习惯'), findsOneWidget);
    expect(prefs.getString('shell.main_tab'), 'habits');
  });
  testWidgets('横滑底栏不打开抽屉，切到更多模式保留已有顺序', (t) async {
    final prefs = await _show(t, start: 'mine');
    await t.dragFrom(const Offset(50, 770), const Offset(250, 0));
    await t.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    await _tap(t, find.text('底栏页面'));
    await _tap(t, find.text('更多模式'));
    await _tap(t, find.byType(BackButton));
    expect(_tab('更多'), findsOneWidget);
    expect(prefs.getStringList('shell.main_tabs'), _names);
    expect(prefs.getString('shell.main_tabs_mode'), 'more');
    await _tap(t, _tab('更多'));
    await _tap(t, _tab('矩阵'));
    expect(find.text('编辑'), findsNothing);
    final scope = ProviderScope.containerOf(t.element(find.byType(QinghuiApp)));
    expect(scope.read(mainTabProvider), MainTab.matrix);
  });
}
