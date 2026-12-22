import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _pumpApp(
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
  return preferences;
}

Finder _bottomTab(String label) =>
    find.descendant(of: find.byType(QhBottomBar), matching: find.text(label));

Future<void> _openSearch(WidgetTester tester, String source) async {
  switch (source) {
    case '任务':
      await tester.tap(find.byTooltip('搜索任务'));
    case '矩阵':
      await tester.tap(_bottomTab('矩阵'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('搜索任务'));
    case '日历':
      await tester.tap(_bottomTab('日历'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('日历视图与更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-menu-search')));
  }
  await tester.pumpAndSettle();
}

String _searchInputKey(String source) => switch (source) {
  '任务' => 'task-search-input',
  '矩阵' => 'matrix-search-input',
  _ => 'calendar-search-input',
};

Future<void> _enterSearchQuery(
  WidgetTester tester,
  String source,
  String query,
) async {
  await tester.enterText(find.byKey(ValueKey(_searchInputKey(source))), query);
  await tester.pump();
  if (source == '日历') {
    await tester.pump(const Duration(milliseconds: 150));
  }
  await tester.pumpAndSettle();
}

void main() {
  for (final source in ['任务', '矩阵', '日历']) {
    testWidgets('$source搜索可从全清单打开归档清单', (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final archived = repository.createProject(name: '归档查找清单');
      repository.createTask(TaskDraft(title: '归档中待办', projectId: archived.id));
      repository.updateProject(id: archived.id, archived: true);

      await _pumpApp(tester, database);
      await _openSearch(tester, source);
      await _enterSearchQuery(tester, source, '归档查找');
      expect(find.text('清单'), findsOneWidget);
      await tester.tap(find.text('归档查找清单'));
      await tester.pumpAndSettle();

      expect(find.text('归档中待办'), findsOneWidget);
      expect(find.byKey(ValueKey(_searchInputKey(source))), findsNothing);
    });

    testWidgets('$source搜索可从全清单按收集箱标签定位', (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final tag = repository.saveTag(projectId: 'inbox', name: '紧急标记');
      repository.createTask(TaskDraft(title: '标签内任务', labels: [tag.id]));
      repository.createTask(const TaskDraft(title: '其他任务'));

      await _pumpApp(tester, database);
      await _openSearch(tester, source);
      await _enterSearchQuery(tester, source, '紧急标记');
      final tagResult = find.text('#紧急标记').last;
      expect(tagResult, findsOneWidget);
      await tester.tap(tagResult);
      await tester.pumpAndSettle();

      expect(find.text('收集箱'), findsWidgets);
      expect(find.text('标签内任务'), findsOneWidget);
      expect(find.text('其他任务'), findsNothing);
    });

    testWidgets('$source空搜索仅在全清单范围显示空白', (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      repository.createTask(TaskDraft(title: '范围任务', dueDate: DateTime.now()));

      await _pumpApp(tester, database);
      await _openSearch(tester, source);
      expect(find.text('范围任务'), findsNothing);
      await tester.tap(find.text('当前范围'));
      await tester.pumpAndSettle();
      expect(find.text('范围任务'), findsOneWidget);
      await tester.tap(find.text('全部清单'));
      await tester.pumpAndSettle();
      expect(find.text('范围任务'), findsNothing);
    });

    testWidgets('$source搜索中重复点当前 tab 会关闭搜索', (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);

      await _pumpApp(tester, database);
      await _openSearch(tester, source);
      final input = find.byKey(ValueKey(_searchInputKey(source)));
      expect(input, findsOneWidget);
      await tester.tap(_bottomTab(source));
      await tester.pumpAndSettle();
      expect(input, findsNothing);
    });
  }
}
