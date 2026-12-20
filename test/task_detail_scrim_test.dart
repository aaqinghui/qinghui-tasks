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

Future<void> _openDetail(
  WidgetTester tester, {
  bool reduceMotion = false,
  bool draft = false,
}) async {
  final database = QhDatabase.inMemory();
  addTearDown(database.close);
  final task = TaskRepository(
    database,
  ).createTask(const TaskDraft(title: '详情任务'));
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(reduceMotion ? 2 : 1),
          ),
          child: child!,
        ),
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

  testWidgets(
    'reduced motion settles at once; the transparent barrier still dismisses',
    (tester) async {
      await _openDetail(tester, reduceMotion: true);
      await tester.tap(_handle);
      await tester.pump();
      expect(_scrimAlpha(tester), 0);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditorSheet), findsNothing);
    },
  );

  testWidgets('a compressed peek remains valid when the viewport grows', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 320);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _openDetail(tester);
    final gesture = await tester.startGesture(tester.getCenter(_handle));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 50));
    await tester.pump();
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
}
