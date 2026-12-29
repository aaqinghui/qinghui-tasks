import 'dart:convert';
import 'dart:io';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/weekly_review.dart';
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
  for (final label in ['任务', '矩阵', '日历']) {
    testWidgets('更多模式直接重选退出搜索 $label', (t) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      await _pumpApp(
        t,
        db,
        initialValues: const {'shell.main_tabs_mode': 'more'},
      );
      await _openSearch(t, label);
      final input = find.byKey(ValueKey(_searchInputKey(label)));
      expect(input, findsOneWidget);
      await t.tap(_bottomTab(label));
      await t.pumpAndSettle();
      expect(input, findsNothing);
    });
  }
  testWidgets('从更多选择当前矩阵不退出搜索', (t) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final prefs = await _pumpApp(
      t,
      db,
      initialValues: const {
        'shell.main_tab': 'matrix',
        'shell.main_tabs_mode': 'more',
        'shell.main_tabs': ['tasks', 'mine', 'calendar', 'assistant', 'matrix'],
      },
    );
    await t.tap(find.byTooltip('搜索任务'));
    await t.pumpAndSettle();
    await t.tap(_bottomTab('更多'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(MainMorePanel),
        matching: find.text('矩阵'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('matrix-search-input')), findsOneWidget);
    expect(prefs.getString('shell.main_tab'), 'matrix');
  });
  testWidgets(
    'one local ID survives page changes, edit, undo, trash and reopen',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync('qinghui-pages-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final path = '${directory.path}/tasks.db';
      var db = QhDatabase.open(path);
      addTearDown(() => db.close());
      await _pumpApp(tester, db);
      final repo = TaskRepository(db);
      Future<void> tab(String label) async {
        await tester.tap(_bottomTab(label));
        await tester.pumpAndSettle();
      }

      // Prime the calendar before the first save to exercise cache invalidation.
      await tab('日历');
      await tab('任务');
      await tester.tap(find.byTooltip('添加任务'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('task-editor-title')),
        '首页核验事项',
      );
      await tester.tap(find.byKey(const ValueKey('task-editor-save')));
      await tester.pumpAndSettle();
      final first = repo.listActive().single;
      expect(first.dueDate, dateOnly(DateTime.now()));
      for (final label in ['日历', '矩阵', '任务']) {
        await tab(label);
        expect(
          find.textContaining(first.title, findRichText: true),
          findsWidgets,
        );
      }
      await tester.tap(find.text(first.title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(first.title).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('task-editor-title')),
        '更新后的事项',
      );
      await tester.tap(find.byKey(const ValueKey('task-editor-save')));
      await tester.pumpAndSettle();
      final edited = repo.findById(first.id)!;
      expect(edited.title, '更新后的事项');
      await _openSearch(tester, '任务');
      await _enterSearchQuery(tester, '任务', '更新后');
      expect(find.text(edited.title), findsOneWidget);
      await tester.tap(find.byTooltip('关闭搜索'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('task-checkbox-false')));
      await tester.pump(const Duration(milliseconds: 420));
      await tester.pumpAndSettle();
      expect(repo.findById(first.id)!.completed, isTrue);
      expect(
        WeeklyReviewProjector.build(
          repo.listActive(),
          weekStart: DateTime.now(),
        ).groups.single.completed.single.task.id,
        first.id,
      );
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(repo.findById(first.id)!.isOpen, isTrue);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(QinghuiApp)),
      );
      final controller = container.read(taskControllerProvider.notifier);
      await tab('日历');
      expect(
        find.textContaining(edited.title, findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining(first.title, findRichText: true),
        findsNothing,
      );
      controller.moveToTrash(first.id);
      await tester.pumpAndSettle();
      expect(repo.listTrash().single.id, first.id);
      expect(
        find.textContaining(edited.title, findRichText: true),
        findsNothing,
      );
      await tab('矩阵');
      expect(
        find.textContaining(edited.title, findRichText: true),
        findsNothing,
      );
      controller.restoreFromTrash(first.id);
      await tester.pumpAndSettle();
      expect(
        find.textContaining(edited.title, findRichText: true),
        findsWidgets,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      db.close();
      db = QhDatabase.open(path);
      await _pumpApp(tester, db);
      final restored = TaskRepository(db);
      expect(restored.listActive().single.id, first.id);
      expect(restored.listTrash(), isEmpty);
      expect(find.text(edited.title), findsOneWidget);
    },
  );

  testWidgets(
    'reopening one instance keeps it visible in matrix and calendar search',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final today = dateOnly(DateTime.now());
      final task = repo.createTask(
        TaskDraft(
          title: '重开一项',
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      repo.setCompleted(task.id, true);
      repo.setOccurrenceCompleted(task.id, isoDate(today), false);
      await _pumpApp(tester, db);
      for (final label in ['日历', '矩阵']) {
        await tester.tap(_bottomTab(label));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(task.title, findRichText: true),
          findsWidgets,
          reason: '$label normal view',
        );
        await _openSearch(tester, label);
        // A full-title query would match the input itself on an empty page.
        await _enterSearchQuery(tester, label, '重开');
        expect(
          find.textContaining(task.title, findRichText: true),
          findsWidgets,
          reason: label,
        );
        await tester.tap(_bottomTab(label));
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('从我的侧栏打开搜索，浏览清单后返回到原搜索和侧栏', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final p = repo.createProject(name: '毕业设计');
    repo.createTask(TaskDraft(title: '整理资料', projectId: p.id));
    final prefs = await _pumpApp(tester, db);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.byTooltip('搜索任务'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('当前范围'), findsNothing);
    expect(find.byTooltip('筛选搜索结果'), findsOneWidget);
    await _enterSearchQuery(tester, '任务', '毕业');
    await tester.tap(find.text('毕业设计'));
    await tester.pumpAndSettle();
    expect(find.text('整理资料'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('task-search-input')))
          .controller!
          .text,
      '毕业',
    );
    await tester.tap(find.byTooltip('关闭搜索'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    expect(prefs.getString('shell.main_tab'), 'mine');
    expect(prefs.getString('tasks.location'), isNull);
  });

  testWidgets('侧栏搜索固定搜全清单，筛选面板不再出现范围开关', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final project = repo.createProject(name: '范围清单');
    repo.createTask(TaskDraft(title: '范围搜索任务', projectId: project.id));
    await _pumpApp(tester, db);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.byTooltip('搜索任务'),
      ),
    );
    await tester.pumpAndSettle();
    await _enterSearchQuery(tester, '任务', '范围搜索');
    expect(find.text('范围搜索任务'), findsOneWidget);
    await tester.tap(find.byTooltip('筛选搜索结果'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-view-scope')), findsNothing);
    expect(find.textContaining('仅搜'), findsNothing);
    expect(find.text('更多条件'), findsOneWidget);
    await tester.tap(find.text('更多条件'));
    await tester.pumpAndSettle();
    expect(find.text('分类'), findsOneWidget);
    expect(find.text('标签'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('范围搜索任务'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭搜索'));
    await tester.pumpAndSettle();
  });

  testWidgets('打开清单搜索结果后清空的列表筛选会持久化，重启不复活', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final source = repo.createProject(name: '来源清单');
    final target = repo.createProject(name: '目标清单');
    repo.createTask(
      TaskDraft(
        title: '目标高优先级',
        projectId: target.id,
        priority: TaskPriority.high,
      ),
    );
    repo.createTask(
      TaskDraft(
        title: '目标低优先级',
        projectId: target.id,
        priority: TaskPriority.low,
      ),
    );
    final prefs = await _pumpApp(
      tester,
      db,
      initialValues: {
        'tasks.location': encodeTaskLocation(TaskLocation.project(source.id)),
        'tasks.list_criteria': jsonEncode(
          const TaskFilterCriteria(priority: 'high').toJson(),
        ),
      },
    );
    expect(find.text('目标高优先级'), findsNothing);
    await _openSearch(tester, '任务');
    await _enterSearchQuery(tester, '任务', '目标清单');
    await tester.tap(find.text('目标清单').last);
    await tester.pumpAndSettle();
    expect(find.text('目标高优先级'), findsOneWidget);
    expect(find.text('目标低优先级'), findsOneWidget);
    final storedLocation = prefs.getString('tasks.location')!;
    final storedCriteria = prefs.getString('tasks.list_criteria')!;
    expect(storedLocation, contains(target.id));
    expect(
      TaskFilterCriteria.fromJson(
        jsonDecode(storedCriteria) as Map<String, dynamic>,
      ).priority,
      TaskFilterCriteria.all,
    );

    await tester.pumpWidget(const SizedBox());
    await _pumpApp(
      tester,
      db,
      initialValues: {
        'tasks.location': storedLocation,
        'tasks.list_criteria': storedCriteria,
      },
    );
    expect(find.text('目标高优先级'), findsOneWidget);
    expect(find.text('目标低优先级'), findsOneWidget);
  });

  testWidgets('搜索中可切换排序方式', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final today = dateOnly(DateTime.now());
    final tomorrow = addCalendarDays(today, 1);
    repo.createTask(
      TaskDraft(title: '排序样本甲', dueDate: tomorrow, priority: TaskPriority.high),
    );
    repo.createTask(
      TaskDraft(title: '排序样本乙', dueDate: today, priority: TaskPriority.low),
    );
    await _pumpApp(tester, db);
    await _openSearch(tester, '任务');
    await _enterSearchQuery(tester, '任务', '排序样本');
    double topOf(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(topOf('排序样本乙'), lessThan(topOf('排序样本甲')));
    await tester.tap(find.byTooltip('排序方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('优先级').last);
    await tester.pumpAndSettle();
    expect(topOf('排序样本甲'), lessThan(topOf('排序样本乙')));
  });

  testWidgets('临时搜索条件可单独清除，取消和退出不写列表偏好', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final project = repo.createProject(name: '论文清单');
    repo.createTask(TaskDraft(title: '阅读论文', projectId: project.id));
    repo.createTask(const TaskDraft(title: '论文笔记'));
    final prefs = await _pumpApp(tester, db);
    await _openSearch(tester, '任务');
    expect(find.text('全部清单'), findsNothing);
    expect(find.byTooltip('更多操作'), findsNothing);
    for (final action in ['取消', '应用']) {
      await tester.tap(find.byTooltip('筛选搜索结果'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '论文清单'));
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.text('阅读论文'), action == '应用' ? findsOneWidget : findsNothing);
    }
    await _enterSearchQuery(tester, '任务', '论文');
    expect(find.text('论文笔记'), findsNothing);
    expect(find.text('清单'), findsNothing);
    await tester.tap(find.byTooltip('移除论文清单'));
    await tester.pumpAndSettle();
    expect(find.text('阅读论文'), findsOneWidget);
    expect(find.text('论文笔记'), findsOneWidget);
    expect(find.text('清单'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(prefs.getString('tasks.list_criteria'), isNull);
    expect(prefs.getString('tasks.inbox_criteria'), isNull);
  });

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
      if (source == '任务') {
        await tester.tap(find.byTooltip('筛选搜索结果'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-view-scope')));
        await tester.tap(find.text('应用'));
      } else {
        await tester.tap(find.text('当前范围'));
      }
      await tester.pumpAndSettle();
      expect(find.text('范围任务'), findsOneWidget);
      if (source == '任务') {
        await tester.tap(find.byTooltip('移除今天'));
      } else {
        await tester.tap(find.text('全部清单'));
      }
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
