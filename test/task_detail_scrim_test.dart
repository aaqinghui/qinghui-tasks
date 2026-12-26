import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/interaction_rules.dart';
import 'package:qinghui_tasks/features/tasks/task_editor_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _openDetail(
  WidgetTester tester, {
  bool reduceMotion = false,
  bool draft = false,
  TaskDraft taskDraft = const TaskDraft(title: '详情任务'),
  double statusTop = 0,
  double horizontalInset = 0,
}) async {
  final database = QhDatabase.inMemory();
  addTearDown(database.close);
  final task = TaskRepository(database).createTask(taskDraft);
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
      ],
      child: MaterialApp(
        theme: reduceMotion ? QhTheme.dark() : QhTheme.light(),
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(reduceMotion ? 2 : 1),
              padding: media.padding.copyWith(
                top: statusTop,
                left: horizontalInset,
                right: horizontalInset,
              ),
              viewPadding: media.viewPadding.copyWith(
                top: statusTop,
                left: horizontalInset,
                right: horizontalInset,
              ),
            ),
            child: child!,
          );
        },
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    showTaskEditor(context, draft ? null : task.id),
                child: const Text('打开详情'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开详情'));
  await tester.pumpAndSettle();
}

final _handle = find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == '全屏查看',
);

double _scrimAlpha(WidgetTester tester) {
  final painted = find.byKey(const ValueKey('task-detail-scrim'));
  if (painted.evaluate().isNotEmpty) {
    return tester.widget<ColoredBox>(painted).color.a;
  }
  return tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color?.a ??
      0;
}

void _phoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}

