import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('320 宽 200% 字号以更多菜单访问矩阵规则，减少动态不生成移动副本', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
        ],
        child: const QinghuiApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(QhBottomBar), matching: find.text('矩阵')),
    );
    await tester.pumpAndSettle();
    final more = find.byTooltip('更多矩阵操作');
    expect(more, findsOneWidget);
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.tap(find.text('矩阵规则').last);
    await tester.pumpAndSettle();
    expect(find.text('什么算紧急'), findsOneWidget);
    expect(find.byKey(const ValueKey('matrix-movement')), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('矩阵只截止任务可试算、取消、切换和撤销，原任务不动', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    repo.createTask(TaskDraft(title: '客户合同', deadlineDate: DateTime.now()));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
        ],
        child: const QinghuiApp(),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.tap(f.last);
      await tester.pumpAndSettle();
    }

    await tap(
      find.descendant(of: find.byType(QhBottomBar), matching: find.text('矩阵')),
    );
    Finder inCell(String id) => find.descendant(
      of: find.byKey(ValueKey('matrix-$id')),
      matching: find.text('客户合同'),
    );
    expect(inCell('later'), findsOneWidget);
    final rules = find.byKey(const ValueKey('matrix-rules-button'));
    expect(rules, findsOneWidget);
    await tap(rules);
    await tap(find.text('截止优先'));
    await tap(find.text('取消'));
    expect(find.text('矩阵规则'), findsOneWidget);
    expect(repo.matrix.read().revision, 0);
    await tap(find.byType(BackButton));
    expect(inCell('later'), findsOneWidget);
    await tap(rules);
    await tap(find.text('截止优先'));
    await tester.tap(find.text('切换方案'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byKey(const ValueKey('matrix-movement')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(inCell('urgentOnly'), findsOneWidget);
    await tap(find.text('撤销'));
    expect(inCell('later'), findsOneWidget);
    expect(repo.listActive().single.version, 1);
    expect(repo.listActive().single.dueDate, isNull);
    await tester.longPress(find.text('客户合同'));
    await tester.pumpAndSettle();
    expect(find.textContaining('无可用排期'), findsOneWidget);
    await tap(find.text('调整规则'));
    await tap(find.text('什么算重要'));
    await tester.enterText(find.byType(TextField).first, '重要客户');
    await tap(find.text('重要条件'));
    await tap(find.text('添加条件'));
    await tap(find.text('置顶'));
    await tap(find.text('完成'));
    await tap(find.text('完成'));
    await tap(find.text('仅保存'));
    await tap(find.text('仅保存'));
    expect(repo.matrix.read().rules.profiles.single['name'], '重要客户');
    expect(repo.matrix.read().rules.activeId, 'builtin:classic@1');
    expect(
      repo.matrix.read().rules.profiles.single['importance']['include'],
      hasLength(2),
    );
  });
}
