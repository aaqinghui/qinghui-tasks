// Drive the real task list with an in-memory database. Observe both the
// painted journey and the durable task, including distinct occurrence keys.
// No animation clock is substituted for the Flutter frame clock.
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

import 'task_interactions_test.dart' show database, launch, tap;

Finder row(Task task) => find.byKey(ValueKey('task-row-${task.id}-'));
Finder check(Task task) =>
    find.descendant(of: row(task), matching: find.byType(QhTaskCheckbox));
Finder flight(Task task) => find.byKey(ValueKey('task-flight-${task.id}:'));
Finder landing(Task task) => find.byKey(ValueKey('task-arrival-${task.id}:'));
Duration ms(int value) => Duration(milliseconds: value);

Future<({TaskRepository repo, Task item})> start(
  WidgetTester t, {
  bool done = false,
}) async {
  final db = database(), repo = TaskRepository(db);
  final day = DateTime.now();
  Task add(String title, int hour) => repo.createTask(
    TaskDraft(title: title, dueDate: day, dueTimeMinutes: hour * 60),
  );
  repo.setCompleted(add('晨间已完成', 8).id, true);
  add('整理反馈', 9);
  final item = add('发送报价', 11);
  if (done) repo.setCompleted(item.id, true);
  repo.setCompleted(add('午间已完成', 12).id, true);
  add('取照片', 15);
  await launch(t, db, mode: 'show');
  return (repo: repo, item: item);
}

