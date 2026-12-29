import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'calendar_view_fixture.dart';

void main() {
  final saturday = addCalendarDays(friday, 1);
  final end = addCalendarDays(friday, 6);
  final agenda = find.byKey(const ValueKey('calendar-agenda-list'));
  late QhDatabase db;
  late TaskRepository repo;
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
  });
  tearDown(() => db.close());

  testWidgets(
    'C01–03 scroll selects the pinned day without rebasing the strip',
    (t) async {
      for (final d in [friday, saturday]) {
        for (var i = 0; i < 9; i++) {
          repo.createTask(TaskDraft(title: 'D${d.day}-$i', dueDate: d));
        }
      }
      final c = await enterCalendar(t, db);
      expect(stripDay(friday), findsOneWidget);
      expect(stripDay(end), findsOneWidget);
      expect(stripDay(addCalendarDays(end, 1)), findsNothing);
      final old = t.getTopLeft(stripDay(friday));
      await t.timedDrag(
        agenda,
        const Offset(0, -710),
        const Duration(seconds: 2),
      );
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), saturday);
      expect(t.getTopLeft(stripDay(friday)), old);
      await t.tap(stripDay(end));
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), end);
      expect(stripDay(friday), findsOneWidget);
      expect(find.text('当天暂无安排'), findsOneWidget);
      await t.tap(find.byTooltip('添加任务'));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('task-editor-title')),
        '最后一天',
      );
      await t.tap(find.byKey(const ValueKey('task-editor-save')));
      await t.pumpAndSettle();
      expect(
        repo.listActive().singleWhere((v) => v.title == '最后一天').dueDate,
        end,
      );
    },
  );
  testWidgets('C04 strip drag can move several days, returning cancels', (
    t,
  ) async {
    final c = await enterCalendar(t, db);
    final start = t.getCenter(stripDay(addCalendarDays(friday, 4)));
    final g = await t.startGesture(start);
    await g.moveBy(const Offset(-72, 0));
    await t.pump();
    await g.moveTo(start);
    await g.up();
    await t.pumpAndSettle();
    expect(c.read(calendarSelectedDateProvider), friday);
    await t.timedDragFrom(
      start,
      const Offset(-168, 0),
      const Duration(seconds: 1),
    );
    await t.pumpAndSettle();
    expect(c.read(calendarSelectedDateProvider), addCalendarDays(friday, 3));
    expect(stripDay(addCalendarDays(friday, 9)), findsOneWidget);
    expect(repo.listActive(), isEmpty);
  });
  testWidgets(
    'C05 anchor stays on its day even if a spanning row changes group',
    (t) async {
      repo.createTask(
        TaskDraft(
          title: '跨年展览',
          dueDate: addCalendarDays(friday, -1),
          endDate: saturday,
        ),
      );
      final c = await enterCalendar(t, db);
      await t.tap(find.byTooltip('上一个时间段'));
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), friday);
      // The sole primary row is now above the pinned Friday heading.
      // Check the live continuation and then scroll back to its owner.
      expect(find.text('跨日安排 · 1'), findsNWidgets(2));
      await t.tap(find.text('跨日安排 · 1').first);
      await t.pumpAndSettle();
      expect(find.text('跨年展览').hitTestable(), findsOneWidget);
      await t.tapAt(const Offset(30, 220));
      await t.pumpAndSettle();
      await t.tap(stripDay(addCalendarDays(friday, -1)));
      await t.pumpAndSettle();
      expect(find.text('跨年展览'), findsOneWidget);
      await t.tap(stripDay(friday));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('下一个时间段'));
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), friday);
      expect(find.text('跨年展览'), findsOneWidget);
    },
  );
  testWidgets('C06 completed sections are local to a day and survive a shift', (
    t,
  ) async {
    for (final day in [friday, saturday]) {
      final task = repo.createTask(
        TaskDraft(title: '已做${day.day}', dueDate: day),
      );
      repo.setCompleted(task.id, true);
    }
    await enterCalendar(t, db);
    expect(find.text('已完成'), findsNWidgets(2));
    await t.tap(find.text('已完成').last);
    await t.pumpAndSettle();
    expect(find.text('已做2'), findsOneWidget);
    expect(find.text('已做1'), findsNothing);
    await t.tap(find.byTooltip('下一个时间段'));
    await t.pumpAndSettle();
    expect(find.text('已做2'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('task-checkbox-true')).first);
    await t.pumpAndSettle();
    expect(
      repo.listActive().singleWhere((x) => x.title == '已做2').completed,
      isFalse,
    );
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    expect(
      repo.listActive().singleWhere((x) => x.title == '已做2').completed,
      isTrue,
    );
  });
  testWidgets('C18 revoked access is not a successful empty device calendar', (
    t,
  ) async {
    final store = TransferStore(db);
    store.setDevices({
      'a': (name: '工作', color: '#107777', visibility: 'calendar'),
    });
    final calls = <String>[];
    const channel = MethodChannel('qinghui/device_calendars');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return false;
    });
    addTearDown(() => m.setMockMethodCallHandler(channel, null));
    repo.createTask(TaskDraft(title: '本机保留', dueDate: friday));
    await enterCalendar(t, db);
    expect(find.text('本机保留'), findsOneWidget);
    expect(find.text('管理日历'), findsOneWidget);
    expect(store.deviceChoices, isEmpty);
    expect(calls, isNot(contains('request')));
  });
}
