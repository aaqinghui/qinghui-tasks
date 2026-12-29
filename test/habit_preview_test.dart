import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import '../tool/habit_preview.dart';

void main() {
  testWidgets('独立示例复用饮水加量和水波，连续三笔可单独回退', (t) async {
    await t.pumpWidget(
      MaterialApp(theme: QhTheme.light(), home: const HabitPreview(count: 5)),
    );
    await t.pumpAndSettle();
    final add = find.byTooltip('饮水，增加 250');
    await t.ensureVisible(add);
    for (var i = 0; i < 3; i++) {
      await t.tap(add);
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(find.byKey(const ValueKey('habit-water-wave')), findsNWidgets(3));
    await t.pumpAndSettle();
    expect(find.text('今日 1/4'), findsOneWidget);
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    expect(find.text('今日 0/4'), findsOneWidget);
    expect(find.textContaining('1,250', findRichText: true), findsOneWidget);
  });

  for (final n in [0, 3, 4, 10, 30]) {
    testWidgets('T0 五入口与点击位置 $n', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: QhTheme.light(),
          home: HabitPreview(count: n),
        ),
      );
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('新增'));
      await tester.enterText(find.byType(TextField), '新项目');
      if (n == 0) {
        await tap(find.text('保存'));
        expect(find.text('新项目'), findsOneWidget);
      } else {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      if (n >= 3) {
        final start = tester.getTopLeft(find.text('早起'));
        if (n == 4) expect(find.text('今日 0/3'), findsOneWidget);
        await tap(find.byTooltip('早起，打卡'));
        if (n == 4) expect(find.text('今日 1/3'), findsOneWidget);
        await tap(find.byTooltip('阅读，增加 10'));
        await tap(find.byTooltip('喝水，增加 1'));
        expect(tester.getTopLeft(find.text('早起')), start);
        if (n == 4) {
          expect(find.text('今日 2/3'), findsOneWidget);
          expect(find.text('本周达标 0/1'), findsOneWidget);
          await tap(find.byTooltip('跑步，打卡'));
          expect(find.text('本周达标 1/1'), findsOneWidget);
          expect(find.text('今日 2/3'), findsOneWidget);
        }
      }
      await tap(find.byTooltip('统计'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(find.text(n == 0 ? '新项目' : '早起'));
      await tap(find.text('删除'));
      await tap(find.byTooltip('管理习惯'));
      await tap(find.text('恢复'));
      await tap(find.text('今天').last);
      expect(find.text('整理会议记录'), findsOneWidget);
      await tap(find.text('今日习惯'));
      expect(find.text('整理会议记录'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
