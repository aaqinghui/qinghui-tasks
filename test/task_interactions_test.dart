import 'package:qinghui_tasks/app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> launch(
  WidgetTester tester,
  QhDatabase db, {
  String mode = 'collapse',
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'tasks.completed_mode': mode,
    'calendar.mode': 'agenda',
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        qhDatabaseProvider.overrideWithValue(db),
      ],
      child: const QinghuiApp(),
    ),
  );
  await tester.pumpAndSettle();
  appRouter.go('/');
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(QinghuiApp)));
}

Future<void> manage(WidgetTester t) async {
  await t.tap(find.byTooltip('打开清单导航'));
  await t.pumpAndSettle();
  await t.ensureVisible(find.text('管理'));
  await t.tap(find.text('管理'));
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String label) async {
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

QhDatabase database() {
  final db = QhDatabase.inMemory();
  addTearDown(db.close);
  return db;
}

void main() {
  testWidgets('收起分组给出短暂的任务名，标记消退不改变折叠状态', (t) async {
    final db = database();
    TaskRepository(
      db,
    ).createTask(TaskDraft(title: '收起时完成', dueDate: DateTime.now()));
    await launch(t, db);
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 420));
    await t.pumpAndSettle();
    final preview = find.descendant(
      of: find.byType(QhGroupHeading),
      matching: find.text('刚刚 · 收起时完成'),
    );
    expect(preview, findsOneWidget);
    await t.pump(const Duration(milliseconds: 2300));
    await t.pumpAndSettle();
    expect(preview, findsNothing);
    expect(find.text('展开'), findsOneWidget);
  });
  testWidgets('隐藏完成项和减少动态仍可撤销', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    final task = repo.createTask(
      TaskDraft(title: '隐藏完成', dueDate: DateTime.now()),
    );
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await launch(t, db, mode: 'hide');
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await t.pump();
    expect(find.byKey(const ValueKey('completion-pop')), findsNothing);
    expect(find.text('隐藏完成'), findsNothing);
    expect(find.text('查看'), findsOneWidget);
    await tap(t, '撤销');
    expect(repo.findById(task.id)!.isOpen, isTrue);
  });

  testWidgets('管理滑块中途可转向，支持拖动和轻量开关', (t) async {
    await launch(t, database());
    await manage(t);
    final pill = find.byKey(const ValueKey('segment-thumb'));
    final start = t.getCenter(pill).dx;
    await t.tap(find.text('标签'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    final mid = t.getCenter(pill).dx;
    expect(mid, inExclusiveRange(start, t.getCenter(find.text('标签')).dx));
    await t.tap(find.text('筛选器'));
    await t.pump();
    expect(t.getCenter(pill).dx, closeTo(mid, 1));
    await t.pumpAndSettle();
    expect(t.getCenter(pill).dx, closeTo(t.getCenter(find.text('筛选器')).dx, 1));
    expect(find.byKey(const ValueKey('compact-switch')).first, findsOneWidget);
    await t.drag(find.text('筛选器'), const Offset(180, 0));
    await t.pumpAndSettle();
    expect(t.getCenter(pill).dx, closeTo(t.getCenter(find.text('标签')).dx, 1));
  });
  testWidgets('底部筛选器保留键盘高度、日期位置、草稿和已选条件', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    final cat = repo.createCategory(name: '写作', icon: '🖋');
    await launch(t, db);
    await manage(t);
    await tap(t, '筛选器');
    await t.tap(find.byTooltip('新建筛选器'));
    await t.pumpAndSettle();
    final panel = find.byKey(const ValueKey('saved-filter-sheet'));
    expect(
      find.ancestor(of: panel, matching: find.byType(BottomSheet)),
      findsOneWidget,
    );
    final bounds = t.getRect(panel);
    expect(t.testTextInput.isVisible, isFalse);
    await t.enterText(find.byType(TextField).last, '论文进度');
    t.view.viewInsets = const FakeViewPadding(bottom: 315);
    await t.pumpAndSettle();
    expect(t.getRect(panel), bounds);
    expect(t.takeException(), isNull);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await tap(t, '全部分类');
    await tap(t, '写作');
    expect(
      find.descendant(of: panel, matching: find.text('🖋')),
      findsOneWidget,
    );
    await t.tap(find.widgetWithText(ChoiceChip, '高'));
    await t.pumpAndSettle();
    final dates = ['今天', '未来 7 天', '已过期', '无日期'];
    Finder date(String name) =>
        find.descendant(of: panel, matching: find.text(name));
    final positions = dates.map((d) => t.getCenter(date(d))).toList();
    for (final d in dates) {
      await t.tap(date(d));
      await t.pumpAndSettle();
      expect(dates.map((k) => t.getCenter(date(k))).toList(), positions);
    }
    await tap(t, '保存');
    expect(repo.listSavedFilters().single.criteria.categoryId, cat.id);
    expect(repo.listSavedFilters().single.criteria.priority, 'high');
    expect(repo.listSavedFilters().single.criteria.dateScope.label, '无日期');
    await t.scrollUntilVisible(
      find.text('论文进度'),
      150,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tap(t, '论文进度');
    expect(find.text('编辑筛选器'), findsOneWidget);
    await tap(t, '取消');
    expect(repo.listSavedFilters().single.name, '论文进度');
  });
  testWidgets('五十个标签仅展示两行，独立折叠并可在全部中搜索编辑', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    repo.createProject(name: '毕业设计');
    for (var i = 0; i < 50; i++) {
      repo.saveTag(projectId: 'inbox', name: '样本标签$i');
    }
    await launch(t, db);
    await manage(t);
    await tap(t, '标签');
    final chips = find.byKey(const ValueKey('tag-cloud-inbox'));
    expect(t.getSize(chips).height, lessThanOrEqualTo(96));
    expect(find.text('毕业设计').hitTestable(), findsOneWidget);
    await tap(t, '收集箱');
    expect(chips, findsNothing);
    await tap(t, '收集箱');
    await tap(t, '查看全部 50 个标签');
    await t.enterText(find.byType(TextField).last, '样本标签49');
    await t.pumpAndSettle();
    await tap(t, '#样本标签49');
    expect(find.text('编辑标签'), findsOneWidget);
    await tap(t, '取消');
    expect(find.text('样本标签49'), findsOneWidget);
  });
  testWidgets('系统收集箱顶栏切换看板并可从放弃列恢复', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    final task = repo.createTask(const TaskDraft(title: '毕业答辩'));
    repo.moveTaskToColumn(task.id, 'abandoned', projectId: 'inbox');
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(QhPageHeader), matching: find.text('看板')),
      findsOneWidget,
    );
    await tap(t, '看板');
    final board = find.byKey(
      const PageStorageKey(('project-board', 'inbox', false)),
    );
    final col = find.byKey(const ValueKey('board-surface-'));
    expect(
      t.getBottomLeft(board).dy - t.getBottomLeft(col).dy,
      lessThanOrEqualTo(12),
    );
    await t.drag(board, const Offset(-1800, 0));
    await t.pumpAndSettle();
    expect(find.text('毕业答辩'), findsOneWidget);
    await t.tap(find.byTooltip('移到列'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('待办')),
    );
    await t.pumpAndSettle();
    expect(repo.findById(task.id)!.isOpen, isTrue);
    await tap(t, '撤销');
    expect(repo.findById(task.id)!.isOpen, isFalse);
  });
  testWidgets('完成动画保留原行并显示真实落点，提示避开加号且允许撤销', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    final today = DateTime.now();
    final item = repo.createTask(TaskDraft(title: '原位勾选', dueDate: today));
    repo.createTask(TaskDraft(title: '另一条', dueDate: today));
    await launch(t, db, mode: 'show');
    final y = t.getCenter(find.text('原位勾选')).dy;
    await t.tap(
      find.descendant(
        of: find.byKey(ValueKey('task-row-${item.id}-')),
        matching: find.byType(QhTaskCheckbox),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 110));
    expect(repo.findById(item.id)!.completed, isTrue);
    expect(t.getCenter(find.text('原位勾选')).dy, y);
    expect(find.byKey(const ValueKey('completion-pop')), findsWidgets);
    await t.pump(const Duration(milliseconds: 315));
    await t.pump();
    await t.pump(const Duration(milliseconds: 110));
    expect(find.text('刚刚'), findsOneWidget);
    await t.pumpAndSettle();
    final msg = t.getRect(find.text('撤销'));
    final fab = t.getRect(find.byType(FloatingActionButton));
    expect(msg.right, lessThan(fab.left));
    expect(msg.center.dy, greaterThan(fab.top));
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.completed, isFalse);
  });
  testWidgets('折叠的已完成不自动展开，主动查看后可定位', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    repo.createTask(TaskDraft(title: '指定落点', dueDate: DateTime.now()));
    await launch(t, db);
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 420));
    await t.pumpAndSettle();
    expect(find.text('指定落点'), findsNothing);
    await tap(t, '查看');
    expect(find.text('指定落点'), findsOneWidget);
    await tap(t, '撤销');
    expect(repo.listActive().single.completed, isFalse);
  });
  testWidgets('日历完成时原位勾选，再通过底部提示撤销', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    final item = repo.createTask(
      TaskDraft(title: '日历勾选', dueDate: DateTime.now()),
    );
    await launch(t, db);
    await tap(t, '日历');
    await t.ensureVisible(find.text('日历勾选'));
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(repo.findById(item.id)!.completed, isTrue);
    expect(find.byKey(const ValueKey('completion-pop')), findsOneWidget);
    await t.pump(const Duration(milliseconds: 360));
    await t.pumpAndSettle();
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.isOpen, isTrue);
  });
  testWidgets('连续完成三个任务各自落位，撤销只恢复最后一条', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    final tasks = [
      for (var i = 0; i < 3; i++)
        repo.createTask(TaskDraft(title: '连续$i', dueDate: DateTime.now())),
    ];
    await launch(t, db, mode: 'show');
    for (final task in tasks) {
      await t.tap(
        find.descendant(
          of: find.byKey(ValueKey('task-row-${task.id}-')),
          matching: find.byType(QhTaskCheckbox),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
    }
    await t.pump(const Duration(milliseconds: 420));
    await t.pumpAndSettle();
    for (final task in tasks) {
      expect(repo.findById(task.id)!.completed, isTrue);
      expect(find.text(task.title), findsOneWidget);
    }
    expect(find.text('撤销'), findsOneWidget);
    await tap(t, '撤销');
    expect(repo.listActive().where((t) => t.isOpen).single.id, tasks.last.id);
  });
  testWidgets('屏外完成不抢滚动，点查看定位到原任务', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    for (var i = 0; i < 26; i++) {
      repo.createTask(
        TaskDraft(
          title: '屏外$i',
          dueDate: DateTime.now(),
          dueTimeMinutes: i * 30,
        ),
      );
    }
    await launch(t, db, mode: 'show');
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 420));
    await t.pumpAndSettle();
    expect(find.text('屏外1').hitTestable(), findsOneWidget);
    await tap(t, '查看');
    expect(find.text('屏外0').hitTestable(), findsOneWidget);
  });
  testWidgets('筛选器窄屏深色大字号下可保存和返回', (t) async {
    final db = database();
    await launch(t, db);
    t.view.physicalSize = const Size(360, 800);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await t.pumpAndSettle();
    await manage(t);
    await tap(t, '筛选器');
    await t.tap(find.byTooltip('新建筛选器'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '大字');
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await tap(t, '保存');
    expect(TaskRepository(db).listSavedFilters().single.name, '大字');
  });
  testWidgets('看板勾选先回弹再移列，支持撤销', (t) async {
    final db = database();
    final repo = TaskRepository(db);
    final item = repo.createTask(const TaskDraft(title: '看板勾选'));
    final container = await launch(t, db);
    container
        .read(taskLocationProvider.notifier)
        .select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '看板');
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(repo.findById(item.id)!.completed, isTrue);
    expect(find.byKey(const ValueKey('completion-pop')), findsOneWidget);
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(find.text('看板勾选'), findsNothing);
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.isOpen, isTrue);
  });
}
