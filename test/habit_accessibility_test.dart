import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/features/habits/habit_page.dart';

void main() {
  testWidgets('H11 暗色窄屏 200% 字号的大列表仍可打卡和打开详情', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = HabitRepository(db);
    for (int i = 0; i < 30; i++) {
      repo.create(
        HabitDraft(
          name: '${i + 1} 阅读计划',
          kind: HabitKind.minutes,
          target: 30,
          step: 10,
        ),
      );
    }
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [qhDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: QhTheme.dark(),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: const HabitPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('管理习惯'), findsOneWidget);
    await tester.tap(find.byTooltip('1 阅读计划，增加 10'));
    await tester.pumpAndSettle();
    expect(repo.rows('entry').single.value['amount'], 10);
    await tester.tap(find.text('1 阅读计划'));
    await tester.pumpAndSettle();
    expect(find.byType(HabitDetail), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
