import 'package:flutter/material.dart';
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
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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
  await tester.tap(find.byTooltip('切换日历视图'));
  await tester.pumpAndSettle();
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('为只读日程'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      final slot = tester.getRect(
        find.byKey(ValueKey('timeline-slot-${isoDate(today)}')),
      );
      await tester.tapAt(Offset(slot.center.dx, slot.top + 12 * 56 + 8));
      await tester.pumpAndSettle();
      final input = tester.widget<TextField>(
        find.byKey(const ValueKey('quick-add-input')),
      );
      expect(input.controller!.text, contains('12:00'));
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

      await tester.tap(find.byTooltip('切换日历视图'));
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

      final slot = tester.getRect(
        find.byKey(ValueKey('timeline-slot-${isoDate(today)}')),
      );
      await tester.dragFrom(
        Offset(slot.center.dx, slot.top + 12 * 56 + 8),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('quick-add-input')), findsNothing);
    },
  );

  testWidgets('selecting a three-day header keeps the window anchored', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final tomorrow = addCalendarDays(today, 1);

    await _pumpApp(tester, database: database);
    await _openCalendarView(tester, 'threeDay');

    final todayColumn = find.byKey(ValueKey('timeline-day-${isoDate(today)}'));
    final tomorrowColumn = find.byKey(
      ValueKey('timeline-day-${isoDate(tomorrow)}'),
    );
    expect(todayColumn, findsOneWidget);
    await tester.tap(find.text(taskDateLabel(tomorrow, today)));
    await tester.pumpAndSettle();

    expect(todayColumn, findsOneWidget);
    expect(tomorrowColumn, findsOneWidget);
  });
}
