import 'dart:async';
import 'package:qinghui_tasks/application/statistics_controller.dart';
import 'package:qinghui_tasks/domain/services/task_statistics.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/system_timezone.dart';
import 'package:qinghui_tasks/features/tasks/task_editor_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Completer<void>? holdUpdate,
  DateTime? now,
}) async {
  tester.view.physicalSize = const Size(390, 920);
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
        if (now != null) statisticsClockProvider.overrideWithValue(() => now),
        if (holdUpdate != null)
          statisticsProvider.overrideWith((ref, q) async {
            final store = ref.watch(taskControllerProvider);
            if (store.tasks.single.dueDate != null) await holdUpdate.future;
            return TaskStatistics.build(
              store.tasks,
              period: StatisticsPeriod.at(q.anchor),
              now: DateTime.now(),
            );
          }),
      ],
      child: const QinghuiApp(),
    ),
  );
  await tester.pumpAndSettle();
  appRouter.go('/');
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target.first);
  await t.pumpAndSettle();
  await t.tap(target.first);
  await t.pumpAndSettle();
}

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
  });
  tearDown(() => db.close());
  for (final reduced in [false, true]) {
    testWidgets('第六批 柱体按压不动数字，明细返回只提示来源柱，切换周期自底生长 reduced=$reduced', (t) async {
      final now = DateTime(2026, 12, 17, 11);
      final first = repo.createTask(TaskDraft(title: '周四核对', dueDate: now));
      repo.createTask(
        TaskDraft(title: '月底核对', dueDate: DateTime(2026, 12, 30)),
      );
      if (reduced) {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      await _pumpApp(t, db, now: now);
      appRouter.push('/statistics');
      await t.pumpAndSettle();
      final bucket = find.byKey(const ValueKey('stat-bucket-scheduled-3'));
      final bar = find.byKey(const ValueKey('stat-bar-scheduled-3'));
      final arrival = find.byKey(const ValueKey('stat-return-scheduled-3'));
      expect(bucket, findsOneWidget);
      await t.ensureVisible(bucket);
      await t.pumpAndSettle();
      final rect = t.getRect(bucket);
      final digit = find.descendant(of: bucket, matching: find.text('1'));
      final digitRect = t.getRect(digit);
      final press = await t.startGesture(rect.center);
      await t.pump(const Duration(milliseconds: 130));
      await t.pump(const Duration(milliseconds: 120));
      final scale = t.widget<Transform>(bar).transform;
      expect(scale.getColumn(0).length, closeTo(reduced ? 1 : .93, .004));
      expect(scale.getColumn(1).length, closeTo(reduced ? 1 : .96, .004));
      expect(t.getRect(digit), digitRect);
      expect(t.getRect(bucket), rect);
      await press.up();
      await t.pumpAndSettle();
      expect(find.text('周四核对'), findsOneWidget);
      expect(find.text('月底核对'), findsNothing);
      await t.tap(find.byType(BackButton).first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(arrival, findsOneWidget);
      expect(
        find.byKey(const ValueKey('stat-return-scheduled-2')),
        findsNothing,
      );
      await t.pump(const Duration(milliseconds: 650));
      await t.pumpAndSettle();
      expect(arrival, findsNothing);
      expect(t.getRect(bucket), rect);
      await t.ensureVisible(find.text('月').first);
      await t.pumpAndSettle();
      await t.tap(find.text('月').first);
      await t.pump();
      final month = find.byKey(const ValueKey('stat-bar-scheduled-2'));
      for (int i = 0; i < 15 && find.text('每周安排').evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 12));
      }
      await t.pump(const Duration(milliseconds: 70));
      final matrix = t.widget<Transform>(month);
      expect(matrix.alignment, Alignment.bottomCenter);
      if (reduced) {
        expect(matrix.transform.getColumn(1).length, 1);
      } else {
        expect(matrix.transform.getColumn(1).length, inExclusiveRange(.35, 1));
      }
      await t.pumpAndSettle();
      expect(t.widget<Transform>(month).transform.getColumn(1).length, 1);
      expect(repo.findById(first.id)!.completed, isFalse);
      appRouter.pop();
      await t.pumpAndSettle();
    });
  }

  testWidgets('第六批 大字横滚明细返回保留原柱位置，未来完成柱不响应', (t) async {
    final now = DateTime(2026, 12, 17, 11);
    final done = repo.createTask(TaskDraft(title: '普通任务', dueDate: now));
    repo.saveTask(
      done.copyWith(status: TaskStatus.completed, completedAt: now),
    );
    repo.createTask(TaskDraft(title: '周日任务', dueDate: DateTime(2026, 12, 20)));
    t.platformDispatcher.textScaleFactorTestValue = 2;
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await _pumpApp(t, db, now: now);
    t.view.physicalSize = const Size(320, 1530);
    appRouter.push('/statistics');
    await t.pumpAndSettle();
    final end = find.byKey(const ValueKey('stat-bucket-scheduled-6'));
    await t.ensureVisible(end);
    await t.pumpAndSettle();
    final before = t.getRect(end);
    expect(before.right, lessThanOrEqualTo(320));
    await t.tap(end);
    await t.pumpAndSettle();
    expect(find.text('周日任务'), findsOneWidget);
    await t.tap(find.byType(BackButton).first);
    await t.pumpAndSettle();
    expect(t.getRect(end), before);
    final chart = find.text('普通任务完成趋势');
    final scroller = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    await t.scrollUntilVisible(chart, 360, scrollable: scroller.last);
    final future = find.byKey(const ValueKey('stat-bucket-finished-6'));
    await t.ensureVisible(future);
    await t.pumpAndSettle();
    expect(
      find.descendant(of: future, matching: find.text('—')),
      findsOneWidget,
    );
    await t.tap(future);
    await t.pumpAndSettle();
    expect(chart, findsOneWidget);
    expect(find.text('完成的普通任务'), findsWidgets);
    expect(t.takeException(), isNull);
    appRouter.pop();
    await t.pumpAndSettle();
  });

  testWidgets('H07 只有习惯也能从统计和每周回顾进入，任务统计仍为空', (t) async {
    final r = repo.habits;
    final id = r.create(
      const HabitDraft(name: '阅读三十分钟', kind: HabitKind.minutes, target: 30),
    );
    r.record(id, r.today, amount: 30);
    await _pumpApp(t, db);
    for (final route in ['/weekly-review', '/statistics']) {
      appRouter.push(route);
      await t.pumpAndSettle();
      expect(find.text('习惯回顾'), findsOneWidget);
      await t.tap(find.text('习惯回顾'));
      await t.pumpAndSettle();
      expect(find.text('阅读三十分钟'), findsOneWidget);
      expect(find.textContaining('30 分钟'), findsWidgets);
      expect(repo.listActive(), isEmpty);
      await t.tap(find.byType(BackButton).first);
      await t.pumpAndSettle();
      appRouter.pop();
      await t.pumpAndSettle();
    }
  });
  testWidgets(
    'resume after Shanghai to UTC reloads the original Monday deadline without restarting',
    (t) async {
      final today = dateOnly(DateTime.now());
      final monday = addCalendarDays(today, 1 - today.weekday);
      final row = repo.createTask(
        TaskDraft(title: '周一截止', deadlineDate: addCalendarDays(monday, -1)),
      );
      await _pumpApp(t, db);
      final previous = systemTimezoneId();
      addTearDown(() => configureSystemTimezone(previous));
      configureSystemTimezone('Asia/Shanghai');
      appRouter.push('/weekly-review');
      await t.pumpAndSettle();
      expect(find.text('周一截止'), findsNothing);
      // Simulate a stale Sunday cache with the Monday civil date still on disk.
      db.raw.execute('UPDATE task_extras SET deadline_date=? WHERE task_id=?', [
        isoDate(monday),
        row.id,
      ]);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      // The bundled IANA data uses the canonical Etc/UTC identifier. Verify
      // the transition itself so a rejected alias cannot simulate a zone change.
      configureSystemTimezone('Etc/UTC');
      expect(systemTimezoneId(), 'Etc/UTC');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('周一截止'), findsOneWidget);
      expect(find.text('待跟进'), findsOneWidget);
    },
  );

  testWidgets('delete confirmation cannot bypass a newly archived project', (
    t,
  ) async {
    final project = repo.createProject(name: '待归档');
    final row = repo.createTask(
      TaskDraft(
        title: '保留这项',
        projectId: project.id,
        dueDate: dateOnly(DateTime.now()),
      ),
    );
    await _pumpApp(t, db);
    appRouter.push('/weekly-review');
    await t.pumpAndSettle();
    await tap(t, find.text('保留这项'));
    await tap(t, find.byTooltip('更多设置'));
    await tap(t, find.text('删除任务'));
    expect(find.text('删除任务？'), findsOneWidget);
    repo.updateProject(id: project.id, archived: true);
    final n = repo.pendingMutations().length;
    await tap(t, find.text('删除').last);
    expect(repo.findById(row.id)!.deleted, isFalse);
    expect(repo.pendingMutations(), hasLength(n));
  });
  testWidgets(
    'weekly review offers occurrence and series editing from one row',
    (t) async {
      final day = dateOnly(DateTime.now());
      repo.createTask(
        TaskDraft(
          title: '每周讲座',
          dueDate: day,
          repeatKind: TaskRepeatKind.weekly,
          repeatUntil: day,
        ),
      );
      await _pumpApp(t, db);
      await tap(t, find.byTooltip('打开清单导航'));
      await tap(
        t,
        find.descendant(of: find.byType(Drawer), matching: find.text('今天')),
      );
      await tap(t, find.byTooltip('更多操作'));
      await tap(t, find.text('每周回顾'));
      await tap(t, find.text('每周讲座'));
      expect(find.text('修改整个系列'), findsOneWidget);
      await tap(t, find.text('只修改本次'));
      expect(find.text('修改本次实例'), findsOneWidget);
      await tap(t, find.byTooltip('关闭'));
      await tap(t, find.text('每周讲座'));
      await tap(t, find.text('修改整个系列'));
      expect(
        t.widget<TaskEditorSheet>(find.byType(TaskEditorSheet)).fromReview,
        isTrue,
      );
    },
  );
  testWidgets('editing only a title preserves the legacy occurrence dueTime', (
    t,
  ) async {
    final day = dateOnly(DateTime.now());
    final row = repo.createTask(
      TaskDraft(
        title: '旧键',
        dueDate: day,
        dueTimeMinutes: 480,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repo.setOccurrenceOverride(row.id, isoDate(day), {'dueTime': '17:25'});
    await _pumpApp(t, db);
    showTaskOccurrenceEditor(
      rootNavigatorKey.currentContext!,
      taskId: row.id,
      occurrenceDate: isoDate(day),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '只改标题');
    await tap(t, find.text('保存本次修改'));
    final config = repo.findById(row.id)!.repeatConfig;
    expect(config['instances'][isoDate(day)]['title'], '只改标题');
    expect(config['instances'][isoDate(day)]['dueTime'], '17:25');
  });
  testWidgets(
    'unknown historical candidate explains the deadline that included it',
    (t) async {
      final now = DateTime(2027, 1, 2, 12);
      final day = DateTime(2026, 12, 26);
      final task = repo.createTask(TaskDraft(title: '待核对', deadlineDate: day));
      db.raw.execute('UPDATE tasks SET created_at=0 WHERE id=?', [task.id]);
      await _pumpApp(t, db, now: now);
      appRouter.push('/weekly-review');
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('上一周'));
      await tap(t, find.text('创建时间未知的跟进项'));
      expect(find.textContaining('截止 2026年12月26日'), findsOneWidget);
    },
  );
  testWidgets(
    'filters are shared, and a moved key is distinguishable in the detail',
    (t) async {
      final day = dateOnly(DateTime.now());
      final monday = addCalendarDays(day, 1 - day.weekday);
      final project = repo.createProject(name: '项目蓝');
      final row = repo.createTask(
        TaskDraft(
          title: '练习',
          projectId: project.id,
          dueDate: monday,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(monday, 1),
        ),
      );
      repo.setOccurrenceOverride(row.id, isoDate(monday), {
        'date': isoDate(addCalendarDays(monday, 1)),
      });
      repo.createTask(TaskDraft(title: '不在选中清单', dueDate: day));
      await _pumpApp(t, db);
      appRouter.push('/statistics');
      await t.pumpAndSettle();
      await tap(t, find.text('全部清单'));
      await tap(t, find.text('项目蓝').last);
      expect(find.text('安排 2 项'), findsOneWidget);
      await tap(t, find.text('每周回顾'));
      expect(find.text('练习'), findsNWidgets(2));
      expect(find.textContaining('原 '), findsOneWidget);
      await tap(t, find.text('总览'));
      expect(find.text('安排 2 项'), findsOneWidget);
      await tap(t, find.byTooltip('清除筛选'));
      expect(find.text('安排 3 项'), findsOneWidget);
    },
  );
  testWidgets(
    'dark 320px and 200 percent text keep the chart and its alternative reachable',
    (t) async {
      final day = dateOnly(DateTime.now());
      repo.createTask(TaskDraft(title: '大字待办', dueDate: day));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
      await _pumpApp(t, db);
      t.view.physicalSize = const Size(320, 1000);
      appRouter.push('/statistics');
      await t.pumpAndSettle();
      expect(find.text('安排 1 项'), findsOneWidget);
      expect(t.takeException(), isNull);
      await tap(t, find.text('安排 1 项'));
      expect(find.text('大字待办'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'open from history, select month, inspect a schedule and return to the drawer',
    (t) async {
      final today = dateOnly(DateTime.now());
      final item = repo.createTask(TaskDraft(title: '图表中的任务', dueDate: today));
      repo.setCompleted(item.id, true);
      await _pumpApp(t, db);
      await tap(t, find.byTooltip('打开清单导航'));
      final entry = find.descendant(
        of: find.byType(Drawer),
        matching: find.text('统计与回顾'),
      );
      expect(entry, findsOneWidget);
      await tap(t, entry);
      expect(find.text('100%'), findsOneWidget);
      await tap(t, find.text('月'));
      expect(find.text('每周安排'), findsOneWidget);
      await tap(t, find.byTooltip('上个月'));
      expect(find.text('本月'), findsOneWidget);
      await tap(t, find.text('本月'));
      await tap(t, find.byKey(const ValueKey('stat-done')));
      expect(find.text('图表中的任务'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('每周安排'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(entry, findsOneWidget);
    },
  );
  testWidgets(
    'undo remains available while replacement statistics are loading',
    (t) async {
      final today = dateOnly(DateTime.now());
      final hold = Completer<void>();
      final row = repo.createTask(
        TaskDraft(title: '计算未完成', deadlineDate: today),
      );
      await _pumpApp(t, db, holdUpdate: hold);
      appRouter.push('/weekly-review');
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('安排日期'));
      await t.tap(find.text('今天').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 400));
      expect(repo.findById(row.id)!.dueDate, today);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await t.tap(find.text('撤销'));
      await t.pump();
      hold.complete();
      await t.pumpAndSettle();
      expect(repo.findById(row.id)!.dueDate, isNull);
      expect(find.text('任务已变化，无法撤销'), findsNothing);
    },
  );
  testWidgets(
    'unknown historical date beyond the following week is not next week',
    (t) async {
      final day = addCalendarDays(dateOnly(DateTime.now()), -7);
      final later = addCalendarDays(day, 21);
      final task = repo.createTask(
        TaskDraft(title: '远期截止', dueDate: day, deadlineDate: later),
      );
      db.raw.execute('UPDATE tasks SET created_at=0 WHERE id=?', [task.id]);
      await _pumpApp(t, db);
      appRouter.push('/weekly-review');
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('上一周'));
      await tap(t, find.text('创建时间未知的跟进项'));
      expect(find.textContaining('本周安排'), findsOneWidget);
      expect(find.textContaining('下周截止'), findsNothing);
    },
  );
  testWidgets('legacy review schedules a deadline only item and undoes it', (
    t,
  ) async {
    final today = dateOnly(DateTime.now());
    final row = repo.createTask(const TaskDraft(title: '仅截止'));
    repo.saveTask(row.copyWith(deadlineDate: today));
    await _pumpApp(t, db);
    appRouter.push('/weekly-review');
    await t.pumpAndSettle();
    expect(find.text('待跟进'), findsOneWidget);
    await tap(t, find.byTooltip('安排日期'));
    await tap(t, find.text('今天'));
    expect(repo.findById(row.id)!.dueDate, today);
    await tap(t, find.text('撤销'));
    expect(repo.findById(row.id)!.dueDate, isNull);
    expect(repo.findById(row.id)!.deadlineDate, today);
  });
  testWidgets(
    'stale occurrence editor cannot complete the replacement ordinary row',
    (t) async {
      final today = dateOnly(DateTime.now());
      final row = repo.createTask(
        TaskDraft(
          title: '旧系列',
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      await _pumpApp(t, db);
      final context = rootNavigatorKey.currentContext!;
      showTaskOccurrenceEditor(
        context,
        taskId: row.id,
        occurrenceDate: isoDate(today),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('本次已完成'));
      repo.saveTask(row.copyWith(repeatKind: TaskRepeatKind.none));
      final writes = repo.pendingMutations().length;
      await tap(t, find.text('保存本次修改'));
      expect(repo.findById(row.id)!.completed, isFalse);
      expect(repo.pendingMutations(), hasLength(writes));
      expect(find.text('修改本次实例'), findsOneWidget);
    },
  );
  testWidgets(
    'task that became archived is still counted but cannot be rescheduled',
    (t) async {
      final project = repo.createProject(name: '档案');
      repo.createTask(
        TaskDraft(
          title: '只读任务',
          dueDate: dateOnly(DateTime.now()),
          projectId: project.id,
        ),
      );
      repo.updateProject(id: project.id, archived: true);
      await _pumpApp(t, db);
      appRouter.push('/weekly-review');
      await t.pumpAndSettle();
      expect(find.text('只读任务'), findsOneWidget);
      expect(find.byTooltip('重新安排'), findsNothing);
    },
  );
}
