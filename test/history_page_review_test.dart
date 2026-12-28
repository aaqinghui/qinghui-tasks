import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/features/activity/activity_page.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  testWidgets('11 confirmation expires exactly at the text deadline', (
    tester,
  ) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    var now = DateTime.utc(2026, 1, 1);
    final repo = TaskRepository(db, clock: () => now);
    final t = repo.createTask(const TaskDraft(title: '验证', note: '过期前原文'));
    repo.saveTask(t.copyWith(note: '改后'));
    now = now
        .add(const Duration(days: 30))
        .subtract(const Duration(milliseconds: 1));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          qhDatabaseProvider.overrideWithValue(db),
          taskRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: QhTheme.light(),
          home: TaskActivityPage(taskId: t.id),
        ),
      ),
    );
    await tester.tap(find.text('我修改了描述'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('恢复修改前的描述'));
    await tester.tap(find.text('恢复修改前的描述'));
    await tester.pumpAndSettle();
    expect(find.text('确认恢复'), findsOneWidget);
    now = now.add(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('确认恢复'), findsNothing);
    expect(find.text('过期前原文', findRichText: true), findsNothing);
  });
  Future<ProviderContainer> show(
    WidgetTester tester,
    QhDatabase db,
    Widget child,
  ) async {
    final container = ProviderContainer(
      overrides: [qhDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: QhTheme.light(), home: child),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('18 page two survives detail, return and background insertion', (
    tester,
  ) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    for (var i = 0; i < 45; i++) {
      repo.createTask(TaskDraft(title: '任务-$i-详情'));
    }
    final container = await show(tester, db, const TaskActivityPage());
    await tester.scrollUntilVisible(find.text('加载更多'), 460);
    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();
    final anchor = find.text('任务-14-详情');
    await tester.ensureVisible(anchor);
    await tester.pumpAndSettle();
    final tile = find.ancestor(of: anchor, matching: find.byType(ListTile));
    await Scrollable.ensureVisible(tester.element(tile), alignment: 0.4);
    await tester.pumpAndSettle();
    final pos = tester.getTopLeft(anchor).dy;
    await tester.tap(find.descendant(of: tile, matching: find.text('我创建了任务')));
    await tester.pumpAndSettle();
    expect(find.text('动态详情'), findsOneWidget);
    container
        .read(taskControllerProvider.notifier)
        .createTask(const TaskDraft(title: '晚到的记录'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(anchor, findsOneWidget);
    expect(tester.getTopLeft(anchor).dy, closeTo(pos, 2));
    expect(find.byTooltip('有新动态'), findsOneWidget);
  });
  testWidgets(
    '16 unknown legacy creation and instance completion do not invent timestamps',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final task = repo.createTask(const TaskDraft(title: '旧任务'));
      db.raw.execute('DELETE FROM task_history_events');
      db.raw.execute(
        "UPDATE tasks SET created_at=0,repeat_kind='daily',due_date='2026-01-01'",
      );
      db.raw.execute(
        "INSERT INTO task_occurrence_completions(task_id, occurrence_date, historical_time) VALUES(?, '2026-01-02', 1000)",
        [task.id],
      );
      await show(tester, db, TaskActivityPage(taskId: task.id));
      expect(find.textContaining('1970'), findsNothing);
      expect(find.text('创建时间未知'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await show(
        tester,
        db,
        TaskActivityPage(taskId: task.id, originalDate: '2026-01-02'),
      );
      expect(find.text('已完成，时间未知'), findsOneWidget);
    },
  );
}
