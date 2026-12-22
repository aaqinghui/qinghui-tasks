import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/features/settings/trash_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _pumpTrash(
  WidgetTester tester,
  QhDatabase database,
) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
      ],
      child: MaterialApp(theme: QhTheme.light(), home: const TrashPage()),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(TrashPage)));
}

void main() {
  testWidgets('loads the next 50 trash rows and can undo batch purge', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    for (var index = 0; index < 51; index++) {
      final task = repository.createTask(TaskDraft(title: '已删除任务 $index'));
      repository.moveToTrash(task.id);
    }
    final hidden = repository.listTrash().last.title;
    await _pumpTrash(tester, database);
    final more = find.text('显示更多');
    await tester.scrollUntilVisible(more, 500);
    expect(find.text(hidden), findsNothing);
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(hidden), 200);
    expect(find.text(hidden), findsOneWidget);
    expect(more, findsNothing);

    await tester.tap(find.text('多选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    final delete = find.widgetWithText(FilledButton, '删除 51 项');
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(repository.listTrash(), hasLength(51));
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '删除 51 项'));
    await tester.pumpAndSettle();
    expect(repository.listTrash(), isEmpty);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(repository.listTrash(), hasLength(51));
    expect(repository.listActive(), isEmpty);
  });

  testWidgets('drops a selected row restored from a different entry point', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(const TaskDraft(title: '准备恢复'));
    repository.moveToTrash(task.id);
    final container = await _pumpTrash(tester, database);
    await tester.tap(find.text('多选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('准备恢复'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 项'), findsOneWidget);

    container.read(taskControllerProvider.notifier).restoreFromTrash(task.id);
    await tester.pumpAndSettle();
    expect(find.text('已选 1 项'), findsNothing);
    expect(find.text('没有最近删除的任务。'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(repository.listActive().single.id, task.id);
  });
}
