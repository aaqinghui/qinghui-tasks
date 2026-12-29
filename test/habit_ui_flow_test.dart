// Exercise production navigation and SQLite outcomes with a shared local clock.
// Both account generation and calendar day can change during an open route.
// Intermediate frames matter for controls that used to move their neighbours.
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:qinghui_tasks/design/qh_components.dart' show QhArrival;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/habit_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/features/habits/habit_page.dart';

class _App {
  _App(this.t) {
    addTearDown(db.close);
  }
  final WidgetTester t;
  final db = QhDatabase.inMemory();
  DateTime now = DateTime(2026, 12, 29, 12);
  late final repo = HabitRepository(db, clock: () => now);
  late ProviderContainer scope;
  int get writes =>
      db.raw.select('SELECT count(*) AS n FROM habit_operations').single['n']
          as int;
  void changeTarget() =>
      db.raw.execute('UPDATE sync_authority SET epoch=epoch+1');
  Future<void> show(Widget page, {bool large = false}) async {
    t.view.physicalSize = Size(large ? 320 : 390, large ? 860 : 1050);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [habitRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: large ? QhTheme.dark() : QhTheme.light(),
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
            child: w!,
          ),
          home: page,
        ),
      ),
    );
    await t.pumpAndSettle();
    scope = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  }

  Future<void> tap(Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> text(String s) => tap(find.text(s).first);
  Future<void> refresh() async {
    scope.read(habitRevisionProvider.notifier).refresh();
    await t.pumpAndSettle();
  }
}

