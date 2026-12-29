import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
import 'package:qinghui_tasks/design/qh_appearance.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/domain/models/appearance.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/appearance_codec.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/features/tasks/quick_add_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _codec = AppearanceCodec(qhAppearanceCatalog);

Future<void> _pumpApp(
  WidgetTester tester, {
  required QhDatabase database,
  required AppearanceConfig appearance,
  Map<String, Object> extra = const {},
  Size size = const Size(1000, 1800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({
    'appearance.rules_v2': _codec.write(appearance),
    ...extra,
  });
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
  testWidgets('calendar page override applies dense timeline on real page', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'calendar': AppearanceLayer(layout: {'timeline': 'dense'}),
      },
    );
    await _pumpApp(
      tester,
      database: database,
      appearance: config,
      extra: const {'calendar.mode': 'day'},
    );
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();

    final today = dateOnly(DateTime.now());
    final hour = find.byKey(ValueKey('timeline-hour-${isoDate(today)}-12'));
    expect(hour, findsOneWidget);
    expect(tester.getSize(hour).height, QhControl.timelineHourHeightDense);
  });

  testWidgets('calendar month order moves summary below grid when grid first', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'calendar': AppearanceLayer(
          orders: {
            'calendar': ['grid', 'summary'],
          },
        ),
      },
    );
    await _pumpApp(
      tester,
      database: database,
      appearance: config,
      extra: const {'calendar.mode': 'month'},
    );
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();

    final summary = find.text('日程月历 · 0 项待完成');
    expect(summary, findsOneWidget);
    expect(find.textContaining('月视图 · 0 项'), findsNothing);
    final pager = find.byKey(const ValueKey('calendar-month-pager'));
    expect(pager, findsOneWidget);
    expect(
      tester.getTopLeft(summary).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(pager).dy),
    );
  });

  testWidgets('calendar filter actions follow page actions layout', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'calendar': AppearanceLayer(layout: {'actions': 'top'}),
      },
    );
    await _pumpApp(tester, database: database, appearance: config);
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-filter-menu-item')));
    await tester.pumpAndSettle();

    final apply = find.byKey(const ValueKey('calendar-filter-apply'));
    final firstOption = find.byKey(const ValueKey('calendar-filter-all'));
    expect(apply, findsOneWidget);
    expect(firstOption, findsOneWidget);
    expect(
      tester.getTopLeft(apply).dy,
      lessThan(tester.getTopLeft(firstOption).dy),
    );
  });

  testWidgets('matrix filter actions follow page actions layout', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'matrix': AppearanceLayer(layout: {'actions': 'top'}),
      },
    );
    await _pumpApp(tester, database: database, appearance: config);
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('matrix-filter-button')));
    await tester.pumpAndSettle();

    final apply = find.byKey(const ValueKey('matrix-filter-apply'));
    final firstOption = find.byKey(const ValueKey('matrix-filter-all'));
    expect(apply, findsOneWidget);
    expect(firstOption, findsOneWidget);
    expect(
      tester.getTopLeft(apply).dy,
      lessThan(tester.getTopLeft(firstOption).dy),
    );
  });

  testWidgets('task scene order controls today group sequence', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final repository = TaskRepository(database);
    repository.createTask(TaskDraft(title: '进行中任务', dueDate: today));
    final done = repository.createTask(
      TaskDraft(title: '已完成任务', dueDate: today),
    );
    repository.setCompleted(done.id, true);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'today': AppearanceLayer(
          orders: {
            'today': ['group2', 'group1'],
          },
        ),
      },
    );
    await _pumpApp(
      tester,
      database: database,
      appearance: config,
      extra: const {'tasks.completed_mode': 'show'},
    );

    expect(find.text('已完成任务'), findsOneWidget);
    expect(find.text('进行中任务'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('已完成任务')).dy,
      lessThan(tester.getTopLeft(find.text('进行中任务')).dy),
    );
  });

  testWidgets('matrix page override applies sections layout on real page', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'matrix': AppearanceLayer(layout: {'matrix': 'sections'}),
      },
    );
    await _pumpApp(tester, database: database, appearance: config);
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();

    final first = find.text('重要且紧急');
    final second = find.text('重要不紧急');
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    expect(
      tester.getTopLeft(second).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
  });
  testWidgets('search layout uses search page instead of host page', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'search': AppearanceLayer(layout: {'search': 'inline'}),
        'calendar': AppearanceLayer(layout: {'search': 'tabs'}),
      },
    );
    await _pumpApp(tester, database: database, appearance: config);
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('日历视图与更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendar-menu-search')));
    await tester.pumpAndSettle();

    final field = find.byKey(const ValueKey('calendar-search-input'));
    final scope = find.byType(QhSearchScopeControl);
    expect(field, findsOneWidget);
    expect(scope, findsOneWidget);
    final fieldRect = tester.getRect(field);
    final scopeRect = tester.getRect(scope);
    expect(scopeRect.left, greaterThan(fieldRect.right));
    expect(scopeRect.top, lessThan(fieldRect.bottom));
  });

  testWidgets('scope-limited search follows the current page scene', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final repository = TaskRepository(database);
    repository.createTask(TaskDraft(title: '范围待办', dueDate: today));
    final done = repository.createTask(
      TaskDraft(title: '范围完成', dueDate: today),
    );
    repository.setCompleted(done.id, true);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'today': AppearanceLayer(
          orders: {
            'today': ['group2', 'group1'],
          },
        ),
      },
    );
    await _pumpApp(
      tester,
      database: database,
      appearance: config,
      extra: const {'tasks.completed_mode': 'show'},
    );
    await tester.tap(find.byTooltip('搜索任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('筛选搜索结果'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('search-view-scope')));
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-search-input')),
      '范围',
    );
    await tester.pumpAndSettle();

    expect(find.text('范围待办'), findsOneWidget);
    expect(find.text('范围完成'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('范围完成')).dy,
      lessThan(tester.getTopLeft(find.text('范围待办')).dy),
    );
  });

  testWidgets('任务页顶部更多操作尊重底部菜单偏好', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    await _pumpApp(
      tester,
      database: db,
      appearance: const AppearanceConfig(
        preset: 'calm',
        pages: {
          'today': AppearanceLayer(layout: {'menupos': 'bottom'}),
        },
      ),
    );
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('每周回顾'),
      ),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('紧凑录入保留右侧添加位置，键盘开合不重排图标和输入框', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(
      tester,
      database: database,
      appearance: const AppearanceConfig(preset: 'compact'),
      size: const Size(390, 844),
    );
    showQuickAddSheet(
      tester.element(find.byType(Scaffold).first),
      initialText: '准备行程',
    );
    await tester.pumpAndSettle();
    final submit = find.byKey(const ValueKey('quick-add-submit'));
    final input = find.byKey(const ValueKey('quick-add-input'));
    final tools = find.byKey(const ValueKey('quick-add-tools'));
    final bounds = tester.getRect(submit);
    final text = tester.getRect(input);
    final center = tester.getCenter(tools);
    expect(bounds.right, closeTo(text.right, 1));
    expect(bounds.width, lessThan(text.width));
    expect(tester.getSize(tools).height, 48);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(submit).bottom, lessThanOrEqualTo(544));
    expect(tester.getRect(submit).size, bounds.size);
    expect(tester.getCenter(tools).dx, center.dx);
    expect(tester.getRect(input).size, text.size);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.getRect(submit), bounds);
    expect(tester.getCenter(tools), center);
    expect(tester.widget<TextField>(input).controller!.text, '准备行程');
    expect(TaskRepository(database).listActive(), isEmpty);
  });

  testWidgets('quick add menus follow today page scope', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'today': AppearanceLayer(layout: {'menupos': 'bottom'}),
      },
    );
    await _pumpApp(tester, database: database, appearance: config);
    showQuickAddSheet(tester.element(find.byType(Scaffold).first));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('优先级，未设置'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNWidgets(2));
    expect(find.text('高优先级'), findsOneWidget);
  });

  testWidgets('editor dialogs keep editor page appearance scope', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final today = dateOnly(DateTime.now());
    final repository = TaskRepository(database);
    repository.createTask(TaskDraft(title: '待删任务', dueDate: today));
    final config = const AppearanceConfig(
      preset: 'calm',
      pages: {
        'editor': AppearanceLayer(layout: {'dialog': 'stack'}),
      },
    );
    await _pumpApp(tester, database: database, appearance: config);
    await tester.tap(find.text('待删任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('更多设置'));
    await tester.pumpAndSettle();
    // Narrow peek menus keep the header uncovered and scroll the last action.
    await tester.ensureVisible(find.text('删除任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除任务'));
    await tester.pumpAndSettle();

    final cancel = find.text('取消');
    final delete = find.text('删除');
    expect(find.text('删除任务？'), findsOneWidget);
    expect(cancel, findsOneWidget);
    expect(delete, findsOneWidget);
    expect(
      tester.getTopLeft(cancel).dy,
      lessThan(tester.getTopLeft(delete).dy),
    );
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });
  testWidgets('matrix keeps two columns on narrow default text', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    const config = AppearanceConfig(preset: 'calm');
    await _pumpApp(
      tester,
      database: database,
      appearance: config,
      size: const Size(320, 900),
    );
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();

    final first = find.byKey(const ValueKey('matrix-importantUrgent'));
    final second = find.byKey(const ValueKey('matrix-importantLater'));
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    expect(
      tester.getTopLeft(second).dy,
      closeTo(tester.getTopLeft(first).dy, 0.01),
    );
    expect(
      tester.getTopLeft(second).dx,
      greaterThan(tester.getTopLeft(first).dx),
    );
  });

  testWidgets('matrix switches to one column at 1.75 text scale', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    const config = AppearanceConfig(preset: 'calm');
    await _pumpApp(
      tester,
      database: database,
      appearance: config,
      textScale: 1.75,
    );
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();

    final first = find.byKey(const ValueKey('matrix-importantUrgent'));
    final second = find.byKey(const ValueKey('matrix-importantLater'));
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    expect(
      tester.getTopLeft(second).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
    expect(
      tester.getTopLeft(second).dx,
      closeTo(tester.getTopLeft(first).dx, 0.01),
    );
  });

  testWidgets('matrix filter sheet caps height and uses clear/apply actions', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.resetPadding);
    const config = AppearanceConfig(preset: 'calm');
    await _pumpApp(
      tester,
      database: database,
      appearance: config,
      size: const Size(1000, 2000),
    );
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('matrix-filter-button')));
    await tester.pumpAndSettle();

    final root = find.byKey(const ValueKey('matrix-filter-sheet-root'));
    expect(root, findsOneWidget);
    final height = tester.getSize(root).height;
    expect(height, lessThanOrEqualTo(2000 * 0.84 + 0.01));
    expect(height, lessThan(2000 * 0.84));
    expect(find.text('清除筛选'), findsOneWidget);
    expect(find.byKey(const ValueKey('matrix-filter-clear')), findsOneWidget);
    expect(find.byKey(const ValueKey('matrix-filter-apply')), findsOneWidget);
    expect(find.text('取消'), findsNothing);
    expect(find.text('重置'), findsNothing);
    expect(
      tester
          .getBottomLeft(find.byKey(const ValueKey('matrix-filter-apply')))
          .dy,
      lessThanOrEqualTo(2000 - 34 + 0.01),
    );
    final focus = FocusManager.instance.primaryFocus;
    expect(focus, isNotNull);
    expect(
      focus!.context?.findAncestorWidgetOfExactType<IconButton>()?.tooltip,
      '关闭筛选',
    );
  });
  testWidgets('matrix filter sheet caps height above the keyboard', (
    tester,
  ) async {
    addTearDown(tester.view.resetViewInsets);
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    const config = AppearanceConfig(preset: 'calm');
    await _pumpApp(
      tester,
      database: database,
      appearance: config,
      size: const Size(1000, 1200),
    );
    await tester.tap(find.text('矩阵'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('matrix-filter-button')));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pumpAndSettle();
    final root = find.byKey(const ValueKey('matrix-filter-sheet-root'));
    expect(root, findsOneWidget);
    expect(tester.getSize(root).height, lessThanOrEqualTo(300 * 0.84 + 0.01));
  });
}
