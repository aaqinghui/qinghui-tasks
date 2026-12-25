import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/tasks/quick_add_sheet.dart';
import 'package:qinghui_tasks/features/tasks/task_date_time_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _openScheduleSheet(
  WidgetTester tester, {
  double textScale = 1,
  double height = 780,
}) async {
  tester.view.physicalSize = Size(390, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
      child: MaterialApp(
        theme: QhTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showTaskDateTimeSheet(
                context,
                TaskSchedule(date: DateTime(2026, 12, 25)),
              ),
              child: const Text('打开日期时间'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开日期时间'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('date time sheet shows a handle above the action row', (
    tester,
  ) async {
    await _openScheduleSheet(tester);

    final handle = find.byKey(const ValueKey('task-schedule-handle'));
    expect(handle, findsOneWidget);
    final close = find.byTooltip('关闭');
    expect(close, findsOneWidget);
    expect(
      tester.getTopLeft(close).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(handle).dy),
    );
    expect(find.text('今天'), findsNothing);
    expect(find.text('明天'), findsNothing);
    expect(find.text('下周一'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('date time sheet stays usable at 200% text scale', (
    tester,
  ) async {
    await _openScheduleSheet(tester, textScale: 2, height: 640);

    expect(find.byKey(const ValueKey('task-schedule-handle')), findsOneWidget);
    expect(find.byTooltip('关闭'), findsOneWidget);
    expect(find.byTooltip('完成日期时间设置'), findsOneWidget);
    expect(find.text('今天'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick add opens the shared sheet with the drag handle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 780);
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
        ],
        child: MaterialApp(
          theme: QhTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showQuickAddSheet(context),
                child: const Text('快速添加'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('快速添加'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置日期和时间'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('task-schedule-handle')), findsOneWidget);
    expect(find.text('今天'), findsNothing);
  });
}
