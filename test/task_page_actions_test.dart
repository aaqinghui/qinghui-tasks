import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Map<String, Object> initialValues = const {},
}) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(initialValues);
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

void main() {
  testWidgets('quick action deletion requires confirmation', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    repository.createTask(TaskDraft(title: '删除前确认', dueDate: today));

    await _pumpApp(tester, database);
    await tester.longPress(find.text('删除前确认'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除任务'));
    await tester.pumpAndSettle();

    expect(find.text('删除任务？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(repository.listActive(), hasLength(1));

    await tester.longPress(find.text('删除前确认'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();

    expect(repository.listActive(), isEmpty);
    expect(repository.listTrash(), hasLength(1));
  });

  testWidgets('multi-select moves tasks to another list', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final project = repository.createProject(name: '工作');
    repository.createTask(TaskDraft(title: '批次甲', dueDate: today));
    repository.createTask(TaskDraft(title: '批次乙', dueDate: today));

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('多选任务'));
    await tester.pumpAndSettle();

    expect(find.text('已选 0 项'), findsOneWidget);
    await tester.tap(find.text('批次甲'));
    await tester.tap(find.text('批次乙'));
    await tester.pump();
    expect(find.text('已选 2 项'), findsOneWidget);
    expect(find.text('改期'), findsOneWidget);
    expect(find.text('移动清单'), findsOneWidget);

    await tester.tap(find.text('移动清单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('工作'));
    await tester.pumpAndSettle();

    expect(find.textContaining('已移动 2 项任务'), findsOneWidget);
    expect(find.text('已选 2 项'), findsNothing);
    expect(
      repository.listActive().every((task) => task.projectId == project.id),
      isTrue,
    );
  });

  testWidgets('global search returns lists and opens the selected list', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    repository.createProject(name: '阅读计划');
    repository.createTask(TaskDraft(title: '无关任务', dueDate: today));

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('搜索任务'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-search-input')),
      '阅读',
    );
    await tester.tap(find.text('全部清单'));
    await tester.pumpAndSettle();

    expect(find.text('清单'), findsOneWidget);
    expect(find.text('阅读计划'), findsOneWidget);
    await tester.tap(find.text('阅读计划'));
    await tester.pumpAndSettle();
    expect(find.text('阅读计划'), findsOneWidget);
    expect(find.byTooltip('打开清单导航'), findsOneWidget);
  });

  testWidgets('hidden settings tab stays reachable from the drawer', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'shell.main_tabs': ['tasks', 'matrix', 'calendar', 'assistant'],
      },
    );

    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();

    expect(find.text('设置'), findsOneWidget);
    expect(find.byTooltip('返回'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('矩阵'), findsNothing);
  });

  testWidgets('new task from a list inherits that list', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '工作');

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('工作')).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('添加任务'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-editor-title')),
      '清单内新任务',
    );
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();

    final created = repository.listActive().single;
    expect(created.title, '清单内新任务');
    expect(created.projectId, project.id);
  });

  testWidgets('manual sorting with pinned tasks stays inside its group', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(const TaskDraft(title: '置顶项', pinned: true));
    repository.createTask(const TaskDraft(title: '普通甲'));
    repository.createTask(const TaskDraft(title: '普通乙'));

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收集箱'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('排序方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('手动排序'));
    await tester.pumpAndSettle();

    final handles = find.bySemanticsLabel('拖动排序');
    expect(handles, findsNWidgets(3));
    await tester.drag(handles.last, const Offset(0, -260));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final tasks = repository.listActive();
    expect(tasks.where((task) => task.pinned), hasLength(1));
    expect(tasks.where((task) => !task.pinned), hasLength(2));
  });

  testWidgets('matrix keeps a repeat whose next instance is months away', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    repository.createTask(
      TaskDraft(
        title: '远期年度任务',
        dueDate: addCalendarDays(today, 120),
        repeatKind: TaskRepeatKind.yearly,
        repeatUntil: addCalendarDays(today, 800),
      ),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();

    expect(find.text('远期年度任务'), findsOneWidget);
  });

  test(
    'task controller reschedules ordinary and projected occurrence tasks',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final container = ProviderContainer(
        overrides: [qhDatabaseProvider.overrideWithValue(database)],
      );
      addTearDown(container.dispose);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final target = addCalendarDays(today, 2);
      final ordinary = repository.createTask(
        TaskDraft(title: '普通任务', dueDate: today),
      );
      final series = repository.createTask(
        TaskDraft(
          title: '循环任务',
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: addCalendarDays(today, 3),
        ),
      );
      final occurrence = RecurrenceProjector.projectRange(
        [series],
        start: today,
        end: today,
      ).single;

      final changed = container
          .read(taskControllerProvider.notifier)
          .rescheduleTasks([ordinary, occurrence], target);

      expect(changed, 2);
      expect(repository.findById(ordinary.id)!.dueDate, target);
      final stored = repository.findById(series.id)!;
      final instances = stored.repeatConfig['instances'] as Map;
      expect((instances[isoDate(today)] as Map)['date'], isoDate(target));
      expect(stored.dueDate, today);
    },
  );

  test('batch changes read fresh rows and preserve unrelated fields', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final container = ProviderContainer(
      overrides: [qhDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final project = repository.createProject(name: '工作');
    final original = repository.createTask(
      TaskDraft(
        title: '旧标题',
        dueDate: today,
        endDate: addCalendarDays(today, 2),
        labels: const ['旧标签'],
        kanbanColumnId: 'doing',
      ),
    );
    repository.saveTask(original.copyWith(title: '同步后的新标题'));

    final controller = container.read(taskControllerProvider.notifier);
    expect(controller.moveTasksToProject([original], project.id), 1);
    var stored = repository.findById(original.id)!;
    expect(stored.title, '同步后的新标题');
    expect(stored.projectId, project.id);
    expect(stored.labels, isEmpty);
    expect(stored.kanbanColumnId, isEmpty);

    final target = addCalendarDays(today, 3);
    expect(controller.rescheduleTasks([original], target), 1);
    stored = repository.findById(original.id)!;
    expect(stored.title, '同步后的新标题');
    expect(stored.dueDate, target);
    expect(stored.endDate, addCalendarDays(target, 2));
  });

  test('new drafts persist their resolved repeat configuration', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final task = repository.createTask(
      TaskDraft(
        title: '按次重复',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatConfig: const {'endType': 'count', 'endCount': 3},
      ),
    );

    expect(task.repeatConfig['endType'], 'count');
    expect(task.repeatConfig['endCount'], 3);
  });
}
