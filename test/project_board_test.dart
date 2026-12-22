import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Size size = const Size(2000, 1800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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

Future<void> _openBoard(WidgetTester tester, String projectName) async {
  await tester.tap(find.byTooltip('打开清单导航'));
  await tester.pumpAndSettle();
  await tester.tap(
    find
        .descendant(of: find.byType(Drawer), matching: find.text(projectName))
        .last,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('看板'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('board shows readable unknown column names', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '看板清单');
    repository.createTask(
      TaskDraft(
        title: '来源列任务',
        projectId: project.id,
        kanbanColumnId: 'legacy-column',
      ),
    );

    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);

    expect(find.text('legacy-column'), findsWidgets);
    expect(find.text('自定义列 · legacy-column'), findsNothing);
    expect(find.text('来源列 · legacy-column'), findsNothing);
  });

  testWidgets('board reports pending board column changes', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '待同步看板');
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: project.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '进行中', 'sort': 0},
        ],
      },
    );

    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);

    expect(find.text('看板列等待同步'), findsOneWidget);
  });

  testWidgets('board conflict status can adopt the server columns', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '冲突看板');
    repository.saveOrganizerDocument(
      kind: 'boardColumns',
      id: project.id,
      data: const {
        'columns': [
          {'id': 'doing', 'name': '本地列', 'sort': 0},
        ],
      },
    );
    final mutation = repository.pendingOrganizerMutations().firstWhere(
      (row) =>
          row['kind'] == 'boardColumns' && row['document_id'] == project.id,
    );
    repository.markOrganizerConflict(mutation['mutation_id'] as String, {
      'kind': 'boardColumns',
      'id': project.id,
      'version': 2,
      'data': const {
        'columns': [
          {'id': 'doing', 'name': '服务器列', 'sort': 0},
        ],
      },
    });

    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);
    expect(find.text('看板列有同步冲突'), findsOneWidget);
    expect(find.text('保留本机'), findsOneWidget);
    expect(find.text('使用服务器'), findsOneWidget);

    await tester.tap(find.text('使用服务器'));
    await tester.pumpAndSettle();
    expect(find.text('看板列有同步冲突'), findsNothing);
    expect(repository.listConflicts(), isEmpty);
    expect(find.text('服务器列'), findsOneWidget);
  });

  testWidgets('board move undo is rejected after a later column change', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '撤销看板');
    final task = repository.createTask(
      TaskDraft(title: '移动任务', projectId: project.id),
    );

    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);
    await tester.tap(find.text('移到…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('进行中').last);
    await tester.pumpAndSettle();
    expect(repository.findById(task.id)!.kanbanColumnId, 'doing');
    expect(find.text('已移到「进行中」'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(taskControllerProvider.notifier)
        .saveTask(
          repository.findById(task.id)!.copyWith(kanbanColumnId: 'short_term'),
        );
    await tester.pumpAndSettle();
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();

    expect(find.text('卡片已再次移动，无法撤销'), findsOneWidget);
    expect(repository.findById(task.id)!.kanbanColumnId, 'short_term');
  });
  testWidgets('board undo reports a task moved to another project', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '原看板');
    final target = repository.createProject(name: '目标看板');
    final task = repository.createTask(
      TaskDraft(title: '转走任务', projectId: project.id),
    );

    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);
    await tester.tap(find.text('移到…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('进行中').last);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(taskControllerProvider.notifier)
        .saveTask(repository.findById(task.id)!.copyWith(projectId: target.id));
    await tester.pumpAndSettle();
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();

    expect(find.text('任务已移出清单'), findsOneWidget);
    expect(repository.findById(task.id)!.projectId, target.id);
  });

  testWidgets('matrix search matches readable kanban labels', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '搜索看板');
    repository.createTask(
      TaskDraft(
        title: '看板列命中',
        projectId: project.id,
        kanbanColumnId: 'legacy-column',
      ),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('搜索任务'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('matrix-search-input')),
      'legacy-column',
    );
    await tester.pumpAndSettle();
    expect(find.text('看板列命中'), findsOneWidget);
  });

  testWidgets('advanced board column can assign the abandoned column', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(
      TaskDraft(
        title: '放弃候选',
        dueDate: dateOnly(DateTime.now()),
        kanbanColumnId: 'doing',
      ),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.text('放弃候选'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('更多设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更多属性'));
    await tester.pumpAndSettle();
    expect(find.text('默认（进行中）'), findsOneWidget);
    final abandoned = find.widgetWithText(ChoiceChip, '放弃');
    await tester.ensureVisible(abandoned);
    await tester.tap(abandoned);
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final stored = repository.findById(task.id)!;
    expect(stored.status, TaskStatus.cancelled);
    expect(stored.kanbanColumnId, '');
  });
  testWidgets('matrix projection cache refreshes when tasks change', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(
      TaskDraft(title: '缓存刷新任务', dueDate: dateOnly(DateTime.now())),
    );

    await _pumpApp(tester, database);
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();
    expect(find.text('缓存刷新任务'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container.read(taskControllerProvider.notifier).setCompleted(task.id, true);
    await tester.pumpAndSettle();
    expect(find.text('缓存刷新任务'), findsNothing);
  });

  testWidgets('board stacks columns vertically at 200 percent text scale', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '大字号看板');

    await _pumpApp(
      tester,
      database,
      size: const Size(390, 1600),
      textScale: 2.0,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(taskLocationProvider.notifier)
        .select(TaskLocation.project(project.id));
    await tester.pumpAndSettle();
    await tester.tap(find.text('看板'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final first = find.text('待办');
    final second = find.text('进行中');
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    final firstRect = tester.getRect(first);
    final secondRect = tester.getRect(second);
    expect(secondRect.top, greaterThan(firstRect.bottom));
    expect(secondRect.left, closeTo(firstRect.left, 0.5));
  });
}
