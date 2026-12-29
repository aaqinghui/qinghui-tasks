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
import 'package:qinghui_tasks/domain/services/recurrence.dart';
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
  testWidgets('清单分段横拖只切换看板，不能同时打开抽屉', (t) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    TaskRepository(db).createProject(name: '导航测试');
    await _pumpApp(t, db, size: const Size(760, 820));
    await t.tap(find.byTooltip('打开清单导航'));
    await t.pumpAndSettle();
    await t.tap(
      find
          .descendant(of: find.byType(Drawer), matching: find.text('导航测试'))
          .last,
    );
    await t.pumpAndSettle();
    final start = t.getCenter(find.text('列表').first);
    final end = t.getCenter(find.text('看板').first);
    await t.dragFrom(start, end - start);
    await t.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    final box = ProviderScope.containerOf(t.element(find.byType(QinghuiApp)));
    expect(box.read(taskBoardModeProvider), isTrue);
  });
  for (final reduced in [false, true]) {
    testWidgets('第六批 看板拖拽只标出合法目标，成功落位与撤销按同一任务反馈 reduced=$reduced', (t) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final project = repo.createProject(name: '列间反馈清单');
      final task = repo.createTask(
        TaskDraft(title: '移动样本', projectId: project.id),
      );
      if (reduced) {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      await _pumpApp(t, db);
      await _openBoard(t, project.name);
      final id = taskSelectionKey(task);
      final flight = find.byKey(ValueKey('board-flight-$id'));
      final landed = find.byKey(ValueKey('board-arrival-$id'));
      final start = t.getRect(
        find.byKey(const ValueKey('board-surface-doing')),
      );
      final before = repo.pendingMutations().length;
      final g = await t.startGesture(t.getCenter(find.text('移动样本')));
      await t.pump(const Duration(milliseconds: 400));
      await g.moveTo(t.getCenter(find.text('待办')));
      await t.pump();
      expect(find.byKey(const ValueKey('board-receive-')), findsNothing);
      await g.moveTo(t.getCenter(find.text('进行中')));
      await t.pump();
      expect(find.byKey(const ValueKey('board-receive-doing')), findsOneWidget);
      expect(
        t.getRect(find.byKey(const ValueKey('board-surface-doing'))),
        start,
      );
      expect(repo.pendingMutations().length, before);
      await g.up();
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(repo.findById(task.id)!.kanbanColumnId, 'doing');
      expect(repo.pendingMutations().length, before + 1);
      expect(flight, reduced ? findsNothing : findsOneWidget);
      await t.pump(const Duration(milliseconds: 270));
      await t.pump();
      expect(flight, findsNothing);
      expect(landed, findsOneWidget);
      expect(t.widget<Opacity>(landed).opacity, greaterThan(0));
      await t.tap(find.text('撤销'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      expect(repo.findById(task.id)!.kanbanColumnId, '');
      expect(flight, reduced ? findsNothing : findsOneWidget);
      await t.pump(const Duration(milliseconds: 260));
      await t.pump();
      expect(landed, findsOneWidget);
      await t.pump(const Duration(milliseconds: 680));
      await t.pumpAndSettle();
      expect(landed, findsNothing);
      expect(find.text('移动样本'), findsOneWidget);
    });
  }
  testWidgets('第六批 看板菜单移列到屏外保留横向阅读位置，返回可见后落位', (t) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final project = repo.createProject(name: '屏外反馈清单');
    final task = repo.createTask(
      TaskDraft(title: '菜单落位', projectId: project.id),
    );
    await _pumpApp(t, db, size: const Size(390, 860));
    await _openBoard(t, project.name);
    final source = find.byKey(const ValueKey('board-surface-'));
    final pos = t.getTopLeft(source);
    await t.tap(find.byTooltip('移到列'));
    await t.pumpAndSettle();
    await t.tap(find.text('已完成').last);
    await t.pumpAndSettle();
    expect(repo.findById(task.id)!.completed, isTrue);
    expect(t.getTopLeft(source), pos);
    final arrival = find.byKey(
      ValueKey('board-arrival-${taskSelectionKey(task)}'),
    );
    expect(arrival, findsNothing);
    final scroller = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
    );
    final scroll = t.state<ScrollableState>(scroller.last).position;
    for (var j = 0; j < 6 && find.text('菜单落位').evaluate().isEmpty; j++) {
      scroll.jumpTo((scroll.pixels + 210).clamp(0.0, scroll.maxScrollExtent));
      await t.pump();
    }
    await t.ensureVisible(find.text('菜单落位'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(arrival, findsOneWidget);
    await t.pumpAndSettle();
    expect(arrival, findsNothing);
    final destination = scroll.pixels;
    scroll.jumpTo(0);
    await t.pumpAndSettle();
    expect(find.text('菜单落位'), findsNothing);
    scroll.jumpTo(destination);
    await t.pump();
    await t.pump(const Duration(milliseconds: 45));
    expect(find.text('菜单落位'), findsOneWidget);
    expect(
      arrival,
      findsNothing,
      reason: 'Returning to a recycled column is not a new move.',
    );
  });

  testWidgets('横向离屏后待办首帧不继承看板横向偏移', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repository = TaskRepository(db);
    final project = repository.createProject(name: '滚动清单');
    repository.createTask(TaskDraft(title: '唯一任务', projectId: project.id));
    await _pumpApp(tester, db, size: const Size(390, 820));
    await _openBoard(tester, project.name);
    final board = find.byWidgetPredicate(
      (w) => w is ListView && w.scrollDirection == Axis.horizontal,
    );
    final top = tester.getTopLeft(find.text('唯一任务')).dy;
    await tester.drag(board, const Offset(-1020, 0));
    await tester.pumpAndSettle();
    expect(find.text('唯一任务'), findsNothing);
    final drag = await tester.startGesture(tester.getCenter(board));
    var sampled = false;
    for (var i = 0; i < 26; i++) {
      await drag.moveBy(const Offset(42, 0));
      await tester.pump(const Duration(milliseconds: 16));
      final columns = find.descendant(
        of: board,
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      if (columns.evaluate().isNotEmpty) {
        final offset = tester
            .state<ScrollableState>(columns.first)
            .position
            .pixels;
        expect(offset, closeTo(0, 0.5), reason: '初次重建的待办纵向位置');
      }
      if (find.text('唯一任务').evaluate().isNotEmpty) {
        sampled = true;
        expect(tester.getTopLeft(find.text('唯一任务')).dy, closeTo(top, 0.5));
      }
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(sampled, isTrue);
    expect(tester.getTopLeft(find.text('唯一任务')).dy, closeTo(top, 0.5));
  });

  testWidgets('放弃后任务仍可从放弃列移回待办', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final p = repo.createProject(name: '状态清单');
    final task = repo.createTask(TaskDraft(title: '可恢复的任务', projectId: p.id));
    await _pumpApp(tester, db);
    await _openBoard(tester, p.name);
    for (final name in ['放弃', '待办']) {
      await tester.tap(find.byTooltip('移到列'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(name),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        repo.findById(task.id)!.status,
        name == '放弃' ? TaskStatus.cancelled : TaskStatus.open,
      );
      expect(find.text('可恢复的任务'), findsOneWidget);
    }
  });

  testWidgets('放弃列中的重复任务单次移回待办并可撤销', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final today = dateOnly(DateTime.now());
    final project = repo.createProject(name: '放弃重复看板');
    final series = repo.createTask(
      TaskDraft(
        title: '放弃循环卡片',
        projectId: project.id,
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: today,
      ),
    );
    repo.moveTaskToColumn(series.id, 'abandoned', projectId: project.id);
    await _pumpApp(tester, db);
    await _openBoard(tester, project.name);
    expect(find.text('放弃循环卡片'), findsOneWidget);

    await tester.tap(find.byTooltip('移到列'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('待办')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择本次实例'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    final moved = RecurrenceProjector.occurrenceAt(
      repo.findById(series.id)!,
      today,
    )!;
    expect(moved.status, TaskStatus.open);
    expect(moved.kanbanColumnId, '');
    expect(repo.findById(series.id)!.status, TaskStatus.cancelled);
    expect(find.text('已移到「待办」'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    final restored = RecurrenceProjector.occurrenceAt(
      repo.findById(series.id)!,
      today,
    )!;
    expect(restored.status, TaskStatus.cancelled);
  });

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
    await tester.tap(find.byTooltip('移到列'));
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
    await tester.tap(find.byTooltip('移到列'));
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
    final project = repository.createProject(name: '移动清单');
    final task = repository.createTask(
      TaskDraft(
        projectId: project.id,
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
    await tester.tap(find.text('移到列'));
    await tester.pumpAndSettle();
    expect(find.text('待办'), findsOneWidget);
    final abandoned = find.text('放弃');
    await tester.ensureVisible(abandoned);
    await tester.tap(abandoned);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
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

  testWidgets('board drag moves cards and rejects same-column drops', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '拖拽看板');
    final task = repository.createTask(
      TaskDraft(title: '拖拽任务', projectId: project.id),
    );

    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);
    final mutationsBefore = repository.pendingMutations().length;

    Future<void> dragTo(Finder target) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('拖拽任务')),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.moveTo(tester.getCenter(target));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await dragTo(find.text('待办'));
    expect(repository.findById(task.id)!.kanbanColumnId, '');
    expect(repository.pendingMutations().length, mutationsBefore);

    await dragTo(find.text('进行中'));
    expect(repository.findById(task.id)!.kanbanColumnId, 'doing');
    expect(repository.pendingMutations().length, mutationsBefore + 1);
    expect(find.text('已移到「进行中」'), findsOneWidget);
  });

  testWidgets('unknown column card still has a non-gesture move entry', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '来源列看板');
    final task = repository.createTask(
      TaskDraft(
        title: '来源列移动',
        projectId: project.id,
        kanbanColumnId: 'legacy-column',
      ),
    );

    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);
    expect(find.byTooltip('移到列'), findsOneWidget);
    await tester.tap(find.byTooltip('移到列'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('legacy-column'),
      ),
      findsNothing,
    );
    await tester.tap(find.text('进行中').last);
    await tester.pumpAndSettle();

    expect(repository.findById(task.id)!.kanbanColumnId, 'doing');
  });

  testWidgets(
    'repeating board move scopes, cancels and bounds single-day dates',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final today = dateOnly(DateTime.now());
      final project = repository.createProject(name: '重复看板');
      final series = repository.createTask(
        TaskDraft(
          title: '重复看板任务',
          projectId: project.id,
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
          repeatUntil: today,
        ),
      );

      await _pumpApp(tester, database);
      await _openBoard(tester, project.name);
      final mutationsBefore = repository.pendingMutations().length;

      await tester.tap(find.byTooltip('移到列'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('进行中').last);
      await tester.pumpAndSettle();
      expect(find.text('移动重复任务'), findsOneWidget);
      expect(find.text('选择本次实例'), findsOneWidget);
      expect(find.text('整个系列'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repository.pendingMutations().length, mutationsBefore);
      expect(repository.findById(series.id)!.kanbanColumnId, '');

      await tester.tap(find.byTooltip('移到列'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('进行中').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('选择本次实例'));
      await tester.pumpAndSettle();
      final picker = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(picker.firstDate, today);
      expect(picker.lastDate, today);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repository.pendingMutations().length, mutationsBefore);
      expect(repository.findById(series.id)!.kanbanColumnId, '');

      await tester.tap(find.byTooltip('移到列'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('进行中').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('整个系列'));
      await tester.pumpAndSettle();
      expect(repository.findById(series.id)!.kanbanColumnId, 'doing');
      expect(repository.pendingMutations().length, mutationsBefore + 1);
    },
  );

  testWidgets('board undo still works after leaving the board', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '离页撤销');
    final task = repository.createTask(
      TaskDraft(title: '离页撤销任务', projectId: project.id),
    );

    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);
    await tester.tap(find.byTooltip('移到列'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('进行中').last);
    await tester.pumpAndSettle();
    expect(repository.findById(task.id)!.kanbanColumnId, 'doing');

    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('所有任务')),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('移到列'), findsNothing);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(repository.findById(task.id)!.kanbanColumnId, '');
  });

  testWidgets('board move failure reports an error without escaping', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '失败看板');
    final task = repository.createTask(
      TaskDraft(title: '失败移动', projectId: project.id),
    );
    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);
    database.raw.execute('''
      CREATE TRIGGER fail_project_board_outbox BEFORE INSERT ON sync_outbox
      WHEN NEW.entity_id = '${task.id}'
      BEGIN
        SELECT RAISE(ABORT, 'outbox unavailable');
      END
    ''');

    await tester.tap(find.byTooltip('移到列'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('进行中').last);
    await tester.pumpAndSettle();

    expect(find.text('卡片移动失败'), findsOneWidget);
    expect(repository.findById(task.id)!.kanbanColumnId, '');
    expect(tester.takeException(), isNull);
  });

  testWidgets('board stale no-op move does not show success or write', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '无操作看板');
    final task = repository.createTask(
      TaskDraft(title: '无操作移动', projectId: project.id),
    );
    await _pumpApp(tester, database);
    await _openBoard(tester, project.name);
    repository.moveTaskToColumn(task.id, 'doing', projectId: project.id);
    final mutationsBefore = repository.pendingMutations().length;

    await tester.tap(find.byTooltip('移到列'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('进行中').last);
    await tester.pumpAndSettle();

    expect(find.text('已移到「进行中」'), findsNothing);
    expect(repository.pendingMutations().length, mutationsBefore);
  });
}