Finder key(String k) => find.byKey(ValueKey(k));
void main() {
  testWidgets('复核 面板跨午夜刷新今天，完成后继续跟随本地日', (t) async {
    final a = _App(t)..now = DateTime(2026, 12, 29, 23, 59);
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('选择日期'));
    a.now = DateTime(2026, 12, 30, 0, 1);
    await a.refresh();
    final today = find.descendant(
      of: key('pick-2026-12-30'),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label?.contains('今天') == true,
      ),
    );
    expect(today, findsOneWidget);
    await a.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('今天')),
    );
    await a.text('完成');
    expect(find.text('12月30日 周三'), findsOneWidget);
    a.now = DateTime(2026, 12, 31);
    await a.refresh();
    expect(find.text('12月31日 周四'), findsOneWidget);
    expect(a.writes, 0);
  });
  testWidgets('复核 跨午夜新建选今天与固定候选分别保留', (t) async {
    final a = _App(t);
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('添加习惯'));
    await t.enterText(key('habit-name'), '早读');
    await a.text('开始日期');
    a.now = DateTime(2026, 12, 30, 0, 1);
    await a.refresh();
    await a.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('今天')),
    );
    await a.text('完成');
    await a.text('结束日期');
    await a.tap(key('pick-2026-12-31'));
    a.now = DateTime(2027, 1, 1);
    await a.refresh();
    await a.text('完成');
    expect(a.writes, 0);
    await a.text('保存');
    final h = a.repo.load().single.habit;
    expect(h.start, '2026-12-30');
    expect(h.end, '2026-12-31');
  });
  testWidgets('复核 日期完成前重新校验编辑下界，即便未收到刷新', (t) async {
    final a = _App(t);
    final id = a.repo.create(const HabitDraft(name: '散步', start: '2026-12-01'));
    await a.show(HabitEditor(existing: a.repo.one(id)));
    await a.text('结束日期');
    await a.tap(find.byTooltip('手动输入日期'));
    await t.enterText(key('habit-date-input'), '20261229');
    a.now = DateTime(2026, 12, 30);
    await a.text('完成');
    expect(find.textContaining('2026-12-30 至'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(a.writes, 1);
  });
  for (final label in ['选择恢复日', '选择结束日']) {
    testWidgets('复核 跨夜后$label不能再选当日', (t) async {
      final a = _App(t);
      a.repo.create(
        HabitDraft(
          name: '跑步',
          start: '2026-12-01',
          end: label == '选择结束日' ? '2026-12-27' : null,
        ),
      );
      await a.show(const HabitManagement());
      await a.tap(find.byTooltip('管理跑步'));
      await a.text(label == '选择结束日' ? '续期' : '暂停');
      await a.text(label);
      a.now = DateTime(2026, 12, 30, 0, 1);
      await a.refresh();
      expect(find.bySemanticsLabel(RegExp('2026-12-30.*不可选')), findsOneWidget);
      await a.text('完成');
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(a.writes, 1);
      await a.tap(key('pick-2026-12-31'));
      await a.text('完成');
      expect(a.writes, 1);
    });
  }
  for (final title in ['选择年份', '手动输入日期']) {
    testWidgets('复核 $title系统返回退一层，点遮罩取消全部', (t) async {
      final a = _App(t);
      await a.show(const HabitPage());
      await a.tap(find.byTooltip('选择日期'));
      await a.tap(key('pick-2026-12-22'));
      await a.tap(find.byTooltip(title));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(key('pick-2026-12-22'), findsOneWidget);
      await a.tap(find.byTooltip(title));
      await t.tapAt(const Offset(10, 25));
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('12月29日 周二'), findsOneWidget);
      expect(a.writes, 0);
    });
  }
  testWidgets('复核 日期格键盘与悬停使用圆角，保持焦点反馈', (t) async {
    final a = _App(t);
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('选择日期'));
    final cell = key('pick-2026-12-22');
    final ink = t.widget<InkWell>(
      find.descendant(of: cell, matching: find.byType(InkWell)),
    );
    expect(ink.borderRadius, isNotNull);
    expect(ink.borderRadius, isNot(BorderRadius.zero));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(t.getCenter(cell));
    await t.pumpAndSettle();
    expect(ink.focusColor, isNot(Colors.transparent));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(a.writes, 0);
  });
  testWidgets('复核 首页复制成功滚到新行并短亮', (t) async {
    final a = _App(t);
    a.repo.create(const HabitDraft(name: '快走'));
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('管理快走'));
    await a.text('复制为新习惯');
    await t.enterText(key('habit-name'), '晚间走路');
    await a.text('保存');
    final created = a.repo
        .load()
        .singleWhere((p) => p.habit.name == '晚间走路')
        .habit
        .id;
    final row = find.byWidgetPredicate(
      (w) =>
          w is QhArrival &&
          w.paintKey == ValueKey('habit-created-$created') &&
          w.signal != null,
    );
    expect(row, findsOneWidget);
    expect(find.text('晚间走路').hitTestable(), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
  });
  testWidgets('复核 首错聚焦单位和步长，保留未提交内容', (t) async {
    final a = _App(t);
    await a.show(const HabitEditor());
    await a.text('喝水');
    await t.enterText(key('habit-unit'), '');
    await t.enterText(key('habit-step'), '0');
    await a.text('保存');
    bool focused(String id) => t
        .widget<EditableText>(
          find.descendant(of: key(id), matching: find.byType(EditableText)),
        )
        .focusNode
        .hasFocus;
    expect(focused('habit-unit'), isTrue);
    await t.enterText(key('habit-unit'), '毫升');
    await a.text('保存');
    expect(focused('habit-step'), isTrue);
    expect(t.widget<TextField>(key('habit-step')).controller!.text, '0');
    expect(a.writes, 0);
  });

  testWidgets('切回有效状态不应丢草稿，错误输入不能变成别的增量', (t) async {
    final a = _App(t);
    await a.show(const HabitPage());
    await a.text('喝水');
    await t.enterText(key('habit-step'), '-2');
    await a.text('保存');
    expect(a.writes, 0);
    expect(find.textContaining('快捷增加应为'), findsOneWidget);
    await t.enterText(key('habit-step'), '2');
    await a.text('指定星期');
    for (final s in '一二三四五'.split('')) {
      await a.tap(find.byTooltip('周$s'));
    }
    expect(find.text('请至少选择一天'), findsOneWidget);
    await a.tap(find.byTooltip('周五'));
    await a.text('保存');
    expect(a.repo.load().single.rule(a.repo.today).mask, 16);
    expect(find.textContaining('2027-01-01'), findsOneWidget);
    expect(a.writes, 1);
  });
  testWidgets('历史页菜单将暂停和跳过分开，暂停只从今天生效', (t) async {
    final a = _App(t);
    final id = a.repo.create(const HabitDraft(name: '运动', start: '2026-12-01'));
    await a.show(HabitPage(initialDate: DateTime(2026, 12, 22)));
    await a.tap(find.byTooltip('管理运动'));
    expect(find.text('所选日 · 2026-12-22'), findsOneWidget);
    expect(find.text('整个习惯 · 2026-12-29'), findsOneWidget);
    await a.text('跳过这一天');
    expect(a.repo.one(id).day(DateTime(2026, 12, 22)).skipped, isTrue);
    expect(a.repo.one(id).day(a.now).skipped, isFalse);
    await a.tap(find.byTooltip('管理运动'));
    await a.text('暂停');
    await a.text('手动恢复');
    expect(a.repo.one(id).resting('2026-12-22'), isFalse);
    expect(a.repo.one(id).resting(a.repo.today), isTrue);
  });
  testWidgets('手动取消与清除结束日分离，确认前不写库', (t) async {
    final a = _App(t);
    await a.show(const HabitEditor());
    await a.text('结束日期');
    await a.tap(key('pick-2026-12-31'));
    await a.text('完成');
    expect(find.textContaining('12月31日'), findsOneWidget);
    await a.text('结束日期');
    await a.text('取消');
    expect(find.textContaining('12月31日'), findsOneWidget);
    await a.text('结束日期');
    await a.text('长期坚持');
    expect(find.text('长期坚持'), findsOneWidget);
    expect(a.writes, 0);
  });
  testWidgets('大字号回退单选滑出取消，重复点当前项不弹放弃', (t) async {
    final a = _App(t);
    await a.show(const HabitPage(), large: true);
    await a.tap(find.byTooltip('添加习惯'));
    await a.text('完成一次');
    await t.drag(find.text('次数'), const Offset(0, -160));
    await t.pumpAndSettle();
    expect(key('habit-target'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(HabitEditor), findsNothing);
    expect(a.writes, 0);
  });

  for (final large in [false, true]) {
    testWidgets('目标切换不移动标签、不抹掉草稿 large=$large', (t) async {
      final a = _App(t);
      await a.show(const HabitEditor(), large: large);
      final item = find.text('次数');
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      final x = t.getCenter(item).dx;
      await t.tap(item);
      await t.pump(const Duration(milliseconds: 95));
      expect(t.getCenter(item).dx, closeTo(x, 1));
      await t.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsNothing);
      await t.enterText(key('habit-target'), '10');
      await t.enterText(key('habit-step'), '2');
      await a.text('次数');
      await a.text('数量');
      await t.enterText(key('habit-unit'), '毫升');
      await a.text('时长');
      await a.text('次数');
      expect(t.widget<TextField>(key('habit-target')).controller!.text, '10');
      expect(t.widget<TextField>(key('habit-step')).controller!.text, '2');
      expect(
        t.getRect(find.text('每日目标')).bottom,
        lessThan(t.getRect(find.text('快捷增加')).top),
      );
      await a.text('数量');
      expect(t.widget<TextField>(key('habit-unit')).controller!.text, '毫升');
      expect(t.takeException(), isNull);
      expect(a.writes, 0);
    });
  }
  testWidgets('同库换代后旧表单不写入，输入仍可核对', (t) async {
    final a = _App(t);
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('添加习惯'));
    await t.enterText(find.byType(TextField).first, '午休');
    a.changeTarget();
    await a.text('保存');
    expect(a.writes, 0);
    expect(find.text('午休'), findsOneWidget);
  });
  testWidgets('模板前后保留草稿、撤销只回退最后一次，任选数字按显示值保存', (t) async {
    final a = _App(t);
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('添加习惯'));
    await t.enterText(find.byType(TextField).first, '晚读');
    await a.text('阅读');
    await a.text('撤销');
    expect(find.text('晚读'), findsOneWidget);
    await a.text('喝水');
    await a.text('每周任选');
    await a.tap(find.byTooltip('每周 4 天'));
    await a.text('保存');
    final p = a.repo.load().single;
    expect(p.rule(a.repo.today).quota, 4);
    expect(p.rule(a.repo.today).target, 8);
    expect(p.habit.unit, '杯');
    expect(a.writes, 1);
  });
  testWidgets('旧菜单过期不得写入跳过或重排', (t) async {
    final a = _App(t);
    a.repo.create(const HabitDraft(name: '散步'));
    a.repo.create(const HabitDraft(name: '绘画'));
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('管理散步'));
    final n = a.writes;
    a.changeTarget();
    await a.text('跳过这一天');
    expect(a.writes, n);
    await a.tap(find.byTooltip('管理散步'));
    final id = a.repo.load().last.habit.id;
    a.repo.lifecycle(id, 'archive');
    final changed = a.writes;
    await a.text('下移');
    expect(a.writes, changed);
  });
  testWidgets('补记确认锁定日期与增量，异改后不写旧值', (t) async {
    final a = _App(t);
    final id = a.repo.create(
      const HabitDraft(
        name: '饮水',
        kind: HabitKind.quantity,
        start: '2026-12-01',
        target: 8,
        step: 2,
      ),
    );
    await a.show(HabitPage(initialDate: DateTime(2026, 12, 22)));
    expect(find.text('当日完成 0/1'), findsOneWidget);
    await a.tap(find.byTooltip('饮水，增加 2'));
    expect(find.textContaining('2026-12-22'), findsWidgets);
    expect(find.textContaining('2 杯'), findsWidgets);
    a.repo.edit(
      id,
      const HabitDraft(
        name: '饮水',
        kind: HabitKind.quantity,
        target: 8,
        step: 3,
      ),
    );
    final n = a.writes;
    await a.text('补记');
    expect(a.writes, n);
    expect(a.repo.one(id).entries, isEmpty);
  });
  testWidgets('撤回待生效规则跨午夜不能创建反向调整', (t) async {
    final a = _App(t);
    final id = a.repo.create(
      const HabitDraft(name: '阅读', kind: HabitKind.minutes, target: 30),
    );
    a.repo.edit(
      id,
      const HabitDraft(name: '阅读', kind: HabitKind.minutes, target: 40),
    );
    await a.show(HabitEditor(existing: a.repo.one(id)));
    await a.text('撤回待生效调整');
    final n = a.writes;
    a.now = DateTime(2026, 12, 30, 0, 1);
    await a.refresh();
    await a.text('保存');
    expect(a.writes, n);
    expect(a.repo.one(id).pending, isNull);
    expect(find.byType(HabitEditor), findsOneWidget);
  });
  testWidgets('日期面板可取消、手输校验、年份与短月、回今天自动换日', (t) async {
    final a = _App(t);
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('选择日期'));
    expect(find.byType(DatePickerDialog), findsNothing);
    await a.tap(key('pick-2026-12-22'));
    await a.text('取消');
    expect(find.text('12月29日 周二'), findsOneWidget);
    await a.tap(find.byTooltip('选择日期'));
    await a.tap(find.byTooltip('手动输入日期'));
    await t.enterText(key('habit-date-input'), '20260229');
    await a.text('完成');
    expect(find.textContaining('有效日期'), findsOneWidget);
    await t.enterText(key('habit-date-input'), '20280229');
    await a.text('完成');
    await a.tap(find.byTooltip('选择日期'));
    await a.tap(find.byTooltip('选择年份'));
    await a.text('2027');
    await a.text('完成');
    expect(find.textContaining('2027年2月28日'), findsOneWidget);
    await a.text('今天');
    a.now = DateTime(2026, 12, 30);
    await a.refresh();
    expect(find.text('12月30日 周三'), findsOneWidget);
    expect(a.writes, 0);
  });
  testWidgets('上界周禁止越界日期及下一周', (t) async {
    final a = _App(t);
    await a.show(HabitPage(initialDate: DateTime(2200)));
    expect(
      t
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == '下一周',
            ),
          )
          .onPressed,
      isNull,
    );
    expect(find.bySemanticsLabel(RegExp('2200-01-02.*不可选')), findsOneWidget);
  });
}
