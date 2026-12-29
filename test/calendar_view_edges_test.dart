// Exercise real scrolling, sheet focus and task writes with a fixed clock.
// Use the same screen widths and record identities in both directions.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/features/tasks/task_row.dart';
import 'calendar_view_fixture.dart';

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
  });
  tearDown(() => db.close());

  testWidgets(
    'C18 a permission lost during a native read hides its delayed result',
    (t) async {
      final m =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('qinghui/device_calendars');
      var allowed = true;
      final store = TransferStore(db);
      store.setDevices({
        'device': (name: '工作', color: '#6688CC', visibility: 'calendar'),
      });
      final methods = <String>[];
      m.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        if (call.method == 'events') {
          allowed = false;
          throw PlatformException(code: 'denied');
        }
        return allowed;
      });
      addTearDown(() => m.setMockMethodCallHandler(channel, null));
      await enterCalendar(t, db);
      expect(find.text('管理日历'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
      expect(methods, isNot(contains('request')));
      expect(store.deviceChoices, isEmpty);
    },
  );
  testWidgets(
    'C20 one hundred rows stay lazy and scrolling does not refetch device calendars',
    (t) async {
      final calls = <String>[];
      final m =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('qinghui/device_calendars');
      m.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'events' ? [] : true;
      });
      addTearDown(() => m.setMockMethodCallHandler(channel, null));
      TransferStore(db).setDevices({
        'device': (name: '工作', color: '#6688CC', visibility: 'calendar'),
      });
      for (int i = 0; i < 110; i++) {
        repo.createTask(
          TaskDraft(title: '资料审核第$i项', dueDate: friday, dueTimeMinutes: i * 10),
        );
      }
      repo.createTask(
        TaskDraft(title: '最后一天', dueDate: addCalendarDays(friday, 6)),
      );
      final c = await enterCalendar(t, db);
      final before = calls.where((v) => v == 'events').length;
      expect(before, greaterThan(0));
      expect(find.byType(TaskRow).evaluate().length, lessThan(40));
      final list = find.byKey(const ValueKey('calendar-agenda-list'));
      await t.drag(list, const Offset(0, -540));
      await t.pumpAndSettle();
      await t.tap(stripDay(addCalendarDays(friday, 6)));
      await t.pumpAndSettle();
      expect(find.text('最后一天').hitTestable(), findsOneWidget);
      expect(c.read(calendarSelectedDateProvider), addCalendarDays(friday, 6));
      expect(calls.where((v) => v == 'events').length, before);
      await t.timedDragFrom(
        t.getCenter(stripDay(addCalendarDays(friday, 4))),
        const Offset(-160, 0),
        const Duration(milliseconds: 700),
      );
      await t.pumpAndSettle();
      expect(calls.where((v) => v == 'events').length, before + 1);
      expect(find.text('最后一天').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'C09 direct restore and in-flight undo keep one task and its original completion time',
    (t) async {
      final item = repo.createTask(TaskDraft(title: '移回原处', dueDate: friday));
      repo.createTask(
        TaskDraft(title: '另一行', dueDate: friday, dueTimeMinutes: 600),
      );
      final done = repo.setCompleted(item.id, true);
      await enterCalendar(t, db, mode: 'show');
      final checkbox = find.byKey(const ValueKey('task-checkbox-true'));
      await t.tap(checkbox);
      await t.pump();
      await t.pump(const Duration(milliseconds: 190));
      await t.pump(const Duration(milliseconds: 70));
      expect(find.byKey(ValueKey('task-flight-${item.id}:')), findsOneWidget);
      expect(repo.findById(item.id)!.completed, isFalse);
      await t.tap(find.text('撤销'));
      await t.pumpAndSettle();
      final restored = repo.findById(item.id)!;
      expect(restored.completed, isTrue);
      expect(restored.completedAt, done.completedAt);
      expect(find.text('移回原处'), findsOneWidget);
      expect(find.byKey(ValueKey('task-flight-${item.id}:')), findsNothing);
    },
  );

  testWidgets(
    'C19 320-wide large type preserves selected day numbers and opens every view',
    (t) async {
      repo.createTask(
        TaskDraft(
          title: '这是一项包含很多中文说明的任务，测试极窄列内显示',
          dueDate: friday,
          dueTimeMinutes: 540,
          endTimeMinutes: 590,
        ),
      );
      repo.createTask(TaskDraft(title: '全天安排', dueDate: friday));
      final container = await enterCalendar(t, db);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.physicalSize = const Size(320, 720);
      for (final mode in [
        CalendarTargetView.agenda,
        CalendarTargetView.week,
        CalendarTargetView.day,
        CalendarTargetView.threeDay,
        CalendarTargetView.year,
      ]) {
        container
            .read(calendarFocusProvider.notifier)
            .focus(friday, view: mode);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: mode.name);
        if (mode == CalendarTargetView.week ||
            mode == CalendarTargetView.agenda) {
          final last = mode == CalendarTargetView.week
              ? DateTime(2027, 1, 3)
              : DateTime(2027, 1, 7);
          expect(stripDay(last).hitTestable(), findsOneWidget);
          expect(
            find.bySemanticsLabel(RegExp('2027年1月${last.day}日')),
            findsWidgets,
          );
        }
      }
      await t.tap(find.byKey(const ValueKey('calendar-year-preview-1')));
      await t.pumpAndSettle();
      expect(find.text('查看这一天'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'C11–12 week list swipe, explicit seek and drawer route stay separate',
    (t) async {
      for (int i = 0; i < 22; i++) {
        repo.createTask(
          TaskDraft(title: '周初$i', dueDate: DateTime(2026, 12, 28)),
        );
      }
      repo.createTask(TaskDraft(title: '周五落点', dueDate: friday));
      final c = await enterCalendar(t, db, view: CalendarTargetView.week);
      await t.tap(find.byTooltip('日历视图与更多'));
      await t.pumpAndSettle();
      await t.tap(find.text('视图与显示'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('calendar-action-weekList')));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('定位到'));
      await t.pumpAndSettle();
      expect(find.text('周五落点').hitTestable(), findsOneWidget);
      await t.dragFrom(const Offset(290, 380), const Offset(-190, 0));
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), addCalendarDays(friday, 7));
      await t.dragFrom(
        t.getCenter(stripDay(addCalendarDays(friday, 5))),
        const Offset(135, 0),
      );
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), friday);
      await t.tap(find.byTooltip('打开清单导航'));
      await t.pumpAndSettle();
      expect(find.text('管理'), findsWidgets);
    },
  );
}
