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
  await tester.tap(find.text('更多属性'));
  await tester.pumpAndSettle();
}

Future<void> _switchProject(WidgetTester tester, {bool header = false}) async {
  final picker = header
      ? find.byTooltip('选择清单')
      : find.widgetWithText(DropdownButtonFormField<String>, '来源清单');
  await tester.ensureVisible(picker);
  await tester.tap(picker);
  await tester.pumpAndSettle();
  await tester.tap(find.text('目标清单').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'unavailable parent is not offered alongside eligible top-level tasks',
    (tester) async {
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
        TaskDraft(title: '待调整', parentId: repeating.id),
      );

      await _openEditor(tester, db, task.id, largeDark: true);
      await _openProperties(tester);
      final unavailable = find.text('上级任务不可用');
      expect(unavailable, findsOneWidget);
      expect(repository.findById(task.id)!.parentId, repeating.id);
      await tester.ensureVisible(unavailable);
      await tester.tap(unavailable);
      await tester.pumpAndSettle();
      expect(find.text('不可选重复任务'), findsNothing);
      expect(find.text('不可选子任务'), findsNothing);
      expect(find.text('不可选已删除任务'), findsNothing);
      expect(find.text('待调整'), findsNothing);
      await tester.tap(find.text(root.title));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(repository.findById(task.id)!.parentId, root.id);
    },
  );

  for (final header in [true, false]) {
    testWidgets(
      '${header ? 'header' : 'properties'} project switch does not carry a same-name tag',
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
        if (!header) await _openProperties(tester);
        await _switchProject(tester, header: header);
        if (header) await _openProperties(tester);

        expect(find.widgetWithText(InputChip, '#仅来源'), findsNothing);
        expect(find.widgetWithText(InputChip, '#共享'), findsNothing);
        final targetChoice = find.widgetWithText(ActionChip, '#共享');
        await tester.ensureVisible(targetChoice);
        await tester.tap(targetChoice);
        await tester.pumpAndSettle();
        await tester.tap(find.text('保存'));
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
