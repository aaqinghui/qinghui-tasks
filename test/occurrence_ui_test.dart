import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';
import 'package:qinghui_tasks/features/tasks/task_group_section.dart';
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

Future<void> _openSeriesEditorFromAllTasks(
  WidgetTester tester,
  String title,
) async {
  await tester.tap(find.byTooltip('打开清单导航'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('所有任务'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('更多设置'));
  await tester.pumpAndSettle();
}

void main() {
  Future<void> selectToday(WidgetTester tester, String title) async {
    await tester.tap(find.text('安排今天'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title).last);
    await tester.pumpAndSettle();
    final dialog = find.byType(DatePickerDialog);
    expect(dialog, findsOneWidget);
    final ok = MaterialLocalizations.of(tester.element(dialog)).okButtonLabel;
    await tester.tap(find.descendant(of: dialog, matching: find.text(ok)));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'day plan selects the moved date and saves the original identity',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final today = dateOnly(DateTime.now());
      final old = addCalendarDays(today, -1);
      final series = repo.createTask(
        TaskDraft(
          title: '临时周会',
          dueDate: old,
          repeatKind: TaskRepeatKind.weekly,
        ),
      );
      repo.setOccurrenceOverride(series.id, isoDate(old), {
        'date': isoDate(today),
        'title': '改期的周会',
      });
      await _pumpApp(tester, db);
      expect(find.text('改期的周会'), findsOneWidget);
      await selectToday(tester, series.title);
      expect(find.text('原日期 ${isoDate(old)}'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('day-plan-save')));
      await tester.pumpAndSettle();
      final plan = repo.findOrganizerDocument('dayPlan', isoDate(today))!;
      expect(plan.data['items'], [
        {'taskId': series.id, 'occurrenceDate': isoDate(old)},
      ]);
      expect(find.text('改期的周会'), findsOneWidget);
      await tester.tap(find.text('安排今天'));
      await tester.pumpAndSettle();
      expect(find.text('改期的周会'), findsOneWidget);
      expect(find.text('任务不可用'), findsNothing);
    },
  );

  testWidgets('day plan distinguishes two daily occurrences on one date', (
    tester,
  ) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final today = dateOnly(DateTime.now());
    final old = addCalendarDays(today, -1);
    final series = repo.createTask(
      TaskDraft(title: '每天复习', dueDate: old, repeatKind: TaskRepeatKind.daily),
    );
    repo.setOccurrenceOverride(series.id, isoDate(old), {
      'date': isoDate(today),
      'title': '补昨天的课',
    });
    await _pumpApp(tester, db);
    await selectToday(tester, series.title);
    expect(find.text('原日期 ${isoDate(today)}'), findsOneWidget);
    await tester.tap(find.text('原日期 ${isoDate(old)}'));
    await tester.pumpAndSettle();
    expect(find.text('补昨天的课'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('day-plan-save')));
    await tester.pumpAndSettle();
    expect(
      repo.findOrganizerDocument('dayPlan', isoDate(today))!.data['items'],
      [
        {'taskId': series.id, 'occurrenceDate': isoDate(old)},
      ],
    );
  });

  testWidgets(
    'saved priority and upcoming filters match the displayed instances',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final today = dateOnly(DateTime.now());
      final series = repo.createTask(
        TaskDraft(
          title: '低优先级系列',
          dueDate: today,
          priority: TaskPriority.low,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: today,
        ),
      );
      repo.setOccurrenceOverride(series.id, isoDate(today), {
        'title': '本次高优先级',
        'priority': 'high',
      });
      final high = repo.saveSavedFilter(
        name: '高优先级例外',
        criteria: const TaskFilterCriteria(
          dateScope: TaskFilterDateScope.today,
          priority: 'high',
        ),
      );
      final future = repo.saveSavedFilter(
        name: '下七日',
        criteria: const TaskFilterCriteria(
          dateScope: TaskFilterDateScope.next7Days,
        ),
      );
      repo.createTask(
        TaskDraft(
          title: '今天开始的跨日事项',
          dueDate: today,
          endDate: addCalendarDays(today, 2),
        ),
      );
      repo.createTask(
        TaskDraft(title: '明天的安排', dueDate: addCalendarDays(today, 1)),
      );
      repo.createTask(
        TaskDraft(title: '窗口末日', dueDate: addCalendarDays(today, 6)),
      );
      repo.createTask(
        TaskDraft(title: '窗口外第八天', dueDate: addCalendarDays(today, 7)),
      );
      await _pumpApp(tester, db);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(QinghuiApp)),
      );
      final nav = container.read(taskLocationProvider.notifier);
      nav.select(TaskLocation.filter(high.id));
      await tester.pumpAndSettle();
      expect(find.text('本次高优先级'), findsOneWidget);
      await tester.tap(find.byTooltip('打开清单导航'));
      await tester.pumpAndSettle();
      final row = find
          .ancestor(of: find.text('未来 7 天'), matching: find.byType(InkWell))
          .first;
      expect(
        find.descendant(of: row, matching: find.text('4')),
        findsOneWidget,
      );
      await tester.tap(find.text('未来 7 天'));
      await tester.pumpAndSettle();
      void checkWindow() {
        expect(find.text('本次高优先级'), findsOneWidget);
        expect(find.text('今天开始的跨日事项'), findsOneWidget);
        expect(find.text('明天的安排'), findsOneWidget);
        expect(find.text('窗口末日'), findsOneWidget);
        expect(find.text('窗口外第八天'), findsNothing);
      }

      checkWindow();
      final groups = tester.widgetList<TaskGroupSection>(
        find.byType(TaskGroupSection),
      );
      expect(groups.map((g) => g.title).take(2), ['今天', '明天']);
      expect(
        groups.first.tasks.map((t) => t.title),
        unorderedEquals(['本次高优先级', '今天开始的跨日事项']),
      );
      nav.select(TaskLocation.filter(future.id));
      await tester.pumpAndSettle();
      checkWindow();
    },
  );

  testWidgets('未来 7 天的关联日程包含今天和第七天，排除第八天', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final store = TransferStore(db);
    final today = dateOnly(DateTime.now());
    final events = [0, 6, 7].map((offset) {
      final day = isoDate(addCalendarDays(today, offset)).replaceAll('-', '');
      return 'BEGIN:VEVENT\nUID:event$offset\nSUMMARY:日程$offset\n'
          'DTSTART;VALUE=DATE:$day\nEND:VEVENT';
    });
    final file = IcsCodec.parse(
      'BEGIN:VCALENDAR\nVERSION:2.0\n${events.join('\n')}\nEND:VCALENDAR',
    );
    store.addFile(file, '课表', 'a1234567890123');
    store.changeFile(store.files.single, visibility: 'tasks');
    await _pumpApp(tester, db);
    expect(find.text('日程0'), findsOneWidget);
    expect(find.text('日程6'), findsNothing);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未来 7 天'));
    await tester.pumpAndSettle();
    expect(find.text('日程0'), findsOneWidget);
    expect(find.text('日程6'), findsOneWidget);
    expect(find.text('日程7'), findsNothing);
    expect(find.text('未来没有待办'), findsNothing);
  });

  testWidgets(
    'task list opens instance actions and the series editor can restore a skipped date',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final series = repository.createTask(
        TaskDraft(
          title: '每日站会',
          dueDate: today,
          dueTimeMinutes: 9 * 60,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: today,
        ),
      );

      await _pumpApp(tester, database);
      await tester.tap(find.text('每日站会'));
      await tester.pumpAndSettle();

      expect(find.text('编辑重复任务'), findsOneWidget);
      expect(find.text('只修改本次'), findsOneWidget);
      expect(find.text('修改整个系列'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('每日站会'));
      await tester.pumpAndSettle();
      expect(find.text('删除重复系列'), findsOneWidget);
      await tester.tap(find.text('跳过本次'));
      await tester.pumpAndSettle();

      final skipped = repository.findById(series.id)!;
      final instances =
          skipped.repeatConfig['instances'] as Map<String, dynamic>;
      expect((instances[isoDate(today)] as Map)['deleted'], isTrue);

      await tester.tap(find.byTooltip('打开清单导航'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('所有任务'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('每日站会'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('更多设置'));
      await tester.pumpAndSettle();
      expect(find.text('删除重复系列'), findsOneWidget);
      expect(find.text('跳过本次'), findsNothing);
      await tester.tap(find.text('重复例外'));
      await tester.pumpAndSettle();
      expect(find.text('已跳过 ${isoDate(today)}'), findsOneWidget);
      await tester.tap(find.text('恢复本次'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '完成'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('task-editor-save')));
      await tester.pumpAndSettle();

      expect(find.text('已跳过 ${isoDate(today)}'), findsNothing);
      final restored = repository.findById(series.id)!;
      expect(
        (restored.repeatConfig['instances'] as Map?)?.isEmpty ?? true,
        isTrue,
      );
    },
  );

  testWidgets(
    'calendar occurrence editor can clear an instance time to all-day',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final series = repository.createTask(
        TaskDraft(
          title: '晨间计划',
          dueDate: today,
          dueTimeMinutes: 9 * 60,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: today,
        ),
      );

      await _pumpApp(tester, database);
      await tester.tap(find.text('日历'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('日历视图与更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('视图与显示'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-action-day')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('晨间计划'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('只修改本次'));
      await tester.pumpAndSettle();

      expect(find.text('修改本次实例'), findsOneWidget);
      final allDayChip = find.widgetWithText(ChoiceChip, '全天');
      expect(allDayChip, findsOneWidget);
      await tester.tap(allDayChip);
      await tester.pump();
      await tester.tap(find.text('保存本次修改'));
      await tester.pumpAndSettle();

      final stored = repository.findById(series.id)!;
      final instance =
          (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
      expect(instance['time'], '');
      final projected = RecurrenceProjector.projectRange(
        [stored],
        start: today,
        end: today,
      ).single;
      expect(projected.dueTimeMinutes, isNull);
    },
  );
  testWidgets('repeat occurrence row exposes the skip menu at row end', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final series = repository.createTask(
      TaskDraft(
        title: '行尾菜单任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: today,
      ),
    );
    await _pumpApp(tester, database);
    expect(find.byTooltip('重复任务操作'), findsOneWidget);
    await tester.tap(find.byTooltip('重复任务操作'));
    await tester.pumpAndSettle();
    expect(find.text('跳过本次'), findsOneWidget);
    await tester.tap(find.text('跳过本次'));
    await tester.pumpAndSettle();
    final stored = repository.findById(series.id)!;
    final instances = stored.repeatConfig['instances'] as Map;
    expect((instances[isoDate(today)] as Map)['deleted'], isTrue);
  });

  testWidgets('skip undo keeps a rescheduled instance date', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final tomorrow = addCalendarDays(today, 1);
    final series = repository.createTask(
      TaskDraft(
        title: '改期跳过任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 2),
      ),
    );
    final rescheduled = repository.rescheduleTasksWithUndo([
      (id: series.id, occurrenceDate: isoDate(today)),
    ], tomorrow);
    expect(rescheduled.changed, 1);

    await _pumpApp(tester, database);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(taskLocationProvider.notifier)
        .select(const TaskLocation.upcoming());
    await tester.pumpAndSettle();

    final row = find.byKey(ValueKey('task-row-${series.id}-${isoDate(today)}'));
    expect(row, findsOneWidget);
    final menu = find.descendant(of: row, matching: find.byTooltip('重复任务操作'));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('跳过本次'));
    await tester.pumpAndSettle();
    var stored = repository.findById(series.id)!;
    var instance =
        (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
    expect(instance['deleted'], isTrue);
    expect(instance['date'], isoDate(tomorrow));
    expect(find.text('撤销'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    stored = repository.findById(series.id)!;
    instance = (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
    expect(instance['deleted'], isNull);
    expect(instance['date'], isoDate(tomorrow));
    final projected = RecurrenceProjector.occurrenceAt(stored, today);
    expect(projected, isNotNull);
    expect(projected!.dueDate, tomorrow);
  });

  testWidgets('restoring a skipped rescheduled instance keeps its date', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final tomorrow = addCalendarDays(today, 1);
    final series = repository.createTask(
      TaskDraft(
        title: '已改期跳过',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 2),
      ),
    );
    repository.rescheduleTasksWithUndo([
      (id: series.id, occurrenceDate: isoDate(today)),
    ], tomorrow);
    repository.setOccurrenceOverride(series.id, isoDate(today), {
      'deleted': true,
    });

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('所有任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已改期跳过'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('更多设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重复例外'));
    await tester.pumpAndSettle();
    expect(find.text('已跳过 ${isoDate(today)}'), findsOneWidget);
    await tester.tap(find.text('恢复本次'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();

    final stored = repository.findById(series.id)!;
    final instance =
        (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
    expect(instance['deleted'], isNull);
    expect(instance['date'], isoDate(tomorrow));
    expect(RecurrenceProjector.occurrenceAt(stored, today)?.dueDate, tomorrow);
  });

  testWidgets('取消重复例外面板不修改任务', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final series = repository.createTask(
      TaskDraft(
        title: '取消例外任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 2),
      ),
    );
    await _pumpApp(tester, database);
    await _openSeriesEditorFromAllTasks(tester, '取消例外任务');
    await tester.tap(find.text('重复例外'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('排除日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('排除 ${isoDate(today)}'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(
      repository.findById(series.id)!.repeatConfig['excludeDates'],
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-editor-save')), findsNothing);
  });

  testWidgets('重复例外完成后放弃任务编辑不写入', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final series = repository.createTask(
      TaskDraft(
        title: '放弃例外任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 2),
      ),
    );
    await _pumpApp(tester, database);
    await _openSeriesEditorFromAllTasks(tester, '放弃例外任务');
    await tester.tap(find.text('重复例外'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('排除日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();
    expect(
      repository.findById(series.id)!.repeatConfig['excludeDates'],
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-editor-save')), findsNothing);
    expect(
      repository.findById(series.id)!.repeatConfig['excludeDates'],
      isNull,
    );
  });

  testWidgets('排除日期可添加、删除并随任务保存', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final series = repository.createTask(
      TaskDraft(
        title: '排除日期任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 2),
      ),
    );
    await _pumpApp(tester, database);
    await _openSeriesEditorFromAllTasks(tester, '排除日期任务');
    await tester.tap(find.text('重复例外'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('排除日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    final chip = find.widgetWithText(InputChip, '排除 ${isoDate(today)}');
    expect(chip, findsOneWidget);
    await tester.tap(
      find.descendant(of: chip, matching: find.byIcon(Icons.clear)),
    );
    await tester.pumpAndSettle();
    expect(chip, findsNothing);
    await tester.tap(find.text('排除日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(chip, findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();
    expect(
      repository.findById(series.id)!.repeatConfig['excludeDates'],
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();

    final saved = repository.findById(series.id)!;
    expect(saved.repeatConfig['excludeDates'], [isoDate(today)]);
    expect(RecurrenceProjector.occurrenceAt(saved, today), isNull);
  });

  testWidgets('恢复本次后取消重复面板不改任务', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final series = repository.createTask(
      TaskDraft(
        title: '恢复取消任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 2),
      ),
    );
    repository.setOccurrenceOverride(series.id, isoDate(today), {
      'deleted': true,
    });
    await _pumpApp(tester, database);
    await _openSeriesEditorFromAllTasks(tester, '恢复取消任务');
    await tester.tap(find.text('重复例外'));
    await tester.pumpAndSettle();
    expect(find.text('已跳过 ${isoDate(today)}'), findsOneWidget);
    await tester.tap(find.text('恢复本次'));
    await tester.pumpAndSettle();
    expect(find.text('已跳过 ${isoDate(today)}'), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    final stored = repository.findById(series.id)!;
    final instance =
        (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
    expect(instance['deleted'], isTrue);
  });

  testWidgets('清除调整后放弃任务编辑不改任务', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final tomorrow = addCalendarDays(today, 1);
    final series = repository.createTask(
      TaskDraft(
        title: '清除调整任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 2),
      ),
    );
    repository.setOccurrenceOverride(series.id, isoDate(today), {
      'date': isoDate(tomorrow),
    });
    await _pumpApp(tester, database);
    await _openSeriesEditorFromAllTasks(tester, '清除调整任务');
    await tester.tap(find.text('重复例外'));
    await tester.pumpAndSettle();
    expect(find.text('已调整 ${isoDate(today)}'), findsOneWidget);
    await tester.tap(find.text('清除调整'));
    await tester.pumpAndSettle();
    expect(find.text('已调整 ${isoDate(today)}'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, '完成'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    final stored = repository.findById(series.id)!;
    final instance =
        (stored.repeatConfig['instances'] as Map)[isoDate(today)] as Map;
    expect(instance['date'], isoDate(tomorrow));
  });
}
