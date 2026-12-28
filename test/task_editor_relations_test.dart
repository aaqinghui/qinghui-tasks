import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:qinghui_tasks/features/tasks/task_editor_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _openEditor(
  WidgetTester tester,
  QhDatabase database,
  String taskId, {
  String? occurrenceDate,
  bool largeDark = false,
}) async {
  tester.view.physicalSize = const Size(1000, 2000);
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
      child: MaterialApp(
        theme: largeDark ? QhTheme.dark() : QhTheme.light(),
        builder: (context, child) => largeDark
            ? MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              )
            : child!,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                if (occurrenceDate == null) {
                  showTaskEditor(context, taskId);
                } else {
                  showTaskOccurrenceEditor(
                    context,
                    taskId: taskId,
                    occurrenceDate: occurrenceDate,
                  );
                }
              },
              child: const Text('打开任务'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开任务'));
  await tester.pumpAndSettle();
}

Future<void> _openProperties(WidgetTester tester) async {
  await tester.tap(find.byTooltip('更多设置'));
  await tester.pumpAndSettle();
  expect(find.text('更多属性'), findsNothing);
}

Future<void> _switchProject(WidgetTester tester, {bool header = false}) async {
  final picker = header ? find.byTooltip('选择清单') : find.text('来源清单');
  await tester.ensureVisible(picker);
  await tester.tap(picker);
  await tester.pumpAndSettle();
  await tester.tap(find.text('目标清单').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('11 清除历史时同步关闭确认框和旧原文选择', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final task = repo.createTask(const TaskDraft(title: '清理', note: '不可继续复制'));
    repo.saveTask(task.copyWith(note: '已更改'));
    await _openEditor(tester, db, task.id);
    await _openProperties(tester);
    await tester.ensureVisible(find.text('任务动态'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('任务动态'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我修改了描述'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复修改前的描述'));
    await tester.pumpAndSettle();
    expect(find.text('确认恢复'), findsOneWidget);
    repo.cleanHistory(clearText: true);
    await tester.pumpAndSettle();
    expect(find.text('确认恢复'), findsNothing);
    expect(find.text('不可继续复制', findRichText: true), findsNothing);
    expect(repo.findById(task.id)!.note, '已更改');
  });
  testWidgets('保存标题时从事务内合并数据库已收到的新正文', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final task = repo.createTask(const TaskDraft(title: '原标题', note: '原稿'));
    await _openEditor(tester, db, task.id);
    await tester.tap(find.text('原标题').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-editor-title')),
      '仅改标题',
    );
    repo.saveTask(task.copyWith(note: '服务器刚到的新稿'));
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();
    expect(repo.findById(task.id)!.title, '仅改标题');
    expect(repo.findById(task.id)!.note, '服务器刚到的新稿');
  });
  testWidgets('长文在深色大字号下能展开，取消恢复保留当前版本', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final prefix = '这是保留的行。\n' * 180;
    final task = repo.createTask(TaskDraft(title: '长文', note: '$prefix原句'));
    repo.saveTask(task.copyWith(note: '$prefix现在的句子'));
    await _openEditor(tester, db, task.id, largeDark: true);
    await _openProperties(tester);
    await tester.ensureVisible(find.text('任务动态'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('任务动态'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我修改了描述'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('展开全文').first);
    await tester.pumpAndSettle();
    expect(find.text('收起全文'), findsOneWidget);
    await tester.tap(find.text('收起全文'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('恢复修改前的描述'),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('恢复修改前的描述'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    expect(repo.findById(task.id)!.note, '$prefix现在的句子');
    expect(tester.takeException(), isNull);
  });
  testWidgets('任务动态可对比和恢复描述，返回时保留任务状态', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final task = repo.createTask(const TaskDraft(title: '布展', note: '带纸胶带'));
    repo.saveTask(task.copyWith(note: '带灯泡'));
    repo.setCompleted(task.id, true);
    await _openEditor(tester, db, task.id);
    await _openProperties(tester);
    await tester.ensureVisible(find.text('任务动态'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('任务动态'));
    await tester.pumpAndSettle();
    expect(find.text('我完成了任务'), findsOneWidget);
    await tester.tap(find.text('我修改了描述'));
    await tester.pumpAndSettle();
    expect(find.text('修改前'), findsOneWidget);
    await tester.tap(find.text('恢复修改前的描述'));
    await tester.pumpAndSettle();
    expect(find.text('当前内容'), findsOneWidget);
    await tester.tap(find.text('确认恢复'));
    await tester.pumpAndSettle();
    expect(repo.findById(task.id)!.note, '带纸胶带');
    expect(repo.findById(task.id)!.completed, isTrue);
  });

  testWidgets('从重复编辑查看本次动态，不打开其他日期', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final day = dateOnly(DateTime.now());
    final series = repo.createTask(
      TaskDraft(title: '练习', dueDate: day, repeatKind: TaskRepeatKind.daily),
    );
    repo.setOccurrenceCompleted(series.id, isoDate(day), true);
    repo.setOccurrenceOverride(
      series.id,
      isoDate(day.add(const Duration(days: 1))),
      {'note': '第二天'},
    );
    await _openEditor(tester, db, series.id, occurrenceDate: isoDate(day));
    await tester.tap(find.byTooltip('本次动态'));
    await tester.pumpAndSettle();
    expect(find.text('我完成了任务'), findsOneWidget);
    expect(find.text('我修改了描述'), findsNothing);
  });
  testWidgets('直接编辑：单次备注没有格式栏，只保存本次 Markdown 原文', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repository = TaskRepository(db);
    final today = dateOnly(DateTime.now());
    final series = repository.createTask(
      TaskDraft(
        title: '例会',
        note: '系列说明',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    await _openEditor(tester, db, series.id, occurrenceDate: isoDate(today));
    final field = find.widgetWithText(TextField, '本次备注');
    await tester.enterText(field, '**临时**安排  \n');
    await tester.pumpAndSettle();
    expect(find.text('预览'), findsNothing);
    expect(find.text('粗体'), findsNothing);
    final save = find.text('保存本次修改');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    final stored = repository.findById(series.id)!;
    expect(stored.note, '系列说明');
    expect(
      RecurrenceProjector.projectRange(
        [stored],
        start: today,
        end: today,
      ).single.note,
      '**临时**安排  \n',
    );
  });

  testWidgets('截止日草稿与安排日期独立，取消保留原值', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final date = dateOnly(DateTime.now());
    final task = repo.createTask(TaskDraft(title: '只设截止', deadlineDate: date));
    await _openEditor(tester, db, task.id);
    for (final cancel in [true, false]) {
      await tester.tap(find.byTooltip('日期与时间'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('清除截止日'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(cancel ? '关闭' : '完成日期时间设置'));
      await tester.pumpAndSettle();
      expect(repo.findById(task.id)!.deadlineDate, date);
    }
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();
    expect(repo.findById(task.id)!.deadlineDate, isNull);
    expect(repo.findById(task.id)!.dueDate, isNull);
  });

  testWidgets('隐藏上级任务和链接，编辑标题保留已有关系、截止日和网址', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repository = TaskRepository(db);
    final today = dateOnly(DateTime.now());
    final root = repository.createTask(const TaskDraft(title: '可选根任务'));
    repository.createTask(TaskDraft(title: '不可选子任务', parentId: root.id));
    final repeating = repository.createTask(
      TaskDraft(
        title: '不可选重复任务',
        dueDate: today,
        repeatKind: TaskRepeatKind.daily,
      ),
    );
    final deleted = repository.createTask(const TaskDraft(title: '不可选已删除任务'));
    repository.moveToTrash(deleted.id);
    final task = repository.createTask(
      TaskDraft(
        title: '待调整',
        parentId: repeating.id,
        url: 'https://example.com/a',
        deadlineDate: today,
      ),
    );

    await _openEditor(tester, db, task.id, largeDark: true);
    await _openProperties(tester);
    expect(find.text('上级任务'), findsNothing);
    expect(find.text('链接'), findsNothing);
    expect(find.text('置顶任务'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('待调整'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('task-editor-title')),
      '换标题',
    );
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();
    final saved = repository.findById(task.id)!;
    expect(saved.title, '换标题');
    expect(saved.parentId, repeating.id);
    expect(saved.url, 'https://example.com/a');
    expect(saved.deadlineDate, today);
  });

  testWidgets('已完成任务仍可通过三点菜单置顶', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final task = repo.createTask(const TaskDraft(title: '已完成待置顶'));
    repo.setCompleted(task.id, true);
    await _openEditor(tester, db, task.id);
    await _openProperties(tester);
    expect(find.text('置顶任务'), findsOneWidget);
    await tester.tap(find.text('置顶任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task-editor-save')));
    await tester.pumpAndSettle();
    final saved = repo.findById(task.id)!;
    expect(saved.completed, isTrue);
    expect(saved.pinned, isTrue);
  });

  for (final editTitle in [true, false]) {
    testWidgets(
      '${editTitle ? 'editing' : 'reading'} project switch does not carry a same-name tag',
      (tester) async {
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final repository = TaskRepository(db);
        final source = repository.createProject(name: '来源清单');
        final target = repository.createProject(name: '目标清单');
        final oldTag = repository.saveTag(projectId: source.id, name: '仅来源');
        repository.saveTag(projectId: source.id, name: '共享');
        final sameName = repository.saveTag(projectId: target.id, name: '共享');
        final task = repository.createTask(
          TaskDraft(
            title: '移动任务',
            projectId: source.id,
            labels: [oldTag.id, '共享'],
          ),
        );
        await _openEditor(tester, db, task.id);
        if (editTitle) {
          await tester.tap(find.text('移动任务'));
          await tester.pumpAndSettle();
        }
        await _switchProject(tester, header: true);
        await tester.tap(find.byTooltip('选择标签'));
        await tester.pumpAndSettle();

        expect(find.widgetWithText(InputChip, '#仅来源'), findsNothing);
        expect(find.widgetWithText(InputChip, '#共享'), findsNothing);
        final targetChoice = find.widgetWithText(FilterChip, '#共享');
        expect(tester.widget<FilterChip>(targetChoice).selected, isFalse);
        await tester.ensureVisible(targetChoice);
        await tester.tap(targetChoice);
        await tester.pumpAndSettle();
        await tester.tap(find.text('完成'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('task-editor-save')));
        await tester.pumpAndSettle();
        final saved = repository.findById(task.id)!;
        expect(saved.projectId, target.id);
        expect(saved.labels, [sameName.id]);
      },
    );
  }

  testWidgets(
    'moving one occurrence clears its source labels without changing the series',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repository = TaskRepository(db);
      final source = repository.createProject(name: '来源清单');
      final target = repository.createProject(name: '目标清单');
      repository.saveTag(projectId: source.id, name: '共享');
      repository.saveTag(projectId: target.id, name: '共享');
      final today = dateOnly(DateTime.now());
      final series = repository.createTask(
        TaskDraft(
          title: '系列任务',
          projectId: source.id,
          dueDate: today,
          repeatKind: TaskRepeatKind.daily,
          labels: ['共享'],
        ),
      );
      await _openEditor(tester, db, series.id, occurrenceDate: isoDate(today));
      await _switchProject(tester);
      expect(find.widgetWithText(InputChip, '#共享'), findsNothing);
      final save = find.text('保存本次修改');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      final stored = repository.findById(series.id)!;
      final occurrence = RecurrenceProjector.projectRange(
        [stored],
        start: today,
        end: today,
      ).single;
      expect(occurrence.projectId, target.id);
      expect(occurrence.labels, isEmpty);
      expect(stored.projectId, source.id);
      expect(stored.labels, ['共享']);
    },
  );
}
