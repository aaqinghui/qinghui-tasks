import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/features/habits/habit_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pumpHabits(WidgetTester tester, QhDatabase db) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        qhDatabaseProvider.overrideWithValue(db),
      ],
      child: const QinghuiApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('H02/H03 真实表单保存后可立即记录并撤销，详情不造任务', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = HabitRepository(db);
    await pumpHabits(tester, db);
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('打开清单导航'));
    await tap(find.text('习惯'));
    await tap(find.text('新建习惯'));
    await tester.enterText(find.byType(TextField).first, '每天拉伸');
    await tap(find.text('保存'));
    await tester.pump(const Duration(seconds: 3));
    expect(repo.load().single.habit.name, '每天拉伸');
    await tap(find.byTooltip('每天拉伸，打卡'));
    expect(find.text('今日完成 1/1'), findsOneWidget);
    await tap(find.text('撤销'));
    expect(find.text('今日完成 0/1'), findsOneWidget);
    await tap(find.text('每天拉伸'));
    expect(find.byType(HabitDetail), findsOneWidget);
    expect(db.raw.select('SELECT * FROM tasks'), isEmpty);
    await tap(find.byType(BackButton));
    await tap(find.byType(BackButton));
    await tap(find.text('今天').last);
  });
  testWidgets('H06 仅有习惯的今天仍可打卡，不产生任务', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = HabitRepository(db);
    repo.create(const HabitDraft(name: '每天走路'));
    repo.setPreference('todayVisible', true);
    await pumpHabits(tester, db);
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('今天')),
    );
    await tester.pumpAndSettle();
    expect(find.text('今日习惯'), findsOneWidget);
    await tester.tap(find.byTooltip('每天走路，打卡'));
    await tester.pumpAndSettle();
    expect(repo.load().single.day(DateTime.now()).done, isTrue);
    expect(db.raw.select('SELECT * FROM tasks'), isEmpty);
  });
  testWidgets('R7 最近删除独立可见，恢复后保留原分区', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final r = HabitRepository(db);
    final id = r.create(const HabitDraft(name: '拉伸'));
    r.lifecycle(id, 'delete');
    await pumpHabits(tester, db);
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('打开清单导航'));
    await tap(find.text('习惯'));
    await tap(find.byTooltip('管理习惯'));
    await tap(find.text('最近删除'));
    await tap(find.text('拉伸'));
    await tap(find.text('恢复习惯'));
    await tap(find.text('恢复'));
    expect(r.one(id).state, HabitState.active);
    expect(find.text('最近删除中暂无习惯'), findsOneWidget);
    expect(find.textContaining('已恢复为进行中'), findsOneWidget);
    await tap(find.byType(BackButton));
    await tap(find.byType(BackButton));
    await tap(find.text('今天').last);
  });

  testWidgets('H01 首次打开从快捷视图进入习惯，未挤占默认底栏', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    await pumpHabits(tester, db);
    expect(
      find.descendant(of: find.byType(QhBottomBar), matching: find.text('习惯')),
      findsNothing,
    );
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    final entry = find.descendant(
      of: find.byType(Drawer),
      matching: find.text('习惯'),
    );
    expect(entry, findsOneWidget);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('新建习惯'), findsWidgets);
    expect(find.byTooltip('管理习惯'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(entry, findsOneWidget);
    await tester.tap(find.text('今天').last);
    await tester.pumpAndSettle();
  });
}
