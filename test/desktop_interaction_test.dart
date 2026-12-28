// End-to-end Flutter interaction checks, independent of launcher installation.
// Exercise the actual forms; host behavior is tracked separately in acceptance.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/desktop_controller.dart';
import 'package:qinghui_tasks/application/desktop_input.dart';
import 'package:qinghui_tasks/application/organizer_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/desktop_widget.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/features/desktop/desktop_editor.dart';
import 'package:qinghui_tasks/features/desktop/desktop_preview.dart';
import 'package:qinghui_tasks/features/desktop/desktop_settings.dart';
import 'package:qinghui_tasks/features/tasks/quick_add_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _mount(
  WidgetTester t,
  Widget child, {
  bool large = false,
}) async {
  t.view.physicalSize = large ? const Size(340, 760) : const Size(480, 980);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final db = QhDatabase.inMemory();
  addTearDown(db.close);
  final p = ProviderContainer(
    overrides: [
      qhDatabaseProvider.overrideWithValue(db),
      sharedPreferencesProvider.overrideWithValue(
        await SharedPreferences.getInstance(),
      ),
    ],
  );
  addTearDown(p.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: p,
      child: MaterialApp(
        theme: large ? QhTheme.dark() : QhTheme.light(),
        builder: (ctx, c) => MediaQuery(
          data: MediaQuery.of(
            ctx,
          ).copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
          child: c!,
        ),
        home: child,
      ),
    ),
  );
  await t.pumpAndSettle();
  return p;
}

void main() {
  test('W3 gallery includes explicit column labels and all-day examples', () {
    final days =
        deskExample(DeskKind.fiveDays, today: DateTime(2026, 12, 30))['days']
            as List;
    expect(days.map((day) => day['label']), ['30', '31', '1/1', '1/2', '1/3']);
    expect(days, hasLength(5));
    expect(days.every((day) => day['label'] != null), isTrue);
    expect(
      days.expand((day) => day['items'] as List).map((row) => row['detail']),
      contains('全天'),
    );
  });
  testWidgets(
    'A10 narrow dark gallery and each card editor remain usable with 200% text',
    (t) async {
      await _mount(t, const DesktopSettings(), large: true);
      for (final kind in DeskKind.values) {
        final target = find.text(kind.label).first;
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
        expect(find.byType(DesktopEditor), findsOneWidget);
        expect(find.text('添加到桌面'), findsOneWidget);
        final advanced = find.text('调整细节');
        await t.ensureVisible(advanced);
        await t.pumpAndSettle();
        await t.tap(advanced);
        await t.pumpAndSettle();
        expect(find.byType(Slider), findsOneWidget);
        expect(t.takeException(), isNull, reason: kind.name);
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }
    },
  );
  for (final detail in [false, true]) {
    testWidgets('A17 ${detail ? "详细" : "快速"}手选标签被同步删除后保留草稿，移除失效项再保存', (
      t,
    ) async {
      late DesktopInput input;
      final p = await _mount(
        t,
        Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showQuickAddSheet(ctx, desktopInput: input),
              child: const Text('从卡片添加'),
            ),
          ),
        ),
      );
      final repo = p.read(taskRepositoryProvider);
      final first = repo.saveTag(projectId: 'inbox', name: '绑定');
      final extra = repo.saveTag(projectId: 'inbox', name: '手选');
      final organizer = p.read(organizerControllerProvider.notifier);
      organizer.refresh();
      input = DesktopInput(
        scope: p.read(desktopControllerProvider.notifier).scope,
        projectId: 'inbox',
        tagId: first.id,
      );
      Future<void> tap(Finder finder) async {
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await tap(find.text('从卡片添加'));
      await t.enterText(
        find.byKey(const ValueKey('quick-add-input')),
        '保留这段输入',
      );
      await t.pumpAndSettle();
      if (detail) {
        await tap(find.byTooltip('更多操作'));
        await tap(find.text('详细设置'));
      }
      await tap(find.byTooltip(detail ? '选择标签' : '标签'));
      await tap(find.text('#手选').last);
      if (detail) await tap(find.text('完成').last);
      repo.deleteTag(extra.id);
      repo.saveTag(projectId: 'inbox', name: '手选');
      organizer.refresh();
      await t.pumpAndSettle();
      final save = detail
          ? find.text('保存任务')
          : find.byKey(const ValueKey('quick-add-submit'));
      await tap(save);
      expect(repo.listActive(), isEmpty);
      expect(repo.listTags(), hasLength(2));
      expect(find.text('保留这段输入'), findsWidgets);
      await tap(find.byTooltip('移除失效标签'));
      await tap(save);
      expect(repo.listActive().single.labels, [first.id]);
      expect(t.takeException(), isNull);
    });
    testWidgets('A17 ${detail ? '详细编辑' : '快捷录入'} 失效标签不误写，去掉后可继续保存', (t) async {
      late DesktopInput input;
      final p = await _mount(
        t,
        Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showQuickAddSheet(
                ctx,
                initialDraft: const TaskDraft(title: '', projectId: 'inbox'),
                desktopInput: input,
              ),
              child: const Text('开始'),
            ),
          ),
        ),
      );
      final repo = p.read(taskRepositoryProvider);
      final tag = repo.saveTag(projectId: 'inbox', name: '旧标签');
      p.read(organizerControllerProvider.notifier).refresh();
      input = DesktopInput(
        scope: p.read(desktopControllerProvider.notifier).scope,
        projectId: 'inbox',
        tagId: tag.id,
      );
      await t.tap(find.text('开始'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('quick-add-input')), '窗边整理');
      await t.pumpAndSettle();
      if (detail) {
        await t.tap(find.byTooltip('更多操作'));
        await t.pumpAndSettle();
        await t.tap(find.text('详细设置'));
        await t.pumpAndSettle();
      }
      repo.deleteTag(tag.id);
      repo.saveTag(projectId: 'inbox', name: '旧标签');
      p.read(organizerControllerProvider.notifier).refresh();
      await t.pumpAndSettle();
      final submit = detail
          ? find.text('保存任务')
          : find.byKey(const ValueKey('quick-add-submit'));
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(repo.listActive(), isEmpty);
      expect(find.textContaining('请重新选择或去掉标签'), findsOneWidget);
      expect(find.text('窗边整理'), findsWidgets);
      await t.tap(find.byTooltip('去掉标签'));
      await t.pumpAndSettle();
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(repo.listActive().single.title, '窗边整理');
      expect(repo.listActive().single.labels, isEmpty);
      expect(repo.listTags(), hasLength(1));
      expect(t.takeException(), isNull);
    });
  }
}
