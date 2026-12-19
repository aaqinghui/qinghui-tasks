import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/qh_appearance.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/appearance.dart';

Widget _host(AppearanceConfig config, Widget child) {
  return MaterialApp(
    theme: QhTheme.light(appearance: config),
    home: QhAppearanceScope(
      config: config,
      catalog: qhAppearanceCatalog,
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('layout and order helpers resolve presets and page overrides', (
    tester,
  ) async {
    final compact = AppearanceConfig(preset: 'compact');
    final pageOverride = compact.editLayer(
      'editor',
      (layer) => layer.copyWith(layout: {'actions': 'top'}),
    );
    String? options;
    String? actions;
    List<String>? order;
    await tester.pumpWidget(
      QhAppearanceScope(
        config: pageOverride,
        catalog: qhAppearanceCatalog,
        child: Builder(
          builder: (context) {
            options = QhAppearanceScope.layoutOf(context, 'options');
            actions = QhAppearanceScope.layoutOf(
              context,
              'actions',
              page: 'editor',
            );
            order = QhAppearanceScope.orderOf(context, 'editor');
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(options, 'rows');
    expect(actions, 'top');
    expect(order, ['schedule', 'checklist', 'tags']);
  });

  testWidgets('filter options and menus follow the selected layout rules', (
    tester,
  ) async {
    final compact = AppearanceConfig(preset: 'compact');
    await tester.pumpWidget(
      _host(
        compact,
        Column(
          children: [
            QhFilterSection(
              title: '筛选',
              children: [
                ChoiceChip(
                  label: const Text('全部'),
                  selected: true,
                  onSelected: (_) {},
                ),
              ],
            ),
            QhMenuButton<String>(
              tooltip: '更多',
              icon: const Icon(Icons.more_vert),
              onSelected: (_) {},
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('编辑')),
              ],
            ),
          ],
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(QhFilterSection),
        matching: find.byType(Wrap),
      ),
      findsNothing,
    );
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
  });

  testWidgets('section cards honor none and inset divider rules', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        AppearanceConfig(preset: 'compact'),
        const QhSectionCard(
          margin: EdgeInsets.zero,
          children: [SizedBox(height: 20), SizedBox(height: 20)],
        ),
      ),
    );
    final inset = tester.widget<Divider>(
      find.descendant(
        of: find.byType(QhSectionCard),
        matching: find.byType(Divider),
      ),
    );
    expect(inset.indent, 64);

    await tester.pumpWidget(
      _host(
        const AppearanceConfig(preset: 'calm'),
        const QhSectionCard(
          margin: EdgeInsets.zero,
          children: [SizedBox(height: 20), SizedBox(height: 20)],
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(QhSectionCard),
        matching: find.byType(Divider),
      ),
      findsNothing,
    );
  });
}
