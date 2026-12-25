import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/features/tasks/task_editor_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _openEditor(
  WidgetTester tester,
  QhDatabase database,
  String taskId, {
  required double width,
  required double height,
  double textScale = 1,
  double bottomPadding = 0,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  if (bottomPadding > 0) {
    tester.view.padding = FakeViewPadding(bottom: bottomPadding);
    addTearDown(tester.view.resetPadding);
  }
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
        theme: QhTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showTaskEditor(context, taskId),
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

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'narrow editor header shows the full inbox label at ${scale}x text',
      (tester) async {
        final database = QhDatabase.inMemory();
        addTearDown(database.close);
        final repository = TaskRepository(database);
        final task = repository.createTask(const TaskDraft(title: '待编辑任务'));

        await _openEditor(
          tester,
          database,
          task.id,
          width: 360,
          height: 780,
          textScale: scale,
        );

        final projectLabel = find.descendant(
          of: find.byTooltip('选择清单'),
          matching: find.text('收集箱'),
        );
        expect(projectLabel, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(projectLabel);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('peek editor project menu stays below the header and scrolls', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    for (var index = 1; index <= 14; index++) {
      repository.createProject(
        name: '清单项目 ${index.toString().padLeft(2, '0')}',
      );
    }
    final task = repository.createTask(const TaskDraft(title: '待编辑任务'));

    await _openEditor(
      tester,
      database,
      task.id,
      width: 390,
      height: 640,
      bottomPadding: 34,
    );

    final header = find.byTooltip('选择清单');
    final headerRect = tester.getRect(header);
    await tester.tap(header);
    await tester.pumpAndSettle();

    final firstProject = find.text('清单项目 01');
    expect(firstProject, findsOneWidget);
    final firstRect = tester.getRect(firstProject);
    expect(firstRect.top, greaterThanOrEqualTo(headerRect.bottom - 0.5));
    expect(firstRect.bottom, lessThanOrEqualTo(640 - 34));

    final menuScroll = find.ancestor(
      of: find.text('清单项目 14'),
      matching: find.byType(Scrollable),
    );
    expect(menuScroll, findsWidgets);
    expect(
      tester.state<ScrollableState>(menuScroll.first).position.maxScrollExtent,
      greaterThan(0),
    );
  });
}