void main() {
  testWidgets('全屏长文：从正文进入编辑，滚动整页并保留底部操作', (tester) async {
    _phoneViewport(tester);
    final raw = List.generate(60, (i) => '第${i + 1}行：长任务说明').join('\n');
    await _openDetail(
      tester,
      statusTop: 39,
      taskDraft: TaskDraft(
        title: '会议准备',
        note: raw,
        checklistItems: const [TaskChecklistItem(id: 'tail', title: '核对纪要')],
      ),
    );
    await tester.tapAt(
      tester.getBottomLeft(find.text('会议准备')) + const Offset(36, 25),
    );
    await tester.pumpAndSettle();
    final doc = find.byKey(const ValueKey('editor-document'));
    final title = find.byKey(const ValueKey('task-editor-title'));
    final note = find.byKey(const ValueKey('task-editor-note'));
    final item = find.byKey(const ValueKey('editor-checklist-tail'));
    final save = find.byKey(const ValueKey('task-editor-save'));
    expect(tester.widget<TextField>(note).controller!.text, raw);
    final viewport = tester.getRect(doc);
    expect(
      tester.getRect(note).bottom,
      greaterThan(viewport.bottom),
      reason: '长描述应铺满正文区域并继续向下延伸',
    );
    final inner = find.descendant(of: note, matching: find.byType(Scrollable));
    expect(tester.state<ScrollableState>(inner).position.maxScrollExtent, 0);
    final top = tester.getTopLeft(title).dy;
    final bottom = tester.getTopLeft(item).dy;
    final actions = [
      save,
      find.byTooltip('添加待办'),
      find.byTooltip('日期与时间'),
      find.byTooltip('选择标签'),
    ];
    final fixed = actions.map(tester.getRect).toList();
    await tester.dragFrom(viewport.center, const Offset(0, -240));
    await tester.pumpAndSettle();
    final moved = top - tester.getTopLeft(title).dy;
    expect(moved, greaterThan(100));
    expect(bottom - tester.getTopLeft(item).dy, closeTo(moved, 0.5));
    expect(actions.map(tester.getRect), fixed);
    await tester.dragFrom(viewport.center, const Offset(0, -1800));
    await tester.pumpAndSettle();
    expect(item.hitTestable(), findsOneWidget);
    expect(actions.map(tester.getRect), fixed);
    expect(tester.takeException(), isNull);
  });

  testWidgets('全屏长文：键盘升降时整页可滚动，末尾修改原文保存后仍可读', (tester) async {
    _phoneViewport(tester);
    final raw = List.generate(60, (i) => '第${i + 1}行 **说明**').join('\n');
    await _openDetail(
      tester,
      statusTop: 39,
      taskDraft: TaskDraft(title: '会议准备', note: raw),
    );
    await tester.tap(find.text('会议准备'));
    await tester.pumpAndSettle();
    final doc = find.byKey(const ValueKey('editor-document'));
    final note = find.byKey(const ValueKey('task-editor-note'));
    final save = find.byKey(const ValueKey('task-editor-save'));
    final source = tester.widget<TextField>(note);
    final initialSave = tester.getRect(save);
    for (final inset in <double>[300, 0, 300]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(note), same(source));
      expect(tester.getRect(save), initialSave.shift(Offset(0, -inset)));
      expect(
        tester.getSize(note).height,
        greaterThan(tester.getSize(doc).height),
      );
      expect(tester.takeException(), isNull);
    }
    await tester.dragFrom(tester.getCenter(doc), const Offset(0, -1800));
    await tester.pumpAndSettle();
    final lastLine = tester.getBottomLeft(note) + const Offset(150, -18);
    expect(tester.getRect(doc).contains(lastLine), isTrue);
    await tester.tapAt(lastLine);
    await tester.pumpAndSettle();
    expect(source.focusNode!.hasFocus, isTrue);
    expect(
      source.controller!.selection.extentOffset,
      greaterThan(raw.lastIndexOf('\n')),
    );
    final updated = '$raw\n**新增结论**  \n';
    tester.testTextInput.enterText(updated);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(note).dy,
      lessThanOrEqualTo(tester.getBottomLeft(doc).dy + 1),
    );
    final editable = tester.state<EditableTextState>(
      find.descendant(of: note, matching: find.byType(EditableText)),
    );
    for (final inset in <double>[0, 300]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pumpAndSettle();
      final render = editable.renderEditable;
      final caret = render.getLocalRectForCaret(
        source.controller!.selection.extent,
      );
      final viewport = tester.getRect(doc);
      expect(
        render.localToGlobal(caret.topLeft).dy,
        greaterThanOrEqualTo(viewport.top),
      );
      expect(
        render.localToGlobal(caret.bottomLeft).dy,
        lessThanOrEqualTo(viewport.bottom),
      );
      expect(source.focusNode!.hasFocus, isTrue);
    }
    expect(save.hitTestable(), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开详情'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('会议准备'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(note).controller!.text, updated);
    expect(tester.takeException(), isNull);
  });

  testWidgets('全屏长文：大字号长标题和描述不各自纵向滚动', (tester) async {
    _phoneViewport(tester);
    final heading = List.filled(12, '会议材料').join('\n');
    await _openDetail(
      tester,
      reduceMotion: true,
      taskDraft: TaskDraft(
        title: heading,
        note: List.filled(36, '会议说明').join('\n'),
      ),
    );
    await tester.tapAt(
      tester.getTopLeft(find.text(heading)) + const Offset(25, 24),
    );
    await tester.pumpAndSettle();
    for (final key in ['task-editor-title', 'task-editor-note']) {
      final field = find.byKey(ValueKey(key));
      final scroll = find.descendant(
        of: field,
        matching: find.byType(Scrollable),
      );
      expect(
        tester.state<ScrollableState>(scroll).position.maxScrollExtent,
        0,
        reason: key,
      );
    }
    expect(
      find.byKey(const ValueKey('task-editor-save')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('直接编辑：面板展开不反复构建描述，键盘先到也不挤掉保存', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await _openDetail(tester);
    await tester.tap(find.text('添加描述'));
    await tester.pump();
    final field = find.byKey(const ValueKey('task-editor-note'));
    final initial = tester.widget<TextField>(field);
    // Allow the focus notification to settle without advancing the animation.
    // The same notification also occurs when there is no keyboard.
    await tester.pump();
    final original = tester.widget<TextField>(field);
    expect(original.controller, same(initial.controller));
    expect(original.focusNode, same(initial.focusNode));
    expect(original.focusNode!.hasFocus, isTrue);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    expect(tester.widget<TextField>(field), same(original));
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('task-editor-save'))).dy,
      lessThanOrEqualTo(544),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 32));
      expect(tester.widget<TextField>(field), same(original));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(original.focusNode!.hasFocus, isTrue);
  });

  testWidgets(
    'Markdown rich reading places real items between sections at 200%',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _openDetail(
        tester,
        reduceMotion: true,
        taskDraft: const TaskDraft(
          title: '出差',
          note:
              '## 计划\n\n{{checklist}}\n\n**行程**\n\n| 日程 | 地点 |\n| --- | --- |\n| 周六 | 西湖 |',
          checklistItems: [TaskChecklistItem(id: 'a', title: '订票')],
        ),
      );
      await tester.tap(_handle);
      await tester.pumpAndSettle();
      expect(find.text('订票'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('订票')).dy,
        greaterThan(tester.getTopLeft(find.text('计划', findRichText: true)).dy),
      );
      expect(
        tester.getTopLeft(find.text('订票')).dy,
        lessThan(tester.getTopLeft(find.text('行程', findRichText: true)).dy),
      );
      expect(find.text('西湖', findRichText: true), findsOneWidget);
      expect(find.text('{{checklist}}'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('直接编辑：含链接的描述不显示编辑按钮，点击正文保留原文', (tester) async {
    const note = '明天**开会**\n\n[议程](https://example.org)';
    await _openDetail(
      tester,
      taskDraft: const TaskDraft(title: '例会', note: note),
    );
    expect(find.text('编辑描述'), findsNothing);
    expect(find.text('议程', findRichText: true), findsOneWidget);
    await tester.tap(find.text('明天开会', findRichText: true));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('task-editor-note')),
    );
    expect(field.controller!.text, note);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.controller!.selection.start, inInclusiveRange(0, 8));
  });

  testWidgets('直接编辑：手写勾选列表不出现工具栏，也不改变已有待办', (tester) async {
    await _openDetail(
      tester,
      taskDraft: const TaskDraft(
        title: '出行',
        note: '订票',
        checklistItems: [
          TaskChecklistItem(id: 'step', title: '出发', completed: true),
        ],
      ),
    );
    await tester.tap(find.text('订票', findRichText: true));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('task-editor-note'));
    const raw = '- [x] 订票\n- [ ] 出发';
    await tester.enterText(field, raw);
    await tester.pumpAndSettle();
    for (final label in [
      '编辑描述',
      '预览',
      '粗体',
      '斜体',
      '删除线',
      '标题',
      '无序列表',
      '有序列表',
      '引用',
      '行内代码',
      '代码块',
      '链接',
      '待办位置',
    ]) {
      expect(find.text(label), findsNothing, reason: label);
    }
    expect(find.byKey(const ValueKey('markdown-convert')), findsNothing);
    expect(find.byTooltip('撤销格式或转换'), findsNothing);
    expect(find.byTooltip('重做格式或转换'), findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, raw);
    expect(find.byKey(const ValueKey('editor-checklist-step')), findsOneWidget);
    expect(
      tester
          .widgetList<Checkbox>(find.byType(Checkbox))
          .where((c) => c.value == true),
      hasLength(1),
    );
    for (final label in ['添加待办', '日期与时间', '选择标签']) {
      expect(find.byTooltip(label), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('task-editor-save')), findsOneWidget);
  });

  testWidgets('直接编辑：代码正文可直接进入编辑，无需额外按钮', (tester) async {
    const raw = '```\nprint(42)\n```';
    await _openDetail(
      tester,
      taskDraft: const TaskDraft(title: '代码', note: raw),
    );
    expect(find.text('编辑描述'), findsNothing);
    await tester.tap(find.text('print(42)', findRichText: true));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('task-editor-note')),
    );
    expect(field.controller!.text, raw);
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets('直接编辑：键盘往返只调整可用高度，输入区和底部操作保持稳定', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await _openDetail(
      tester,
      taskDraft: const TaskDraft(title: '出差', note: '明天**开会**'),
    );
    await tester.tap(find.text('明天开会', findRichText: true));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('task-editor-note'));
    final save = find.byKey(const ValueKey('task-editor-save'));
    await tester.enterText(field, '草稿**内容**');
    await tester.pumpAndSettle();
    final original = tester.widget<TextField>(field);
    final start = tester.getBottomLeft(save).dy;
    var changes = 0;
    for (final inset in <double>[40, 110, 200, 300, 240, 150, 60, 0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump(const Duration(milliseconds: 16));
      if (!identical(original, tester.widget<TextField>(field))) changes++;
      expect(tester.getBottomLeft(save).dy, closeTo(start - inset, 0.5));
      expect(tester.widget<TextField>(field).controller!.text, '草稿**内容**');
      expect(original.focusNode!.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    }
    expect(changes, 0, reason: '键盘升降不应重新创建输入控件');
  });

  testWidgets(
    'drag fades the scrim, cancellation restores it, and tap expands',
    (tester) async {
      await _openDetail(tester);
      expect(_scrimAlpha(tester), closeTo(.28, .001));

      final peekTop = tester.getTopLeft(_handle).dy;
      final gesture = await tester.startGesture(tester.getCenter(_handle));
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -230));
      await tester.pump();
      expect(_scrimAlpha(tester), inExclusiveRange(0, .14));
      expect(tester.getTopLeft(_handle).dy, lessThan(peekTop));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(_scrimAlpha(tester), closeTo(.28, .001));
      expect(tester.getTopLeft(_handle).dy, closeTo(peekTop, .01));

      await tester.tap(_handle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(_scrimAlpha(tester), inExclusiveRange(0, .28));
      await tester.pumpAndSettle();
      expect(_scrimAlpha(tester), 0);
      expect(_handle, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditorSheet), findsNothing);
    },
  );

  testWidgets('peek barrier dismisses the detail sheet', (tester) async {
    await _openDetail(tester);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorSheet), findsNothing);
  });

  testWidgets('reduced motion expands to full height at once', (tester) async {
    await _openDetail(tester, reduceMotion: true);
    await tester.tap(_handle);
    await tester.pump();
    expect(_scrimAlpha(tester), 0);
    expect(
      tester.getRect(find.byKey(const ValueKey('task-detail-sheet'))),
      const Rect.fromLTRB(0, 0, 800, 600),
    );
    expect(_handle, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorSheet), findsNothing);
  });

  testWidgets('downward drag stays pinned when the viewport grows', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 320);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _openDetail(tester);
    final sheet = find.byKey(const ValueKey('task-detail-sheet'));
    final peekHeight = tester.getSize(sheet).height;
    final gesture = await tester.startGesture(tester.getCenter(_handle));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 50));
    await tester.pump();
    expect(tester.getSize(sheet).height, closeTo(peekHeight, 0.01));
    expect(_scrimAlpha(tester), closeTo(.28, .001));
    await gesture.cancel();
    tester.view.physicalSize = const Size(800, 800);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(_scrimAlpha(tester), closeTo(.28, .001));
  });

  testWidgets('new drafts keep their default scrim', (tester) async {
    await _openDetail(tester, draft: true);
    expect(_scrimAlpha(tester), closeTo(.28, .001));
  });
  testWidgets(
    'peek uses compact cap and read fills the viewport without handle',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _openDetail(
        tester,
        statusTop: 39,
        taskDraft: TaskDraft(
          title: '长详情任务',
          checklistItems: [
            for (var index = 0; index < 24; index++)
              TaskChecklistItem(
                id: 'step-$index',
                title: '步骤 $index',
                sortOrder: index,
              ),
          ],
        ),
      );
      final sheet = find.byKey(const ValueKey('task-detail-sheet'));
      final cap = QhInteractionRules.taskDetailCompactCap(844, 39, true);
      expect(tester.getSize(sheet).height, closeTo(cap, 0.01));
      expect(tester.getTopLeft(sheet).dy, closeTo(844 - cap, 0.01));
      expect(_handle, findsOneWidget);
      final drag = await tester.startGesture(tester.getCenter(_handle));
      await drag.moveBy(const Offset(0, -30));
      await tester.pump();
      await drag.moveBy(const Offset(0, -30));
      await tester.pump();
      final draggedHeight = tester.getSize(sheet).height;
      expect(draggedHeight, greaterThan(cap));
      expect(draggedHeight, lessThanOrEqualTo(cap + 40));
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, closeTo(cap, 0.01));

      await tester.tap(_handle);
      await tester.pumpAndSettle();
      expect(tester.getRect(sheet), const Rect.fromLTRB(0, 0, 390, 844));
      expect(_handle, findsNothing);
      expect(_scrimAlpha(tester), 0);
      expect(
        tester.getTopLeft(find.byTooltip('关闭任务详情')).dy,
        greaterThanOrEqualTo(39),
      );
    },
  );

  testWidgets('draft sheet wraps content under draft cap and status bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _openDetail(tester, draft: true, statusTop: 40);
    final sheet = find.byKey(const ValueKey('task-detail-sheet'));
    final cap = QhInteractionRules.taskDetailCompactCap(240, 40, false);
    final rect = tester.getRect(sheet);
    expect(rect.height, lessThanOrEqualTo(cap + 0.01));
    expect(rect.top, greaterThanOrEqualTo(40 - 0.01));
    expect(_handle, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unchanged edit back dismisses the detail sheet', (tester) async {
    await _openDetail(tester);
    await tester.tap(find.text('添加描述'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('task-editor-note')), findsOneWidget);
    expect(find.byTooltip('返回编辑'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorSheet), findsNothing);
  });
  testWidgets('dragging the document area expands the peek sheet', (
    tester,
  ) async {
    await _openDetail(tester);
    final document = find.byKey(const ValueKey('editor-document'));
    final gesture = await tester.startGesture(tester.getCenter(document));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey('task-detail-sheet'))),
      const Rect.fromLTRB(0, 0, 800, 600),
    );
    expect(_handle, findsNothing);
  });

  testWidgets('detail and advanced views respect safe area insets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _openDetail(tester, statusTop: 40, horizontalInset: 44);
    final sheet = find.byKey(const ValueKey('task-detail-sheet'));
    final rect = tester.getRect(sheet);
    expect(rect.left, 44);
    expect(rect.right, 800 - 44);
    expect(tester.getTopLeft(find.text('详情任务')).dx, closeTo(62, 1));

    await tester.tap(find.byTooltip('更多设置'));
    await tester.pumpAndSettle();
    expect(find.text('更多属性'), findsNothing);
    final item = find.textContaining('分类');
    expect(tester.getTopLeft(item).dx, greaterThanOrEqualTo(44));
    expect(tester.getTopLeft(item).dy, greaterThanOrEqualTo(40));
    expect(tester.takeException(), isNull);
  });
}
