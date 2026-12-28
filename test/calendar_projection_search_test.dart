import 'dart:math' as math;

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/organizer_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';

Future<void> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Map<String, Object> initialValues = const {},
}) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  TaskRepository(
    database,
  ).configureSync(serverUrl: 'https://tasks.example.com', workspaceId: 'ws1');
  SharedPreferences.setMockInitialValues({
    'sync.server_url': 'https://tasks.example.com',
    'sync.email': 'user@example.com',
    ...initialValues,
  });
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
}

Finder _searchResult(String text) =>
    find.descendant(of: find.byType(ListView), matching: find.text(text));

Future<void> _openCalendarSearch(WidgetTester tester) async {
  await tester.tap(find.text('日历'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('calendar-overflow-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('calendar-menu-search')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('R01 calendar search with file events settles after debounce', (
    t,
  ) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final day = isoDate(DateTime.now()).replaceAll('-', '');
    TransferStore(db).addFile(
      IcsCodec.parse(
        'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:one\nDTSTART;VALUE=DATE:$day\nSUMMARY:活动会面\nEND:VEVENT\nEND:VCALENDAR',
      ),
      '课程',
      '10000000-0000-4000-8000-000000000001',
    );
    TaskRepository(
      db,
    ).createTask(TaskDraft(title: '活动任务', dueDate: DateTime.now()));
    await _pumpApp(t, db);
    await _openCalendarSearch(t);
    await t.tap(find.text('当前范围'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('calendar-search-input')),
      '活动',
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    await t.pump(const Duration(milliseconds: 150));
    expect(find.text('正在查找…'), findsNothing);
    expect(_searchResult('活动会面'), findsOneWidget);
    expect(_searchResult('活动任务'), findsOneWidget);
  });

  testWidgets('两级日历菜单都跟随右上角，系统返回逐层关闭', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    final trigger = find.byKey(const ValueKey('calendar-overflow-menu'));
    final button = tester.getRect(trigger);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    final display = find.byKey(const ValueKey('calendar-view-display-menu'));
    // Material menus keep an 8px inset from the screen edge, while the trailing
    // AppBar action sits 4px from it; the menu aligns to that safe boundary.
    final screenWidth =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final expectedRight = math.min(button.right, screenWidth - 8);
    for (final item in [
      display,
      find.byKey(const ValueKey('calendar-display-back')),
    ]) {
      final surface = tester.getRect(
        find.ancestor(of: item, matching: find.byType(Material)).last,
      );
      expect(surface.right, closeTo(expectedRight, 1));
      expect(surface.top, greaterThanOrEqualTo(button.bottom));
      if (item == display) {
        await tester.tap(item);
        await tester.pumpAndSettle();
      }
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(display, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(display, findsNothing);
  });

  testWidgets(
    'calendar search debounces with loading and ignores stale queries',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      final repository = TaskRepository(database);
      repository.createTask(TaskDraft(title: '旧关键词任务', dueDate: today));
      repository.createTask(TaskDraft(title: '新关键词任务', dueDate: today));

      await _pumpApp(tester, database);
      await _openCalendarSearch(tester);
      final input = find.byKey(const ValueKey('calendar-search-input'));
      expect(input, findsOneWidget);

      await tester.enterText(input, '旧关键词');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('calendar-search-loading')),
        findsOneWidget,
      );
      expect(find.text('正在查找…'), findsOneWidget);
      expect(_searchResult('旧关键词任务'), findsNothing);

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('calendar-search-loading')),
        findsNothing,
      );
      expect(_searchResult('旧关键词任务'), findsOneWidget);

      await tester.enterText(input, '新关键词');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('calendar-search-loading')),
        findsOneWidget,
      );
      expect(_searchResult('旧关键词任务'), findsNothing);
      expect(_searchResult('新关键词任务'), findsNothing);

      await tester.enterText(input, '新');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.enterText(input, '新关键词任务');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('calendar-search-loading')),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(_searchResult('新关键词任务'), findsOneWidget);
      expect(_searchResult('旧关键词任务'), findsNothing);

      await tester.enterText(input, '没有匹配');
      await tester.pump();
      expect(find.text('正在查找…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(find.text('没有找到结果'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('closing calendar search cancels pending debounce', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    TaskRepository(
      database,
    ).createTask(TaskDraft(title: '取消查询任务', dueDate: today));

    await _pumpApp(tester, database);
    await _openCalendarSearch(tester);
    final input = find.byKey(const ValueKey('calendar-search-input'));
    await tester.enterText(input, '取消查询');
    await tester.pump();
    expect(find.text('正在查找…'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container.read(searchCloseRequestProvider.notifier).close();
    await tester.pump();
    expect(input, findsNothing);
    expect(find.text('正在查找…'), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('取消查询任务'), findsWidgets);

    await _openCalendarSearch(tester);
    await tester.enterText(input, '取消查询');
    await tester.pump();
    expect(find.text('正在查找…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(_searchResult('取消查询任务'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'scoped calendar search includes matching read-only external events',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      ExternalCalendarRepository(database).replaceCache(
        subscriptions: const [
          ExternalCalendarSubscription(
            id: 'team',
            kind: 'ics',
            name: '团队日历',
            color: '#7B6DD8',
            enabled: true,
          ),
        ],
        events: [
          ExternalEvent(
            id: 'external-search',
            subscriptionId: 'team',
            calendarName: '团队日历',
            title: '外部牙医',
            startDate: today,
            endDate: today,
            startTimeMinutes: 9 * 60,
            endTimeMinutes: 10 * 60,
            allDay: false,
            location: '口腔医院',
            sourceName: '团队日历',
          ),
        ],
      );

      await _pumpApp(tester, database);
      await _openCalendarSearch(tester);
      final input = find.byKey(const ValueKey('calendar-search-input'));
      await tester.tap(find.text('当前范围'));
      await tester.pumpAndSettle();
      await tester.enterText(input, '外部牙医');
      await tester.pump();
      expect(find.text('正在查找…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(_searchResult('外部牙医'), findsOneWidget);
      await tester.tap(_searchResult('外部牙医'));
      await tester.pumpAndSettle();
      expect(find.text('外部日历 · 只读'), findsOneWidget);
      expect(find.text('来源：团队日历'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('calendar search refreshes after task and tag changes', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final repository = TaskRepository(database);
    final tag = repository.saveTag(projectId: 'inbox', name: '旧标签名');
    repository.createTask(
      TaskDraft(title: '搜索刷新任务', dueDate: today, labels: [tag.id]),
    );

    await _pumpApp(tester, database);
    await _openCalendarSearch(tester);
    final input = find.byKey(const ValueKey('calendar-search-input'));
    await tester.enterText(input, '搜索刷新');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(_searchResult('搜索刷新任务'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    final task = repository.listActive().first;
    repository.saveTask(task.copyWith(title: '搜索刷新新任务'));
    container.read(taskControllerProvider.notifier).refresh();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('calendar-search-loading')),
      findsOneWidget,
    );
    expect(_searchResult('搜索刷新任务'), findsNothing);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(_searchResult('搜索刷新新任务'), findsOneWidget);

    await tester.enterText(input, '旧标签名');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(_searchResult('搜索刷新新任务'), findsOneWidget);

    container
        .read(organizerControllerProvider.notifier)
        .saveTag(id: tag.id, projectId: tag.projectId, name: '新标签名');
    await tester.pump();
    expect(
      find.byKey(const ValueKey('calendar-search-loading')),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.text('没有找到结果'), findsOneWidget);

    await tester.enterText(input, '新标签名');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(_searchResult('搜索刷新新任务'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'calendar projection cache refreshes after task and filter updates',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      final repository = TaskRepository(database);
      repository.createTask(TaskDraft(title: '缓存旧标题', dueDate: today));

      await _pumpApp(tester, database);
      await tester.tap(find.text('日历'));
      await tester.pumpAndSettle();
      expect(find.text('缓存旧标题'), findsWidgets);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(QinghuiApp)),
      );
      final updated = repository.listActive().first.copyWith(title: '缓存新标题');
      repository.saveTask(updated);
      container.read(taskControllerProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(find.text('缓存旧标题'), findsNothing);
      expect(find.text('缓存新标题'), findsWidgets);

      repository.setCompleted(updated.id, true);
      container.read(taskControllerProvider.notifier).refresh();
      container
          .read(appPreferencesProvider.notifier)
          .setCompletedMode(CompletedDisplayMode.hide);
      await tester.pumpAndSettle();
      expect(find.text('缓存新标题'), findsNothing);

      repository.createTask(TaskDraft(title: '缓存新增任务', dueDate: today));
      container.read(taskControllerProvider.notifier).refresh();
      container
          .read(appPreferencesProvider.notifier)
          .setCompletedMode(CompletedDisplayMode.show);
      await tester.pumpAndSettle();
      expect(find.text('缓存新增任务'), findsWidgets);
      expect(find.text('缓存新标题'), findsWidgets);

      await tester.tap(find.byKey(ValueKey('month-day-${isoDate(today)}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('month-day-panel')), findsOneWidget);
      expect(find.text('缓存新增任务'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
