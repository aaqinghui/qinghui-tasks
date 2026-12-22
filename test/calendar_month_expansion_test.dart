import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(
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
}

Future<void> _openMonth(WidgetTester tester) async {
  await tester.tap(find.text('日历'));
  await tester.pumpAndSettle();
}

Finder _day(DateTime date) =>
    find.byKey(ValueKey('month-day-${isoDate(date)}'));

void main() {
  testWidgets('expanded month day disables paging/FAB and back collapses', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final monthTitle = '${today.year}年${today.month}月';
    TaskRepository(
      database,
    ).createTask(TaskDraft(title: '展开任务', dueDate: today));

    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'calendar.mode': 'month',
        'calendar.month_style': 'schedule',
      },
    );
    await _openMonth(tester);
    expect(find.byTooltip('添加任务'), findsOneWidget);
    expect(find.text(monthTitle), findsOneWidget);

    await tester.tap(_day(today));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('month-day-panel')), findsOneWidget);
    expect(find.text('展开任务'), findsWidgets);
    expect(find.byTooltip('添加任务'), findsNothing);

    await tester.drag(
      find.byKey(const ValueKey('calendar-month-pager')),
      const Offset(-320, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text(monthTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('month-day-panel')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('month-day-panel')), findsNothing);
    expect(find.byTooltip('添加任务'), findsOneWidget);
    expect(find.text(monthTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'month expansion closes on same-day tap and clears on tab switch',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final today = dateOnly(DateTime.now());
      await _pumpApp(
        tester,
        database,
        initialValues: const {
          'calendar.mode': 'month',
          'calendar.month_style': 'schedule',
        },
      );
      await _openMonth(tester);

      await tester.tap(_day(today));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('month-day-panel')), findsOneWidget);
      await tester.tap(_day(today));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('month-day-panel')), findsNothing);
      expect(find.byTooltip('添加任务'), findsOneWidget);

      await tester.tap(_day(today));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('month-day-panel')), findsOneWidget);
      await tester.tap(find.text('任务'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('日历'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('month-day-panel')), findsNothing);
      expect(find.byTooltip('添加任务'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('expanded month keeps the first week anchor when changing days', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final anchorDay = DateTime(today.year, today.month, 10);
    final nextWeekDay = DateTime(today.year, today.month, 17);
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'calendar.mode': 'month',
        'calendar.month_style': 'schedule',
      },
    );
    await _openMonth(tester);

    await tester.tap(_day(anchorDay));
    await tester.pumpAndSettle();
    expect(_day(anchorDay), findsOneWidget);
    await tester.tap(_day(nextWeekDay));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('month-day-panel')), findsOneWidget);
    expect(
      find.text(calendarAgendaDateLabel(nextWeekDay, today)),
      findsOneWidget,
    );
    expect(_day(anchorDay), findsOneWidget);
    expect(_day(nextWeekDay), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adjacent month cell selects the month without expanding', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'calendar.mode': 'month',
        'calendar.month_style': 'schedule',
      },
    );
    await _openMonth(tester);
    var visibleMonth = DateTime(today.year, today.month);
    var dates = monthGridDates(visibleMonth);
    if (!dates.any((date) => date.month != visibleMonth.month)) {
      await tester.tap(find.byTooltip('下一个时间段'));
      await tester.pumpAndSettle();
      visibleMonth = DateTime(visibleMonth.year, visibleMonth.month + 1);
      dates = monthGridDates(visibleMonth);
    }
    final adjacent = dates.firstWhere(
      (date) => date.month != visibleMonth.month,
    );
    await tester.tap(_day(adjacent));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('month-day-panel')), findsNothing);
    expect(find.byTooltip('添加任务'), findsOneWidget);
    expect(find.text('${adjacent.year}年${adjacent.month}月'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
