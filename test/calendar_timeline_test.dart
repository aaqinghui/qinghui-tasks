import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(
  WidgetTester tester, {
  required QhDatabase database,
  Size size = const Size(1000, 1800),
  double textScaleFactor = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScaleFactor;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues({});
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

Future<void> _openCalendarView(WidgetTester tester, String actionName) async {
  await tester.tap(find.text('日历'));
  await tester.pumpAndSettle();
  Future<void> openViewSubmenu() async {
    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('视图与显示'));
    await tester.pumpAndSettle();
  }

  await openViewSubmenu();
  if (actionName == 'weekGrid' || actionName == 'weekList') {
    await tester.tap(find.byKey(const ValueKey('calendar-action-week')));
    await tester.pumpAndSettle();
    await openViewSubmenu();
    await tester.tap(find.byKey(ValueKey('calendar-action-$actionName')));
    await tester.pumpAndSettle();
    return;
  }
  await tester.tap(find.byKey(ValueKey('calendar-action-$actionName')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'day timeline lays out overlaps, all-day items and read-only external events',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final now = DateTime.now();
      final today = dateOnly(now);
      final repository = TaskRepository(database);
      repository.createTask(
        TaskDraft(
          title: '上午方案评审',
          dueDate: today,
          dueTimeMinutes: 9 * 60,
          endTimeMinutes: 10 * 60 + 30,
        ),
      );
      repository.createTask(
        TaskDraft(
          title: '重叠会议',
          dueDate: today,
          dueTimeMinutes: 9 * 60 + 30,
          endTimeMinutes: 10 * 60,
        ),
      );
      repository.createTask(TaskDraft(title: '全天整理', dueDate: today));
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
            id: 'external-1',
            subscriptionId: 'team',
            calendarName: '团队日历',
            title: '外部日程',
            startDate: today,
            endDate: today,
            startTimeMinutes: 10 * 60,
            endTimeMinutes: 11 * 60,
            allDay: false,
            sourceName: '团队日历',
            timezone: 'Asia/Shanghai',
            url: 'https://calendar.example.com/event-1',
            recurring: true,
          ),
        ],
      );

      await _pumpApp(tester, database: database);
      await _openCalendarView(tester, 'day');

      expect(
        find.byKey(ValueKey('timeline-slot-${isoDate(today)}')),
        findsOneWidget,
      );
      expect(find.text('上午方案评审'), findsOneWidget);
      expect(find.text('重叠会议'), findsOneWidget);
      expect(find.text('全天整理'), findsOneWidget);
      expect(find.text('外部日程'), findsOneWidget);
      final first = tester.getTopLeft(find.text('上午方案评审'));
      final second = tester.getTopLeft(find.text('重叠会议'));
      expect((first.dx - second.dx).abs(), greaterThan(10));

      await tester.tap(find.text('外部日程'));
      await tester.pumpAndSettle();
      expect(find.text('外部日历 · 只读'), findsOneWidget);
      expect(find.text('来源：团队日历'), findsOneWidget);
      expect(find.text('打开来源'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();

      final noon = tester.getRect(
        find.byKey(ValueKey('timeline-hour-${isoDate(today)}-12')),
      );
      await tester.tapAt(noon.center);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('task-editor-title')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('task-editor-title')),
        '午间整理',
      );
      await tester.tap(find.byKey(const ValueKey('task-editor-save')));
      await tester.pumpAndSettle();
      final created = repository.listActive().firstWhere(
        (task) => task.title == '午间整理',
      );
      expect(created.dueTimeMinutes, 12 * 60);
      expect(created.dueDate, today);
    },
  );

  testWidgets(
    'week view defaults to the Android week grid and can show a list',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      TaskRepository(
        database,
      ).createTask(TaskDraft(title: '周计划', dueDate: today));

      await _pumpApp(tester, database: database);
      await _openCalendarView(tester, 'weekGrid');

      final monday = addCalendarDays(today, -(today.weekday - 1));
      for (var index = 0; index < 7; index++) {
        final day = addCalendarDays(monday, index);
        expect(
          find.byKey(ValueKey('timeline-day-${isoDate(day)}')),
          findsOneWidget,
        );
      }

      await tester.tap(find.byTooltip('日历视图与更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('视图与显示'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-action-weekList')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('timeline-day-${isoDate(today)}')),
        findsNothing,
      );
      expect(find.text('周计划'), findsOneWidget);
    },
  );

  testWidgets(
    'dragging inside the timeline grid scrolls without opening quick add',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());

      await _pumpApp(tester, database: database);
      await _openCalendarView(tester, 'day');

      final noon = tester.getRect(
        find.byKey(ValueKey('timeline-hour-${isoDate(today)}-12')),
      );
      await tester.dragFrom(noon.center, const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('task-editor-title')), findsNothing);
    },
  );

  testWidgets(
    'selecting a three-day date moves the agenda window like Android',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      final tomorrow = addCalendarDays(today, 1);

      await _pumpApp(tester, database: database);
      await _openCalendarView(tester, 'threeDay');

      final todayColumn = find.byKey(
        ValueKey('timeline-day-${isoDate(today)}'),
      );
      final tomorrowColumn = find.byKey(
        ValueKey('timeline-day-${isoDate(tomorrow)}'),
      );
      expect(todayColumn, findsOneWidget);
      await tester.tap(
        find.byKey(ValueKey('calendar-strip-${isoDate(tomorrow)}')),
      );
      await tester.pumpAndSettle();

      expect(todayColumn, findsNothing);
      expect(tomorrowColumn, findsOneWidget);
      expect(
        find.byKey(
          ValueKey('timeline-day-${isoDate(addCalendarDays(today, 2))}'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          ValueKey('timeline-day-${isoDate(addCalendarDays(today, 3))}'),
        ),
        findsOneWidget,
      );
    },
  );

  test(
    'month grid uses five or six complete weeks like the Android calendar',
    () {
      final december = monthGridDates(DateTime(2026, 12));
      expect(december, hasLength(35));
      expect(december.first, DateTime(2026, 11, 30));
      expect(december.last, DateTime(2027, 1, 3));

      final august = monthGridDates(DateTime(2026, 8));
      expect(august, hasLength(42));
      expect(august.first, DateTime(2026, 7, 27));
      expect(august.last, DateTime(2026, 9, 6));
    },
  );

  testWidgets(
    'agenda paging moves its seven-day window with the selected date',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      final repository = TaskRepository(database);
      repository.createTask(
        TaskDraft(title: '明天任务', dueDate: addCalendarDays(today, 1)),
      );
      repository.createTask(
        TaskDraft(title: '第八天任务', dueDate: addCalendarDays(today, 8)),
      );

      await _pumpApp(tester, database: database);
      await _openCalendarView(tester, 'list');

      expect(find.text('明天任务'), findsOneWidget);
      expect(find.text('第八天任务'), findsNothing);
      await tester.tap(find.byTooltip('下一个时间段'));
      await tester.pumpAndSettle();
      expect(find.text('第八天任务'), findsNothing);
      await tester.tap(find.byTooltip('下一个时间段'));
      await tester.pumpAndSettle();
      expect(find.text('第八天任务'), findsOneWidget);
    },
  );

  testWidgets('year view shows twelve month dots cards and opens month view', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    TaskRepository(
      database,
    ).createTask(TaskDraft(title: '年度任务', dueDate: today));

    await _pumpApp(tester, database: database, size: const Size(1000, 2600));
    await _openCalendarView(tester, 'year');

    for (var month = 1; month <= 12; month++) {
      expect(
        find.byKey(ValueKey('calendar-year-month-$month')),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.byKey(ValueKey('calendar-year-month-${today.month}')),
    );
    await tester.pumpAndSettle();
    expect(find.text('${today.year}年${today.month}月'), findsOneWidget);
    expect(find.textContaining('月视图'), findsOneWidget);
  });

  testWidgets('year view switches to two columns at 200 percent text scale', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    TaskRepository(
      database,
    ).createTask(TaskDraft(title: '年度任务', dueDate: today));

    await _pumpApp(
      tester,
      database: database,
      size: const Size(390, 844),
      textScaleFactor: 2.0,
    );
    await _openCalendarView(tester, 'year');

    expect(tester.takeException(), isNull);
    final first = tester.getRect(
      find.byKey(const ValueKey('calendar-year-month-1')),
    );
    final second = tester.getRect(
      find.byKey(const ValueKey('calendar-year-month-2')),
    );
    final third = tester.getRect(
      find.byKey(const ValueKey('calendar-year-month-3')),
    );
    expect(second.top, closeTo(first.top, 0.5));
    expect(third.top, greaterThan(first.top));
  });

  testWidgets('week list uses the date strip and keeps the week on selection', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final monday = addCalendarDays(today, -(today.weekday - 1));
    final target = addCalendarDays(monday, 2);
    TaskRepository(
      database,
    ).createTask(TaskDraft(title: '周三任务', dueDate: target));

    await _pumpApp(tester, database: database);
    await _openCalendarView(tester, 'weekList');

    expect(
      find.byKey(ValueKey('calendar-strip-${isoDate(target)}')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(ValueKey('calendar-strip-${isoDate(target)}')));
    await tester.pumpAndSettle();
    expect(find.text('周三任务'), findsOneWidget);
  });

  testWidgets('agenda list shows external calendar events in a date group', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final eventDay = addCalendarDays(today, 2);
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
          id: 'event-agenda',
          subscriptionId: 'team',
          calendarName: '团队日历',
          title: '外部日程列表项',
          startDate: eventDay,
          endDate: eventDay,
          startTimeMinutes: 9 * 60,
          endTimeMinutes: 10 * 60,
          allDay: false,
        ),
      ],
    );

    await _pumpApp(tester, database: database);
    await _openCalendarView(tester, 'list');

    expect(
      find.byKey(ValueKey('calendar-strip-${isoDate(eventDay)}')),
      findsOneWidget,
    );
    expect(find.text('外部日程列表项'), findsOneWidget);
  });

  testWidgets('calendar drawer blocking does not leak to task tab', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database: database);
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Scaffold>(find.byType(Scaffold).first)
          .drawerEnableOpenDragGesture,
      isFalse,
    );
    await tester.tap(find.text('任务'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Scaffold>(find.byType(Scaffold).first)
          .drawerEnableOpenDragGesture,
      isTrue,
    );
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).drawerEdgeDragWidth,
      48,
    );
  });

  testWidgets('system back closes the open drawer before leaving the app', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database: database);

    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    expect(find.text('清辉清单'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('清辉清单'), findsNothing);
    expect(find.text('今天'), findsWidgets);
  });
}
