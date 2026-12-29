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

Future<void> _pumpApp(WidgetTester tester, QhDatabase database) async {
  tester.view.physicalSize = const Size(1000, 1800);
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

Future<void> _openDayView(WidgetTester tester) async {
  await tester.tap(find.text('日历'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('日历视图与更多'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('视图与显示'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('calendar-action-day')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'scheduling an unscheduled task writes a timed interval and undo',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final task = repository.createTask(const TaskDraft(title: '待安排任务'));

      await _pumpApp(tester, database);
      await _openDayView(tester);
      await tester.tap(find.byKey(const ValueKey('calendar-waiting-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('待安排任务'), findsOneWidget);

      await tester.tap(find.byKey(ValueKey('waiting-task-${task.id}')));
      await tester.pumpAndSettle();
      expect(find.text('选择排期时段'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('schedule-duration')),
        '45',
      );
      await tester.tap(find.byKey(const ValueKey('schedule-save')));
      await tester.pumpAndSettle();

      final scheduled = repository.findById(task.id)!;
      expect(scheduled.dueDate, today);
      expect(scheduled.dueTimeMinutes, 9 * 60);
      expect(scheduled.endDate, today);
      expect(scheduled.endTimeMinutes, 9 * 60 + 45);
      expect(find.text('已安排「待安排任务」'), findsOneWidget);

      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      final restored = repository.findById(task.id)!;
      expect(restored.dueDate, isNull);
      expect(restored.dueTimeMinutes, isNull);
      expect(restored.endDate, isNull);
      expect(restored.endTimeMinutes, isNull);
    },
  );

  testWidgets('overlapping schedule requires confirmation before writing', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    repository.createTask(
      TaskDraft(
        title: '已有会议',
        dueDate: today,
        dueTimeMinutes: 9 * 60,
        endTimeMinutes: 10 * 60,
      ),
    );
    final waiting = repository.createTask(const TaskDraft(title: '冲突任务'));

    await _pumpApp(tester, database);
    await _openDayView(tester);
    await tester.tap(find.byKey(const ValueKey('calendar-waiting-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('waiting-task-${waiting.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('schedule-save')));
    await tester.pumpAndSettle();

    expect(find.text('时段重叠'), findsOneWidget);
    expect(find.textContaining('已有会议 ·'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(repository.findById(waiting.id)!.dueTimeMinutes, isNull);

    await tester.tap(find.byKey(ValueKey('waiting-task-${waiting.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('schedule-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续安排'));
    await tester.pumpAndSettle();
    expect(repository.findById(waiting.id)!.dueTimeMinutes, 9 * 60);
  });

  testWidgets('adjust mode routes timeline task taps to the schedule picker', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    repository.createTask(
      TaskDraft(
        title: '已有会议',
        dueDate: today,
        dueTimeMinutes: 9 * 60,
        endTimeMinutes: 10 * 60,
      ),
    );

    await _pumpApp(tester, database);
    await _openDayView(tester);
    await tester.tap(find.byKey(const ValueKey('calendar-adjust-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('完成调整'), findsOneWidget);
    expect(find.text('点任务选择时段，也可以长按拖动。'), findsOneWidget);

    await tester.tap(find.text('已有会议'));
    await tester.pumpAndSettle();
    expect(find.text('选择排期时段'), findsOneWidget);
    expect(find.text('已有会议'), findsWidgets);
  });

  testWidgets('dragging an unscheduled chip to the timeline schedules it', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final task = repository.createTask(const TaskDraft(title: '拖放任务'));

    await _pumpApp(tester, database);
    await _openDayView(tester);
    await tester.tap(find.byKey(const ValueKey('calendar-waiting-toggle')));
    await tester.pumpAndSettle();

    final hour = find.byKey(ValueKey('timeline-hour-${isoDate(today)}-12'));
    await tester.ensureVisible(hour);
    await tester.pumpAndSettle();
    final target = Offset(
      tester.getRect(hour).center.dx,
      tester.getRect(hour).top + 3,
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('waiting-task-${task.id}'))),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(target);
    await tester.pump(const Duration(milliseconds: 100));
    final preview = find.byKey(const ValueKey('calendar-drop-preview'));
    expect(preview, findsOneWidget);
    expect(
      find.descendant(of: preview, matching: find.textContaining('12:00')),
      findsOneWidget,
    );
    expect(repository.findById(task.id)!.dueTimeMinutes, isNull);
    await gesture.up();
    await tester.pumpAndSettle();

    final scheduled = repository.findById(task.id)!;
    expect(scheduled.dueDate, today);
    expect(scheduled.dueTimeMinutes, 12 * 60);
  });
}
