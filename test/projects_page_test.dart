import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('project management edits and archives a list', (tester) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '旧清单');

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
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '清单'));
    await tester.pumpAndSettle();

    expect(find.text('管理'), findsOneWidget);
    expect(find.text('旧清单'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '新清单');
    await tester.tap(find.widgetWithText(ChoiceChip, '橙'));
    await tester.tap(find.text('归档清单'));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('新清单'), findsOneWidget);
    expect(find.text('已归档 · 任务仍保留'), findsOneWidget);
    final stored = repository
        .listProjects(includeArchived: true)
        .singleWhere((item) => item.id == project.id);
    expect(stored.name, '新清单');
    expect(stored.color, '#E67E22');
    expect(stored.archived, isTrue);

    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();
    expect(
      repository
          .listProjects(includeArchived: true)
          .singleWhere((item) => item.id == project.id)
          .archived,
      isFalse,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'editing a task in an archived list keeps the project selectable',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final project = repository.createProject(name: '归档清单');
      repository.createTask(TaskDraft(title: '保留任务', projectId: project.id));
      repository.updateProject(id: project.id, archived: true);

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
      await tester.tap(find.byTooltip('打开清单导航'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('所有任务'));
      await tester.pumpAndSettle();
      expect(find.text('保留任务'), findsNothing);
      await tester.tap(find.byTooltip('搜索任务'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('task-search-input')),
        '保留任务',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('保留任务').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('editor-document')), findsOneWidget);
      expect(find.text('归档清单'), findsOneWidget);
    },
  );

  testWidgets('editing project name preserves a non-preset color', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '自定义颜色', color: '#123ABC');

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
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '清单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '仅改名');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final stored = repository
        .listProjects(includeArchived: true)
        .singleWhere((item) => item.id == project.id);
    expect(stored.name, '仅改名');
    expect(stored.color, '#123ABC');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  });
}