void main() {
  for (final restoring in [false, true]) {
    testWidgets('真实排序中间行双向移动，落位后撤销 restoring=$restoring', (t) async {
      final (:repo, :item) = await start(t, done: restoring);
      final origin = t.getTopLeft(row(item)).dy;
      await t.tap(check(item));
      await t.pump();
      expect(repo.findById(item.id)!.completed, !restoring);
      expect(find.text('撤销'), findsOneWidget);
      await t.pump(ms(100));
      expect(t.getTopLeft(row(item)).dy, closeTo(origin, 1));
      expect(
        find.byKey(const ValueKey('completion-pop')),
        restoring ? findsNothing : findsOneWidget,
      );
      await t.pump(ms(restoring ? 80 : 320));
      await t.pump();
      await t.pump(ms(110));
      expect(flight(item), findsOneWidget);
      expect(
        find.descendant(
          of: flight(item),
          matching: find.byType(QhTaskCheckbox),
        ),
        findsOneWidget,
      );
      final middle = t.getTopLeft(flight(item)).dy;
      await t.pumpAndSettle();
      final target = t.getTopLeft(row(item)).dy;
      expect(
        middle,
        restoring
            ? inExclusiveRange(target, origin)
            : inExclusiveRange(origin, target),
      );
      expect(
        t.getTopLeft(find.text(restoring ? '整理反馈' : '晨间已完成')).dy,
        lessThan(target),
      );
      expect(
        t.getTopLeft(find.text(restoring ? '取照片' : '午间已完成')).dy,
        greaterThan(target),
      );
      expect(find.text(item.title), findsOneWidget);
      await t.tap(find.text('撤销'));
      await t.pump();
      await t.pump(ms(110));
      expect(repo.findById(item.id)!.completed, restoring);
      expect(
        t.getTopLeft(flight(item)).dy,
        restoring
            ? inExclusiveRange(target, origin)
            : inExclusiveRange(origin, target),
      );
      await t.pumpAndSettle();
      expect(t.getTopLeft(row(item)).dy, closeTo(origin, 1));
      expect(find.text(item.title), findsOneWidget);
      expect(find.text('撤销'), findsNothing);
    });
  }

  testWidgets('按下滑出取消、停留期撤销和飞行折返不闪回起点', (t) async {
    final (:repo, :item) = await start(t);
    final origin = t.getTopLeft(row(item)).dy;
    final gesture = await t.startGesture(t.getCenter(check(item)));
    await t.pump(ms(110));
    await gesture.moveBy(const Offset(70, 0));
    await gesture.up();
    await t.pumpAndSettle();
    expect(repo.findById(item.id)!.completed, isFalse);
    expect(find.text('撤销'), findsNothing);
    await t.tap(check(item));
    await t.pump(ms(90));
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.isOpen, isTrue);
    expect(flight(item), findsNothing);
    await t.tap(check(item));
    await t.pump();
    await t.pump(ms(420));
    await t.pump();
    await t.pump(ms(130));
    final turn = t.getTopLeft(flight(item)).dy;
    expect(turn, greaterThan(origin + 20));
    await t.tap(find.text('撤销'));
    await t.pump();
    expect(t.getTopLeft(flight(item)).dy, closeTo(turn, 2));
    await t.pump(ms(65));
    expect(t.getTopLeft(flight(item)).dy, inExclusiveRange(origin, turn));
    await t.pumpAndSettle();
    expect(flight(item), findsNothing);
    expect(t.getTopLeft(row(item)).dy, closeTo(origin, 1));
    expect(repo.findById(item.id)!.completed, isFalse);
  });

  testWidgets('落位才开始高亮，150 毫秒后淡出，600 毫秒退净，撤销仍在', (t) async {
    final (:repo, :item) = await start(t);
    double opacity() => t.widget<FadeTransition>(landing(item)).opacity.value;
    await t.tap(check(item));
    await t.pump();
    await t.pump(ms(420));
    await t.pump();
    await t.pump(ms(220));
    await t.pump();
    expect(opacity(), 1);
    await t.pump(ms(150));
    expect(opacity(), 1);
    await t.pump(ms(225));
    expect(opacity(), inExclusiveRange(.0, 1));
    await t.pump(ms(225));
    expect(opacity(), 0);
    await t.pump(ms(2400));
    expect(find.text('撤销').hitTestable(), findsOneWidget);
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.isOpen, isTrue);
  });

  testWidgets('连续两行各自计时，撤销只恢复最后一条', (t) async {
    final (:repo, :item) = await start(t);
    final second = repo.listActive().firstWhere((r) => r.title == '取照片');
    await t.tap(check(item));
    await t.pump();
    await t.pump(ms(220));
    await t.tap(check(second));
    await t.pump();
    await t.pump(ms(200));
    await t.pump();
    await t.pump(ms(220));
    await t.pump();
    await t.pump(ms(220));
    await t.pump();
    expect(
      t.widget<FadeTransition>(landing(item)).opacity.value,
      inExclusiveRange(.0, 1),
    );
    expect(t.widget<FadeTransition>(landing(second)).opacity.value, 1);
    await tap(t, '撤销');
    expect(repo.findById(second.id)!.isOpen, isTrue);
    expect(repo.findById(item.id)!.completed, isTrue);
  });

  testWidgets('重复任务恢复和撤销仅改当天实例', (t) async {
    final db = database(),
        repo = TaskRepository(db),
        day = dateOnly(DateTime.now());
    final item = repo.createTask(
      TaskDraft(title: '同名晨读', dueDate: day, repeatKind: TaskRepeatKind.daily),
    );
    final date = isoDate(day), next = isoDate(addCalendarDays(day, 1));
    repo.setOccurrenceCompleted(item.id, date, true);
    repo.setOccurrenceCompleted(item.id, next, true);
    await launch(t, db, mode: 'show');
    await t.tap(find.byKey(const ValueKey('task-checkbox-true')));
    await t.pump();
    await t.pump(ms(185));
    await t.pumpAndSettle();
    expect(repo.findById(item.id)!.completedOccurrences, {next});
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.completedOccurrences, {date, next});
    expect(repo.findById(item.id)!.isOpen, isTrue);
  });

  testWidgets('撤销恢复保留原完成时刻和待同步状态', (t) async {
    final db = database();
    final then = DateTime.utc(2026, 2, 4, 10, 11);
    final repo = TaskRepository(db, clock: () => then);
    final item = repo.createTask(
      TaskDraft(title: '核对时刻', dueDate: DateTime.now()),
    );
    repo.setCompleted(item.id, true);
    repo.markMutationsDone(
      repo.pendingMutations().map((r) => r['mutation_id'] as String),
    );
    await launch(t, db, mode: 'show');
    await t.tap(check(item));
    await t.pump();
    await t.pump(ms(180));
    await t.pumpAndSettle();
    await tap(t, '撤销');
    final saved = repo.findById(item.id)!;
    expect(saved.completedAt!.toUtc(), then);
    expect(saved.completed, isTrue);
    expect(repo.pendingMutations(), isNotEmpty);
  });

  testWidgets('失败时原地重试，恢复后的旧撤销不能覆盖后续编辑', (t) async {
    final db = database(), repo = TaskRepository(db);
    final item = repo.createTask(
      TaskDraft(title: '原任务', dueDate: DateTime.now()),
    );
    await launch(t, db, mode: 'show');
    db.raw.execute(
      "CREATE TRIGGER fail_once BEFORE UPDATE ON tasks BEGIN SELECT RAISE(ABORT, 'busy'); END",
    );
    await t.tap(check(item));
    await t.pumpAndSettle();
    expect(repo.findById(item.id)!.isOpen, isTrue);
    expect(flight(item), findsNothing);
    expect(find.byKey(const ValueKey('completion-pop')), findsNothing);
    db.raw.execute('DROP TRIGGER fail_once');
    await t.tap(find.text('重试'));
    await t.pump();
    await t.pump(ms(420));
    await t.pumpAndSettle();
    expect(repo.findById(item.id)!.completed, isTrue);
    await t.tap(check(item));
    await t.pump();
    await t.pump(ms(180));
    await t.pumpAndSettle();
    final newer = repo.saveTask(
      repo.findById(item.id)!.copyWith(title: '稍后编辑'),
    );
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.version, newer.version);
    expect(repo.findById(item.id)!.isOpen, isTrue);
  });

  testWidgets('屏外完成后查看再撤销，主动定位回待办并高亮', (t) async {
    final db = database(), repo = TaskRepository(db);
    final tasks = [
      for (var i = 0; i < 28; i++)
        repo.createTask(
          TaskDraft(
            title: '长清单$i',
            dueDate: DateTime.now(),
            dueTimeMinutes: i * 20,
          ),
        ),
    ];
    await launch(t, db, mode: 'show');
    final item = tasks.first;
    await t.tap(check(item));
    await t.pump();
    await t.pump(ms(420));
    await t.pumpAndSettle();
    await tap(t, '查看');
    expect(find.text(item.title).hitTestable(), findsOneWidget);
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.isOpen, isTrue);
    expect(find.text(item.title).hitTestable(), findsNothing);
    await t.tap(find.text('查看'));
    await t.pump();
    await t.pump(ms(270));
    await t.pump();
    await t.pump(ms(270));
    await t.pump();
    expect(find.text(item.title).hitTestable(), findsOneWidget);
    expect(
      t.widget<FadeTransition>(landing(item)).opacity.value,
      greaterThan(0),
    );
    await t.pumpAndSettle();
  });

  testWidgets('手动排序恢复落位后立即能拖动原任务', (t) async {
    final db = database(), repo = TaskRepository(db);
    final item = repo.createTask(const TaskDraft(title: '要归位'));
    repo.createTask(const TaskDraft(title: '留在原组'));
    repo.setCompleted(item.id, true);
    final p = await launch(t, db, mode: 'show');
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('更多操作'));
    await t.pumpAndSettle();
    await tap(t, '排序方式');
    await tap(t, '手动排序');
    await t.tap(check(item));
    await t.pump();
    await t.pump(ms(180));
    await t.pumpAndSettle();
    expect(repo.findById(item.id)!.isOpen, isTrue);
    expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));
  });

  testWidgets('已完成组保持折叠时，撤销从组头回到待办原位', (t) async {
    final db = database(), repo = TaskRepository(db);
    final day = DateTime.now();
    final item = repo.createTask(
      TaskDraft(title: '折叠目标', dueDate: day, dueTimeMinutes: 600),
    );
    repo.createTask(
      TaskDraft(title: '后续一项', dueDate: day, dueTimeMinutes: 700),
    );
    repo.createTask(
      TaskDraft(title: '后续二项', dueDate: day, dueTimeMinutes: 800),
    );
    await launch(t, db);
    final origin = t.getTopLeft(row(item)).dy;
    await t.tap(check(item));
    await t.pump();
    await t.pump(ms(420));
    await t.pumpAndSettle();
    final header = t.getTopLeft(find.text('展开')).dy;
    expect(row(item), findsNothing);
    await t.tap(find.text('撤销'));
    await t.pump();
    await t.pump(ms(110));
    expect(t.getTopLeft(flight(item)).dy, inExclusiveRange(origin, header));
    await t.pumpAndSettle();
    expect(t.getTopLeft(row(item)).dy, closeTo(origin, 1));
    expect(repo.findById(item.id)!.isOpen, isTrue);
  });
}
