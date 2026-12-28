// Exercise management, tag identity, accessibility and keyboard interactions
// with the real app and disposable repositories, including legacy name labels.
// Render bounds and semantic checks are host evidence only.
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/services/task_filter.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/features/tasks/task_row.dart';
import 'package:qinghui_tasks/features/tasks/quick_add_sheet.dart';
import 'task_interactions_test.dart' show launch, database, manage, tap;

void main() {
  testWidgets('从任务页编辑同名标签时能识别清单并保存相应 ID', (t) async {
    final db = database(), r = TaskRepository(db);
    final list = r.createProject(name: '第二清单');
    final a = r.saveTag(projectId: 'inbox', name: '相同');
    final b = r.saveTag(projectId: list.id, name: '相同');
    final f = r.saveSavedFilter(
      name: '按标签',
      criteria: TaskFilterCriteria(tagId: a.id),
    );
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(TaskLocation.filter(f.id));
    await t.pumpAndSettle();
    Future<void> edit() async {
      await t.tap(find.byTooltip('更多操作'));
      await t.pumpAndSettle();
      await tap(t, '编辑筛选器');
    }

    await edit();
    expect(find.text('#相同 · 收集箱'), findsOneWidget);
    final choice = find.widgetWithText(ChoiceChip, '#相同 · 第二清单');
    await t.ensureVisible(choice);
    await t.pumpAndSettle();
    await t.tap(choice);
    await t.pumpAndSettle();
    await tap(t, '应用');
    expect(r.listSavedFilters().single.criteria.tagId, b.id);
    await edit();
    expect(t.widget<ChoiceChip>(choice).selected, isTrue);
  });
  testWidgets('管理删除标签后编辑标题不会用旧 ID 新建标签', (t) async {
    final db = database(), r = TaskRepository(db);
    final tag = r.saveTag(projectId: 'inbox', name: '待校对');
    final item = r.createTask(
      TaskDraft(title: '含标签任务', labels: [tag.id], dueDate: DateTime.now()),
    );
    await launch(t, db);
    await manage(t);
    await tap(t, '标签');
    await t.tap(find.byTooltip('标签更多操作'));
    await t.pumpAndSettle();
    await tap(t, '删除标签');
    await tap(t, '删除');
    appRouter.go('/');
    await t.pumpAndSettle();
    if (find.byType(Drawer).evaluate().isNotEmpty) {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }
    expect(find.text('#${tag.id}'), findsNothing);
    await t.tap(find.text(item.title).hitTestable().first);
    await t.pumpAndSettle();
    await t.tap(find.text(item.title).hitTestable().last);
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('task-editor-title')),
      '修改后的标题',
    );
    await t.tap(find.byKey(const ValueKey('task-editor-save')));
    await t.pumpAndSettle();
    expect(r.listTags(), isEmpty);
    expect(r.findById(item.id)!.title, '修改后的标题');
    expect(r.findById(item.id)!.labels, isEmpty);
  });

  test('按实例的有效清单匹配旧名称，改名后仍能筛到同一实例', () {
    final db = database(), repo = TaskRepository(db);
    final today = dateOnly(DateTime.now());
    final list = repo.createProject(name: '第二清单');
    final tag = repo.saveTag(projectId: 'inbox', name: '同名');
    repo.saveTag(projectId: list.id, name: '同名');
    final item = repo.createTask(
      TaskDraft(
        title: '重复',
        projectId: list.id,
        labels: ['同名'],
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    repo.setOccurrenceOverride(item.id, isoDate(today), {
      'projectId': 'inbox',
      'tagIds': ['同名'],
    });
    List<Task> project() => TaskFilterProjector.project(
      repo.listActive(),
      TaskFilterCriteria(tagId: tag.id, dateScope: TaskFilterDateScope.today),
      today: today,
      tagNames: {for (final v in repo.listTags()) v.id: v.name},
      tagProjects: {for (final v in repo.listTags()) v.id: v.projectId},
    );
    expect(project().single.projectId, 'inbox');
    repo.saveTag(id: tag.id, projectId: 'inbox', name: '已改名');
    expect(project().single.labels, [tag.id]);
    expect(repo.findById(item.id)!.labels, ['同名']);
  });
  test('标签改名时任务写入失败则标签、任务和待发一起回滚', () {
    final db = database(), repo = TaskRepository(db);
    final tag = repo.saveTag(projectId: 'inbox', name: '原名');
    final task = repo.createTask(const TaskDraft(title: '回滚', labels: ['原名']));
    final writes = repo.pendingMutations().length;
    final tags = repo
        .pendingOrganizerMutations()
        .map((v) => v['mutation_id'])
        .toList();
    db.raw.execute(
      "CREATE TRIGGER fail_rename BEFORE INSERT ON sync_outbox BEGIN SELECT RAISE(ABORT,'test'); END",
    );
    expect(
      () => repo.saveTag(id: tag.id, projectId: 'inbox', name: '新名'),
      throwsA(isA<Exception>()),
    );
    expect(repo.findById(task.id)!.labels, ['原名']);
    expect(repo.listTags().single.name, '原名');
    expect(repo.pendingMutations(), hasLength(writes));
    expect(repo.pendingOrganizerMutations().map((v) => v['mutation_id']), tags);
  });
  testWidgets('四组主题在明暗模式下的分段文字均可读', (t) async {
    for (final p in QhPaletteName.values) {
      for (final theme in [
        QhTheme.light(palette: p),
        QhTheme.dark(palette: p),
      ]) {
        await t.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Center(
                child: QhSegmented(
                  labels: const ['清单', '筛选器', '分类', '标签'],
                  selectedIndex: 1,
                  width: 320,
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await expectLater(t, meetsGuideline(textContrastGuideline));
      }
    }
  });
  for (final amount in [0, 8]) {
    testWidgets('快速新增 $amount 个标签保留短菜单与新增操作', (t) async {
      final db = database(), r = TaskRepository(db);
      for (var i = 0; i < amount; i++) {
        r.saveTag(projectId: 'inbox', name: '选项$i');
      }
      await launch(t, db);
      showQuickAddSheet(t.element(find.byType(QhPageHeader).first));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('标签'));
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.textContaining('新建标签'), findsOneWidget);
      expect(find.text(amount == 0 ? '暂无标签' : '#选项0'), findsOneWidget);
    });
  }

  testWidgets('已删除条件可显式选择全部并持久清除', (t) async {
    final db = database(), r = TaskRepository(db);
    final tag = r.saveTag(name: '样本', projectId: 'inbox');
    final filter = r.saveSavedFilter(
      name: '按标签',
      criteria: TaskFilterCriteria(tagId: tag.id),
    );
    r.deleteTag(tag.id);
    await launch(t, db);
    await manage(t);
    await tap(t, '筛选器');
    await t.ensureVisible(find.text(filter.name));
    await t.pumpAndSettle();
    await tap(t, filter.name);
    expect(find.text('标签已删除'), findsOneWidget);
    await tap(t, '标签已删除');
    await tap(t, '全部标签');
    await tap(t, '保存');
    expect(r.listSavedFilters().single.criteria.tagId, TaskFilterCriteria.all);
  });
  testWidgets('标签改名后名称和 ID 的两项使用及筛选都保留', (t) async {
    final db = database(), r = TaskRepository(db);
    final tag = r.saveTag(projectId: 'inbox', name: '原名');
    r.createTask(TaskDraft(title: 'taskById', labels: [tag.id]));
    r.createTask(TaskDraft(title: 'taskByName', labels: [tag.name]));
    final f = r.saveSavedFilter(
      name: '标签查询',
      criteria: TaskFilterCriteria(tagId: tag.id),
    );
    final p = await launch(t, db);
    await manage(t);
    await tap(t, '标签');
    await tap(t, '#原名');
    await t.enterText(find.byType(TextField).last, '新名');
    await tap(t, '保存');
    final cloud = find.byKey(ValueKey('tag-cloud-inbox'));
    expect(
      find.descendant(of: cloud, matching: find.text('2')),
      findsOneWidget,
    );
    appRouter.go('/');
    await t.pumpAndSettle();
    p.read(taskLocationProvider.notifier).select(TaskLocation.filter(f.id));
    await t.pumpAndSettle();
    expect(
      t.widgetList<TaskRow>(find.byType(TaskRow)).map((x) => x.task.title),
      unorderedEquals(['taskById', 'taskByName']),
    );
  });
  test('个人备份保留稳定标签 ID 和已保存的筛选', () {
    final r = TaskRepository(database()), b = TaskRepository(database());
    final tag = r.saveTag(projectId: 'inbox', name: '原名');
    final a = r.createTask(TaskDraft(title: '用ID创建', labels: [tag.id]));
    r.saveSavedFilter(
      name: '有标签',
      criteria: TaskFilterCriteria(tagId: tag.id),
    );
    BackupService(b).importJson(BackupService(r).exportJson());
    final keys = b.listActive().single.labels;
    expect(a.labels.single, tag.id);
    expect(keys.single, tag.id);
    expect(b.listSavedFilters().single.criteria.tagId, tag.id);
    b.saveTag(id: tag.id, name: '新名', projectId: 'inbox');
    expect(b.listActive().single.labels, [tag.id]);
  });
  testWidgets('跨清单同名标签筛选只匹配所选项目', (t) async {
    final db = database(), r = TaskRepository(db);
    final pr = r.createProject(name: '项目B');
    final tag = r.saveTag(projectId: 'inbox', name: '同名');
    r.saveTag(projectId: pr.id, name: '同名');
    r.createTask(TaskDraft(title: 'A', labels: [tag.name]));
    r.createTask(TaskDraft(title: 'B', labels: [tag.name], projectId: pr.id));
    final f = r.saveSavedFilter(
      name: '标签查询',
      criteria: TaskFilterCriteria(tagId: tag.id),
    );
    final p = await launch(t, db);
    p.read(taskLocationProvider.notifier).select(TaskLocation.filter(f.id));
    await t.pumpAndSettle();
    expect(
      t.widgetList<TaskRow>(find.byType(TaskRow)).map((x) => x.task.title),
      ['A'],
    );
  });
  testWidgets('同名标签选择项显示所属清单', (t) async {
    final db = database(), r = TaskRepository(db);
    final p = r.createProject(name: 'second');
    r.saveTag(projectId: 'inbox', name: '相同');
    r.saveTag(projectId: p.id, name: '相同');
    await launch(t, db);
    await manage(t);
    await tap(t, '筛选器');
    await t.tap(find.byTooltip('新建筛选器'));
    await t.pumpAndSettle();
    await tap(t, '全部标签');
    final both = find.widgetWithText(ListTile, '#相同');
    expect(both, findsNWidgets(2));
    for (final name in ['收集箱', 'second']) {
      expect(
        find.descendant(of: both, matching: find.text(name)),
        findsOneWidget,
      );
    }
  });
  testWidgets('200% 窄屏看板标题仍可辨认', (t) async {
    final db = database(), r = TaskRepository(db);
    r.createTask(
      TaskDraft(
        title: '子任务查看比较长的标题和信息',
        dueDate: DateTime.now(),
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    final p = await launch(t, db);
    t.view.physicalSize = const Size(320, 800);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    p.read(taskLocationProvider.notifier).select(const TaskLocation.inbox());
    await t.pumpAndSettle();
    await tap(t, '看板');
    final el = find.descendant(
      of: find.byType(QhPageHeader),
      matching: find.text('收集箱'),
    );
    final title = t.renderObject<RenderParagraph>(el);
    expect(
      title.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 3),
      ),
      isNotEmpty,
    );
    expect(find.byTooltip('更多操作').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('长分类图标不会挤出选择字段', (t) async {
    final db = database(), r = TaskRepository(db);
    final cat = r.createCategory(name: '自定义', icon: 'ABCDEFGHIJKLMNO');
    final f = r.saveSavedFilter(
      name: '自定义筛选',
      criteria: TaskFilterCriteria(categoryId: cat.id),
    );
    await launch(t, db);
    t.view.physicalSize = const Size(320, 800);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    await manage(t);
    await tap(t, '筛选器');
    await t.scrollUntilVisible(
      find.text(f.name),
      150,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    await tap(t, f.name);
    expect(t.takeException(), isNull);
    expect(find.text('保存').hitTestable(), findsOneWidget);
  });
  for (final dark in [false, true]) {
    testWidgets('管理分段文字对比和点击目标 dark=$dark', (t) async {
      final db = database();
      final r = TaskRepository(db);
      r.saveTag(projectId: 'inbox', name: '金', color: '#D35400');
      t.platformDispatcher.platformBrightnessTestValue = dark
          ? Brightness.dark
          : Brightness.light;
      addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
      await launch(t, db);
      await manage(t);
      await tap(t, '标签');
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    });
  }
  testWidgets('键盘打开任务菜单后 Esc 退出并归还焦点', (t) async {
    await launch(t, database());
    final icon = find
        .descendant(of: find.byTooltip('更多操作'), matching: find.byType(Icon))
        .first;
    final focus = Focus.of(t.element(icon));
    focus.requestFocus();
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.text('每周回顾'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('每周回顾'), findsNothing);
    expect(focus.hasFocus, isTrue);
  });
  testWidgets('快速新增长标签进入可搜索面板并保留新增入口', (t) async {
    final db = database(), r = TaskRepository(db);
    for (int i = 0; i < 50; i++) {
      r.saveTag(projectId: 'inbox', name: '标签$i');
    }
    await launch(t, db);
    showQuickAddSheet(t.element(find.byType(QhPageHeader).first));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('标签'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNWidgets(2));
    expect(find.textContaining('搜索标签'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '标签49');
    await t.pumpAndSettle();
    expect(find.text('#标签49'), findsOneWidget);
    expect(find.textContaining('新建标签'), findsOneWidget);
    await tap(t, '#标签49');
    expect(find.byType(BottomSheet), findsOneWidget);
  });
}
