import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'calendar_view_fixture.dart';

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
  });
  tearDown(() => db.close());
  Finder hour(DateTime d, int h) =>
      find.byKey(ValueKey('timeline-hour-${isoDate(d)}-$h'));
  Future<void> turn(WidgetTester t, {bool back = false}) async {
    await t.dragFrom(
      Offset(back ? 85 : 310, 400),
      Offset(back ? 215 : -215, 0),
    );
    await t.pumpAndSettle();
  }

  testWidgets('C17 year grid opens enlarged month and can enter a day', (
    t,
  ) async {
    final c = await enterCalendar(t, db, view: CalendarTargetView.year);
    await t.tap(find.byKey(const ValueKey('calendar-year-preview-2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('calendar-year-date-2027-02-03')));
    await t.pumpAndSettle();
    expect(c.read(calendarSelectedDateProvider), friday);
    await t.tap(find.text('查看这一天'));
    await t.pumpAndSettle();
    expect(c.read(calendarSelectedDateProvider), DateTime(2027, 2, 3));
    expect(hour(DateTime(2027, 2, 3), 12), findsOneWidget);
  });

  testWidgets(
    'C17 year swipe preserves leap-month focus and read-only preview',
    (t) async {
      final leap = DateTime(2028, 2, 29);
      repo.createTask(
        TaskDraft(title: '跨月', dueDate: leap, endDate: DateTime(2028, 3, 1)),
      );
      final c = await enterCalendar(
        t,
        db,
        view: CalendarTargetView.year,
        date: leap,
      );
      expect(find.bySemanticsLabel(RegExp('2028年2月，1 项')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('calendar-year-preview-2')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('calendar-year-date-2028-02-03')));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('关闭'));
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), leap);
      await turn(t);
      expect(c.read(calendarSelectedDateProvider), DateTime(2029, 2, 28));
      await turn(t, back: true);
      expect(c.read(calendarSelectedDateProvider), DateTime(2028, 2, 28));
      expect(repo.listActive().single.dueDate, leap);
    },
  );
}
