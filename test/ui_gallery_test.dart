// Exercise the same public controls as the app, with deterministic data.
// The checks below cover semantics and layout, not hardware or touch feel.
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/tasks/task_row.dart';
import '../tool/ui_gallery.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('实际设置控件的热区、语义标签和文字对比度 dark=$dark', (t) async {
      final handle = t.ensureSemantics();
      try {
        var enabled = false;
        await t.pumpWidget(
          MaterialApp(
            theme: dark ? QhTheme.dark() : QhTheme.light(),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, refresh) => Column(
                  children: [
                    QhSwitchTile(
                      value: enabled,
                      onChanged: (v) => refresh(() => enabled = v),
                      title: const Text('同步提醒'),
                    ),
                    QhSettingsActionRow(
                      icon: Icons.schedule,
                      title: '选择时段',
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        for (final state in [false, true]) {
          expect(enabled, state);
          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
          await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(t, meetsGuideline(textContrastGuideline));
          await t.tap(find.byType(Switch));
          await t.pumpAndSettle();
        }
        expect(enabled, isFalse);
      } finally {
        handle.dispose();
      }
    });
  }
  testWidgets('展示页切换选项后真实控件保留状态，任务可完成再撤销', (t) async {
    await t.pumpWidget(const UiGallery());
    await t.pumpAndSettle();
    expect(find.byType(QhSegmented), findsOneWidget);
    await t.tap(find.text('显示已完成'));
    await t.pumpAndSettle();
    expect(
      t.widget<QhSwitchTile>(find.widgetWithText(QhSwitchTile, '显示已完成')).value,
      isTrue,
    );
    await t.tap(find.text('任务'));
    await t.pumpAndSettle();
    expect(find.byType(TaskRow), findsWidgets);
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 110));
    expect(find.byKey(const ValueKey('completion-pop')), findsOneWidget);
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    expect(
      t.widget<TaskRow>(find.byType(TaskRow).first).task.completed,
      isFalse,
    );
    await t.tap(find.text('控件'));
    await t.pumpAndSettle();
    expect(
      t.widget<QhSwitchTile>(find.widgetWithText(QhSwitchTile, '显示已完成')).value,
      isTrue,
    );
  });
  testWidgets('展示页可直接恢复并撤销恢复', (t) async {
    await t.pumpWidget(const UiGallery());
    await t.pumpAndSettle();
    await t.tap(find.text('显示已完成'));
    await t.pumpAndSettle();
    await t.tap(find.text('任务'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('task-checkbox-false')).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 420));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('task-checkbox-true')).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 180));
    await t.pumpAndSettle();
    expect(find.text('已恢复第 1 项'), findsOneWidget);
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    expect(
      t.widget<TaskRow>(find.byType(TaskRow).first).task.completed,
      isTrue,
    );
  });

  testWidgets('展示页在窄屏、大字号、深色与不同任务量之间可切换', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(const UiGallery());
    await t.pumpAndSettle();
    Future<void> change(String name) async {
      final option = find.text(name).last;
      await t.ensureVisible(option);
      await t.pumpAndSettle();
      await t.tap(option);
      await t.pumpAndSettle();
    }

    Future<void> settings(String count) async {
      await t.tap(find.byTooltip('预览设置'));
      await t.pumpAndSettle();
      await change(count);
      await change('应用');
    }

    await t.tap(find.byTooltip('预览设置'));
    await t.pumpAndSettle();
    for (final choice in ['深色', '320', '200%', '0 项', '应用']) {
      await change(choice);
    }
    final ctx = t.element(find.byType(QhSegmented));
    expect(Theme.of(ctx).brightness, Brightness.dark);
    expect(MediaQuery.textScalerOf(ctx).scale(14), 28);
    expect(t.getSize(find.byType(Scaffold).first).width, 320);
    await change('任务');
    expect(find.byType(QhEmptyState), findsOneWidget);
    for (final n in [1, 10, 50, 100]) {
      await settings('$n 项');
      expect(find.byType(TaskRow), findsWidgets);
      expect(find.text('$n'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    await change('反馈');
    await change('打开面板');
    expect(find.byType(BottomSheet), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('展示页的独立开关和文字各有一个动作', (t) async {
    await t.pumpWidget(const UiGallery());
    await t.pumpAndSettle();
    final sw = find.byKey(const ValueKey('preview-filter-visible'));
    expect(t.widget<QhSwitch>(sw).value, isTrue);
    await t.tap(sw);
    await t.pumpAndSettle();
    expect(t.widget<QhSwitch>(sw).value, isFalse);
    expect(find.byType(BottomSheet), findsNothing);
    await t.tap(find.text('工作日重点'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.widget<QhSwitch>(sw).value, isFalse);
  });
}
