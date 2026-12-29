// Drive production entry points with a separate SQLite database per test.
// Fix the repository clock within one second to exercise timestamp collisions.
// No platform installation or external account is involved.
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/habit_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/habit_projector.dart';
import 'package:qinghui_tasks/features/habits/habit_page.dart';

Duration ms(int n) => Duration(milliseconds: n);
final _plus = find.byTooltip('饮水，增加 250');
final _wave = find.byKey(const ValueKey('habit-water-wave'));
final _press = find.byKey(const ValueKey('habit-action-scale'));
Finder _entry(String id) => find.byKey(ValueKey('habit-entry-$id'));
Finder _highlight(String id) => find.byKey(ValueKey('habit-highlight-$id'));

class _Fixture {
  _Fixture() {
    addTearDown(db.close);
    water = repo.create(
      const HabitDraft(
        name: '饮水',
        kind: HabitKind.quantity,
        icon: 3,
        unit: '毫升',
        step: 250,
        target: 1500,
      ),
    );
  }
  final db = QhDatabase.inMemory();
  final now = DateUtils.dateOnly(
    DateTime.now(),
  ).add(const Duration(hours: 14, minutes: 26, seconds: 8, milliseconds: 125));
  late final repo = HabitRepository(db, clock: () => now);
  late final String water;
  final hits = <Object?>[];
  int get amount => repo.one(water, date: now).day(now).amount;
  String add(int n) => repo.record(water, repo.today, amount: n);
  Future<ProviderContainer> launch(
    WidgetTester t, {
    bool calendar = false,
    bool reduce = false,
    bool large = false,
    Widget? home,
  }) async {
    t.view.physicalSize = Size(large ? 320 : 390, large ? 1060 : 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') hits.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [habitRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: large ? QhTheme.dark() : QhTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reduce,
              textScaler: TextScaler.linear(large ? 2 : 1),
            ),
            child: child!,
          ),
          home:
              home ??
              (calendar
                  ? Scaffold(
                      body: HabitSection(
                        rows: repo.load(),
                        date: now,
                        calendar: true,
                      ),
                    )
                  : const HabitPage()),
        ),
      ),
    );
    await t.pumpAndSettle();
    return ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  }

  Future<void> day(WidgetTester t) async {
    await t.tap(find.byTooltip('管理饮水'));
    await t.pumpAndSettle();
    await t.tap(find.text('当日明细'));
    await t.pumpAndSettle();
    expect(find.text(repo.today), findsOneWidget);
  }

  Future<void> increment(WidgetTester t, String amount) async {
    await t.tap(find.text('打卡'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), amount);
    await t.pump();
    await t.tap(find.text('保存'));
    await t.pump();
  }
}

