// Real list and quick-add routes verify hit geometry and SQLite results.
// The button specimens exercise the same theme and asynchronous action slot.
// No platform service or production account is needed.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/tasks/quick_add_sheet.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import '../tool/ui_gallery.dart';
import 'task_interactions_test.dart' show launch, database, tap;

Duration ms(int n) => Duration(milliseconds: n);
final _quick = find.byType(QuickAddSheet);
final _submit = find.byKey(const ValueKey('quick-add-submit'));
final _title = find.byKey(const ValueKey('quick-add-input'));
final _note = find.byKey(const ValueKey('quick-add-description'));
final _strip = find.byKey(const ValueKey('quick-add-tools'));
final _motion = find.byKey(const ValueKey('qh-button-motion'));

Future<void> open(
  WidgetTester t, {
  String text = '',
  TaskDraft? initial,
}) async {
  showQuickAddSheet(
    t.element(find.byType(QhPageHeader).first),
    initialText: text,
    initialDraft: initial,
  );
  await t.pumpAndSettle();
}

double scale(WidgetTester t, Finder button) {
  final transform = find.descendant(of: button, matching: _motion);
  return t.widget<Transform>(transform.first).transform.storage[0];
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('快速添加保留原来六个图标的单行和顺序，宽度 $width', (t) async {
      final db = database();
      await launch(t, db);
      t.view.physicalSize = Size(width, 900);
      if (width == 320) {
        t.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await open(
        t,
        initial: TaskDraft(
          title: '行程',
          dueDate: DateTime(2026, 12, 31),
          dueTimeMinutes: 870,
        ),
      );
      final tools =
          [
                Symbols.calendar_month_rounded,
                Symbols.flag_rounded,
                Symbols.sell_rounded,
                Symbols.folder_open_rounded,
                Symbols.checklist_rounded,
                Symbols.more_vert_rounded,
              ]
              .map((i) => find.descendant(of: _quick, matching: find.byIcon(i)))
              .toList();
      final points = tools.map(t.getCenter).toList();
      for (var i = 0; i < points.length; i++) {
        expect(points[i].dy, closeTo(points.first.dy, .5));
        if (i > 0) {
          expect(points[i].dx - points[i - 1].dx, greaterThanOrEqualTo(48));
        }
        expect(points[i].dx, inInclusiveRange(24, width - 24));
      }
      expect(
        find.descendant(of: _strip, matching: find.byType(Text)),
        findsNothing,
      );
      expect(t.getSize(_strip).height, 48);
      expect(t.getRect(_title).left, closeTo(t.getRect(_submit).left, 1));
      expect(t.getRect(_title).width, closeTo(t.getRect(_submit).width, 1));
      expect(t.getRect(_note).bottom, lessThanOrEqualTo(t.getRect(_strip).top));
      expect(t.getRect(_strip).bottom, lessThan(t.getRect(_submit).top));
      expect(t.takeException(), isNull);
      expect(
        find.descendant(of: _quick, matching: find.text('取消')),
        findsNothing,
      );
      expect(find.byTooltip('添加待办'), findsOneWidget);
    });
  }

  testWidgets('优先级轻压、拖出和选中不移动工具栏，更多仍进入分类与详细设置', (t) async {
    final db = database();
    await launch(t, db);
    await open(t, text: '核对海报');
    final flag = find.byTooltip('优先级，未设置');
    final rect = t.getRect(flag);
    final g = await t.startGesture(rect.center);
    await t.pump();
    await t.pump(ms(105));
    expect(scale(t, flag), closeTo(.90, .01));
    expect(t.getRect(flag), rect);
    await g.moveBy(const Offset(70, 0));
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('高优先级'), findsNothing);
    expect(scale(t, flag), 1);
    await t.tap(flag);
    await t.pumpAndSettle();
    await tap(t, '高优先级');
    final newFlag = find.byTooltip('优先级，高');
    expect(t.getRect(newFlag), rect);
    expect(
      find.descendant(
        of: _strip,
        matching: find.byKey(const ValueKey('tool-active')),
      ),
      findsWidgets,
    );
    await t.tap(find.descendant(of: _quick, matching: find.byTooltip('更多操作')));
    await t.pumpAndSettle();
    expect(find.text('详细设置'), findsOneWidget);
    expect(find.textContaining('分类：'), findsWidgets);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(_title).controller!.text, '核对海报');
    expect(TaskRepository(db).listActive(), isEmpty);
  });

  testWidgets('焦点描边不改变输入框尺寸，子面板返回保留选区和草稿', (t) async {
    final db = database();
    await launch(t, db);
    await open(t, text: '报价');
    final frame = find.byKey(const ValueKey('quick-input-focus'));
    final rect = t.getRect(frame);
    expect(rect.contains(t.getCenter(_title)), isTrue);
    expect(rect.contains(t.getCenter(_note)), isTrue);
    Color? borderColor() =>
        (t.widget<AnimatedContainer>(frame).decoration as BoxDecoration)
            .border!
            .top
            .color;
    expect(borderColor(), QhPalette.of(t.element(_quick)).primary);
    FocusManager.instance.primaryFocus!.unfocus();
    await t.pumpAndSettle();
    expect(borderColor(), Colors.transparent);
    expect(t.getRect(frame), rect);
    await t.tap(_title);
    await t.pumpAndSettle();
    final field = t.widget<TextField>(_title);
    field.controller!.selection = const TextSelection.collapsed(offset: 1);
    await t.tap(_note);
    await t.enterText(_note, '带上规格');
    await t.pumpAndSettle();
    expect(t.getRect(frame), rect);
    expect(borderColor(), QhPalette.of(t.element(_quick)).primary);
    await t.tap(find.byTooltip('设置日期和时间'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(t.widget<TextField>(_title).controller!.text, '报价');
    expect(t.widget<TextField>(_title).controller!.selection.baseOffset, 1);
    expect(t.widget<TextField>(_note).controller!.text, '带上规格');
    expect(TaskRepository(db).listActive(), isEmpty);
  });

  testWidgets('标题输入法组合期间禁用，失败可原位重试，连续激活只提交一次', (t) async {
    final db = database(), repo = TaskRepository(db);
    await launch(t, db);
    await open(t);
    final input = t.widget<TextField>(_title).controller!;
    input.value = const TextEditingValue(
      text: 'sheji',
      composing: TextRange(start: 0, end: 5),
    );
    await t.pump();
    expect(t.widget<FilledButton>(_submit).onPressed, isNull);
    await t.enterText(_title, '设计');
    await t.pumpAndSettle();
    final size = t.getSize(_submit);
    db.raw.execute(
      "CREATE TRIGGER reject_button BEFORE INSERT ON tasks BEGIN SELECT RAISE(ABORT, 'busy'); END",
    );
    await t.tap(_submit);
    await t.pumpAndSettle();
    expect(repo.listActive(), isEmpty);
    expect(input.text, '设计');
    expect(find.text('重试'), findsOneWidget);
    expect(t.getSize(_submit), size);
    db.raw.execute('DROP TRIGGER reject_button');
    final activate = t.widget<FilledButton>(_submit).onPressed!;
    activate();
    activate();
    await t.pumpAndSettle();
    expect(repo.listActive().single.title, '设计');
    expect(_quick, findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('四类按钮和图标按钮按压不改变外框，成功松开只激活一次 dark=$dark', (t) async {
      var calls = 0;
      void press() {
        calls++;
      }

      await t.pumpWidget(
        MaterialApp(
          theme: dark ? QhTheme.dark() : QhTheme.light(),
          home: Scaffold(
            body: Column(
              children: [
                FilledButton(onPressed: press, child: const Text('实心')),
                FilledButton.tonal(onPressed: press, child: const Text('浅底')),
                OutlinedButton(onPressed: press, child: const Text('描边')),
                TextButton(onPressed: press, child: const Text('文字')),
                IconButton(onPressed: press, icon: const Icon(Icons.add)),
                const FilledButton(onPressed: null, child: Text('禁用')),
              ],
            ),
          ),
        ),
      );
      final buttons = [
        for (final s in ['实心', '浅底']) find.widgetWithText(FilledButton, s),
        find.byType(OutlinedButton),
        find.byType(TextButton),
        find.byType(IconButton),
      ];
      for (final (i, b) in buttons.indexed) {
        final before = t.getRect(b);
        final g = await t.startGesture(before.center);
        await t.pump();
        await t.pump(ms(110));
        expect(scale(t, b), closeTo(i == 4 ? .9 : .95, .01));
        expect(t.getRect(b), before);
        expect(calls, i);
        await g.up();
        await t.pump();
        await t.pump(ms(110));
        expect(scale(t, b), greaterThan(1));
        await t.pumpAndSettle();
        expect(calls, i + 1);
        expect(scale(t, b), 1);
      }
      await t.tap(find.text('禁用'));
      await t.pumpAndSettle();
      expect(calls, 5);
    });
  }

  testWidgets('悬浮添加保持原位，取消手势无导航，减少动态时不缩放', (t) async {
    final db = database();
    await launch(t, db);
    final face = find.byType(FloatingActionButton);
    final fab = find.byKey(const ValueKey('task-add-motion'));
    final area = t.getRect(face);
    expect(t.getRect(fab), area);
    final pressed = await t.startGesture(area.center);
    await t.pump();
    await t.pump(ms(110));
    expect(
      scale(t, find.byKey(const ValueKey('task-add-motion'))),
      closeTo(.9, .01),
    );
    expect(t.getRect(fab), area);
    expect(t.getSize(face), area.size);
    expect(t.getCenter(face), area.center);
    expect(t.getRect(face).width, closeTo(area.width * .9, .1));
    final edge = t.hitTestOnBinding(area.centerLeft + const Offset(1, 0));
    final control = t.renderObject<RenderBox>(
      find.descendant(of: face, matching: find.byType(InkWell)).first,
    );
    expect(edge.path.any((e) => e.target == control), isTrue);
    await pressed.cancel();
    await t.pumpAndSettle();
    expect(_quick, findsNothing);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pumpAndSettle();
    final g = await t.startGesture(area.center);
    await t.pump();
    await t.pump(ms(110));
    expect(scale(t, find.byKey(const ValueKey('task-add-motion'))), 1);
    await g.cancel();
    await t.pumpAndSettle();
    expect(TaskRepository(db).listActive(), isEmpty);
  });

  testWidgets('展示页独立按钮保留宽度并展示失败、重试和成功，未连接任务库', (t) async {
    await t.pumpWidget(const UiGallery());
    await t.pumpAndSettle();
    await tap(t, '反馈');
    final entry = find.byKey(const ValueKey('gallery-button-samples'));
    await t.ensureVisible(entry);
    await t.tap(entry);
    await t.pumpAndSettle();
    await tap(t, '模拟失败');
    final action = find.byKey(const ValueKey('button-example-filled'));
    final before = t.getSize(action);
    await t.tap(action);
    await t.pump();
    await t.pump(ms(180));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.getSize(action), before);
    await t.pump(ms(400));
    await t.pumpAndSettle();
    expect(find.text('重试'), findsOneWidget);
    expect(t.getSize(action), before);
    await t.tap(find.text('重试'));
    await t.pump();
    await t.pump(ms(500));
    await t.pump();
    expect(find.byIcon(Symbols.check_rounded), findsOneWidget);
    await t.pump(ms(800));
    await t.pumpAndSettle();
    expect(t.getSize(action), before);
  });

  testWidgets('展示页复用日期、待办和可搜索清单面板，禁用时停止预览', (t) async {
    await t.pumpWidget(const UiGallery());
    await t.pumpAndSettle();
    await tap(t, '反馈');
    final entry = find.byKey(const ValueKey('gallery-button-samples'));
    await t.ensureVisible(entry);
    await t.tap(entry);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('日期与时间'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-schedule-handle')), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('待办'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, '添加待办步骤'), '可编辑步骤');
    await t.tap(find.byTooltip('添加待办'));
    await t.pumpAndSettle();
    await tap(t, '完成');
    expect(find.byTooltip('待办，1项'), findsOneWidget);
    await t.tap(find.byTooltip('清单'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, '搜索清单'), '旅行');
    await t.pumpAndSettle();
    await tap(t, '旅行计划');
    expect(find.byTooltip('清单，旅行计划'), findsOneWidget);
    await tap(t, '禁用');
    await t.tap(find.byTooltip('日期与时间'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('工具栏在按压时给予局部底色，取消不改变日程', (t) async {
    await launch(t, database());
    await open(t);
    final date = find.byTooltip('设置日期和时间');
    final finger = await t.startGesture(t.getCenter(date));
    await t.pump();
    await t.pump(ms(105));
    final face = find.descendant(
      of: date,
      matching: find.byKey(const ValueKey('tool-idle')),
    );
    final box = t.widget<AnimatedContainer>(face).decoration as BoxDecoration;
    expect(box.color, QhPalette.of(t.element(date)).primarySoft);
    await finger.cancel();
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-schedule-handle')), findsNothing);
    expect(
      (t.widget<AnimatedContainer>(face).decoration as BoxDecoration).color,
      Colors.transparent,
    );
  });
}
