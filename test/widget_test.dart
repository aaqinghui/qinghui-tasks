import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('creates a local task from the Android-style quick add sheet', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
        ],
        child: const QinghuiApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('今天'), findsWidgets);
    expect(find.text('任务'), findsOneWidget);
    expect(find.text('矩阵'), findsOneWidget);
    expect(find.text('日历'), findsOneWidget);

    await tester.tap(find.byTooltip('添加任务'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('quick-add-input')),
      '今天下午三点整理方案 #工作 !高',
    );
    await tester.pump();

    expect(find.text('交周报'), findsNothing);
    expect(find.text('下午'), findsNothing);
    expect(find.text('高优先级'), findsOneWidget);
    expect(find.text('#工作'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('quick-add-submit')));
    await tester.pumpAndSettle();
    expect(find.text('整理方案'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('task-checkbox-false')));
    await tester.pump();
    expect(find.textContaining('已完成“整理方案”'), findsOneWidget);
    expect(find.text('撤销'), findsOneWidget);
  });
}
