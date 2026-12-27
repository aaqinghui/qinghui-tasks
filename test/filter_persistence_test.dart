import 'dart:convert';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/organizer_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Map<String, Object> initialValues = const {},
  SharedPreferences? preferences,
}) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  var store = preferences;
  if (store == null) {
    SharedPreferences.setMockInitialValues(initialValues);
    store = await SharedPreferences.getInstance();
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(store),
        qhDatabaseProvider.overrideWithValue(database),
      ],
      child: const QinghuiApp(),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

Finder _bottomTab(String label) =>
    find.descendant(of: find.byType(QhBottomBar), matching: find.text(label));

Future<void> _openTaskFilter(WidgetTester tester) async {
  await tester.tap(find.byTooltip('更多操作'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('筛选'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('分类仅按清单筛选时显示生效标记、摘要和读屏提示，重置后恢复', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '出行计划');
    repository.createTask(TaskDraft(title: '预订车票', projectId: project.id));
    repository.createTask(const TaskDraft(title: '日常采购'));
    await _pumpApp(
      tester,
      database,
      initialValues: {
        'tasks.location': encodeTaskLocation(
          const TaskLocation.category('life'),
        ),
      },
    );
    final badge = find.byKey(const ValueKey('task-filter-active'));
    expect(badge, findsNothing);
    expect(find.text('日常采购'), findsOneWidget);
    await _openTaskFilter(tester);
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '出行计划'));
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(find.text('日常采购'), findsNothing);
    expect(find.text('预订车票'), findsOneWidget);
    expect(badge, findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('已筛选，出行计划')), findsOneWidget);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(PopupMenuItem<VoidCallback>, '出行计划'),
      findsOneWidget,
    );
    await tester.tap(find.text('筛选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置'));
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(badge, findsNothing);
    expect(find.text('日常采购'), findsOneWidget);
    expect(find.text('预订车票'), findsOneWidget);
  });

  testWidgets('已保存筛选器的摘要和读屏提示跟随实际查询条件', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final filter = repository.saveSavedFilter(
      name: '今日安排',
      criteria: const TaskFilterCriteria(dateScope: TaskFilterDateScope.today),
    );
    repository.createTask(
      TaskDraft(title: '当日事项', dueDate: dateOnly(DateTime.now())),
    );
    repository.createTask(const TaskDraft(title: '未安排事项'));
    await _pumpApp(
      tester,
      database,
      initialValues: {
        'tasks.location': encodeTaskLocation(TaskLocation.filter(filter.id)),
        'tasks.list_criteria': jsonEncode(
          const TaskFilterCriteria(
            dateScope: TaskFilterDateScope.noDate,
          ).toJson(),
        ),
      },
    );
    expect(find.text('当日事项'), findsOneWidget);
    expect(find.text('未安排事项'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('已筛选，今天')), findsOneWidget);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(PopupMenuItem<VoidCallback>, '今天'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(PopupMenuItem<VoidCallback>, '无日期'),
      findsNothing,
    );
    await tester.tap(find.text('编辑筛选器'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '无日期'));
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(find.text('未安排事项'), findsOneWidget);
    expect(find.text('当日事项'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('已筛选，无日期')), findsOneWidget);
  });

  testWidgets('任务筛选与排序在重启后恢复，归档清单后清理失效筛选', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '目标清单');
    repository.createTask(TaskDraft(title: '乙任务', projectId: project.id));
    repository.createTask(TaskDraft(title: '甲任务', projectId: project.id));
    repository.createTask(const TaskDraft(title: '其他清单任务'));

    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: {
        'tasks.location': encodeTaskLocation(const TaskLocation.all()),
      },
    );
    expect(find.text('其他清单任务'), findsOneWidget);
    await _openTaskFilter(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '目标清单'));
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(find.text('甲任务'), findsOneWidget);
    expect(find.text('乙任务'), findsOneWidget);
    expect(find.text('其他清单任务'), findsNothing);
    expect(
      (jsonDecode(preferences.getString('tasks.list_criteria')!)
          as Map)['projectId'],
      project.id,
    );

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('排序方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标题'));
    await tester.pumpAndSettle();
    expect(preferences.getString('tasks.sort_mode'), 'title');
    expect(
      tester.getTopLeft(find.text('甲任务')).dy,
      lessThan(tester.getTopLeft(find.text('乙任务')).dy),
    );

    await _pumpApp(tester, database, preferences: preferences);
    expect(find.text('甲任务'), findsOneWidget);
    expect(find.text('乙任务'), findsOneWidget);
    expect(find.text('其他清单任务'), findsNothing);
    expect(
      tester.getTopLeft(find.text('甲任务')).dy,
      lessThan(tester.getTopLeft(find.text('乙任务')).dy),
    );

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(taskControllerProvider.notifier)
        .updateProject(project.id, archived: true);
    await tester.pumpAndSettle();

    expect(find.text('甲任务'), findsNothing);
    expect(find.text('乙任务'), findsNothing);
    expect(find.text('其他清单任务'), findsOneWidget);
    expect(
      (jsonDecode(preferences.getString('tasks.list_criteria')!)
          as Map)['projectId'],
      TaskFilterCriteria.all,
    );
  });

  testWidgets('任务筛选在归档所属清单后同时清理项目与标签', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '带标签清单');
    final tag = repository.saveTag(projectId: project.id, name: '归档清单标签');
    repository.createTask(
      TaskDraft(title: '清单标签任务', projectId: project.id, labels: [tag.id]),
    );
    repository.createTask(const TaskDraft(title: '其他任务'));

    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: {
        'tasks.location': encodeTaskLocation(const TaskLocation.all()),
      },
    );
    await _openTaskFilter(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '带标签清单'));
    await tester.tap(find.widgetWithText(ChoiceChip, '#归档清单标签'));
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(find.text('清单标签任务'), findsOneWidget);
    expect(find.text('其他任务'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(taskControllerProvider.notifier)
        .updateProject(project.id, archived: true);
    await tester.pumpAndSettle();

    expect(find.text('清单标签任务'), findsNothing);
    expect(find.text('其他任务'), findsOneWidget);
    final saved =
        jsonDecode(preferences.getString('tasks.list_criteria')!) as Map;
    expect(saved['projectId'], TaskFilterCriteria.all);
    expect(saved['tagId'], TaskFilterCriteria.all);
  });

  testWidgets('标签删除后清理任务筛选器中的失效标签', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final tag = repository.saveTag(projectId: 'inbox', name: '临时标签');
    repository.createTask(TaskDraft(title: '带标签任务', labels: [tag.id]));
    repository.createTask(const TaskDraft(title: '无标签任务'));

    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: {
        'tasks.location': encodeTaskLocation(const TaskLocation.all()),
      },
    );
    await _openTaskFilter(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '#临时标签'));
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(find.text('带标签任务'), findsOneWidget);
    expect(find.text('无标签任务'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container.read(organizerControllerProvider.notifier).deleteTag(tag.id);
    await tester.pumpAndSettle();

    expect(find.text('带标签任务'), findsOneWidget);
    expect(find.text('无标签任务'), findsOneWidget);
    expect(
      (jsonDecode(preferences.getString('tasks.list_criteria')!)
          as Map)['tagId'],
      TaskFilterCriteria.all,
    );
  });

  testWidgets('日历筛选在归档清单后清理并持久化归一化', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final project = repository.createProject(name: '日历归档清单');
    final tag = repository.saveTag(projectId: project.id, name: '日历标签');
    repository.createTask(
      TaskDraft(
        title: '清单内日程',
        projectId: project.id,
        dueDate: today,
        labels: [tag.id],
      ),
    );
    repository.createTask(TaskDraft(title: '普通日程', dueDate: today));

    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: {
        'calendar.selected_date': isoDate(today),
        'calendar.mode': 'day',
        'calendar.filter_project': project.id,
        'calendar.filter_tag': tag.id,
      },
    );
    await tester.tap(_bottomTab('日历'));
    await tester.pumpAndSettle();
    expect(find.text('清单内日程'), findsOneWidget);
    expect(find.text('普通日程'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(taskControllerProvider.notifier)
        .updateProject(project.id, archived: true);
    await tester.pumpAndSettle();

    expect(preferences.getString('calendar.filter_project'), isNull);
    expect(preferences.getString('calendar.filter_tag'), isNull);
    expect(find.text('普通日程'), findsOneWidget);
  });

  testWidgets('日历标签与分类删除后清理失效筛选', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final tag = repository.saveTag(projectId: 'inbox', name: '日历标签');
    repository.createTask(
      TaskDraft(title: '标签日程', dueDate: today, labels: [tag.id]),
    );
    repository.createTask(TaskDraft(title: '普通日程', dueDate: today));

    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: {
        'calendar.selected_date': isoDate(today),
        'calendar.mode': 'day',
        'calendar.filter_tag': tag.id,
        'calendar.filter_priority': 'invalid-priority',
      },
    );
    await tester.tap(_bottomTab('日历'));
    await tester.pumpAndSettle();
    expect(find.text('标签日程'), findsOneWidget);
    expect(find.text('普通日程'), findsNothing);
    expect(preferences.getString('calendar.filter_priority'), isNull);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container.read(organizerControllerProvider.notifier).deleteTag(tag.id);
    await tester.pumpAndSettle();
    expect(preferences.getString('calendar.filter_tag'), isNull);
    expect(find.text('普通日程'), findsOneWidget);

    container
        .read(appPreferencesProvider.notifier)
        .setCalendarFilter(categoryIds: {'study'});
    await tester.pumpAndSettle();
    expect(find.text('普通日程'), findsNothing);
    container.read(taskControllerProvider.notifier).deleteCategory('study');
    await tester.pumpAndSettle();
    expect(preferences.getStringList('calendar.filter_categories'), isNull);
    expect(find.text('普通日程'), findsOneWidget);
  });

  testWidgets('矩阵筛选持久化并在归档与标签删除后清理', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = dateOnly(DateTime.now());
    final project = repository.createProject(name: '矩阵清单');
    final tag = repository.saveTag(projectId: project.id, name: '矩阵标签');
    repository.createTask(
      TaskDraft(
        title: '矩阵命中',
        projectId: project.id,
        dueDate: today,
        priority: TaskPriority.high,
        labels: [tag.id],
      ),
    );
    repository.createTask(
      TaskDraft(title: '矩阵其他', dueDate: today, priority: TaskPriority.high),
    );

    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: {
        'matrix.filter_project': project.id,
        'matrix.filter_tag': tag.id,
        'matrix.filter_priority': 'invalid-priority',
      },
    );
    await tester.tap(_bottomTab('矩阵'));
    await tester.pumpAndSettle();
    expect(find.text('矩阵命中'), findsOneWidget);
    expect(find.text('矩阵其他'), findsNothing);
    expect(preferences.getString('matrix.filter_priority'), isNull);

    await _pumpApp(tester, database, preferences: preferences);
    expect(find.text('矩阵命中'), findsOneWidget);
    expect(find.text('矩阵其他'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container.read(organizerControllerProvider.notifier).deleteTag(tag.id);
    await tester.pumpAndSettle();
    expect(preferences.getString('matrix.filter_tag'), isNull);
    expect(find.text('矩阵其他'), findsNothing);

    container
        .read(taskControllerProvider.notifier)
        .updateProject(project.id, archived: true);
    await tester.pumpAndSettle();
    expect(preferences.getString('matrix.filter_project'), isNull);
    expect(find.text('矩阵其他'), findsOneWidget);
  });

  testWidgets('重启日历回到今天，保留模式、月历样式与周列表', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: {
        'calendar.selected_date': isoDate(
          DateTime(DateTime.now().year + 1, 1, 15),
        ),
        'calendar.mode': 'month',
        'calendar.month_style': 'schedule',
        'calendar.week_grid': true,
      },
    );
    await tester.tap(_bottomTab('日历'));
    await tester.pumpAndSettle();
    final today = dateOnly(DateTime.now());
    DateTime selectedDate() => ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    ).read(calendarSelectedDateProvider);
    expect(selectedDate(), today);
    expect(find.text('${today.year}年${today.month}月'), findsOneWidget);

    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('视图与显示'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-style-compact')));
    await tester.pumpAndSettle();
    expect(preferences.getString('calendar.month_style'), 'compact');

    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('视图与显示'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-action-week')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('视图与显示'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-action-weekList')));
    await tester.pumpAndSettle();
    expect(preferences.getString('calendar.mode'), 'week');
    expect(preferences.getBool('calendar.week_grid'), isFalse);

    await tester.tap(find.byTooltip('下一个时间段'));
    await tester.pumpAndSettle();
    final selected = addCalendarDays(today, 7);
    expect(selectedDate(), selected);
    await tester.tap(_bottomTab('任务'));
    await tester.pumpAndSettle();
    await tester.tap(_bottomTab('日历'));
    await tester.pumpAndSettle();
    expect(selectedDate(), selected);
    final monday = addCalendarDays(selected, -(selected.weekday - 1));
    expect(
      find.byKey(ValueKey('week-list-${isoDate(monday)}')),
      findsOneWidget,
    );

    // Dispose the old IndexedStack and providers before reusing disk state.
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpApp(tester, database, preferences: preferences);
    final start = addCalendarDays(today, 1 - today.weekday);
    final end = addCalendarDays(start, 6);
    expect(selectedDate(), today);
    expect(
      find.text('${start.month}月${start.day}日 – ${end.month}月${end.day}日'),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey('week-list-${isoDate(start)}')), findsOneWidget);
    expect(preferences.getString('calendar.month_style'), 'compact');
  });
}
