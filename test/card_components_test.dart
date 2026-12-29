// Exercise the production controls with stable layout and real task state.
// Observe intermediate frames, not just the final widget tree.
// Rendering preferences and mock storage are scoped to each test.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_appearance.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/appearance.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/features/tasks/task_group_section.dart';
import 'package:qinghui_tasks/features/tasks/task_row.dart';

import '../tool/card_gallery.dart';
import '../tool/ui_gallery.dart';
import 'task_interactions_test.dart' show database, launch, manage;

Duration ms(int n) => Duration(milliseconds: n);
Widget host(
  Widget child, {
  double width = 358,
  double height = 540,
  bool reduced = false,
  bool dark = false,
  double scale = 1,
  String preset = 'calm',
}) {
  final config = AppearanceConfig(preset: preset);
  return MaterialApp(
    theme: dark
        ? QhTheme.dark(appearance: config)
        : QhTheme.light(appearance: config),
    home: QhAppearanceScope(
      config: config,
      child: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: reduced,
            ),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, height: height, child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

// A 2D scale leaves Z at 1, so the largest of all three axes hides compression.
double paintedScale(WidgetTester t, Finder f) =>
    t.renderObject<RenderBox>(f).getTransformTo(null).getColumn(0).length;
Finder inside(Type type, Finder f) =>
    find.descendant(of: find.byType(type), matching: f);
Widget action({
  VoidCallback? onTap,
  String title = '控件类型',
  String value = '全局',
  Widget? trailing,
}) => QhSettingsActionRow(
  icon: Symbols.layers_rounded,
  title: title,
  value: value,
  onTap: onTap,
  trailing: trailing,
);
Widget heading(int count, {bool open = false, VoidCallback? onToggle}) =>
    QhGroupHeading(
      title: '已完成',
      count: count,
      animateCount: true,
      dotColor: Colors.green,
      expanded: open,
      onToggle: onToggle ?? () {},
    );
Widget blank(String title, {Widget? action}) => QhEmptyState(
  icon: Symbols.folder_open_rounded,
  title: title,
  action: action,
);
void main() {
  testWidgets('设置行按下只缩图标，默认箭头微移，滑出由滚动接管', (t) async {
    var taps = 0;
    await t.pumpWidget(
      host(
        ListView(
          children: [
            action(onTap: () => taps++),
            const SizedBox(height: 1000),
          ],
        ),
      ),
    );
    final row = find.byType(ListTile);
    final icon = find.byIcon(Symbols.layers_rounded);
    final arrow = inside(ListTile, find.byType(RichText)).last;
    final bounds = t.getRect(row), start = t.getCenter(arrow);
    final gesture = await t.startGesture(t.getCenter(row));
    await t.pump(ms(130));
    await t.pump(ms(150));
    expect(paintedScale(t, icon), closeTo(.93, .005));
    expect(t.getCenter(arrow).dx - start.dx, closeTo(2, .1));
    expect(t.getRect(row), bounds);
    await gesture.moveBy(const Offset(0, -48));
    await t.pump();
    await gesture.up();
    await t.pumpAndSettle();
    expect(taps, 0);
    expect(paintedScale(t, icon), 1);
    expect(t.getCenter(arrow).dx, start.dx);
  });
  testWidgets('设置行值改变时原位进入，键盘激活只执行一次', (t) async {
    var taps = 0;
    void activate() {
      taps++;
    }

    await t.pumpWidget(host(action(onTap: activate)));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(taps, 1);
    final y = t.getCenter(find.text('全局')).dy;
    await t.pumpWidget(host(action(value: '今天', onTap: activate)));
    expect(t.getCenter(find.text('今天')).dy, greaterThan(y));
    await t.pumpAndSettle();
    expect(t.getCenter(find.text('今天')).dy, y);
    expect(find.text('全局'), findsNothing);
    expect(taps, 1);
  });
  testWidgets('窄屏双倍字号时标题和设置值保留单行与完整语义', (t) async {
    const name = '页面与控件的显示范围', value = '今天的紧凑分组视图';
    await t.pumpWidget(
      host(
        action(title: name, value: value, onTap: () {}),
        width: 288,
        scale: 2,
        dark: true,
      ),
    );
    expect(t.takeException(), isNull);
    for (final label in [name, value]) {
      final text = t.widget<Text>(find.text(label));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(t.getSize(find.text(label)).width, greaterThan(0));
      expect(find.bySemanticsLabel(RegExp(label)), findsWidgets);
    }
    expect(
      t.getCenter(find.text(name)).dy,
      closeTo(t.getCenter(find.text(value)).dy, 1),
    );
  });
  testWidgets('自定义尾部、只读设置和减少动态不产生额外位移', (t) async {
    var taps = 0;
    const suffix = Icon(Symbols.lock_rounded);
    await t.pumpWidget(
      host(
        Column(
          children: [
            action(),
            action(trailing: suffix, onTap: () => taps++),
          ],
        ),
        reduced: true,
      ),
    );
    final pos = t.getCenter(find.byWidget(suffix));
    for (final row in [
      find.byType(ListTile).first,
      find.byType(ListTile).last,
    ]) {
      final p = await t.startGesture(t.getCenter(row));
      await t.pump(ms(200));
      await t.pump(ms(150));
      expect(t.getCenter(find.byWidget(suffix)), pos);
      expect(paintedScale(t, find.byIcon(Symbols.layers_rounded).last), 1);
      await p.up();
      await t.pumpAndSettle();
    }
    expect(taps, 1);
  });
  testWidgets('已完成组连续展开收起，箭头和内容高度中途折返', (t) async {
    final db = database(), repo = TaskRepository(db);
    final item = repo.createTask(
      TaskDraft(title: '读完设计稿', dueDate: DateTime.now()),
    );
    repo.setCompleted(item.id, true);
    await launch(t, db);
    final section = find.ancestor(
      of: find.text('展开'),
      matching: find.byType(TaskGroupSection),
    );
    final closed = t.getSize(section).height;
    await t.tap(find.text('展开'));
    await t.pump();
    await t.pump(ms(65));
    final rotated = inside(QhGroupHeading, find.byType(RotationTransition));
    expect(rotated, findsOneWidget);
    final turn = t.widget<RotationTransition>(rotated).turns.value.abs();
    expect(turn, inExclusiveRange(0, .5));
    final openSection = find.ancestor(
      of: find.text('收起'),
      matching: find.byType(TaskGroupSection),
    );
    final during = t.getSize(openSection).height;
    expect(during, greaterThan(closed));
    await t.tap(find.text('收起'));
    await t.pump();
    expect(t.getSize(section).height, closeTo(during, .1));
    await t.pumpAndSettle();
    expect(t.getSize(section).height, closed);
    expect(find.text('读完设计稿'), findsNothing);
    await t.tap(find.text('展开'));
    await t.pumpAndSettle();
    expect(t.getSize(openSection).height, greaterThan(during));
    expect(find.text('读完设计稿'), findsOneWidget);
    expect(repo.findById(item.id)!.completed, isTrue);
  });
  testWidgets('计数变化只朗读和绘制最新值，快速连变不叠字', (t) async {
    await t.pumpWidget(host(heading(9)));
    await t.pumpWidget(host(heading(10)));
    await t.pump(ms(50));
    expect(find.text('9'), findsNothing);
    await t.pumpWidget(host(heading(11)));
    await t.pump(ms(108));
    expect(find.text('10'), findsNothing);
    expect(paintedScale(t, find.text('11')), greaterThan(1));
    await t.pumpAndSettle();
    expect(paintedScale(t, find.text('11')), 1);
  });
  testWidgets('减少动态立即切换，标题提供展开状态和操作', (t) async {
    var calls = 0;
    await t.pumpWidget(
      host(heading(7, onToggle: () => calls++), reduced: true),
    );
    await t.tap(find.text('展开'));
    expect(calls, 1);
    await t.pumpWidget(host(heading(8, open: true), reduced: true));
    expect(
      t.getSemantics(find.text('收起')),
      matchesSemantics(
        isExpanded: true,
        hasExpandedState: true,
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        label: '已完成\n8\n收起',
      ),
    );
    expect(paintedScale(t, find.text('8')), 1);
  });
  for (final dark in [false, true]) {
    testWidgets('真实任务行长分类限宽，不挤标题，单独朗读分类名，深色 $dark', (t) async {
      const name = '来访记录和重要文件归档';
      final task = TaskRepository(
        database(),
      ).createTask(const TaskDraft(title: '本周整理'));
      await t.pumpWidget(
        host(
          TaskRow(
            task: task,
            category: TaskCategory(
              id: 'one',
              name: name,
              color: dark ? '#151922' : '#FDF4A0',
              icon: '书',
            ),
            today: DateTime.now(),
            onTap: () {},
            onToggle: () {},
            onLongPress: null,
          ),
          width: 260,
          dark: dark,
          scale: 2,
        ),
      );
      expect(t.takeException(), isNull);
      expect(
        t.getSize(find.byType(QhCategoryBadge)).width,
        lessThanOrEqualTo(260 * .32 + .01),
      );
      final txt = t.widget<Text>(find.text(name));
      expect(txt.maxLines, 1);
      expect(find.bySemanticsLabel('分类 $name'), findsOneWidget);
      final badge = inside(QhCategoryBadge, find.byType(DecoratedBox));
      final fill =
          (t.widget<DecoratedBox>(badge).decoration as BoxDecoration).color!;
      final a = txt.style!.color!.computeLuminance() + .05,
          b = fill.computeLuminance() + .05;
      expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
      expect(t.getSize(find.text('本周整理')).width, greaterThan(70));
    });
  }
  testWidgets('空状态进入和换场有轻弹，同一状态重建不重播', (t) async {
    final icon = find.byIcon(Symbols.folder_open_rounded);
    await t.pumpWidget(host(blank('今天没有安排')));
    expect(paintedScale(t, icon), closeTo(.9, .005));
    await t.pump(ms(150));
    expect(paintedScale(t, icon), greaterThan(1));
    await t.pumpAndSettle();
    await t.pumpWidget(host(blank('今天没有安排')));
    expect(paintedScale(t, icon), 1);
    await t.pumpWidget(host(blank('收集箱是空的')));
    expect(paintedScale(t, icon), closeTo(.9, .005));
    await t.pumpWidget(host(blank('没有匹配结果'), reduced: true));
    expect(paintedScale(t, icon), 1);
    expect(find.text('收集箱是空的'), findsNothing);
  });
  testWidgets('双倍字号和键盘挤压下可触达空状态原有操作', (t) async {
    var taps = 0;
    await t.pumpWidget(
      host(
        blank(
          '还没有自定义清单',
          action: FilledButton(
            onPressed: () => taps++,
            child: const Text('新建清单'),
          ),
        ),
        height: 165,
        width: 288,
        scale: 2,
        dark: true,
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.text('新建清单'));
    await t.pumpAndSettle();
    await t.tap(find.text('新建清单'));
    await t.pumpAndSettle();
    expect(taps, 1);
  });
  testWidgets('管理页空清单可直接新建，取消仍在原处', (t) async {
    final db = database();
    await launch(t, db);
    await manage(t);
    expect(find.byType(QhEmptyState), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, '新建清单'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
    await t.tap(find.text('取消').last);
    await t.pumpAndSettle();
    expect(find.text('还没有自定义清单'), findsOneWidget);
  });

  testWidgets('切换设置分隔线不改变任一行的位置和高度', (t) async {
    Widget sample(String preset) => host(
      Card(
        margin: EdgeInsets.zero,
        child: QhSettingsActionGroup(
          children: [
            action(title: '页面与控件'),
            action(title: '布局项目'),
          ],
        ),
      ),
      preset: preset,
    );
    await t.pumpWidget(sample('calm'));
    final rows = find.byType(ListTile);
    final a = t.getRect(rows.first), b = t.getRect(rows.last);
    expect(inside(QhSettingsActionGroup, find.byType(Divider)), findsNothing);
    await t.pumpWidget(sample('compact'));
    await t.pumpAndSettle();
    expect(t.getRect(rows.first), a);
    expect(t.getRect(rows.last), b);
    final divider = t.getRect(
      inside(QhSettingsActionGroup, find.byType(Divider)),
    );
    expect(divider.left, t.getTopLeft(find.text('页面与控件')).dx);
    expect(divider.bottom, b.top);
    expect(divider.height, 1);
  });
  testWidgets('关闭过程中退出触控和读屏，收起后不构建隐藏内容', (t) async {
    var calls = 0, builds = 0;
    Widget sample(bool expanded, {bool reduced = false}) => host(
      Column(
        children: [
          QhGroupReveal(
            expanded: expanded,
            child: Builder(
              builder: (context) {
                builds++;
                return action(title: '仅展开时可用', onTap: () => calls++);
              },
            ),
          ),
        ],
      ),
      reduced: reduced,
    );
    await t.pumpWidget(sample(false));
    expect(builds, 0);
    await t.pumpWidget(sample(true));
    await t.pumpAndSettle();
    final point = t.getCenter(find.text('仅展开时可用'));
    // Closing rows can still paint and have cached debugSemantics.
    // Query the attached accessibility tree, as a screen reader would.
    final accessible = find.semantics.byLabel(RegExp('仅展开时可用'));
    expect(accessible, findsOneWidget);
    await t.pumpWidget(sample(false));
    await t.pump(ms(35));
    expect(accessible, findsNothing);
    expect(
      t
          .widget<ExcludeSemantics>(
            inside(QhGroupReveal, find.byType(ExcludeSemantics)).first,
          )
          .excluding,
      isTrue,
    );
    await t.tapAt(point);
    await t.pumpAndSettle();
    expect(calls, 0);
    expect(find.text('仅展开时可用'), findsNothing);
    await t.pumpWidget(sample(true, reduced: true));
    expect(find.text('仅展开时可用'), findsOneWidget);
    await t.pumpWidget(sample(false, reduced: true));
    expect(find.text('仅展开时可用'), findsNothing);
  });
  testWidgets('组件示例中的组、分类和空状态可独立切换，不写入业务', (t) async {
    await t.pumpWidget(
      host(const CardGallery(), width: 320, height: 700, scale: 2, dark: true),
    );
    await t.pumpAndSettle();
    Future<void> tapLabel(String text) async {
      final item = find.text(text).last;
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    await tapLabel('分隔线');
    expect(
      inside(QhSettingsActionGroup, find.byType(Divider)),
      findsNWidgets(2),
    );
    await tapLabel('分类名称');
    expect(find.text('需要核对的跨组项目材料'), findsOneWidget);
    await tapLabel('改变数量');
    expect(inside(QhGroupHeading, find.text('10')), findsOneWidget);
    await tapLabel('收起');
    expect(find.text('分类名称'), findsNothing);
    await tapLabel('展开');
    expect(find.text('需要核对的跨组项目材料'), findsOneWidget);
    await tapLabel('今天');
    await tapLabel('已完成');
    expect(find.text('待办都完成了'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('反馈展示页保留按钮入口，并能进入和退出分组示例', (t) async {
    await t.pumpWidget(const UiGallery());
    await t.pumpAndSettle();
    await t.tap(find.text('反馈'));
    await t.pumpAndSettle();
    final button = find.byKey(const ValueKey('gallery-button-samples'));
    final card = find.byKey(const ValueKey('gallery-card-samples'));
    expect(t.getTopLeft(button).dy, lessThan(t.getTopLeft(card).dy));
    await t.ensureVisible(card);
    await t.pumpAndSettle();
    await t.tap(card);
    await t.pumpAndSettle();
    expect(find.byType(CardGallery), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(button, findsOneWidget);
    expect(card, findsOneWidget);
  });

  testWidgets('第六批 局部反馈取消不触发，到位保持 150 毫秒再用 450 毫秒退净', (t) async {
    await t.pumpWidget(host(const CardGallery(), width: 390, height: 760));
    await t.pumpAndSettle();
    final area = find.byKey(const ValueKey('gallery-local-press'));
    final glow = find.byKey(const ValueKey('gallery-arrival'));
    final rect = t.getRect(area);
    final g = await t.startGesture(rect.center);
    await t.pump(ms(120));
    await t.pump(ms(120));
    await g.cancel();
    await t.pumpAndSettle();
    expect(glow, findsNothing);
    await t.tap(area);
    await t.pump();
    await t.pump(ms(150));
    expect(t.widget<Opacity>(glow).opacity, 1);
    await t.pump(ms(225));
    expect(t.widget<Opacity>(glow).opacity, closeTo(.5, .001));
    await t.pump(ms(225));
    expect(glow, findsNothing);
    expect(t.getRect(area), rect);
    await t.pumpAndSettle();
  });
}
