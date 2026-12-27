import 'package:flutter/semantics.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/manual_sort.dart';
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
  testWidgets('更多菜单仅在可见分组之间显示分隔线', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final project = TaskRepository(db).createProject(name: '毕业设计');
    await _pumpApp(tester, db);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    for (final location in [
      TaskLocation.project(project.id),
      const TaskLocation.upcoming(),
      const TaskLocation.today(),
    ]) {
      container.read(taskLocationProvider.notifier).select(location);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      final trigger = find.byType(PopupMenuButton<VoidCallback>).first;
      final menu = tester.widget<PopupMenuButton<VoidCallback>>(trigger);
      expect(
        menu.popUpAnimationStyle?.duration,
        const Duration(milliseconds: 140),
      );
      final items = menu.itemBuilder(tester.element(trigger));
      expect(items.first, isA<PopupMenuItem<VoidCallback>>());
      expect(items.last, isA<PopupMenuItem<VoidCallback>>());
      expect(
        items.whereType<PopupMenuDivider>(),
        hasLength(location.view == TaskView.upcoming ? 1 : 2),
      );
      await tester.tapAt(const Offset(10, 900));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('普通待办和已分列任务均可选移到列，选中项准确', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final project = repository.createProject(name: '项目清单');
    repository.createTask(
      TaskDraft(title: '普通待办', dueDate: today, projectId: project.id),
    );
    repository.createTask(
      TaskDraft(
        title: '看板待办',
        dueDate: today,
        projectId: project.id,
        kanbanColumnId: 'doing',
      ),
    );
    await _pumpApp(tester, database);

    Future<void> openProperties(String title) async {
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('更多设置'));
      await tester.pumpAndSettle();
      expect(find.text('更多属性'), findsNothing);
      await tester.tap(find.text('移到列'));
      await tester.pumpAndSettle();
    }

    await openProperties('普通待办');
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, '待办')).selected,
      isTrue,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await openProperties('看板待办');
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, '进行中')).selected,
      isTrue,
    );
  });

  testWidgets('completion undo remains specific to a repeating date', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final tomorrow = addCalendarDays(dateOnly(DateTime.now()), 1);
    final nextDay = addCalendarDays(tomorrow, 1);
    final series = repository.createTask(
      TaskDraft(
        title: '每日复习',
        dueDate: tomorrow,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: nextDay,
      ),
    );
    await _pumpApp(tester, database);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(taskLocationProvider.notifier)
        .select(const TaskLocation.upcoming());
    await tester.pumpAndSettle();

    Finder checkbox(DateTime date) => find.descendant(
      of: find.byKey(ValueKey('task-row-${series.id}-${isoDate(date)}')),
      matching: find.byKey(const ValueKey('task-checkbox-false')),
    );
    await tester.tap(checkbox(tomorrow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    await tester.pumpAndSettle();
    expect(find.text('撤销'), findsOneWidget);

    await tester.tap(checkbox(nextDay));
    await tester.pump();
    expect(repository.findById(series.id)!.completedOccurrences, {
      isoDate(tomorrow),
      isoDate(nextDay),
    });
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(repository.findById(series.id)!.completedOccurrences, {
      isoDate(nextDay),
    });
    await tester.pumpWidget(const SizedBox.shrink());
  });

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
    final row = find
        .ancestor(of: find.text('批次甲'), matching: find.byType(InkWell))
        .first;
    final ink = tester.widget<InkWell>(row);
    final palette = QhPalette.of(tester.element(row));
    expect(ink.splashFactory, NoSplash.splashFactory);
    expect(ink.highlightColor, palette.primarySoft);
    final checkbox = tester.widget<InkResponse>(
      find.descendant(of: row, matching: find.byType(InkResponse)).first,
    );
    expect(checkbox.splashFactory, NoSplash.splashFactory);
    expect(checkbox.highlightColor, palette.primarySoft);
    final touch = await tester.startGesture(tester.getCenter(find.text('批次甲')));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('已选 0 项'), findsOneWidget);
    await touch.cancel();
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

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(
      repository.listActive().every((task) => task.projectId == 'inbox'),
      isTrue,
    );
    expect(find.text('已撤销本次操作'), findsOneWidget);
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
    expect(find.text('全部清单'), findsNothing);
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
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('打开清单导航'), findsOneWidget);
    expect(find.text('矩阵'), findsOneWidget);
  });

  testWidgets('new task from a list inherits that list', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '工作');

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    final projectRow = find.byKey(ValueKey('drawer-project-${project.id}'));
    expect(
      find.descendant(of: projectRow, matching: find.text('工作')),
      findsOneWidget,
    );
    await tester.tap(projectRow);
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
    final first = repository.createTask(const TaskDraft(title: '普通甲'));
    final second = repository.createTask(const TaskDraft(title: '普通乙'));
    repository.reorderTasks([first.id, second.id]);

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
    expect(handles, findsNWidgets(2));
    await tester.drag(handles.last, const Offset(0, -260));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final ordered = tasksInManualOrder(repository.listActive());
    expect(ordered.first.pinned, isTrue);
    expect(ordered.where((task) => !task.pinned), hasLength(2));
  });

  testWidgets('manual sorting exposes only same-group accessible moves', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(const TaskDraft(title: '置顶项', pinned: true));
    final first = repository.createTask(const TaskDraft(title: '普通甲'));
    final second = repository.createTask(const TaskDraft(title: '普通乙'));
    repository.reorderTasks([first.id, second.id]);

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

    List<Map<CustomSemanticsAction, VoidCallback>> moveHandles() {
      return [
        for (final element in find.byType(Semantics).evaluate())
          if ((element.widget as Semantics).properties.label == '拖动排序' &&
              (element.widget as Semantics).properties.customSemanticsActions !=
                  null)
            (element.widget as Semantics).properties.customSemanticsActions!,
      ];
    }

    var actions = moveHandles();
    expect(actions, hasLength(2));
    expect(actions[0].keys.map((action) => action.label), ['下移']);
    expect(actions[1].keys.map((action) => action.label), ['上移']);

    actions[0].values.single();
    await tester.pumpAndSettle();
    expect(
      tasksInManualOrder(repository.listActive()).map((task) => task.title),
      ['置顶项', '普通乙', '普通甲'],
    );

    actions = moveHandles();
    expect(actions[0].keys.map((action) => action.label), ['下移']);
    expect(actions[1].keys.map((action) => action.label), ['上移']);
    actions[1].values.single();
    await tester.pumpAndSettle();
    expect(
      tasksInManualOrder(repository.listActive()).map((task) => task.title),
      ['置顶项', '普通甲', '普通乙'],
    );
    expect(find.text('已调整顺序'), findsOneWidget);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(
      tasksInManualOrder(repository.listActive()).map((task) => task.title),
      ['置顶项', '普通乙', '普通甲'],
    );
  });

  testWidgets('manual sorting exposes completed group accessible moves', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final openFirst = repository.createTask(
      const TaskDraft(title: '未完成甲'),
      id: 'done-test-open-a',
    );
    final openSecond = repository.createTask(
      const TaskDraft(title: '未完成乙'),
      id: 'done-test-open-b',
    );
    final doneFirst = repository.createTask(
      const TaskDraft(title: '已完成甲'),
      id: 'done-test-done-a',
    );
    final doneSecond = repository.createTask(
      const TaskDraft(title: '已完成乙'),
      id: 'done-test-done-b',
    );
    repository.saveTask(openFirst.copyWith(sortOrder: 1024));
    repository.saveTask(openSecond.copyWith(sortOrder: 2048));
    repository.setCompleted(doneFirst.id, true);
    repository.setCompleted(doneSecond.id, true);
    repository.saveTask(
      repository.findById(doneFirst.id)!.copyWith(sortOrder: 1024),
    );
    repository.saveTask(
      repository.findById(doneSecond.id)!.copyWith(sortOrder: 2048),
    );

    await _pumpApp(
      tester,
      database,
      initialValues: const {'tasks.completed_mode': 'show'},
    );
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

    List<Map<CustomSemanticsAction, VoidCallback>> moveHandles() {
      return [
        for (final element in find.byType(Semantics).evaluate())
          if ((element.widget as Semantics).properties.label == '拖动排序' &&
              (element.widget as Semantics).properties.customSemanticsActions !=
                  null)
            (element.widget as Semantics).properties.customSemanticsActions!,
      ];
    }

    final actions = moveHandles();
    expect(actions, hasLength(4));
    expect(actions[2].keys.map((action) => action.label), ['下移']);
    expect(actions[3].keys.map((action) => action.label), ['上移']);
    actions[2].values.single();
    await tester.pumpAndSettle();

    final ordered = tasksInManualOrder(repository.listActive());
    expect(
      ordered
          .where((task) => task.completed)
          .map((task) => task.title)
          .toList(),
      ['已完成乙', '已完成甲'],
    );
    expect(
      ordered
          .where((task) => !task.completed)
          .map((task) => task.title)
          .toList(),
      ['未完成甲', '未完成乙'],
    );
  });

  testWidgets('batch reschedule offers guarded undo', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final first = repository.createTask(const TaskDraft(title: '改期甲'));
    final second = repository.createTask(const TaskDraft(title: '改期乙'));

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收集箱'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('多选任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('改期甲'));
    await tester.tap(find.text('改期乙'));
    await tester.pump();
    await tester.tap(find.text('改期'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(find.text('已改期 2 项任务'), findsOneWidget);
    expect(repository.findById(first.id)!.dueDate, today);
    expect(repository.findById(second.id)!.dueDate, today);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(repository.findById(first.id)!.dueDate, isNull);
    expect(repository.findById(second.id)!.dueDate, isNull);
    expect(find.text('已撤销本次操作'), findsOneWidget);
  });

  testWidgets('changing sort mode offers undo', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    repository.createTask(TaskDraft(title: '乙任务', dueDate: today));
    repository.createTask(
      TaskDraft(title: '甲任务', dueDate: addCalendarDays(today, 1)),
    );

    await _pumpApp(tester, database);
    final preferences = await SharedPreferences.getInstance();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收集箱'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('乙任务')).dy,
      lessThan(tester.getTopLeft(find.text('甲任务')).dy),
    );
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('排序方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标题'));
    await tester.pumpAndSettle();
    expect(preferences.getString('tasks.sort_mode'), 'title');
    expect(find.text('已切换为标题'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('甲任务')).dy,
      lessThan(tester.getTopLeft(find.text('乙任务')).dy),
    );

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(preferences.getString('tasks.sort_mode'), 'date');
    expect(find.text('已撤销本次操作'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('乙任务')).dy,
      lessThan(tester.getTopLeft(find.text('甲任务')).dy),
    );
  });

  testWidgets('all tasks and category views hide archived lists', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final active = repository.createProject(name: '活跃清单');
    final archived = repository.createProject(name: '归档清单');
    repository.createTask(
      TaskDraft(title: '活跃任务', projectId: active.id, categoryId: 'life'),
    );
    repository.createTask(
      TaskDraft(title: '归档任务', projectId: archived.id, categoryId: 'life'),
    );
    repository.updateProject(id: archived.id, archived: true);

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('所有任务')),
    );
    await tester.pumpAndSettle();
    expect(find.text('活跃任务'), findsOneWidget);
    expect(find.text('归档任务'), findsNothing);

    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('生活')),
    );
    await tester.pumpAndSettle();
    expect(find.text('活跃任务'), findsOneWidget);
    expect(find.text('归档任务'), findsNothing);
  });

  testWidgets('drawer upcoming badge counts expanded repeat instances', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    repository.createTask(
      TaskDraft(
        title: '跨日重复',
        dueDate: today,
        endDate: addCalendarDays(today, 1),
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: addCalendarDays(today, 10),
      ),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    final upcomingRow = find
        .ancestor(of: find.text('未来 7 天'), matching: find.byType(InkWell))
        .first;
    expect(
      find.descendant(of: upcomingRow, matching: find.text('7')),
      findsOneWidget,
    );
    await tester.tap(find.text('未来 7 天'));
    await tester.pumpAndSettle();
    expect(find.text('跨日重复'), findsNWidgets(7));
  });

  testWidgets('inbox filtering lives in overflow and marks active criteria', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(const TaskDraft(title: '待筛选'));

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收集箱'));
    await tester.pumpAndSettle();
    expect(find.text('筛选 · 全部任务'), findsNothing);
    expect(find.byKey(const ValueKey('inbox-filter-chip')), findsNothing);
    final badge = find.byKey(const ValueKey('task-filter-active'));
    expect(badge, findsNothing);
    Future<void> openFilter() async {
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('筛选'));
      await tester.pumpAndSettle();
      expect(find.text('显示已完成'), findsOneWidget);
    }

    await openFilter();
    await tester.tap(find.widgetWithText(ChoiceChip, '今天'));
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(badge, findsOneWidget);
    await openFilter();
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(badge, findsNothing);
  });

  testWidgets('batch move undo reports failure when source list is archived', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final source = repository.createProject(name: '来源清单');
    final target = repository.createProject(name: '目标清单');
    final task = repository.createTask(
      TaskDraft(title: '归档撤销', projectId: source.id, dueDate: today),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('多选任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('归档撤销'));
    await tester.pump();
    await tester.tap(find.text('移动清单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('目标清单'));
    await tester.pumpAndSettle();
    expect(repository.findById(task.id)!.projectId, target.id);

    repository.updateProject(id: source.id, archived: true);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('撤销失败，请重试'), findsOneWidget);
    expect(repository.findById(task.id)!.projectId, target.id);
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
    expect(stored.kanbanColumnId, 'doing');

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

  testWidgets('moving overdue tasks does not reschedule spanning tasks', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final overdue = repository.createTask(
      TaskDraft(
        title: '昨天过期',
        dueDate: addCalendarDays(today, -1),
        endDate: addCalendarDays(today, -1),
      ),
    );
    final spanning = repository.createTask(
      TaskDraft(
        title: '跨日任务',
        dueDate: addCalendarDays(today, -2),
        endDate: addCalendarDays(today, 1),
      ),
    );

    await _pumpApp(tester, database);
    expect(find.text('跨日任务'), findsOneWidget);
    await tester.tap(find.text('顺延'));
    await tester.pumpAndSettle();

    expect(isoDate(repository.findById(overdue.id)!.dueDate!), isoDate(today));
    final unchanged = repository.findById(spanning.id)!;
    expect(isoDate(unchanged.dueDate!), isoDate(addCalendarDays(today, -2)));
    expect(isoDate(unchanged.endDate!), isoDate(addCalendarDays(today, 1)));
  });

  testWidgets('editor save merges with changes made through another entry', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final task = repository.createTask(
      TaskDraft(title: '原标题', note: '旧备注', dueDate: today),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.text('原标题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('旧备注').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-editor-note')),
      '新备注',
    );
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    final latest = repository.findById(task.id)!;
    container
        .read(taskControllerProvider.notifier)
        .saveTask(latest.copyWith(title: '别处标题', updatedAt: DateTime.now()));
    container.read(taskControllerProvider.notifier).setCompleted(task.id, true);
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();
    final saved = repository.findById(task.id)!;
    expect(saved.title, '别处标题');
    expect(saved.note, '新备注');
    expect(saved.completed, isTrue);
  });

  testWidgets('editor keeps its draft when the task was removed elsewhere', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final task = repository.createTask(
      TaskDraft(title: '将被移除', note: '原备注', dueDate: today),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.text('将被移除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('原备注').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-editor-note')),
      '尚未保存的备注',
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container.read(taskControllerProvider.notifier).moveToTrash(task.id);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-editor-save')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();
    expect(find.text('任务已移除，当前修改尚未保存'), findsOneWidget);
    expect(repository.listActive(), isEmpty);
    expect(repository.listTrash(), hasLength(1));
  });

  testWidgets('editor keeps untouched yearly rules', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(
      TaskDraft(
        title: '年度任务',
        note: '原有备注',
        dueDate: DateTime(2026, 2, 5),
        repeatKind: TaskRepeatKind.yearly,
        repeatConfig: const {
          'enabled': true,
          'type': 'yearly',
          'interval': 1,
          'months': [2, 8],
          'monthDays': [5, 20],
        },
      ),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('收集箱')).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('年度任务'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('原有备注'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-editor-title')),
      '年度任务改名',
    );
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();

    final saved = repository.findById(task.id)!;
    expect(saved.title, '年度任务改名');
    expect(saved.repeatConfig['months'], [2, 8]);
    expect(saved.repeatConfig['monthDays'], [5, 20]);
  });

  testWidgets('saving an unchanged editor does not create a new version', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(
      TaskDraft(
        title: '未改动任务',
        note: '未改动备注',
        dueDate: dateOnly(DateTime.now()),
      ),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.text('未改动任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未改动备注').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();

    final saved = repository.findById(task.id)!;
    expect(saved.version, task.version);
    expect(repository.pendingMutations(), hasLength(1));
  });

  testWidgets('main tab and task location restore after restart', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    TaskRepository(database).createTask(const TaskDraft(title: '过的去'));
    await _pumpApp(tester, database);
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container.read(mainTabProvider.notifier).select(MainTab.calendar);
    container
        .read(taskLocationProvider.notifier)
        .select(const TaskLocation.upcoming());
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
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
    final reopened = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(reopened.read(mainTabProvider), MainTab.calendar);
    expect(reopened.read(taskLocationProvider).view, TaskView.upcoming);
  });
}
