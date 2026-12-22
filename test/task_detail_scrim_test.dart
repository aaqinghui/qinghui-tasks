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
import 'package:qinghui_tasks/domain/services/interaction_rules.dart';
import 'package:qinghui_tasks/features/tasks/task_editor_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _openDetail(
  WidgetTester tester, {
  bool reduceMotion = false,
  bool draft = false,
  TaskDraft taskDraft = const TaskDraft(title: '详情任务'),
  double statusTop = 0,
  double horizontalInset = 0,
}) async {
  final database = QhDatabase.inMemory();
  addTearDown(database.close);
  final task = TaskRepository(database).createTask(taskDraft);
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
      ],
      child: MaterialApp(
        theme: reduceMotion ? QhTheme.dark() : QhTheme.light(),
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(reduceMotion ? 2 : 1),
              padding: media.padding.copyWith(
                top: statusTop,
                left: horizontalInset,
                right: horizontalInset,
              ),
              viewPadding: media.viewPadding.copyWith(
                top: statusTop,
                left: horizontalInset,
                right: horizontalInset,
              ),
            ),
            child: child!,
          );
        },
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    showTaskEditor(context, draft ? null : task.id),
                child: const Text('打开详情'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开详情'));
  await tester.pumpAndSettle();
}

final _handle = find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == '全屏查看',
);

double _scrimAlpha(WidgetTester tester) {
  final painted = find.byKey(const ValueKey('task-detail-scrim'));
  if (painted.evaluate().isNotEmpty) {
    return tester.widget<ColoredBox>(painted).color.a;
  }
  return tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color?.a ??
      0;
}

void main() {
  testWidgets(
    'drag fades the scrim, cancellation restores it, and tap expands',
    (tester) async {
      await _openDetail(tester);
      expect(_scrimAlpha(tester), closeTo(.28, .001));

      final peekTop = tester.getTopLeft(_handle).dy;
      final gesture = await tester.startGesture(tester.getCenter(_handle));
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -230));
      await tester.pump();
      expect(_scrimAlpha(tester), inExclusiveRange(0, .14));
      expect(tester.getTopLeft(_handle).dy, lessThan(peekTop));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(_scrimAlpha(tester), closeTo(.28, .001));
      expect(tester.getTopLeft(_handle).dy, closeTo(peekTop, .01));

      await tester.tap(_handle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(_scrimAlpha(tester), inExclusiveRange(0, .28));
      await tester.pumpAndSettle();
      expect(_scrimAlpha(tester), 0);
      expect(_handle, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditorSheet), findsNothing);
    },
  );

  testWidgets('peek barrier dismisses the detail sheet', (tester) async {
    await _openDetail(tester);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorSheet), findsNothing);
  });

  testWidgets('reduced motion expands to full height at once', (tester) async {
    await _openDetail(tester, reduceMotion: true);
    await tester.tap(_handle);
    await tester.pump();
    expect(_scrimAlpha(tester), 0);
    expect(
      tester.getRect(find.byKey(const ValueKey('task-detail-sheet'))),
      const Rect.fromLTRB(0, 0, 800, 600),
    );
    expect(_handle, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorSheet), findsNothing);
  });

  testWidgets('downward drag stays pinned when the viewport grows', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 320);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _openDetail(tester);
    final sheet = find.byKey(const ValueKey('task-detail-sheet'));
    final peekHeight = tester.getSize(sheet).height;
    final gesture = await tester.startGesture(tester.getCenter(_handle));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 50));
    await tester.pump();
    expect(tester.getSize(sheet).height, closeTo(peekHeight, 0.01));
    expect(_scrimAlpha(tester), closeTo(.28, .001));
    await gesture.cancel();
    tester.view.physicalSize = const Size(800, 800);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(_scrimAlpha(tester), closeTo(.28, .001));
  });

  testWidgets('new drafts keep their default scrim', (tester) async {
    await _openDetail(tester, draft: true);
    expect(_scrimAlpha(tester), closeTo(.28, .001));
  });
  testWidgets(
    'peek uses compact cap and read fills the viewport without handle',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _openDetail(
        tester,
        statusTop: 39,
        taskDraft: TaskDraft(
          title: '长详情任务',
          checklistItems: [
            for (var index = 0; index < 24; index++)
              TaskChecklistItem(
                id: 'step-$index',
                title: '步骤 $index',
                sortOrder: index,
              ),
          ],
        ),
      );
      final sheet = find.byKey(const ValueKey('task-detail-sheet'));
      final cap = QhInteractionRules.taskDetailCompactCap(844, 39, true);
      expect(tester.getSize(sheet).height, closeTo(cap, 0.01));
      expect(tester.getTopLeft(sheet).dy, closeTo(844 - cap, 0.01));
      expect(_handle, findsOneWidget);
      final drag = await tester.startGesture(tester.getCenter(_handle));
      await drag.moveBy(const Offset(0, -30));
      await tester.pump();
      await drag.moveBy(const Offset(0, -30));
      await tester.pump();
      final draggedHeight = tester.getSize(sheet).height;
      expect(draggedHeight, greaterThan(cap));
      expect(draggedHeight, lessThanOrEqualTo(cap + 40));
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, closeTo(cap, 0.01));

      await tester.tap(_handle);
      await tester.pumpAndSettle();
      expect(tester.getRect(sheet), const Rect.fromLTRB(0, 0, 390, 844));
      expect(_handle, findsNothing);
      expect(_scrimAlpha(tester), 0);
      expect(
        tester.getTopLeft(find.byTooltip('关闭任务详情')).dy,
        greaterThanOrEqualTo(39),
      );
    },
  );

  testWidgets('draft sheet wraps content under draft cap and status bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _openDetail(tester, draft: true, statusTop: 40);
    final sheet = find.byKey(const ValueKey('task-detail-sheet'));
    final cap = QhInteractionRules.taskDetailCompactCap(240, 40, false);
    final rect = tester.getRect(sheet);
    expect(rect.height, lessThanOrEqualTo(cap + 0.01));
    expect(rect.top, greaterThanOrEqualTo(40 - 0.01));
    expect(_handle, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unchanged edit back dismisses the detail sheet', (tester) async {
    await _openDetail(tester);
    await tester.tap(find.text('添加描述'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-editor-note')), findsOneWidget);
    expect(find.byTooltip('返回编辑'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorSheet), findsNothing);
  });
  testWidgets('dragging the document area expands the peek sheet', (
    tester,
  ) async {
    await _openDetail(tester);
    final document = find.byKey(const ValueKey('editor-document'));
    final gesture = await tester.startGesture(tester.getCenter(document));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey('task-detail-sheet'))),
      const Rect.fromLTRB(0, 0, 800, 600),
    );
    expect(_handle, findsNothing);
  });

  testWidgets('detail and advanced views respect safe area insets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _openDetail(tester, statusTop: 40, horizontalInset: 44);
    final sheet = find.byKey(const ValueKey('task-detail-sheet'));
    final rect = tester.getRect(sheet);
    expect(rect.left, 44);
    expect(rect.right, 800 - 44);
    expect(tester.getTopLeft(find.text('详情任务')).dx, closeTo(62, 1));

    await tester.tap(find.byTooltip('更多设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更多属性'));
    await tester.pumpAndSettle();
    expect(find.text('任务属性'), findsOneWidget);
    final back = find.byTooltip('返回编辑');
    final backTopLeft = tester.getTopLeft(back);
    expect(backTopLeft.dx, greaterThanOrEqualTo(44));
    expect(backTopLeft.dy, greaterThanOrEqualTo(40));
    expect(tester.takeException(), isNull);
  });
}
