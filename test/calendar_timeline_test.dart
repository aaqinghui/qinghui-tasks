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
  Map<String, Object> initialValues = const {},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScaleFactor;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  // Cached external calendars are readable only for a database whose saved
  // server identity still matches its workspace binding.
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

Future<void> _openCalendarView(WidgetTester tester, String actionName) async {
  await tester.tap(find.text('日历'));
  await tester.pumpAndSettle();
  Future<void> openViewSubmenu() async {
    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('视图与显示'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-menu-today')), findsNothing);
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

Finder _cell(DateTime date) =>
    find.byKey(ValueKey('month-day-${isoDate(date)}'));

List<Color> _dotColors(WidgetTester tester, DateTime date) {
  final cell = _cell(date);
  final bounds = tester.getRect(cell);
  final dots = <Color>[];
  for (final element
      in find
          .descendant(of: cell, matching: find.byType(DecoratedBox))
          .evaluate()) {
    final box = element.renderObject as RenderBox;
    if (box.size != const Size.square(5)) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    expect(bounds.intersect(rect), rect);
    final decoration =
        (element.widget as DecoratedBox).decoration as BoxDecoration;
    dots.add(decoration.color!);
  }
  return dots;
}

void main() {
  testWidgets('日历仅左缘 24/47 可滑，48 及之外不打开', (t) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    await _pumpApp(t, database: db);
    await _openCalendarView(t, 'list');
    for (final dx in [24.0, 47.0, 48.0, 49.0, 145.0]) {
      await t.dragFrom(Offset(dx, 480), const Offset(295, 0));
      await t.pumpAndSettle();
      expect(
        find.byType(Drawer),
        dx < 48 ? findsOneWidget : findsNothing,
        reason: 'x=$dx',
      );
      if (dx < 48) {
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
      }
    }
  });

  for (final limit in [3, 6]) {
    testWidgets('简约月历优先展示不同颜色，换日与切回日程月历保留完整安排（每日上限$limit）', (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repo = TaskRepository(database);
      final now = DateTime.now();
      DateTime day(int d) => DateTime(now.year, now.month, d);
      const red = Color(0xFFFF0000),
          green = Color(0xFF00FF00),
          blue = Color(0xFF0000FF);
      final categories = [
        for (final hex in [
          '#FF0000',
          '#00FF00',
          '#0000FF',
          '#FFA500',
          '#8844CC',
        ])
          repo.createCategory(name: '分类$hex', color: hex),
      ];
      void add(int d, List<int> colors) {
        for (var i = 0; i < colors.length; i++) {
          repo.createTask(
            TaskDraft(
              title: '事项$i',
              categoryId: categories[colors[i]].id,
              dueDate: day(d),
              dueTimeMinutes: (9 + i) * 60,
            ),
          );
        }
      }

      add(10, [0, 0, 0, 1, 2]);
      add(11, [0, 1, 2, 3, 4]);
      add(12, [0, 0, 0]);
      add(13, [1, 1]);
      add(14, [2]);
      add(15, [0, 0, 1, 1]);
      final pending = repo.pendingMutations().length;
      await _pumpApp(
        tester,
        database: database,
        initialValues: {
          'calendar.mode': 'month',
          'calendar.max_tasks_per_day': limit,
        },
      );
      await tester.tap(find.text('日历'));
      await tester.pumpAndSettle();
      Future<void> style(String name) async {
        await tester.tap(find.byTooltip('日历视图与更多'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('视图与显示'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
      }

      final title = find.descendant(
        of: _cell(day(10)),
        matching: find.text('事项0'),
      );
      final overflow = find.descendant(
        of: _cell(day(10)),
        matching: find.text('+2'),
      );
      expect(title, findsOneWidget);
      await style('简约月历');
      expect(title, findsNothing);
      expect(overflow, findsNothing);
      expect(_dotColors(tester, day(10)), [red, green, blue]);
      expect(_dotColors(tester, day(11)), [red, green, blue]);
      expect(_dotColors(tester, day(12)), [red, red, red]);
      expect(_dotColors(tester, day(13)), [green, green]);
      expect(_dotColors(tester, day(14)), [blue]);
      expect(_dotColors(tester, day(15)), [red, green, red]);
      expect(_dotColors(tester, day(16)), isEmpty);
      final panel = find.byKey(const ValueKey('month-day-panel'));
      await tester.tap(_cell(day(10)));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: panel, matching: find.textContaining('事项')),
        findsNWidgets(5),
      );
      expect(_dotColors(tester, day(10)), [red, green, blue]);
      await tester.tap(_cell(day(16)));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: panel, matching: find.text('当天没有安排')),
        findsOneWidget,
      );
      await style('日程月历');
      expect(title, findsOneWidget);
      expect(overflow, limit == 3 ? findsOneWidget : findsNothing);
      expect(panel, findsNothing);
      expect(repo.pendingMutations().length, pending);
    });
  }

  testWidgets('简约月历大字号和农历下显示外部日程颜色，隐藏已完成任务不占点', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repo = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final hidden = repo.createTask(TaskDraft(title: '隐藏项', dueDate: today));
    repo.setCompleted(hidden.id, true);
    ExternalCalendarRepository(database).replaceCache(
      subscriptions: const [
        ExternalCalendarSubscription(
          id: 'team',
          kind: 'ics',
          name: '工作',
          color: '#7B6DD8',
          enabled: true,
        ),
      ],
      events: [
        ExternalEvent(
          id: 'meeting',
          subscriptionId: 'team',
          calendarName: '工作',
          title: '周会',
          startDate: today,
          endDate: today,
          color: '#7B6DD8',
        ),
      ],
    );
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await _pumpApp(
      tester,
      database: database,
      size: const Size(390, 960),
      textScaleFactor: 2,
      initialValues: const {
        'calendar.mode': 'month',
        'calendar.month_style': 'compact',
        'calendar.show_lunar': true,
        'tasks.completed_mode': 'hide',
      },
    );
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(_dotColors(tester, today), [const Color(0xFF7B6DD8)]);
    expect(
      find.descendant(of: _cell(today), matching: find.text('周会')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('month-day-panel')),
        matching: find.text('周会'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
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

  testWidgets('agenda list merges rows by date and separates completed tasks', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final tomorrow = addCalendarDays(today, 1);
    final repository = TaskRepository(database);
    repository.createTask(
      TaskDraft(title: '上午活动', dueDate: today, dueTimeMinutes: 9 * 60),
    );
    repository.createTask(
      TaskDraft(title: '仅结束时间', dueDate: today, endTimeMinutes: 12 * 60),
    );
    repository.createTask(TaskDraft(title: '明日任务', dueDate: tomorrow));
    final completed = repository.createTask(
      TaskDraft(title: '已完成日程', dueDate: today, dueTimeMinutes: 10 * 60),
    );
    repository.setCompleted(completed.id, true);
    final earlierCompleted = repository.createTask(
      TaskDraft(title: '已完成较早', dueDate: today, dueTimeMinutes: 9 * 60 + 30),
    );
    repository.setCompleted(earlierCompleted.id, true);
    final nextDone = repository.createTask(
      TaskDraft(title: '明日已完成', dueDate: tomorrow),
    );
    repository.setCompleted(nextDone.id, true);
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
          id: 'event-agenda-order',
          subscriptionId: 'team',
          calendarName: '团队日历',
          title: '晨间外部日程',
          startDate: today,
          endDate: today,
          startTimeMinutes: 8 * 60,
          endTimeMinutes: 8 * 60 + 30,
          allDay: false,
        ),
      ],
    );

    await _pumpApp(tester, database: database);
    await _openCalendarView(tester, 'list');

    expect(find.text('晨间外部日程'), findsOneWidget);
    expect(find.text('上午活动'), findsOneWidget);
    expect(find.text('明日任务'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('晨间外部日程')).dy,
      lessThan(tester.getTopLeft(find.text('上午活动')).dy),
    );
    expect(
      tester.getTopLeft(find.text('上午活动')).dy,
      lessThan(tester.getTopLeft(find.text('仅结束时间')).dy),
    );
    expect(find.text('已完成日程'), findsNothing);
    expect(find.text('已完成较早'), findsNothing);
    expect(find.text('已完成'), findsNWidgets(2));
    await tester.tap(find.text('已完成').first);
    await tester.pumpAndSettle();
    expect(find.text('已完成较早'), findsOneWidget);
    expect(find.text('已完成日程'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('已完成较早')).dy,
      lessThan(tester.getTopLeft(find.text('已完成日程')).dy),
    );
    expect(
      tester.getTopLeft(find.text('已完成较早')).dy,
      lessThan(tester.getTopLeft(find.text('明日任务')).dy),
    );
    expect(find.text('明日已完成'), findsNothing);
    await tester.tap(find.text('已完成').last);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('明日已完成')).dy,
      greaterThan(tester.getTopLeft(find.text('明日任务')).dy),
    );
    expect(find.text('已完成较早'), findsOneWidget);
  });

  testWidgets('week list keeps scroll offset when selecting another day', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final repository = TaskRepository(database);
    for (var index = 0; index < 36; index++) {
      repository.createTask(TaskDraft(title: '周列表滚动 $index', dueDate: today));
    }
    await _pumpApp(tester, database: database);
    await _openCalendarView(tester, 'weekList');
    final list = find.byKey(const ValueKey('calendar-agenda-list'));
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    final scrollable = find.descendant(
      of: list,
      matching: find.byType(Scrollable),
    );
    final before = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(before, greaterThan(0));
    final monday = addCalendarDays(today, -(today.weekday - 1));
    final targetDay = monday == today ? addCalendarDays(today, 1) : monday;
    await tester.tap(
      find.byKey(ValueKey('calendar-strip-${isoDate(targetDay)}')),
    );
    await tester.pumpAndSettle();
    final after = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(const ValueKey('calendar-agenda-list')),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .pixels;
    expect(after, closeTo(before, 0.5));
  });

  testWidgets('agenda list hides completed tasks in hide mode', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final repository = TaskRepository(database);
    repository.createTask(TaskDraft(title: '活动任务', dueDate: today));
    final completed = repository.createTask(
      TaskDraft(title: '隐藏完成', dueDate: today),
    );
    repository.setCompleted(completed.id, true);

    await _pumpApp(
      tester,
      database: database,
      initialValues: const {'tasks.completed_mode': 'hide'},
    );
    await _openCalendarView(tester, 'list');
    expect(find.text('活动任务'), findsOneWidget);
    expect(find.text('隐藏完成'), findsNothing);
    expect(find.text('已完成'), findsNothing);
  });

  testWidgets('calendar header uses compact two-row layout at 200 percent', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(
      tester,
      database: database,
      size: const Size(390, 844),
      textScaleFactor: 2.0,
    );
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final compactMonth = '${now.year}.${now.month.toString().padLeft(2, '0')}';
    expect(find.text(compactMonth), findsOneWidget);
    expect(find.textContaining('月视图 · 0 项'), findsOneWidget);
    expect(find.byTooltip('打开清单导航'), findsOneWidget);
    expect(find.byTooltip('上一个时间段'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
          .widget<DrawerController>(find.byType(DrawerController).first)
          .enableOpenDragGesture,
      isFalse,
    );
    await tester.tap(find.text('任务'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DrawerController>(find.byType(DrawerController).first)
          .enableOpenDragGesture,
      isTrue,
    );
    final body = tester.getRect(find.byType(Scaffold).first);
    await tester.dragFrom(body.center, Offset(body.width * 0.45, 0));
    await tester.pumpAndSettle();
    expect(find.text('清辉清单'), findsOneWidget);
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

  testWidgets(
    'month grid shows a task and a read-only external event together',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      TaskRepository(database).createTask(
        TaskDraft(title: '月历任务', dueDate: today, dueTimeMinutes: 10 * 60),
      );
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
            id: 'month-external-1',
            subscriptionId: 'team',
            calendarName: '团队日历',
            title: '月历外部日程',
            startDate: today,
            endDate: today,
            startTimeMinutes: 9 * 60,
            endTimeMinutes: 9 * 60 + 30,
            allDay: false,
          ),
        ],
      );

      await _pumpApp(tester, database: database);
      await tester.tap(find.text('日历'));
      await tester.pumpAndSettle();

      final cell = find.byKey(ValueKey('month-day-${isoDate(today)}'));
      expect(cell, findsOneWidget);
      final external = find.descendant(of: cell, matching: find.text('月历外部日程'));
      final task = find.descendant(of: cell, matching: find.text('月历任务'));
      expect(external, findsOneWidget);
      expect(task, findsOneWidget);
      expect(
        tester.getTopLeft(external).dy,
        lessThan(tester.getTopLeft(task).dy),
      );
    },
  );

  testWidgets(
    'month grid merges tasks and external events for maxTasks overflow',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      final repository = TaskRepository(database);
      repository.createTask(
        TaskDraft(title: '仅结束时间', dueDate: today, endTimeMinutes: 9 * 60 + 30),
      );
      repository.createTask(
        TaskDraft(title: '十点任务', dueDate: today, dueTimeMinutes: 10 * 60),
      );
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
            id: 'month-external-early',
            subscriptionId: 'team',
            calendarName: '团队日历',
            title: '外部九点',
            startDate: today,
            endDate: today,
            startTimeMinutes: 9 * 60,
            endTimeMinutes: 9 * 60 + 30,
            allDay: false,
          ),
          ExternalEvent(
            id: 'month-external-late',
            subscriptionId: 'team',
            calendarName: '团队日历',
            title: '外部十一点',
            startDate: today,
            endDate: today,
            startTimeMinutes: 11 * 60,
            endTimeMinutes: 11 * 60 + 30,
            allDay: false,
          ),
        ],
      );

      await _pumpApp(
        tester,
        database: database,
        initialValues: const {'calendar.max_tasks_per_day': 3},
      );
      await tester.tap(find.text('日历'));
      await tester.pumpAndSettle();

      final cell = find.byKey(ValueKey('month-day-${isoDate(today)}'));
      expect(cell, findsOneWidget);
      final early = find.descendant(of: cell, matching: find.text('外部九点'));
      final endOnly = find.descendant(of: cell, matching: find.text('仅结束时间'));
      final ten = find.descendant(of: cell, matching: find.text('十点任务'));
      expect(early, findsOneWidget);
      expect(endOnly, findsOneWidget);
      expect(ten, findsOneWidget);
      expect(
        find.descendant(of: cell, matching: find.text('外部十一点')),
        findsNothing,
      );
      expect(
        find.descendant(of: cell, matching: find.text('+1')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(early).dy,
        lessThan(tester.getTopLeft(endOnly).dy),
      );
      expect(
        tester.getTopLeft(endOnly).dy,
        lessThan(tester.getTopLeft(ten).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
