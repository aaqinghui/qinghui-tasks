// Regression coverage for the reviewed completion paths. Drive the real
// pages and verify durable effects separately from the animated feedback.
// The in-memory repositories use no user data or network sessions.
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/features/tasks/completion_feedback.dart';
import 'package:qinghui_tasks/features/tasks/task_row.dart';
import 'package:qinghui_tasks/features/tasks/task_editor_sheet.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

import 'task_interactions_test.dart' show launch, database, tap;

void main() {
  for (final initial in [0.0, 8.0, 45.0]) {
    testWidgets('定位中按下后先移动 $initial 再跨一帧拖动，用户保留控制权', (t) async {
      final db = database(), repo = TaskRepository(db);
      for (var i = 0; i < 30; i++) {
        repo.createTask(
          TaskDraft(
            title: '手动接管$i',
            dueDate: DateTime.now(),
            dueTimeMinutes: i * 23,
          ),
        );
      }
      await launch(t, db, mode: 'show');
      await t.tap(find.byKey(const ValueKey('task-checkbox-false')).first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 430));
      await t.pumpAndSettle();
      final position = Scrollable.of(t.element(find.text('手动接管1'))).position;
      Future<void> frame() => t.pump(const Duration(milliseconds: 16));
      await t.tap(find.text('查看'));
      await t.pump();
      await frame();
      await frame();
      final moving = position.pixels;
      expect(moving, greaterThan(0));
      final gesture = await t.startGesture(const Offset(170, 390));
      if (initial > 0) {
        await gesture.moveBy(Offset(0, initial));
      }
      await frame();
      for (final delta in [45.0, 72.0, 30.0]) {
        await gesture.moveBy(Offset(0, delta));
        await frame();
      }
      await t.pump(const Duration(milliseconds: 180));
      await gesture.up();
      await t.pumpAndSettle();
      expect(find.byType(TaskEditorSheet), findsNothing);
      expect(position.pixels, inExclusiveRange(0, moving));
      expect(find.text('撤销').hitTestable(), findsOneWidget);
      expect(repo.listActive().where((e) => e.completed), hasLength(1));
    });
  }

  testWidgets('换清单后重新点击查看可以进入原任务', (t) async {
    final db = database(), repo = TaskRepository(db);
    final a = repo.createTask(
      TaskDraft(title: '来源任务', dueDate: DateTime.now()),
    );
    final p = await launch(t, db, mode: 'hide');
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '查看');
    expect(find.byType(TaskEditorSheet), findsOneWidget);
    expect(find.text(a.title), findsWidgets);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, '撤销');
    expect(repo.findById(a.id)!.isOpen, isTrue);
  });
  testWidgets('看板完成再排序仅保留排序撤销', (t) async {
    final db = database(), repo = TaskRepository(db);
    final a = repo.createTask(const TaskDraft(title: '多动作'));
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '看板');
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('更多操作'));
    await t.pumpAndSettle();
    await tap(t, '排序方式');
    await tap(t, '标题');
    expect(find.text('撤销').hitTestable(), findsOneWidget);
    expect(find.byType(TaskCompletionNotice), findsNothing);
    await tap(t, '撤销');
    expect(repo.findById(a.id)!.completed, isTrue);
  });

  testWidgets('侧栏搜索下钻后可撤销并返回原搜索词', (t) async {
    final db = database(), repo = TaskRepository(db);
    final list = repo.createProject(name: '毕业设计');
    final item = repo.createTask(
      TaskDraft(title: '提交论文', dueDate: DateTime.now(), projectId: list.id),
    );
    for (var i = 0; i < 24; i++) {
      repo.createTask(TaskDraft(title: '参考资料$i', projectId: list.id));
    }
    await launch(t, db, mode: 'hide');
    await t.tap(find.byTooltip('打开清单导航'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.byTooltip('搜索任务'),
      ),
    );
    await t.pumpAndSettle();
    const key = ValueKey('task-search-input');
    await t.enterText(find.byKey(key), '毕业');
    await t.pumpAndSettle();
    await tap(t, '毕业设计');
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 440));
    await t.pumpAndSettle();
    expect(repo.findById(item.id)!.completed, isTrue);
    expect(find.text('查看'), findsOneWidget);
    await tap(t, '查看');
    expect(find.text('提交论文').hitTestable(), findsOneWidget);
    await tap(t, '撤销');
    expect(repo.findById(item.id)!.completed, isFalse);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(key)).controller!.text, '毕业');
  });

  testWidgets('撤销以已落库的远端状态为准，不覆盖未刷新到页面的放弃', (t) async {
    final db = database(), r = TaskRepository(db);
    final task = r.createTask(TaskDraft(title: 'xyz', dueDate: DateTime.now()));
    final p = await launch(t, db);
    await t.tap(find.byKey(ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(Duration(milliseconds: 430));
    await t.pumpAndSettle();
    r.markMutationsDone(
      r.pendingMutations().map((v) => v['mutation_id'] as String),
    );
    r.applyRemotePage([
      {
        'entityType': 'task',
        'entityId': task.id,
        'entity': {
          'id': task.id,
          'version': 3,
          'status': 'cancelled',
          'updatedAt': '2026-12-27T12:00:00Z',
        },
      },
    ], 3);
    expect(r.findById(task.id)!.status, TaskStatus.cancelled);
    expect(p.read(taskControllerProvider).tasks.single.completed, isTrue);
    await tap(t, '撤销');
    expect(r.findById(task.id)!.status, TaskStatus.cancelled);
    expect(r.pendingMutations(), isEmpty);
  });
  testWidgets('看板回到同一列也拒绝旧撤销', (t) async {
    final db = database(), r = TaskRepository(db);
    final a = r.createTask(const TaskDraft(title: 'board item'));
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '看板');
    await t.tap(find.byKey(ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(Duration(milliseconds: 400));
    await t.pumpAndSettle();
    final e = p.read(taskControllerProvider.notifier);
    e.moveTaskToColumn(a.id, 'doing', projectId: 'inbox');
    e.moveTaskToColumn(a.id, 'completed', projectId: 'inbox');
    await t.pumpAndSettle();
    final version = r.findById(a.id)!.version;
    await tap(t, '撤销');
    expect(r.findById(a.id)!.version, version);
    expect(r.findById(a.id)!.completed, isTrue);
  });
  testWidgets('看板切换会话后旧撤销不写库', (t) async {
    final db = database(), r = TaskRepository(db);
    final task = r.createTask(TaskDraft(title: 'xyz'));
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '看板');
    await t.tap(find.byKey(ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(Duration(milliseconds: 430));
    await t.pumpAndSettle();
    p.read(syncControllerProvider.notifier).switchFixture();
    await t.pumpAndSettle();
    if (find.text('撤销').evaluate().isNotEmpty) {
      await tap(t, '撤销');
    }
    expect(r.findById(task.id)!.completed, isTrue);
  });
  testWidgets('跨清单实例可以撤销，母任务仍归原清单', (t) async {
    final db = database(), r = TaskRepository(db);
    final today = dateOnly(DateTime.now());
    final original = isoDate(today);
    final project = r.createProject(name: '普通清单');
    final a = r.createTask(
      TaskDraft(
        title: 'daily',
        projectId: project.id,
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    r.setOccurrenceOverride(a.id, original, {'projectId': 'inbox'});
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('更多操作'));
    await t.pumpAndSettle();
    await tap(t, '筛选');
    await t.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('今天')),
    );
    await t.pumpAndSettle();

    await tap(t, '应用');
    await tap(t, '看板');
    await t.tap(find.byKey(ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(Duration(milliseconds: 460));
    await t.pumpAndSettle();
    expect(r.findById(a.id)!.completedOccurrences, contains(original));
    await tap(t, '撤销');
    final saved = r.findById(a.id)!;
    expect(saved.completedOccurrences, isEmpty);
    expect(saved.projectId, project.id);
    expect(find.text('任务已移出清单'), findsNothing);
  });
  testWidgets('看板完成后立即重开只显示本次操作的撤销', (t) async {
    final db = database(), r = TaskRepository(db);
    final a = r.createTask(const TaskDraft(title: 'board item'));
    final p = await launch(t, db);
    t.view.physicalSize = const Size(1700, 900);
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '看板');
    await t.tap(find.byKey(ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('task-checkbox-true')));
    await t.pumpAndSettle();
    expect(find.text('撤销'), findsOneWidget);
    expect(find.textContaining('已完成「'), findsNothing);
    expect(r.findById(a.id)!.isOpen, isTrue);
    await tap(t, '撤销');
    expect(r.findById(a.id)!.completed, isTrue);
  });
  testWidgets('看板选本次后在发起卡片回弹并标明日期', (t) async {
    final db = database(), r = TaskRepository(db);
    final today = dateOnly(DateTime.now());
    final a = r.createTask(
      TaskDraft(title: '卡片', dueDate: today, repeatKind: TaskRepeatKind.daily),
    );
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '看板');
    await t.tap(find.byKey(ValueKey('task-checkbox-false')));
    await t.pumpAndSettle();
    await tap(t, '选择本次实例');
    await t.tap(find.text('确定'));
    await t.pump();
    await t.pump(Duration(milliseconds: 100));
    expect(r.findById(a.id)!.completedOccurrences, contains(isoDate(today)));
    expect(find.byKey(const ValueKey('completion-pop')), findsOneWidget);
    expect(find.textContaining(isoDate(today)), findsWidgets);
    await t.pump(const Duration(milliseconds: 360));
    await t.pumpAndSettle();
    expect(r.findById(a.id)!.completed, isFalse);
    await tap(t, '撤销');
    expect(r.findById(a.id)!.completedOccurrences, isEmpty);
  });
  testWidgets('日历隐藏已完成仍保留原位回弹', (t) async {
    final db = database(), r = TaskRepository(db);
    final task = r.createTask(
      TaskDraft(title: 'reviewXYZ', dueDate: DateTime.now()),
    );
    await launch(t, db, mode: 'hide');
    await tap(t, '日历');
    await t.ensureVisible(find.text(task.title));
    await t.tap(find.byKey(ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('completion-pop')), findsOneWidget);
    expect(find.text(task.title), findsOneWidget);
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
    expect(find.text(task.title), findsNothing);
    await tap(t, '撤销');
    expect(r.findById(task.id)!.completed, isFalse);
  });
  for (final ms in [90, 600]) {
    testWidgets('日历完成后切日仍能撤销原日期 $ms', (t) async {
      final db = database(), r = TaskRepository(db);
      final task = r.createTask(
        TaskDraft(
          title: 'reviewXYZ',
          dueDate: DateTime.now(),
          repeatKind: TaskRepeatKind.daily,
        ),
      );
      await launch(t, db);
      await tap(t, '日历');
      await t.ensureVisible(find.text(task.title).first);
      await t.tap(find.byKey(ValueKey('task-checkbox-false')).first);
      await t.pump();
      await t.pump(Duration(milliseconds: ms));
      await t.tap(
        find.byKey(
          ValueKey(
            'calendar-strip-${isoDate(addCalendarDays(DateTime.now(), 1))}',
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.pump(Duration(milliseconds: 550));
      await t.pumpAndSettle();
      expect(r.findById(task.id)!.completedOccurrences, {
        isoDate(DateTime.now()),
      });
      await tap(t, '撤销');
      expect(r.findById(task.id)!.completedOccurrences, isEmpty);
      expect(find.text('任务已更新，无法撤销'), findsNothing);
    });
  }
  testWidgets('侧栏搜索有查看与撤销', (t) async {
    final db = database(), r = TaskRepository(db);
    final task = r.createTask(TaskDraft(title: 'reviewXYZ'));
    await launch(t, db, mode: 'hide');
    await t.tap(find.byTooltip('打开清单导航'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.byTooltip('搜索任务'),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byKey(ValueKey('task-search-input')), task.title);
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('task-checkbox-false')));
    await t.pump();
    await t.pump(Duration(milliseconds: 450));
    await t.pumpAndSettle();
    expect(r.findById(task.id)!.completed, isTrue);
    expect(find.byType(TaskCompletionNotice), findsOneWidget);
    expect(find.text('查看'), findsOneWidget);
    await tap(t, '撤销');
    expect(r.findById(task.id)!.isOpen, isTrue);
  });
  testWidgets('已完成同名清单手动排序不与系统组共用定位键', (t) async {
    final db = database(), r = TaskRepository(db);
    final project = r.createProject(name: '已完成');
    final a = r.createTask(TaskDraft(title: 'a', projectId: project.id));
    r.createTask(TaskDraft(title: 'b', projectId: project.id));
    r.setCompleted(a.id, true);
    final p = await launch(t, db, mode: 'show');
    p
        .read(taskLocationProvider.notifier)
        .select(TaskLocation.project(project.id));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip("更多操作"));
    await t.pumpAndSettle();
    await tap(t, '排序方式');
    await tap(t, '手动排序');
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await t.pump(const Duration(milliseconds: 430));
    await t.pumpAndSettle();
    await tap(t, '撤销');
    expect(r.listActive().where((x) => x.isOpen).single.title, 'b');
  });
  testWidgets('无完成落点的筛选器打开详情后保持阅读位置', (t) async {
    final db = database(), r = TaskRepository(db);
    final filter = r.saveSavedFilter(
      name: '未完成',
      criteria: const TaskFilterCriteria(),
    );
    for (int i = 0; i < 25; i++) {
      r.createTask(
        TaskDraft(
          title: 'item${i.toString().padLeft(2, "0")}',
          dueDate: DateTime.now(),
          dueTimeMinutes: i * 23,
        ),
      );
    }
    final p = await launch(t, db);
    p
        .read(taskLocationProvider.notifier)
        .select(TaskLocation.filter(filter.id));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('task-checkbox-false')).first);
    await t.pump();
    await t.pump(Duration(milliseconds: 430));
    await t.pumpAndSettle();
    final before = t.getTopLeft(find.text('item01'));
    await tap(t, '查看');
    expect(find.byType(TaskEditorSheet), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('item01')), before);
  });
  for (final undo in [true, false]) {
    testWidgets('定位被打断不打开旧详情 $undo', (t) async {
      final db = database(), r = TaskRepository(db);
      for (int i = 0; i < 30; i++) {
        r.createTask(
          TaskDraft(
            title: 'item${i.toString().padLeft(2, "0")}',
            dueDate: DateTime.now(),
            dueTimeMinutes: i * 23,
          ),
        );
      }
      final p = await launch(t, db, mode: 'show');
      await t.tap(find.byKey(ValueKey('task-checkbox-false')).first);
      await t.pump();
      await t.pump(Duration(milliseconds: 430));
      await t.pumpAndSettle();
      final position = Scrollable.of(t.element(find.text('item01'))).position;
      final before = position.pixels;
      await t.tap(find.text("查看"));
      await t.pump();
      await t.pump(Duration(milliseconds: 30));
      if (undo) {
        await t.tap(find.text("撤销"));
      } else {
        await t.tap(find.text('日历'));
      }
      await t.pumpAndSettle();
      await t.pump(Duration(milliseconds: 550));
      await t.pumpAndSettle();
      expect(find.byType(TaskEditorSheet), findsNothing);
      expect(p.read(mainTabProvider), undo ? MainTab.tasks : MainTab.calendar);
      if (!undo) {
        await tap(t, '任务');
      }
      expect(position.pixels, closeTo(before, 1));
      expect(find.text('item01').hitTestable(), findsOneWidget);
      expect(r.listActive().where((x) => x.completed).length, undo ? 0 : 1);
    });
  }
  for (final inbox in [false, true]) {
    testWidgets('最后一行的结束帧与下一帧落点一致 inbox=$inbox', (t) async {
      final db = database(), r = TaskRepository(db);
      final task = r.createTask(
        TaskDraft(title: 'row', dueDate: DateTime.now()),
      );
      final p = await launch(t, db, mode: 'show');
      if (inbox) {
        p
            .read(taskLocationProvider.notifier)
            .select(const TaskLocation.inbox());
        await t.pumpAndSettle();
      }
      await t.tap(find.byKey(ValueKey('task-checkbox-false')));
      await t.pump();
      await t.pump(Duration(milliseconds: 420));
      await t.pump();
      final row = find.byWidgetPredicate(
        (w) => w is TaskRow && w.task.completed && w.task.id == task.id,
      );
      await t.pump(const Duration(milliseconds: 219));
      final almost = t.getTopLeft(row).dy;
      await t.pump(const Duration(milliseconds: 1));
      final end = t.getTopLeft(row).dy;
      await t.pump(const Duration(milliseconds: 16));
      expect(end, closeTo(t.getTopLeft(row).dy, 1));
      expect(almost, closeTo(end, 1));
    });
  }
  testWidgets('辅助导航可以不撤销直接关闭提示', (t) async {
    final db = database();
    final r = TaskRepository(db);
    r.createTask(TaskDraft(title: 'a', dueDate: DateTime.now()));
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final handle = t.ensureSemantics();
    try {
      await launch(t, db);
      await t.tap(find.byKey(ValueKey('task-checkbox-false')));
      await t.pump();
      await t.pump(Duration(milliseconds: 450));
      await t.pumpAndSettle();
      await t.pump(Duration(seconds: 20));
      await t.pumpAndSettle();
      final notice = find.byType(TaskCompletionNotice);
      final close = find.descendant(of: notice, matching: find.byTooltip('关闭'));
      expect(close, findsOneWidget);
      await t.tap(close);
      await t.pumpAndSettle();
      expect(notice, findsNothing);
      expect(r.listActive().single.completed, isTrue);
    } finally {
      handle.dispose();
    }
  });
  testWidgets('移列选择器打开期间任务变化时拒绝过期选择', (t) async {
    final db = database(), repo = TaskRepository(db);
    final task = repo.createTask(const TaskDraft(title: '选择期间改变'));
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '看板');
    await t.tap(find.byTooltip('移到列'));
    await t.pumpAndSettle();
    p
        .read(taskControllerProvider.notifier)
        .moveTaskToColumn(task.id, 'long_term', projectId: 'inbox');
    await t.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('进行中')),
    );
    await t.pumpAndSettle();
    expect(repo.findById(task.id)!.kanbanColumnId, 'long_term');
  });
}

// The real controller has no public operation for simulating an account change
// without a live login. Only this test swaps its session while keeping SQLite.
extension on SyncController {
  void switchFixture() {
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    state = state.copyWith(
      workspaceId: 'synthetic-B',
      email: 'synthetic@example.invalid',
    );
  }
}
