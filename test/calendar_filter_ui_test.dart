import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('calendar filter sheet persists and applies category filters', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(
      TaskDraft(
        title: '日历筛选任务',
        dueDate: DateTime.now(),
        categoryId: 'work',
        priority: TaskPriority.high,
      ),
    );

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
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(find.text('日历筛选任务'), findsOneWidget);

    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-filter-menu-item')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('calendar-filter-category-study')),
    );
    await tester.tap(find.byKey(const ValueKey('calendar-filter-apply')));
    await tester.pumpAndSettle();

    expect(find.text('日历筛选任务'), findsNothing);
    expect(preferences.getStringList('calendar.filter_categories'), ['study']);

    await tester.tap(find.byTooltip('日历视图与更多，筛选已启用'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-filter-menu-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-filter-clear')));
    await tester.tap(find.byKey(const ValueKey('calendar-filter-apply')));
    await tester.pumpAndSettle();

    expect(find.text('日历筛选任务'), findsOneWidget);
    expect(preferences.getStringList('calendar.filter_categories'), isNull);
  });

  testWidgets('calendar filter sheet keeps focus and capped height at 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(TaskDraft(title: '筛选弹层任务', dueDate: DateTime.now()));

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
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-filter-menu-item')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final root = find.byKey(const ValueKey('calendar-filter-sheet-root'));
    expect(root, findsOneWidget);
    expect(tester.getSize(root).height, lessThanOrEqualTo(844 * 0.84 + 1));
    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    expect(
      focus!.context?.findAncestorWidgetOfExactType<IconButton>()?.tooltip,
      '关闭筛选',
    );
  });

  testWidgets('calendar filter sheet keeps focus and capped height at 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(TaskDraft(title: '筛选弹层任务', dueDate: DateTime.now()));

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
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-filter-menu-item')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final root = find.byKey(const ValueKey('calendar-filter-sheet-root'));
    expect(root, findsOneWidget);
    expect(tester.getSize(root).height, lessThanOrEqualTo(844 * 0.84 + 1));
    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    expect(
      focus!.context?.findAncestorWidgetOfExactType<IconButton>()?.tooltip,
      '关闭筛选',
    );
  });

  testWidgets('calendar filter sheet persists and applies priority filters', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final today = DateTime.now();
    repository.createTask(
      TaskDraft(title: '高优先级日程', dueDate: today, priority: TaskPriority.high),
    );
    repository.createTask(
      TaskDraft(
        title: '普通优先级日程',
        dueDate: today,
        priority: TaskPriority.medium,
      ),
    );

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
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(find.text('高优先级日程'), findsOneWidget);
    expect(find.text('普通优先级日程'), findsOneWidget);

    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-filter-menu-item')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('calendar-filter-priority-high')),
    );
    await tester.tap(find.byKey(const ValueKey('calendar-filter-apply')));
    await tester.pumpAndSettle();

    expect(find.text('高优先级日程'), findsOneWidget);
    expect(find.text('普通优先级日程'), findsNothing);
    expect(preferences.getString('calendar.filter_priority'), 'high');
  });
}
