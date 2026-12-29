import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/features/calendar/calendar_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

final friday = DateTime(2027, 1, 1);

Finder stripDay(DateTime date) =>
    find.byKey(ValueKey('calendar-strip-${isoDate(date)}'));

Future<ProviderContainer> enterCalendar(
  WidgetTester t,
  QhDatabase db, {
  CalendarTargetView view = CalendarTargetView.agenda,
  DateTime? date,
  String mode = 'collapse',
}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({
    'tasks.completed_mode': mode,
    'calendar.mode': 'agenda',
  });
  final prefs = await SharedPreferences.getInstance();
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        qhDatabaseProvider.overrideWithValue(db),
        calendarClockProvider.overrideWithValue(
          () => DateTime(2027, 1, 1, 10, 30),
        ),
      ],
      child: const QinghuiApp(),
    ),
  );
  await t.pumpAndSettle();
  final container = ProviderScope.containerOf(
    t.element(find.byType(QinghuiApp)),
  );
  container
      .read(calendarFocusProvider.notifier)
      .focus(date ?? friday, view: view);
  await t.tap(find.text('日历'));
  await t.pumpAndSettle();
  return container;
}
