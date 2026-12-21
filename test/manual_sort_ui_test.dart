import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('reorders a visible sibling group without crossing projects', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final first = repository.createTask(const TaskDraft(title: '第一项'));
    final second = repository.createTask(const TaskDraft(title: '第二项'));
    final third = repository.createTask(const TaskDraft(title: '第三项'));
    repository.reorderTasks([first.id, second.id, third.id]);

    repository.reorderTaskGroup([third.id, first.id, second.id]);

    expect(
      repository
          .listActive()
          .where((task) => task.projectId == 'inbox')
          .map((task) => task.title),
      ['第三项', '第一项', '第二项'],
    );
    final otherProject = repository.createProject(name: '另一个清单');
    final other = repository.createTask(
      TaskDraft(title: '别处任务', projectId: otherProject.id),
    );
    expect(
      () => repository.reorderTaskGroup([third.id, other.id]),
      throwsA(isA<TaskValidationException>()),
    );
  });

  testWidgets('manual sort moves a task relative to the visible list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final first = repository.createTask(const TaskDraft(title: '第一项'));
    final second = repository.createTask(const TaskDraft(title: '第二项'));
    final third = repository.createTask(const TaskDraft(title: '第三项'));
    repository.reorderTasks([first.id, second.id, third.id]);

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
    await tester.tap(find.text('收集箱'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('排序方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('手动排序'));
    await tester.pumpAndSettle();

    final handles = find.byIcon(Symbols.drag_indicator_rounded);
    expect(handles, findsNWidgets(3));
    await tester.drag(handles.last, const Offset(0, -150));
    await tester.pumpAndSettle();

    final firstY = tester.getTopLeft(find.text('第一项')).dy;
    final secondY = tester.getTopLeft(find.text('第二项')).dy;
    final thirdY = tester.getTopLeft(find.text('第三项')).dy;
    expect(firstY, lessThan(thirdY));
    expect(thirdY, lessThan(secondY));
    expect(repository.findById(third.id)!.sortOrder, 1536);
    expect(find.text('已调整顺序'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(repository.findById(third.id)!.sortOrder, 3072);
    expect(find.text('已撤销本次操作'), findsOneWidget);
    final restoredSecondY = tester.getTopLeft(find.text('第二项')).dy;
    final restoredThirdY = tester.getTopLeft(find.text('第三项')).dy;
    expect(restoredSecondY, lessThan(restoredThirdY));
  });
}
