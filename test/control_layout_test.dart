import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';

Future<void> _pumpControl(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: QhTheme.light(),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  testWidgets('segmented control keeps a 48 touch target at 200 percent', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var selected = 0;
    await _pumpControl(
      tester,
      QhSegmented(
        labels: const ['列表', '看板'],
        selectedIndex: selected,
        onSelect: (index) => selected = index,
      ),
    );
    expect(tester.takeException(), isNull);
    final segments = find.descendant(
      of: find.byType(QhSegmented),
      matching: find.byType(InkWell),
    );
    expect(segments, findsNWidgets(2));
    for (final element in segments.evaluate()) {
      final box = element.renderObject! as RenderBox;
      expect(box.size.height, greaterThanOrEqualTo(QhControl.minTouch));
    }
    await tester.tap(find.text('看板'));
    await tester.pump();
    expect(selected, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search scope options keep a 48 touch target at 200 percent', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var allLists = false;
    await _pumpControl(
      tester,
      QhSearchScopeControl(
        allLists: allLists,
        onChanged: (value) => allLists = value,
      ),
    );
    expect(tester.takeException(), isNull);
    final options = find.descendant(
      of: find.byType(QhSearchScopeControl),
      matching: find.byType(InkWell),
    );
    expect(options, findsNWidgets(2));
    for (final element in options.evaluate()) {
      final box = element.renderObject! as RenderBox;
      expect(box.size.height, greaterThanOrEqualTo(QhControl.minTouch));
    }
    await tester.tap(find.text('全部清单'));
    await tester.pump();
    expect(allLists, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'inline search scope fits its narrow container without wrapping',
    (tester) async {
      await _pumpControl(
        tester,
        SizedBox(
          width: 164,
          child: QhSearchScopeControl(allLists: false, onChanged: (_) {}),
        ),
      );
      expect(tester.takeException(), isNull);
      final selected = find.text('当前范围');
      final unselected = find.text('全部清单');
      expect(selected, findsOneWidget);
      expect(unselected, findsOneWidget);
      expect(
        tester.getSize(selected).height,
        closeTo(tester.getSize(unselected).height, 0.5),
      );
      final options = find.descendant(
        of: find.byType(QhSearchScopeControl),
        matching: find.byType(InkWell),
      );
      for (final element in options.evaluate()) {
        final box = element.renderObject! as RenderBox;
        expect(box.size.height, greaterThanOrEqualTo(QhControl.minTouch));
      }
    },
  );
}
