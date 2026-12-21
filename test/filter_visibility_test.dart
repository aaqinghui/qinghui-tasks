import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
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
    await tester.tap(find.widgetWithText(ChoiceChip, '筛选器'));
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
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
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
