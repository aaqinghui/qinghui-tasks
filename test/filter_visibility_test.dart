import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('management toggles drawer filter visibility', (tester) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    repository.saveTag(projectId: 'inbox', name: '论文');
    repository.saveTag(projectId: 'inbox', name: '资料');
    final filter = repository.saveSavedFilter(
      name: '重要工作',
      criteria: const TaskFilterCriteria(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          qhDatabaseProvider.overrideWithValue(database),
        ],
        child: const QinghuiApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.text('重要工作')),
      findsOneWidget,
    );
    await tester.tap(find.text('管理'));
    await tester.pumpAndSettle();
    List<double> positions() => [
      for (final label in ['清单', '筛选器', '分类', '标签'])
        tester.getCenter(find.text(label)).dx,
    ];
    final before = positions();
    await tester.tap(find.text('筛选器'));
    await tester.pumpAndSettle();
    expect(find.textContaining('开关控制侧栏显示'), findsNothing);
    expect(positions(), before);
    expect(find.byType(QhSectionCard), findsNWidgets(2));
    await tester.tap(find.text('重要工作'));
    await tester.pumpAndSettle();
    expect(find.text('编辑筛选器'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    await tester.tap(find.text('全部清单'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('收集箱')),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('筛选器更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除筛选器'));
    await tester.pumpAndSettle();
    expect(find.text('删除筛选器？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(ValueKey('filter-visible-custom:${filter.id}')),
    );
    await tester.pumpAndSettle();
    expect(
      preferences.getStringList('filters.hidden_navigation'),
      contains('custom:${filter.id}'),
    );

    await tester.tap(find.byKey(const ValueKey('filter-visible-system:today')));
    await tester.pumpAndSettle();
    expect(
      preferences.getStringList('filters.hidden_navigation'),
      contains('system:today'),
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('filter-visible-system:all')),
    );
    await tester.tap(find.byKey(const ValueKey('filter-visible-system:all')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('filter-visible-category:life')),
    );
    await tester.tap(
      find.byKey(const ValueKey('filter-visible-category:life')),
    );
    await tester.pumpAndSettle();
    expect(
      preferences.getStringList('filters.hidden_navigation'),
      containsAll(['system:all', 'category:life']),
    );
    await tester.tap(find.text('标签'));
    await tester.pumpAndSettle();
    expect(positions(), before);
    final group = find.ancestor(
      of: find.text('#论文'),
      matching: find.byType(QhSectionCard),
    );
    expect(
      find.descendant(of: group, matching: find.text('#资料')),
      findsOneWidget,
    );
    await tester.tap(find.text('#论文'));
    await tester.pumpAndSettle();
    expect(find.text('编辑标签'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('标签更多操作').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除标签'));
    await tester.pumpAndSettle();
    expect(find.text('删除标签？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(360, 800);
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
    );
    await tester.pumpAndSettle();
    final narrow = positions();
    await tester.tap(find.text('筛选器'));
    await tester.pumpAndSettle();
    expect(positions(), narrow);
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('filter-visible-custom:${filter.id}')),
      220,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('重要工作'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.binding.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.physicalSize = const Size(1000, 2000);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.text('重要工作')),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.text('今天')),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.text('所有任务')),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.text('生活')),
      findsNothing,
    );
  });
}
