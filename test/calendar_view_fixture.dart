import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

import 'task_interactions_test.dart' show launch;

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
  final container = await launch(t, db, mode: mode);
  container
      .read(calendarFocusProvider.notifier)
      .focus(date ?? friday, view: view);
  await t.tap(find.text('日历'));
  await t.pumpAndSettle();
  return container;
}
