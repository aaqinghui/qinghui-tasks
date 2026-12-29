// The controls are driven by touch, keyboard and state changes. Storage
// failures are injected only at the existing filter preference boundary.
// Management renders real rows and local database projections.
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/settings/management_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'task_interactions_test.dart' show database, launch, manage, tap;

Duration ms(int n) => Duration(milliseconds: n);

class _Preferences extends Fake implements SharedPreferences {
  final values = <String, List<String>>{};
  bool reject = true;
  int writes = 0;
  Completer<bool>? barrier;
  @override
  String? getString(String key) => null;
  @override
  bool? getBool(String key) => null;
  @override
  int? getInt(String key) => null;
  @override
  double? getDouble(String key) => null;
  @override
  List<String>? getStringList(String key) => values[key];
  @override
  bool containsKey(String key) => values.containsKey(key);
  @override
  Future<bool> setStringList(String key, List<String> value) async {
    writes++;
    values[key] = List.of(value);
    if (barrier != null) {
      final held = barrier!;
      barrier = null;
      return held.future;
    }
    if (reject) {
      reject = false;
      return false;
    }
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    values.remove(key);
    return true;
  }
}

Future<void> host(
  WidgetTester t,
  Widget child, {
  bool rtl = false,
  bool reduce = false,
}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: QhTheme.light(),
      home: Scaffold(
        body: Center(
          child: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  for (final tile in [false, true]) {
    testWidgets('按压改变滑块宽度，热区不动，点按只提交一次 tile=$tile', (t) async {
      var enabled = false, changes = 0;
      await host(
        t,
        StatefulBuilder(
          builder: (_, set) {
            void toggle(bool value) => set(() {
              changes++;
              enabled = value;
            });
            return tile
                ? QhSwitchTile(
                    title: const Text('今天'),
                    value: enabled,
                    onChanged: toggle,
                  )
                : QhSwitch(value: enabled, onChanged: toggle);
          },
        ),
      );
      final thumb = find.byKey(const ValueKey('qh-switch-thumb'));
      final track = find.byType(QhSwitch);
      final box = t.getRect(track);
      expect(box.height, greaterThanOrEqualTo(48));
      expect(t.getSize(thumb), const Size(18, 18));
      final g = await t.startGesture(
        t.getCenter(tile ? find.text('今天') : track),
      );
      await t.pump();
      await t.pump(ms(110));
      expect(t.getSize(thumb).width, closeTo(21, .1));
      expect(t.getRect(track), box);
      expect(changes, 0);
      await g.up();
      await t.pumpAndSettle();
      expect(enabled, isTrue);
      expect(changes, 1);
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(enabled, isFalse);
      expect(changes, 2);
    });
  }

  for (final rtl in [false, true]) {
    testWidgets('开关横拖预览、滑出和系统取消均不误写 rtl=$rtl', (t) async {
      var enabled = false, changes = 0;
      await host(
        t,
        StatefulBuilder(
          builder: (_, set) => QhSwitch(
            value: enabled,
            onChanged: (v) => set(() {
              changes++;
              enabled = v;
            }),
          ),
        ),
        rtl: rtl,
      );
      final sw = find.byType(QhSwitch);
      final sign = rtl ? -1.0 : 1.0;
      final center = t.getCenter(sw);
      Future<TestGesture> begin() =>
          t.startGesture(center - Offset(sign * 10, 0));
      final escaped = await begin();
      await escaped.moveBy(Offset(sign * 88, 0));
      await t.pump();
      await escaped.up();
      await t.pumpAndSettle();
      expect(changes, 0);
      final thumb = find.byKey(const ValueKey('qh-switch-thumb'));
      final x = t.getCenter(thumb).dx;
      final cancel = await begin();
      await cancel.moveBy(Offset(sign * 13, 0));
      await t.pump();
      expect((t.getCenter(thumb).dx - x) * sign, greaterThan(4));
      expect(changes, 0);
      await cancel.cancel();
      await t.pumpAndSettle();
      expect(changes, 0);
      expect(t.getCenter(thumb).dx, closeTo(x, 1));
      final accepted = await begin();
      await accepted.moveBy(Offset(sign * 23, 0));
      await t.pump();
      await accepted.up();
      await t.pumpAndSettle();
      expect(changes, 1);
      expect(enabled, isTrue);
    });
  }

  testWidgets('管理分段拖出后释放回原段，拖动中不切换实际内容', (t) async {
    await launch(t, database());
    await manage(t);
    final pill = find.byKey(const ValueKey('segment-thumb'));
    final origin = t.getCenter(pill);
    final gesture = await t.startGesture(origin);
    await gesture.moveBy(const Offset(195, 0));
    await t.pump();
    expect(t.getCenter(pill).dx, greaterThan(origin.dx + 60));
    expect(find.text('系统筛选器'), findsNothing);
    await gesture.moveBy(const Offset(0, 94));
    await t.pump();
    await gesture.up();
    await t.pumpAndSettle();
    expect(t.getCenter(pill).dx, closeTo(origin.dx, 1));
    expect(find.text('新建分类'), findsNothing);
  });

  testWidgets('320 宽双倍字号的管理分段按真实文字分配宽度，四段均可读', (t) async {
    await launch(t, database());
    t.view.physicalSize = const Size(320, 844);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await manage(t);
    final pill = find.byKey(const ValueKey('segment-thumb'));
    await tap(t, '筛选器');
    final selected = t.getRect(pill);
    expect(selected.width, greaterThan(70));
    expect(
      t.getSize(find.text('筛选器')).height,
      closeTo(t.getSize(find.text('清单')).height, 1),
    );
    expect(selected.center.dx, closeTo(t.getCenter(find.text('筛选器')).dx, 1));
    expect(find.text('系统筛选器'), findsOneWidget);
    await tap(t, '标签');
    expect(t.getCenter(pill).dx, closeTo(t.getCenter(find.text('标签')).dx, 1));
    expect(t.takeException(), isNull);
  });

  testWidgets('分段键盘方向键与读屏选中态一致，减少动态无过渡', (t) async {
    var value = 0, writes = 0;
    await host(
      t,
      StatefulBuilder(
        builder: (_, set) => QhSegmented(
          labels: const ['列表', '看板'],
          selectedIndex: value,
          onSelect: (v) => set(() {
            writes++;
            value = v;
          }),
        ),
      ),
      reduce: true,
    );
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(value, 1);
    expect(writes, 1);
    expect(
      t.getCenter(find.byKey(const ValueKey('segment-thumb'))).dx,
      closeTo(t.getCenter(find.text('看板')).dx, 1),
    );
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(writes, 1);
  });

  testWidgets('草稿框使用主题色，点文字编辑，取消触控不改值', (t) async {
    var changes = 0, checked = false;
    await host(
      t,
      StatefulBuilder(
        builder: (_, set) => QhDraftCheck(
          value: checked,
          title: TextFormField(initialValue: '检查装备'),
          secondary: IconButton(
            onPressed: () {},
            icon: const Icon(Icons.close),
          ),
          onChanged: (v) => set(() {
            checked = v!;
            changes++;
          }),
        ),
      ),
    );
    final box = find.byType(Checkbox);
    expect(
      t.widget<Checkbox>(box).activeColor,
      QhPalette.of(t.element(box)).primary,
    );
    expect(
      t.getCenter(box).dx,
      lessThan(t.getCenter(find.byType(TextFormField)).dx),
    );
    await t.tap(find.byType(TextFormField));
    await t.pump();
    await t.enterText(find.byType(TextFormField), '检查手电');
    expect(changes, 0);
    final g = await t.startGesture(t.getCenter(box));
    await t.pump(ms(100));
    await g.cancel();
    await t.pumpAndSettle();
    expect(changes, 0);
    await t.tap(box);
    await t.pumpAndSettle();
    expect(changes, 1);
    expect(checked, isTrue);
    expect(find.text('检查手电'), findsOneWidget);
  });

  testWidgets('真实管理页存储失败回退，重试只切换对应筛选器', (t) async {
    final db = database(), prefs = _Preferences();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(theme: QhTheme.light(), home: const ProjectsPage()),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, '筛选器');
    final tile = find.byKey(const ValueKey('filter-visible-system:today'));
    await t.tap(tile);
    await t.pumpAndSettle();
    expect(t.widget<QhSwitchTile>(tile).value, isTrue);
    expect(prefs.getStringList('filters.hidden_navigation'), isNull);
    await tap(t, '重试');
    expect(t.widget<QhSwitchTile>(tile).value, isFalse);
    expect(prefs.getStringList('filters.hidden_navigation'), ['system:today']);
  });

  test('快速修改不同开关时失败写入不污染下一项', () async {
    final prefs = _Preferences()..reject = false;
    final barrier = Completer<bool>();
    prefs.barrier = barrier;
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final controller = container.read(appPreferencesProvider.notifier);
    controller.setFilterVisible('system:today', false);
    controller.setFilterVisible('system:all', false);
    await Future<void>.delayed(Duration.zero);
    barrier.complete(false);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(appPreferencesProvider).hiddenFilterKeys, {
      'system:all',
    });
    expect(prefs.getStringList('filters.hidden_navigation'), ['system:all']);
  });

  testWidgets('已勾选的草稿在输入时收起划线，失焦后恢复且保留输入', (t) async {
    await host(
      t,
      Builder(
        builder: (context) => QhDraftCheck(
          value: true,
          onChanged: (_) {},
          title: TextFormField(
            initialValue: '露营',
            style: qhDraftTextStyle(context, true),
          ),
        ),
      ),
    );
    final text = find.byType(EditableText);
    TextDecoration? decoration() =>
        t.widget<EditableText>(text).style.decoration;
    expect(decoration(), TextDecoration.lineThrough);
    await t.tap(text);
    await t.pumpAndSettle();
    expect(decoration(), TextDecoration.none);
    await t.enterText(text, '露营清单');
    FocusManager.instance.primaryFocus!.unfocus();
    await t.pumpAndSettle();
    expect(decoration(), TextDecoration.lineThrough);
    expect(t.widget<EditableText>(text).controller.text, '露营清单');
  });

  testWidgets('筛选器只在保存成功后给一次轻触反馈', (t) async {
    final db = database(), prefs = _Preferences();
    final calls = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments);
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
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(theme: QhTheme.light(), home: const ProjectsPage()),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, '筛选器');
    await t.tap(find.byKey(const ValueKey('filter-visible-system:today')));
    await t.pumpAndSettle();
    expect(calls, isEmpty);
    await tap(t, '重试');
    expect(calls, ['HapticFeedbackType.lightImpact']);
  });

  testWidgets('分段拖动时系统取消回到已提交选择，不触发第二次修改', (t) async {
    var writes = 0, tab = 1;
    await host(
      t,
      StatefulBuilder(
        builder: (_, set) => QhSegmented(
          labels: const ['清单', '筛选器', '分类', '标签'],
          selectedIndex: tab,
          width: 320,
          onSelect: (i) => set(() {
            tab = i;
            writes++;
          }),
        ),
      ),
      rtl: true,
    );
    final thumb = find.byKey(const ValueKey('segment-thumb'));
    final x = t.getCenter(thumb);
    final g = await t.startGesture(x);
    await g.moveBy(const Offset(-105, 0));
    await t.pump();
    expect(t.getCenter(thumb).dx, lessThan(x.dx - 60));
    expect(writes, 0);
    await g.cancel();
    await t.pumpAndSettle();
    expect(writes, 0);
    expect(t.getCenter(thumb).dx, closeTo(x.dx, 1));
    await t.tap(find.text('筛选器'));
    await t.pumpAndSettle();
    expect(writes, 0);
    await t.drag(find.text('筛选器'), const Offset(-145, 0));
    await t.pumpAndSettle();
    expect(tab, 3);
    expect(writes, 1);
  });
}
