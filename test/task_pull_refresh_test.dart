import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/features/tasks/task_pull_refresh.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Map<String, Object> initialValues = const {},
}) async {
  tester.view.physicalSize = const Size(400, 800);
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
  appRouter.go('/');
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty task page pulls to refresh from the blank area', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);

    expect(find.text('今天没有安排'), findsOneWidget);
    await tester.dragFrom(const Offset(200, 620), const Offset(0, 200));
    await tester.pumpAndSettle();

    expect(find.text('登录服务器后可以同步任务'), findsOneWidget);
    expect(find.text('同步设置'), findsOneWidget);
    await tester.tap(find.text('同步设置'));
    await tester.pumpAndSettle();
    expect(find.text('同步与备份'), findsOneWidget);
  });

  testWidgets('short task list pulls to refresh outside the card', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(
      TaskDraft(title: '唯一的任务', dueDate: dateOnly(DateTime.now())),
    );
    await _pumpApp(tester, database);

    expect(find.text('唯一的任务'), findsOneWidget);
    await tester.dragFrom(const Offset(200, 620), const Offset(0, 200));
    await tester.pumpAndSettle();

    expect(find.text('登录服务器后可以同步任务'), findsOneWidget);
  });

  testWidgets('manual sort disables task pull to refresh', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(
      tester,
      database,
      initialValues: {'tasks.sort_mode': 'manual'},
    );

    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收集箱').last);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(200, 620), const Offset(0, 200));
    await tester.pumpAndSettle();

    expect(find.text('登录服务器后可以同步任务'), findsNothing);
  });

  testWidgets('multi-select disables task pull to refresh', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.createTask(
      TaskDraft(title: '待选择任务', dueDate: dateOnly(DateTime.now())),
    );
    await _pumpApp(tester, database);

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('多选任务'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 项'), findsOneWidget);
    await tester.dragFrom(const Offset(200, 620), const Offset(0, 200));
    await tester.pumpAndSettle();

    expect(find.text('登录服务器后可以同步任务'), findsNothing);
  });

  testWidgets('login prompt auto dismisses instead of staying on screen', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);

    await tester.dragFrom(const Offset(200, 620), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(find.text('登录服务器后可以同步任务'), findsOneWidget);
    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.persist, isFalse);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('登录服务器后可以同步任务'), findsNothing);
  });

  testWidgets('a short pull does not trigger and resets the indicator', (
    tester,
  ) async {
    var refreshCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: Scaffold(
          body: TaskPullRefresh(
            enabled: true,
            onRefresh: () async => refreshCount++,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [SizedBox(height: 100, child: Text('内容'))],
            ),
          ),
        ),
      ),
    );

    await tester.dragFrom(const Offset(200, 560), const Offset(0, 30));
    await tester.pumpAndSettle();

    expect(refreshCount, 0);
    expect(find.text('同步中…'), findsNothing);
  });

  testWidgets('crossing the threshold keeps the refreshing pill until done', (
    tester,
  ) async {
    final gate = Completer<void>();
    var refreshCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: Scaffold(
          body: TaskPullRefresh(
            enabled: true,
            onRefresh: () {
              refreshCount++;
              return gate.future;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [SizedBox(height: 100, child: Text('内容'))],
            ),
          ),
        ),
      ),
    );

    await tester.dragFrom(const Offset(200, 560), const Offset(0, 160));
    await tester.pump();

    expect(refreshCount, 1);
    expect(find.text('同步中…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('同步中…'), findsNothing);
  });

  testWidgets('disabled pull surface ignores the drag', (tester) async {
    var refreshCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: Scaffold(
          body: TaskPullRefresh(
            enabled: false,
            onRefresh: () async => refreshCount++,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [SizedBox(height: 100, child: Text('内容'))],
            ),
          ),
        ),
      ),
    );

    await tester.dragFrom(const Offset(200, 560), const Offset(0, 160));
    await tester.pumpAndSettle();

    expect(refreshCount, 0);
    expect(find.text('同步中…'), findsNothing);
  });
}
