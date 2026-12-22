import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpApp(WidgetTester tester, QhDatabase database) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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
  appRouter.go('/');
  await tester.pumpAndSettle();
}

Future<void> _openArchive(WidgetTester tester) async {
  await tester.tap(find.byTooltip('打开清单导航'));
  await tester.pumpAndSettle();
  final entry = find.descendant(
    of: find.byType(Drawer),
    matching: find.text('已完成'),
  );
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('archive resolves tag names from the task project cache', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final project = repository.createProject(name: '归档清单');
    final other = repository.createProject(name: '其他清单');
    final ownTag = repository.saveTag(projectId: project.id, name: '项目标签');
    final foreignTag = repository.saveTag(projectId: other.id, name: '他项目标签');
    final own = repository.createTask(
      TaskDraft(title: '归档标签任务', projectId: project.id, labels: [ownTag.id]),
    );
    repository.setCompleted(own.id, true);
    final foreign = repository.createTask(
      TaskDraft(
        title: '跨清单标签任务',
        projectId: project.id,
        labels: [foreignTag.id],
      ),
    );
    repository.setCompleted(foreign.id, true);

    await _pumpApp(tester, database);
    await _openArchive(tester);

    expect(find.text('#项目标签'), findsOneWidget);
    expect(find.text('#他项目标签'), findsNothing);
    expect(find.text('#${foreignTag.id}'), findsOneWidget);
  });

  testWidgets('archive delete action reuses the shared confirmation dialog', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(TaskDraft(title: '归档删除任务'));
    repository.setCompleted(task.id, true);

    await _pumpApp(tester, database);
    await _openArchive(tester);
    await tester.longPress(find.text('归档删除任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除任务'));
    await tester.pumpAndSettle();

    expect(find.text('删除任务？'), findsOneWidget);
    expect(find.text('删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(repository.findById(task.id)!.deleted, isFalse);

    await tester.longPress(find.text('归档删除任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '删除'));
    await tester.pumpAndSettle();
    expect(repository.findById(task.id)!.deleted, isTrue);
    expect(find.text('还没有已完成任务'), findsOneWidget);
  });

  testWidgets('archive repeating task uses series deletion wording', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(
      TaskDraft(
        title: '归档重复任务',
        dueDate: dateOnly(DateTime.now()),
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repository.setCompleted(task.id, true);

    await _pumpApp(tester, database);
    await _openArchive(tester);
    await tester.longPress(find.text('归档重复任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除重复系列'));
    await tester.pumpAndSettle();
    expect(find.text('删除重复系列？'), findsOneWidget);
    expect(find.text('这会删除「归档重复任务」的整个重复系列，其他日期也不会再出现。'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(repository.findById(task.id)!.deleted, isFalse);
  });
}