void main() {
  testWidgets('按下仅形变，滑出不记数，有效释放才有水波和一次提交', (t) async {
    final f = _Fixture();
    f.add(750);
    await f.launch(t);
    final box = t.getRect(_plus), text = t.getTopLeft(find.text('饮水'));
    expect(box.width, greaterThanOrEqualTo(48));
    expect(box.height, greaterThanOrEqualTo(48));
    final g = await t.startGesture(box.center);
    await t.pump();
    await t.pump(ms(105));
    expect(
      t.widget<Transform>(_press).transform.storage.first,
      closeTo(.92, .01),
    );
    expect(t.getRect(_plus), box);
    expect(f.amount, 750);
    expect(f.hits, isEmpty);
    await g.moveBy(const Offset(-90, 0));
    await g.up();
    await t.pumpAndSettle();
    expect(f.amount, 750);
    expect(_wave, findsNothing);
    await t.tap(_plus);
    await t.pump();
    await t.pump(ms(140));
    expect(_wave, findsOneWidget);
    expect(f.amount, 1000);
    expect(t.widget<Transform>(_press).transform.storage.first, greaterThan(1));
    expect(f.hits, ['HapticFeedbackType.lightImpact']);
    expect(t.getTopLeft(find.text('饮水')), text);
    expect(find.text('今日完成 0/1'), findsOneWidget);
    await t.pump(ms(230));
    expect(_wave, findsNothing);
    await t.pumpAndSettle();
  });

  testWidgets('从 750 毫升连记三笔，只有最后一笔撤销，进度平滑回退', (t) async {
    final f = _Fixture();
    f.add(750);
    await f.launch(t);
    final bar = find.byType(LinearProgressIndicator);
    final rect = t.getRect(_plus);
    for (var i = 0; i < 3; i++) {
      await t.tap(_plus);
      await t.pump();
      await t.pump(ms(50));
      expect(f.amount, 1000 + 250 * i);
      expect(t.getRect(_plus), rect);
    }
    expect(_wave, findsNWidgets(3));
    expect(
      t.widget<LinearProgressIndicator>(bar).value,
      inExclusiveRange(0, 1),
    );
    expect(find.text('今日完成 1/1'), findsOneWidget);
    expect(f.hits, hasLength(3));
    await t.pumpAndSettle();
    expect(find.text('撤销'), findsOneWidget);
    await t.tap(find.text('撤销'));
    await t.pump();
    await t.pump(ms(90));
    expect(
      t.widget<LinearProgressIndicator>(bar).value,
      inExclusiveRange(0, 1),
    );
    await t.pumpAndSettle();
    expect(f.amount, 1250);
    expect(f.hits, hasLength(3));
    expect(f.repo.rows('entry').where((x) => !x.voided), hasLength(3));
    expect(find.text('今日完成 0/1'), findsOneWidget);
  });

  testWidgets('写入失败原值不动、不震动，重试仅补一笔，切换数据空间后撤销失效', (t) async {
    final f = _Fixture();
    f.add(1250);
    await f.launch(t);
    f.db.raw.execute(
      "CREATE TRIGGER reject_habit BEFORE INSERT ON habit_entries BEGIN SELECT RAISE(ABORT, 'busy'); END",
    );
    await t.tap(_plus);
    await t.pumpAndSettle();
    expect(f.amount, 1250);
    expect(f.hits, isEmpty);
    f.db.raw.execute('DROP TRIGGER reject_habit');
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(f.amount, 1500);
    expect(f.hits, hasLength(1));
    f.db.raw.execute('UPDATE sync_authority SET epoch=epoch+1');
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    expect(f.amount, 1500);
  });

  testWidgets('标题、数值、更多互不误触，精确输入保留失败草稿并支持撤销', (t) async {
    final f = _Fixture();
    f.add(750);
    await f.launch(t);
    await t.tap(find.text('饮水'));
    await t.pumpAndSettle();
    expect(find.byType(HabitDetail), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('管理饮水'));
    await t.pumpAndSettle();
    expect(find.text('当日明细'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(f.amount, 750);
    await t.tapAt(t.getBottomLeft(find.text('饮水')) + const Offset(5, 20));
    await t.pumpAndSettle();
    expect(find.text('本次增加'), findsOneWidget);
    await t.enterText(find.byType(TextFormField), '125');
    await t.pump();
    expect(find.text('保存后 875/1500 毫升'), findsOneWidget);
    f.db.raw.execute(
      "CREATE TRIGGER block_amount BEFORE INSERT ON habit_entries BEGIN SELECT RAISE(ABORT, 'busy'); END",
    );
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expect(f.amount, 750);
    expect(f.hits, isEmpty);
    expect(
      t.widget<EditableText>(find.byType(EditableText)).controller.text,
      '125',
    );
    f.db.raw.execute('DROP TRIGGER block_amount');
    await t.tap(find.text('重试'));
    await t.pumpAndSettle();
    expect(f.amount, 875);
    expect(f.hits, hasLength(1));
    expect(find.text('撤销'), findsOneWidget);
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    expect(f.amount, 750);
  });

  testWidgets('当日明细只展开新的一行，支持同秒辨认和按身份撤销', (t) async {
    final f = _Fixture();
    final old = f.add(200);
    final box = await f.launch(t);
    await f.day(t);
    expect(find.textContaining('14:26:08'), findsOneWidget);
    final y = t.getTopLeft(_entry(old)).dy;
    await f.increment(t, '300');
    final fresh = f.repo.rows('entry').singleWhere((e) => e.id != old).id;
    await t.pump(ms(110));
    final middle = t.getTopLeft(_entry(old)).dy;
    expect(middle, greaterThan(y));
    await t.pump(ms(110));
    await t.pump();
    expect(t.getTopLeft(_entry(old)).dy, greaterThan(middle));
    expect(t.getTopLeft(_entry(fresh)).dy, closeTo(y, 1));
    expect(find.textContaining('第 2 笔'), findsOneWidget);
    expect(find.textContaining('第 1 笔'), findsOneWidget);
    expect(_highlight(old), findsNothing);
    double glow() => t.widget<FadeTransition>(_highlight(fresh)).opacity.value;
    expect(glow(), 1);
    await t.pump(ms(150));
    expect(glow(), 1);
    await t.pump(ms(225));
    expect(glow(), inExclusiveRange(.0, 1));
    await t.pump(ms(225));
    expect(glow(), 0);
    await t.pumpAndSettle();
    expect(f.hits, hasLength(1));
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    expect(f.repo.find('entry', fresh)!.voided, isTrue);
    expect(f.repo.find('entry', old)!.voided, isFalse);
    final passive = f.add(50);
    box.read(habitRevisionProvider.notifier).refresh();
    await t.pumpAndSettle();
    expect(_highlight(passive), findsNothing);
    expect(f.hits, hasLength(1));
  });

  testWidgets('日历只读入口到明细不露出写操作', (t) async {
    final f = _Fixture();
    f.add(500);
    await f.launch(t, calendar: true);
    expect(find.byTooltip('饮水，查看当日明细'), findsOneWidget);
    await t.tap(find.byTooltip('饮水，查看当日明细'));
    await t.pumpAndSettle();
    expect(find.text('500 毫升'), findsOneWidget);
    expect(find.text('打卡'), findsNothing);
    expect(find.byTooltip('撤销这笔'), findsNothing);
    expect(find.text('写日志'), findsNothing);
    await t.tap(find.text('500 毫升'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(f.amount, 500);
  });

  testWidgets('减少动态与双倍字号仍能连续加量并即时看到进度', (t) async {
    final f = _Fixture();
    f.add(1250);
    await f.launch(t, reduce: true, large: true);
    final before = t.getRect(_plus);
    await t.tap(_plus);
    await t.pump();
    expect(f.amount, 1500);
    expect(_wave, findsNothing);
    expect(t.widget<Transform>(_press).transform.storage.first, 1);
    expect(t.getRect(_plus).center.dx, before.center.dx);
    expect(
      t
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      1,
    );
    expect(f.hits, isEmpty);
    await t.pumpAndSettle();
    expect(find.text('撤销'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('次数、时长与每周任选分别计数，重复点击已达标单次只查看', (t) async {
    final f = _Fixture();
    f.repo.create(
      const HabitDraft(name: '活动', kind: HabitKind.count, target: 1, step: 1),
    );
    f.repo.create(
      const HabitDraft(
        name: '阅读',
        kind: HabitKind.minutes,
        target: 10,
        step: 10,
        icon: 2,
      ),
    );
    f.repo.create(
      HabitDraft(
        name: '跑步',
        quota: 1,
        icon: 4,
        start: isoDate(habitMonday(f.now)),
      ),
    );
    await f.launch(t);
    for (final text in ['活动，增加 1', '阅读，增加 10', '跑步，打卡']) {
      await t.tap(find.byTooltip(text));
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(f.hits, hasLength(3));
    expect(find.text('今日完成 2/3'), findsOneWidget);
    expect(find.text('本周达标 1/1'), findsOneWidget);
    expect(_wave, findsNothing);
    await t.tap(find.byTooltip('跑步，查看记录'));
    await t.pumpAndSettle();
    expect(find.text('已打卡'), findsOneWidget);
    expect(f.hits, hasLength(3));
  });

  testWidgets('年度热力图选中原日期，查看另一天返回仍保留该格焦点', (t) async {
    final f = _Fixture();
    final when = DateTime(f.now.year, 1, 5);
    await f.launch(
      t,
      home: HabitDetail(id: f.water, date: when),
    );
    final target = isoDate(DateTime(when.year, 1, 6));
    final cell = find.byKey(ValueKey('habit-heat-$target'));
    await t.scrollUntilVisible(
      find.text('${when.year} 年热力图'),
      190,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(cell);
    await t.pumpAndSettle();
    expect(t.widget<Semantics>(cell).properties.selected, isFalse);
    await t.tap(cell);
    await t.pumpAndSettle();
    expect(find.text(target), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(t.widget<Semantics>(cell).properties.selected, isTrue);
    expect(f.hits, isEmpty);
  });

  testWidgets('年末打开详情时选中日期已在热力图可见区内，不抢外层滚动', (t) async {
    final f = _Fixture(), when = DateTime(2026, 12, 29);
    await f.launch(
      t,
      home: HabitDetail(id: f.water, date: when),
    );
    await t.scrollUntilVisible(
      find.text('2026 年热力图'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.text('2026 年热力图'));
    await t.pumpAndSettle();
    final initial = find.byKey(const ValueKey('habit-heat-2026-12-29'));
    expect(t.widget<Semantics>(initial).properties.selected, isTrue);
    expect(t.getCenter(initial).dx, inInclusiveRange(16, 374));
    expect(initial.hitTestable(), findsOneWidget);
  });

  testWidgets('当日明细的单次打卡只为本次新增行播放动画', (t) async {
    final f = _Fixture();
    final id = f.repo.create(const HabitDraft(name: '早起', icon: 1));
    await f.launch(t);
    await t.tap(find.byTooltip('管理早起'));
    await t.pumpAndSettle();
    await t.tap(find.text('当日明细'));
    await t.pumpAndSettle();
    await t.tap(find.text('打卡'));
    await t.pump();
    await t.pump(ms(100));
    final key = activeChecks(f.repo.one(id).days[f.repo.today]!.value).single;
    expect(_highlight(key), findsOneWidget);
    expect(find.text('已打卡'), findsOneWidget);
    await t.pumpAndSettle();
    expect(f.hits, hasLength(1));
  });

  testWidgets('切换周后点击旧重试不向原日期写入，也不补到新日期', (t) async {
    final f = _Fixture();
    await f.launch(t);
    f.db.raw.execute(
      "CREATE TRIGGER stale BEFORE INSERT ON habit_entries BEGIN SELECT RAISE(ABORT, 'busy'); END",
    );
    await t.tap(_plus);
    await t.pumpAndSettle();
    f.db.raw.execute('DROP TRIGGER stale');
    await t.tap(find.byTooltip('下一周'));
    await t.pumpAndSettle();
    if (find.text('重试').evaluate().isNotEmpty) {
      await t.tap(find.text('重试'));
      await t.pumpAndSettle();
    }
    expect(f.repo.rows('entry'), isEmpty);
    expect(f.hits, isEmpty);
  });

  testWidgets('修改同秒中的一笔后撤销另一笔，保留修改和原记录时间', (t) async {
    final f = _Fixture();
    final one = f.add(225), two = f.add(325);
    await f.launch(t);
    await f.day(t);
    await t.tap(
      find.descendant(of: _entry(one), matching: find.text('225 毫升')),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '275');
    await t.pump();
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expect(f.amount, 600);
    expect(
      f.repo.find('entry', one)!.value['recordedAt'],
      f.now.millisecondsSinceEpoch,
    );
    await t.tap(
      find.descendant(of: _entry(two), matching: find.byTooltip('撤销这笔')),
    );
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, '撤销'));
    await t.pumpAndSettle();
    expect(f.amount, 275);
    expect(f.repo.find('entry', one)!.voided, isFalse);
    expect(f.repo.find('entry', two)!.voided, isTrue);
    expect(find.textContaining('14:26:08'), findsOneWidget);
    expect(f.hits, isEmpty);
  });

  testWidgets('逐笔撤销只收起被撤销的记录，其他记录连续补位', (t) async {
    final f = _Fixture();
    f.add(140);
    f.add(210);
    await f.launch(t);
    await f.day(t);
    final items = f.repo.one(f.water).entries[f.repo.today]!;
    final first = _entry(items.first.id), second = _entry(items.last.id);
    final original = t.getTopLeft(second).dy, landing = t.getTopLeft(first).dy;
    await t.tap(find.descendant(of: first, matching: find.byTooltip('撤销这笔')));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, '撤销'));
    await t.pump();
    await t.pump(ms(90));
    expect(f.repo.find('entry', items.first.id)!.voided, isTrue);
    expect(t.getTopLeft(second).dy, inExclusiveRange(landing, original));
    await t.pumpAndSettle();
    expect(t.getTopLeft(second).dy, closeTo(landing, 1));
    expect(first, findsNothing);
  });

  testWidgets('精确录入拒绝零和超出范围的值，取消不写入任何记录', (t) async {
    final f = _Fixture();
    await f.launch(t);
    await t.tapAt(t.getBottomLeft(find.text('饮水')) + const Offset(5, 20));
    await t.pumpAndSettle();
    for (final v in ['0', '1000000', '-1']) {
      await t.enterText(find.byType(TextFormField), v);
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, '保存'))
            .onPressed,
        isNull,
      );
      expect(find.text('请输入 1 到 999,999 之间的整数'), findsOneWidget);
    }
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(f.amount, 0);
    expect(f.hits, isEmpty);
  });
}
