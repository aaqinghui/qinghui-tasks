// Exercise production navigation and SQLite outcomes with a shared local clock.
// Both account generation and calendar day can change during an open route.
// Intermediate frames matter for controls that used to move their neighbours.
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
  testWidgets('复核 已开始习惯的下一周是未结算，达标率有口径', (t) async {
    final a = _App(t);
    a.repo.create(const HabitDraft(name: '运动', start: '2026-12-01'));
    await a.show(HabitStatsPage(date: a.now));
    await a.tap(find.byTooltip('下一期'));
    expect(find.textContaining('尚未开始'), findsNothing);
    expect(find.textContaining('未结算'), findsWidgets);
    expect(find.byTooltip('达标率按已结束周期统计'), findsWidgets);
  });
  testWidgets('复核 详情下月不误报尚未开始', (t) async {
    final a = _App(t);
    final id = a.repo.create(
      const HabitDraft(name: '慢跑', quota: 3, start: '2026-12-01'),
    );
    await a.show(HabitDetail(id: id, date: a.now));
    await a.tap(find.byTooltip('下个月'));
    expect(find.textContaining('周达标 — · 未结算'), findsOneWidget);
    expect(find.byTooltip('达标率按已结束周期统计'), findsOneWidget);
  });
  testWidgets('复核 归档后显示去向，保留当前空筛选与恢复结果', (t) async {
    final a = _App(t);
    final id = a.repo.create(const HabitDraft(name: '午休'));
    await a.show(const HabitManagement());
    await a.text('已归档');
    expect(find.text('已归档中暂无习惯'), findsOneWidget);
    await a.text('查看全部');
    await a.tap(find.byTooltip('管理午休'));
    await a.text('归档');
    expect(find.textContaining('「午休」已归档'), findsOneWidget);
    await a.text('已归档');
    await a.tap(find.byTooltip('管理午休'));
    await a.text('恢复归档');
    await a.text('恢复');
    expect(find.text('已归档中暂无习惯'), findsOneWidget);
    expect(find.textContaining('已恢复为进行中'), findsOneWidget);
    expect(a.repo.one(id).state, HabitState.active);
  });

  testWidgets('免考核与已结算的零达标分开显示，保留混合日周目标', (t) async {
    final a = _App(t);
    a.repo.create(const HabitDraft(name: '仅本周', quota: 7));
    a.repo.create(const HabitDraft(name: '每天', start: '2026-12-28'));
    await a.show(HabitStatsPage(date: a.now));
    expect(find.textContaining('日达标 0/1'), findsWidgets);
    expect(find.textContaining('周达标 — · 免考核'), findsWidgets);
    expect(find.textContaining('本期没有计划'), findsNothing);
  });
  testWidgets('年度图入口保留单项和年份，日期定位可返回', (t) async {
    final a = _App(t);
    final id = a.repo.create(const HabitDraft(name: '运动', start: '2026-01-01'));
    await a.show(HabitDetail(id: id, date: a.now));
    await t.scrollUntilVisible(
      find.text('2026 年热力图'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await a.text('2026-12-29');
    await a.tap(key('pick-2026-12-22'));
    await a.text('完成');
    expect(find.text('2026-12-22'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(
      t.widget<Semantics>(key('habit-heat-2026-12-22')).properties.selected,
      isTrue,
    );
    await a.tap(find.textContaining('✓ 达标'));
    final page = t.widget<HabitStatsPage>(find.byType(HabitStatsPage));
    expect(page.initialPeriod, 2);
    expect(page.id, id);
    expect(page.date.year, 2026);
  });
  testWidgets('旧日明细撤销确认在同库切换目标后不再生效', (t) async {
    final a = _App(t);
    final id = a.repo.create(const HabitDraft(name: '午休'));
    a.repo.record(id, a.repo.today);
    await a.show(const HabitPage());
    await a.tap(find.byTooltip('午休，查看记录'));
    await a.text('撤销');
    final n = a.writes;
    a.changeTarget();
    await a.tap(find.widgetWithText(FilledButton, '撤销'));
    expect(a.repo.one(id).day(a.now).done, isTrue);
    expect(a.writes, n);
  });

  testWidgets('翻月后不改变操作日，从月统计进入同一个月', (t) async {
    final a = _App(t);
    final id = a.repo.create(const HabitDraft(name: '健身', start: '2026-10-01'));
    await a.show(HabitDetail(id: id, date: DateTime(2026, 12, 29)));
    await a.tap(find.byTooltip('上个月'));
    expect(find.textContaining('2026-12-29 ·'), findsOneWidget);
    await a.tap(find.textContaining('本月 ').first);
    final page = t.widget<HabitStatsPage>(find.byType(HabitStatsPage));
    expect(page.initialPeriod, 1);
    expect(page.date, DateTime(2026, 11));
    expect(page.id, id);
  });
  testWidgets('只有未结算周目标时保留周口径', (t) async {
    final a = _App(t);
    a.repo.create(const HabitDraft(name: '跑步', quota: 3));
    await a.show(HabitStatsPage(date: a.now));
    expect(find.textContaining('周达标 —'), findsWidgets);
    expect(find.textContaining('日达标'), findsNothing);
    expect(find.text('本期概览'), findsOneWidget);
  });
  testWidgets('管理筛选不挤动，删除后换目标不能撤销到新空间', (t) async {
    final a = _App(t);
    final id = a.repo.create(const HabitDraft(name: '阅读'));
    await a.show(const HabitManagement());
    expect(find.byType(ChoiceChip), findsNothing);
    await a.tap(find.byTooltip('管理阅读'));
    await a.text('删除');
    await a.text('删除');
    final n = a.writes;
    a.changeTarget();
    await a.text('撤销');
    expect(a.writes, n);
    expect(a.repo.one(id).habit.deleted, isNotNull);
  });
  testWidgets('统计区分尚未开始与已结算零成功', (t) async {
    final a = _App(t);
    a.repo.create(const HabitDraft(name: '跑步', start: '2027-01-04'));
    await a.show(HabitStatsPage(date: a.now));
    expect(find.textContaining('尚未开始'), findsWidgets);
    a.repo.create(const HabitDraft(name: '已开始', start: '2026-12-28'));
    await a.refresh();
    expect(find.textContaining('日达标 0/1'), findsWidgets);
  });
}
