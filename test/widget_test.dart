import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/features/tasks/quick_add_sheet.dart';
import 'package:qinghui_tasks/features/tasks/completion_feedback.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('15 快速添加的同名待办保留各自勾选时间', (tester) async {
    tester.view.physicalSize = const Size(960, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: QhTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showQuickAddSheet(context),
                child: const Text('新建'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('新建'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('quick-add-input')), '出行');
    await tester.tap(find.bySemanticsLabel('添加待办').first);
    await tester.pumpAndSettle();
    for (int i = 0; i < 2; i++) {
      await tester.enterText(find.widgetWithText(TextField, '添加待办步骤'), '同名');
      await tester.tap(find.byTooltip('添加待办').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('完成').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-add-submit')));
    await tester.pumpAndSettle();
    final t = repo.listActive().single;
    final log = repo.activities(taskId: t.id, kinds: {'itemComplete'});
    expect(log, hasLength(2));
    expect(
      log.map((e) => e.itemId).toSet(),
      t.checklistItems.map((i) => i.id).toSet(),
    );
    expect(log.every((e) => !e.occurred.isAfter(e.committed)), isTrue);
  });
  testWidgets('creates a local task from the Android-style task detail sheet', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);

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

    expect(find.text('今天'), findsWidgets);
    expect(find.text('任务'), findsOneWidget);
    expect(find.text('矩阵'), findsOneWidget);
    expect(find.text('日历'), findsOneWidget);

    await tester.tap(find.byTooltip('添加任务'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-editor-title')),
      '整理方案',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();
    expect(find.text('整理方案'), findsOneWidget);

    final repository = TaskRepository(database);
    final checkbox = find.byKey(const ValueKey('task-checkbox-false'));
    final originalPosition = tester.getTopLeft(find.text('整理方案'));
    await tester.tap(checkbox);
    await tester.pump();

    expect(repository.listActive().single.completed, isTrue);
    expect(tester.getTopLeft(find.text('整理方案')), originalPosition);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == '正在完成：整理方案' &&
            widget.properties.checked == true &&
            widget.properties.enabled == false,
      ),
      findsOneWidget,
    );
    expect(find.text('撤销'), findsNothing);

    await tester.pump(const Duration(milliseconds: 420));
    await tester.pumpAndSettle();
    expect(find.text('已完成「整理方案」'), findsOneWidget);
    expect(
      tester
          .widget<TaskCompletionNotice>(find.byType(TaskCompletionNotice))
          .duration,
      const Duration(seconds: 4),
    );
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(repository.listActive().single.completed, isFalse);
    expect(checkbox, findsOneWidget);
  });

  testWidgets('quick add parses and saves all recognised fields', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
        ],
        child: MaterialApp(
          theme: QhTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showQuickAddSheet(context),
                  child: const Text('打开快速录入'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开快速录入'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('quick-add-input')),
      '今天下午三点整理方案 #工作 !高',
    );
    await tester.pump();
    expect(find.textContaining('高优先级'), findsOneWidget);
    final recognition = tester.widget<Text>(
      find.byKey(const ValueKey('quick-add-recognition')),
    );
    expect(recognition.data, contains('#工作'));
    final field = find.byKey(const ValueKey('quick-add-description'));
    await tester.enterText(field, '**开会**  \n');
    await tester.pumpAndSettle();
    expect(find.text('粗体'), findsNothing);
    expect(find.text('预览'), findsNothing);
    expect(find.text('待办位置'), findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, '**开会**  \n');
    expect(find.text('添加任务'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quick-add-submit')));
    await tester.pumpAndSettle();

    final created = repository.listActive().single;
    expect(created.title, '整理方案');
    expect(created.note, '**开会**  \n');
    expect(created.dueDate, dateOnly(DateTime.now()));
    expect(created.dueTimeMinutes, 15 * 60);
    expect(created.priority.name, 'high');
    final work = repository
        .listTags(projectId: created.projectId)
        .singleWhere((tag) => tag.name == '工作');
    expect(created.labels, [work.id]);
  });

  testWidgets('toggles lunar calendar display settings in preferences', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);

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

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('月视图显示'));
    await tester.pumpAndSettle();
    final lunarSwitch = find.widgetWithText(ListTile, '农历与节气');
    await tester.tap(lunarSwitch);
    await tester.pumpAndSettle();
    expect(preferences.getBool('calendar.show_lunar'), isTrue);

    final holidaysSwitch = find.widgetWithText(ListTile, '节假日');
    await tester.tap(holidaysSwitch);
    await tester.pumpAndSettle();
    expect(preferences.getBool('calendar.show_holidays'), isTrue);

    final observancesSwitch = find.widgetWithText(ListTile, '纪念日');
    await tester.tap(observancesSwitch);
    await tester.pumpAndSettle();
    expect(preferences.getBool('calendar.show_observances'), isTrue);
  });
}
