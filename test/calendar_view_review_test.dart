// Exercise review findings through the real shell and gesture arena. Reading
// positions refer to a particular date and viewport, not a fixed row count.
// All writes go to the fixture's disposable database.
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'calendar_view_fixture.dart';

Finder _key(String id) => find.byKey(ValueKey(id));
Finder _hour(DateTime d, int hour) => _key('timeline-hour-${isoDate(d)}-$hour');

Future<void> _search(WidgetTester t, {required bool type}) async {
  Future<void> toggle() async {
    await t.tap(_key('calendar-overflow-menu'));
    await t.pumpAndSettle();
    await t.tap(_key('calendar-menu-search'));
    await t.pumpAndSettle();
  }

  await toggle();
  if (type) {
    await t.enterText(_key('calendar-search-input'), '没有匹配的日程');
    await t.pump(const Duration(milliseconds: 165));
    await t.pumpAndSettle();
  }
  await toggle();
  expect(_key('calendar-search-input'), findsNothing);
}

Future<void> _fold(WidgetTester t) async {
  await t.ensureVisible(find.text('收起夜间时段'));
  await t.pumpAndSettle();
  await t.tap(find.text('收起夜间时段'));
  await t.pumpAndSettle();
  final position = Scrollable.of(t.element(_hour(friday, 15))).position;
  position.jumpTo(320);
  await t.pumpAndSettle();
  expect(find.text('显示全天时段'), findsOneWidget);
  expect(_hour(friday, 0), findsNothing);
}

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  final saturday = addCalendarDays(friday, 1);
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
  });
  tearDown(() => db.close());
  for (final view in [
    CalendarTargetView.day,
    CalendarTargetView.week,
    CalendarTargetView.threeDay,
  ]) {
    testWidgets(
      'C18 ${view.name} keeps folded hours and clock after entering and closing search',
      (t) async {
        final c = await enterCalendar(t, db, view: view);
        await _fold(t);
        final y = t.getTopLeft(_hour(friday, 15)).dy;
        for (final typed in [false, true]) {
          await _search(t, type: typed);
          expect(_hour(friday, 0), findsNothing);
          expect(find.text('显示全天时段'), findsOneWidget);
          expect(t.getTopLeft(_hour(friday, 15)).dy, closeTo(y, 1));
          expect(c.read(calendarSelectedDateProvider), friday);
        }
      },
    );
  }
  testWidgets('C18 the week list keeps its reading position after a search', (
    t,
  ) async {
    for (int i = 0; i < 30; i++) {
      repo.createTask(
        TaskDraft(title: '阅读位置$i', dueDate: friday, dueTimeMinutes: 540 + i),
      );
    }
    await enterCalendar(t, db, view: CalendarTargetView.week);
    for (final key in [
      'calendar-overflow-menu',
      'calendar-view-display-menu',
      'calendar-action-weekList',
    ]) {
      await t.tap(_key(key));
      await t.pumpAndSettle();
    }
    final list = _key('calendar-agenda-list');
    ScrollPosition position() => t
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)),
        )
        .position;
    position().jumpTo(412);
    await t.pumpAndSettle();
    final y = t.getTopLeft(find.text('阅读位置8')).dy;
    for (final typed in [true, false]) {
      await _search(t, type: typed);
      expect(position().pixels, closeTo(412, .5));
      expect(t.getTopLeft(find.text('阅读位置8')).dy, closeTo(y, .5));
    }
  });
  for (final end in [0, 60]) {
    testWidgets('C08 agenda marks actual covered days for a $end minute end', (
      t,
    ) async {
      repo.createTask(
        TaskDraft(
          title: '晚间电话',
          dueDate: friday,
          dueTimeMinutes: 1380,
          endDate: saturday,
          endTimeMinutes: end,
        ),
      );
      await enterCalendar(t, db);
      final daySemantics = find.bySemanticsLabel(RegExp('2027年1月2日.*有安排'));
      expect(daySemantics, end == 0 ? findsNothing : findsOneWidget);
      expect(find.text('晚间电话'), findsOneWidget);
      expect(
        find.textContaining('跨日安排'),
        end == 0 ? findsNothing : findsOneWidget,
      );
    });
  }
  for (final reverse in [false, true]) {
    testWidgets(
      'C12 a last-moment opposing flick cancels the residual drag, reverse=$reverse',
      (t) async {
        final c = await enterCalendar(t, db, view: CalendarTargetView.week);
        final sign = reverse ? -1.0 : 1.0;
        final gesture = await t.startGesture(const Offset(185, 437));
        await gesture.moveBy(
          Offset(-90 * sign, 0),
          timeStamp: const Duration(milliseconds: 90),
        );
        await t.pump(const Duration(milliseconds: 90));
        for (int i = 0; i <= 4; i++) {
          await gesture.moveBy(
            Offset((i == 0 ? 1 : 14) * sign, 0),
            timeStamp: Duration(milliseconds: 210 + i * 8),
          );
          await t.pump(const Duration(milliseconds: 8));
        }
        await gesture.up(timeStamp: const Duration(milliseconds: 244));
        await t.pumpAndSettle();
        expect(c.read(calendarSelectedDateProvider), friday);
        expect(_hour(friday, 12), findsOneWidget);
      },
    );
  }
  for (final reduced in [true, false]) {
    testWidgets(
      'C09 View reveals the actual completed row beyond 30 items reduced=$reduced',
      (t) async {
        if (reduced) {
          t.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
        }
        final target = repo.createTask(
          TaskDraft(title: '要找到这一行', dueDate: friday, dueTimeMinutes: 333),
        );
        for (int i = 0; i < 34; i++) {
          repo.createTask(
            TaskDraft(
              title: '其余事项$i',
              dueDate: friday,
              dueTimeMinutes: 420 + i,
            ),
          );
        }
        await enterCalendar(t, db);
        final row = _key('calendar-agenda-task-${target.id}-');
        await t.tap(
          find.descendant(of: row, matching: _key('task-checkbox-false')),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 430));
        await t.pump(const Duration(milliseconds: 230));
        await t.pumpAndSettle();
        expect(repo.findById(target.id)!.completed, isTrue);
        await t.tap(find.text('查看'));
        await t.pumpAndSettle();
        expect(row.hitTestable(), findsOneWidget);
        expect(
          find.descendant(of: row, matching: _key('task-checkbox-true')),
          findsOneWidget,
        );
        expect(_key('task-arrival-${target.id}:'), findsOneWidget);
        expect(find.text('撤销'), findsOneWidget);
      },
    );
  }
  for (final queue in [false, true]) {
    testWidgets(
      'C14 adjacent preview tracks the folded grid, queue and all-day band, queue=$queue',
      (t) async {
        repo.createTask(TaskDraft(title: '周六全天', dueDate: saturday));
        final c = await enterCalendar(t, db, view: CalendarTargetView.day);
        if (queue) {
          await t.tap(_key('calendar-waiting-toggle'));
          await t.pumpAndSettle();
        }
        await _fold(t);
        final g = await t.startGesture(const Offset(320, 430));
        await g.moveBy(const Offset(-185, 0));
        await t.pump();
        await t.pump(const Duration(milliseconds: 30));
        expect(_hour(saturday, 15), findsOneWidget);
        expect(
          t.getTopLeft(_hour(saturday, 15)).dy,
          closeTo(t.getTopLeft(_hour(friday, 15)).dy, 1),
        );
        expect(_hour(saturday, 0), findsNothing);
        expect(c.read(calendarSelectedDateProvider), friday);
        if (queue) expect(find.text('收起待安排'), findsNWidgets(2));
        await g.cancel();
        await t.pumpAndSettle();
        expect(c.read(calendarSelectedDateProvider), friday);
        expect(_hour(saturday, 15), findsNothing);
      },
    );
  }
  testWidgets(
    'C04 system cancellation during a date-strip drag must not move the seven-day window',
    (t) async {
      final c = await enterCalendar(t, db);
      final g = await t.startGesture(
        t.getCenter(stripDay(addCalendarDays(friday, 4))),
      );
      await g.moveBy(const Offset(-120, 0));
      await t.pump();
      await g.cancel();
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), friday);
      expect(stripDay(friday), findsOneWidget);
      expect(stripDay(addCalendarDays(friday, 7)), findsNothing);
    },
  );

  testWidgets(
    'C18 a temporary read error keeps selected sources and retries just the failed device read',
    (t) async {
      const channel = MethodChannel('qinghui/device_calendars');
      final m =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      int reads = 0, requests = 0;
      final store = TransferStore(db);
      store.setDevices({
        'test': (name: '本地日历', color: '#3159DA', visibility: 'calendar'),
      });
      var fail = true;
      m.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'request') requests++;
        if (call.method == 'events') {
          reads++;
          if (fail) throw PlatformException(code: 'unavailable');
          return [];
        }
        return true;
      });
      addTearDown(() => m.setMockMethodCallHandler(channel, null));
      repo.createTask(TaskDraft(title: '任务仍可见', dueDate: friday));
      await enterCalendar(t, db);
      expect(find.text('任务仍可见'), findsOneWidget);
      expect(store.deviceChoices.containsKey('test'), isTrue);
      expect(find.text('管理日历'), findsNothing);
      final before = reads;
      fail = false;
      await t.tap(find.text('重试'));
      await t.pumpAndSettle();
      expect(reads, before + 1);
      expect(requests, 0);
      expect(find.text('重试'), findsNothing);
      expect(store.deviceChoices.containsKey('test'), isTrue);
    },
  );

  testWidgets(
    'C16 dragging a waiting series still needs explicit confirmation and cancelling writes nothing',
    (t) async {
      final series = repo.createTask(
        TaskDraft(
          title: '晨练',
          dueDate: friday,
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      await enterCalendar(t, db, view: CalendarTargetView.day);
      await t.tap(_key('calendar-waiting-toggle'));
      await t.pumpAndSettle();
      final before = repo.pendingMutations();
      final g = await t.startGesture(
        t.getCenter(_key('waiting-task-${series.id}')),
      );
      await t.pump(const Duration(milliseconds: 700));
      await g.moveTo(t.getCenter(_hour(friday, 12)));
      await t.pump();
      await g.up();
      await t.pumpAndSettle();
      expect(find.text('安排整个重复系列？'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(repo.pendingMutations(), before);
      expect(repo.findById(series.id)!.dueTimeMinutes, isNull);
    },
  );

  for (final year in [2027, 2028]) {
    testWidgets(
      'C17 direct month heading clamps 31 January to February $year',
      (t) async {
        final c = await enterCalendar(
          t,
          db,
          view: CalendarTargetView.year,
          date: DateTime(year, 1, 31),
        );
        await t.tap(_key('calendar-year-month-2'));
        await t.pumpAndSettle();
        expect(
          c.read(calendarSelectedDateProvider),
          DateTime(year, 2, year == 2028 ? 29 : 28),
        );
        expect(find.textContaining('月视图'), findsWidgets);
      },
    );
  }
}
