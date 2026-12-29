// Regression coverage for clearing reminders, week-end attribution and the
// habit page's history anchor, including a real shell tab round trip.
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/habit_controller.dart';
import 'package:qinghui_tasks/application/reminder_sync_feedback.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/features/habits/habit_page.dart';
import 'package:qinghui_tasks/platform/native_surfaces.dart';
import 'habit_flow_test.dart' show pumpHabits;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('C08 取消最后一条时桥接异常及逐项失败必须可重试', () async {
    const channel = MethodChannel('test/habit-cleanup');
    final bridge = NativeSurfaces(channel: channel);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'failed'),
    );
    final failure = await bridge.syncReminders([]);
    expect(reminderSyncWarning(failure, hasPlan: false), contains('重试'));
    for (final error in [
      {'error': 'native_failed'},
      for (final reason in ['unknown', 'cancelFailed', 'scheduleFailed'])
        {
          'receipts': [
            {'logicalId': 'h1', 'result': reason},
          ],
        },
    ]) {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => jsonEncode(error),
      );
      expect(
        reminderSyncWarning(await bridge.syncReminders([]), hasPlan: false),
        contains('重试'),
      );
    }
  });
  test('C08 旧代回执不能清掉待处理状态', () async {
    const channel = MethodChannel('test/habit-stale');
    final bridge = NativeSurfaces(channel: channel);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(
      channel,
      (c) async => jsonEncode({'planRevision': 0, 'scheduled': 0}),
    );
    expect(
      reminderSyncWarning(await bridge.syncReminders([]), hasPlan: false),
      contains('重试'),
    );
  });
  testWidgets('C09 结束在上月的周目标在周日所在月可下钻', (t) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final r = HabitRepository(db, clock: () => DateTime(2027, 1, 4));
    final id = r.create(
      const HabitDraft(
        name: '运动',
        quota: 3,
        start: '2026-12-28',
        end: '2026-12-31',
      ),
    );
    for (final day in [28, 29, 30]) {
      r.record(id, '2026-12-$day');
    }
    await t.pumpWidget(
      ProviderScope(
        overrides: [habitRepositoryProvider.overrideWithValue(r)],
        child: MaterialApp(
          theme: QhTheme.light(),
          home: Scaffold(
            body: HabitReview(
              first: DateTime(2027),
              end: DateTime(2027, 1, 31),
              month: true,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('周达标 1/1'), findsOneWidget);
    await t.tap(find.text('习惯回顾'));
    await t.pumpAndSettle();
    expect(find.text('运动'), findsOneWidget);
    expect(find.textContaining('周达标 1/1'), findsWidgets);
  });
  for (final create in [false, true]) {
    testWidgets('C10 历史日和滚动位置在切页或新建后保留 create=$create', (t) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final r = HabitRepository(db);
      final prior = isoDate(addCalendarDays(DateTime.now(), -7));
      for (int i = 0; i < 20; i++) {
        r.create(HabitDraft(name: '习惯 $i', start: prior));
      }
      await pumpHabits(t, db);
      final box = ProviderScope.containerOf(t.element(find.byType(QinghuiApp)));
      box.read(appPreferencesProvider.notifier).setMainTabs([
        MainTab.tasks,
        MainTab.habits,
      ]);
      box.read(mainTabProvider.notifier).select(MainTab.habits);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('上一周'));
      await t.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.selected == true &&
              (w.properties.label ?? '').startsWith('$prior '),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          '${parseIsoDate(prior)!.month}月${parseIsoDate(prior)!.day}日 周',
        ),
        findsOneWidget,
      );
      Finder scroller() => find
          .descendant(
            of: find.byType(HabitPage),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      await t.drag(scroller(), const Offset(0, -310));
      await t.pumpAndSettle();
      double offset() =>
          t.widget<SingleChildScrollView>(scroller()).controller!.offset;
      final old = offset();
      expect(old, greaterThan(100));
      if (create) {
        await t.tap(find.byTooltip('添加习惯'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, '新增');
        await t.tap(find.text('保存'));
        await t.pumpAndSettle();
      } else {
        box.read(mainTabProvider.notifier).select(MainTab.tasks);
        await t.pumpAndSettle();
        box.read(mainTabProvider.notifier).select(MainTab.habits);
        await t.pumpAndSettle();
      }
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.selected == true &&
              (w.properties.label ?? '').startsWith('$prior '),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          '${parseIsoDate(prior)!.month}月${parseIsoDate(prior)!.day}日 周',
        ),
        findsOneWidget,
      );
      expect(offset(), closeTo(old, 1));
    });
  }
  testWidgets('C11 热力图独立展示跳过与休息，屏幕阅读描述包含日期', (t) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    var now = DateTime(2027, 1, 4);
    final r = HabitRepository(db, clock: () => now);
    final id = r.create(const HabitDraft(name: '阅读', start: '2027-01-01'));
    r.setSkipped(id, '2027-01-03', true);
    r.lifecycle(id, 'pause', until: '2027-01-05');
    now = DateTime(2027, 1, 5);
    final handle = t.ensureSemantics();
    try {
      await t.pumpWidget(
        ProviderScope(
          overrides: [habitRepositoryProvider.overrideWithValue(r)],
          child: MaterialApp(
            theme: QhTheme.light(),
            home: HabitDetail(id: id, date: now),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('2027 年热力图'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(find.text('2027 年热力图'));
      await t.pumpAndSettle();
      expect(find.text('—'), findsWidgets);
      expect(find.text('休'), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('2027-01-03 已跳过')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('2027-01-04 休息')), findsWidgets);
    } finally {
      handle.dispose();
    }
  });
  test('C11 历史漏打、当日待打与周任选空日使用不同语义', () {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final r = HabitRepository(db, clock: () => DateTime(2027, 1, 9));
    final id = r.create(const HabitDraft(name: '阅读', start: '2027-01-01'));
    final p = r.one(id);
    expect(p.day(DateTime(2027, 1, 8)).status, '漏打');
    expect(p.day(DateTime(2027, 1, 9)).status, '待打卡');
    final w = r.create(
      const HabitDraft(name: '周任选', start: '2027-01-01', quota: 2),
    );
    expect(r.one(w).day(DateTime(2027, 1, 8)).status, '未记录');
  });
}
