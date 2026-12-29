import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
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

  testWidgets('C11 week titles and seven columns share the same centres', (
    t,
  ) async {
    await enterCalendar(t, db, view: CalendarTargetView.week);
    for (int i = -4; i <= 2; i++) {
      final d = addCalendarDays(friday, i);
      final cell = t.getRect(hour(d, 12));
      expect(cell.right, lessThanOrEqualTo(390.1));
      expect(cell.center.dx, closeTo(t.getCenter(stripDay(d)).dx, .6));
    }
    await t.tap(stripDay(friday));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-day-details')), findsOneWidget);
  });
  for (final pair in [
    (CalendarTargetView.week, 7),
    (CalendarTargetView.threeDay, 3),
    (CalendarTargetView.day, 1),
  ]) {
    testWidgets(
      'C12–14 ${pair.$1.name} pages from the body and keeps its clock',
      (t) async {
        final c = await enterCalendar(t, db, view: pair.$1);
        await t.dragFrom(const Offset(190, 510), const Offset(0, -190));
        await t.pumpAndSettle();
        final y = t.getTopLeft(hour(friday, 15)).dy;
        for (final offset in [1, 2, 1]) {
          await turn(
            t,
            back:
                offset == 1 &&
                c.read(calendarSelectedDateProvider) ==
                    addCalendarDays(friday, pair.$2 * 2),
          );
          final date = addCalendarDays(friday, offset * pair.$2);
          expect(c.read(calendarSelectedDateProvider), date);
          expect(t.getTopLeft(hour(date, 15)).dy, closeTo(y, 1));
          expect(find.byKey(const ValueKey('task-editor-title')), findsNothing);
        }
        expect(repo.listActive(), isEmpty);
      },
    );
  }

  testWidgets('C15 fourth all-day task and night slots are reachable', (
    t,
  ) async {
    for (int i = 0; i < 4; i++) {
      repo.createTask(TaskDraft(title: '全天$i', dueDate: friday));
    }
    repo.createTask(
      TaskDraft(title: '去接站', dueDate: friday, dueTimeMinutes: 1290),
    );
    await enterCalendar(t, db, view: CalendarTargetView.day);
    expect(hour(friday, 0), findsOneWidget);
    expect(hour(friday, 23), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('timeline-all-2027-01-01')));
    await t.pumpAndSettle();
    for (int i = 0; i < 4; i++) {
      expect(find.text('全天$i').hitTestable(), findsOneWidget);
    }
    await t.tapAt(const Offset(40, 140));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('查看夜间安排'));
    await t.pumpAndSettle();
    expect(find.text('去接站').hitTestable(), findsOneWidget);
  });
  testWidgets('C15 dense overlap opens all real tasks', (t) async {
    for (int i = 0; i < 3; i++) {
      repo.createTask(
        TaskDraft(
          title: '冲突$i',
          dueDate: friday,
          dueTimeMinutes: 540 + i * 5,
          endTimeMinutes: 610,
        ),
      );
    }
    await enterCalendar(t, db, view: CalendarTargetView.week);
    await t.tap(find.byKey(const ValueKey('timeline-stack-2027-01-01-540')));
    await t.pumpAndSettle();
    for (int i = 0; i < 3; i++) {
      expect(find.text('冲突$i').hitTestable(), findsOneWidget);
    }
  });
  testWidgets(
    'C08 C15 midnight is exclusive, next-day clips use the real end',
    (t) async {
      final second = addCalendarDays(friday, 1);
      for (final m in [0, 60]) {
        repo.createTask(
          TaskDraft(
            title: '夜间$m',
            dueDate: friday,
            dueTimeMinutes: 1380,
            endDate: second,
            endTimeMinutes: m,
          ),
        );
      }
      await enterCalendar(t, db, view: CalendarTargetView.day, date: second);
      expect(find.text('夜间0'), findsNothing);
      expect(find.text('夜间60'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('夜间60')).dy,
        closeTo(t.getTopLeft(hour(second, 0)).dy, 14),
      );
    },
  );
  testWidgets(
    'C16 the same record cannot be scheduled through an expired data-space lease',
    (t) async {
      final target = repo.createTask(const TaskDraft(title: '旧会话任务'));
      await enterCalendar(t, db, view: CalendarTargetView.day);
      await t.tap(find.byKey(const ValueKey('calendar-waiting-toggle')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(ValueKey('waiting-task-${target.id}')));
      await t.pumpAndSettle();
      repo.ledger.pause();
      final before = repo.pendingMutations();
      await t.tap(find.byKey(const ValueKey('schedule-save')));
      await t.pumpAndSettle();
      expect(repo.findById(target.id)!.dueDate, isNull);
      expect(repo.pendingMutations(), before);
      expect(find.textContaining('重新选择'), findsOneWidget);
    },
  );

  testWidgets('C16 stale picker cannot overwrite a newer schedule', (t) async {
    final target = repo.createTask(const TaskDraft(title: '目标'));
    await enterCalendar(t, db, view: CalendarTargetView.day);
    await t.tap(find.byKey(const ValueKey('calendar-waiting-toggle')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('waiting-task-${target.id}')));
    await t.pumpAndSettle();
    repo.scheduleTaskInterval(
      taskId: target.id,
      start: DateTime(2027, 1, 2, 14),
      durationMinutes: 45,
    );
    await t.tap(find.byKey(const ValueKey('schedule-save')));
    await t.pumpAndSettle();
    expect(repo.findById(target.id)!.dueTimeMinutes, 840);
    expect(repo.findById(target.id)!.dueDate, DateTime(2027, 1, 2));
    expect(find.textContaining('重新选择'), findsOneWidget);
  });
  testWidgets('C16 untimed series in the queue requires explicit consent', (
    t,
  ) async {
    final task = repo.createTask(
      TaskDraft(
        title: '晨间复盘',
        dueDate: friday,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    await enterCalendar(t, db, view: CalendarTargetView.day);
    await t.tap(find.byKey(const ValueKey('calendar-waiting-toggle')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('waiting-task-${task.id}')));
    await t.pumpAndSettle();
    expect(find.text('安排整个重复系列？'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(repo.findById(task.id)!.dueTimeMinutes, isNull);
    expect(repo.findById(task.id)!.dueDate, friday);
  });

  testWidgets('C16 conflicts are re-read when consent returns', (t) async {
    final target = repo.createTask(const TaskDraft(title: '待安排的材料'));
    repo.createTask(
      TaskDraft(
        title: '已有安排',
        dueDate: friday,
        dueTimeMinutes: 540,
        endTimeMinutes: 600,
      ),
    );
    await enterCalendar(t, db, view: CalendarTargetView.day);
    await t.tap(find.byKey(const ValueKey('calendar-waiting-toggle')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('waiting-task-${target.id}')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('schedule-save')));
    await t.pumpAndSettle();
    expect(find.text('时段重叠'), findsOneWidget);
    repo.createTask(
      TaskDraft(
        title: '刚同步的会议',
        dueDate: friday,
        dueTimeMinutes: 550,
        endTimeMinutes: 600,
      ),
    );
    final outbox = repo.pendingMutations();
    await t.tap(find.text('继续安排'));
    await t.pumpAndSettle();
    expect(find.textContaining('刚同步的会议'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(repo.findById(target.id)!.dueDate, isNull);
    expect(repo.pendingMutations(), outbox);
  });
  testWidgets(
    'C16 day column changes just this occurrence and undo restores its series',
    (t) async {
      final task = repo.createTask(
        TaskDraft(
          title: '每天阅读',
          dueDate: friday,
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      await enterCalendar(t, db, view: CalendarTargetView.day);
      await t.tap(find.byKey(const ValueKey('calendar-adjust-toggle')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('timeline-all-2027-01-01')));
      await t.pumpAndSettle();
      expect(find.text('仅安排本次重复任务'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('schedule-save')));
      await t.pumpAndSettle();
      final saved = repo.findById(task.id)!;
      expect(saved.dueTimeMinutes, isNull);
      final overrides = saved.repeatConfig['instances'] as Map;
      expect(overrides.keys, ['2027-01-01']);
      expect(overrides['2027-01-01']['time'], '09:00');
      await t.tap(find.text('撤销'));
      await t.pumpAndSettle();
      expect(
        (repo.findById(task.id)!.repeatConfig['instances'] as Map?)
                ?.containsKey('2027-01-01') ??
            false,
        isFalse,
      );
    },
  );
  testWidgets(
    'C16 undo refuses newer edits even when organization is unchanged',
    (t) async {
      final target = repo.createTask(const TaskDraft(title: '等排期'));
      await enterCalendar(t, db, view: CalendarTargetView.day);
      await t.tap(find.byKey(const ValueKey('calendar-waiting-toggle')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(ValueKey('waiting-task-${target.id}')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('schedule-save')));
      await t.pumpAndSettle();
      final saved = repo.findById(target.id)!;
      repo.saveTask(saved.copyWith(title: '同步后的标题'));
      final before = repo.pendingMutations();
      await t.tap(find.text('撤销'));
      await t.pumpAndSettle();
      expect(repo.findById(target.id)!.title, '同步后的标题');
      expect(repo.findById(target.id)!.dueTimeMinutes, 540);
      expect(repo.pendingMutations(), before);
      expect(find.textContaining('无法撤销'), findsOneWidget);
    },
  );
  testWidgets(
    'C12–14 a second swipe during settlement advances a second page',
    (t) async {
      final c = await enterCalendar(t, db, view: CalendarTargetView.week);
      for (int i = 0; i < 2; i++) {
        await t.dragFrom(const Offset(300, 405), const Offset(-190, 0));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
      expect(c.read(calendarSelectedDateProvider), addCalendarDays(friday, 14));
      expect(repo.listActive(), isEmpty);
    },
  );
  testWidgets(
    'C14 changing all-day height keeps the centre time in the viewport',
    (t) async {
      repo.createTask(
        TaskDraft(title: '次日全天', dueDate: addCalendarDays(friday, 1)),
      );
      await enterCalendar(t, db, view: CalendarTargetView.day);
      final panel = find.byKey(const ValueKey('calendar-hours'));
      double centre(DateTime d) =>
          t.getCenter(panel).dy - t.getTopLeft(hour(d, 12)).dy;
      final before = centre(friday);
      await turn(t);
      expect(centre(addCalendarDays(friday, 1)), closeTo(before, 1));
    },
  );
}
