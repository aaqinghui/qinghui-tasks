// Standalone Flutter target for exploring actual Qinghui widgets.
// Samples never open the app shell, storage, sync or plugin services.
// Only these preview controls override MediaQuery. The production app does not.
import 'dart:async';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/app/localization_delegates.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/interaction_rules.dart';
import 'package:qinghui_tasks/features/tasks/completion_feedback.dart';
import 'package:qinghui_tasks/features/tasks/task_row.dart';

import 'navigation_gallery.dart';
import 'button_gallery.dart';
import 'card_gallery.dart';

void main() => runApp(const UiGallery());

/// Local examples for manual inspection and widget regression tests.
class UiGallery extends StatefulWidget {
  const UiGallery({super.key});
  @override
  State<UiGallery> createState() => _UiGalleryState();
}

class _UiGalleryState extends State<UiGallery> {
  bool dark = false;
  bool reduce = false;
  double width = 390;
  int percent = 100;
  int count = 10;
  QhPaletteName palette = QhPaletteName.qinghui;
  int tab = 0;
  bool showDone = false;
  bool filterVisible = true;
  String previewCondition = '高优先级';
  bool checked = false;
  bool invalid = false;
  String project = 'inbox';
  String priority = TaskFilterCriteria.all;
  TaskFilterDateScope date = TaskFilterDateScope.all;
  final done = <int>{};
  final pending = <int, Timer>{};
  final today = DateTime(2026, 12, 27);

  @override
  void dispose() {
    for (final timer in pending.values) {
      timer.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '清辉组件展示',
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: const [
      qhMaterialLocalizationsDelegate,
      GlobalWidgetsLocalizations.delegate,
      qhCupertinoLocalizationsDelegate,
    ],
    theme: dark
        ? QhTheme.dark(palette: palette)
        : QhTheme.light(palette: palette),
    themeAnimationDuration: Duration.zero,
    builder: (context, child) => LayoutBuilder(
      builder: (context, constraints) {
        final actual = width.clamp(0.0, constraints.maxWidth);
        final mq = MediaQuery.of(context);
        return ColoredBox(
          color: QhPalette.of(context).line,
          child: Center(
            child: SizedBox(
              width: actual,
              child: MediaQuery(
                data: mq.copyWith(
                  size: Size(actual, mq.size.height),
                  textScaler: TextScaler.linear(percent / 100),
                  disableAnimations: reduce || mq.disableAnimations,
                ),
                child: child!,
              ),
            ),
          ),
        );
      },
    ),
    home: Builder(
      builder: (context) => Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              QhPageHeader(
                title: '清辉组件',
                actions: [
                  IconButton(
                    tooltip: '预览设置',
                    icon: const Icon(Symbols.tune_rounded),
                    onPressed: () => options(context),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(QhSpacing.sm),
                child: LayoutBuilder(
                  builder: (_, box) => QhSegmented(
                    width: box.maxWidth,
                    labels: const ['控件', '任务', '反馈'],
                    selectedIndex: tab,
                    onSelect: (i) => setState(() => tab = i),
                  ),
                ),
              ),
              Expanded(
                child: CompletionSurface(
                  active: tab == 1,
                  child: Builder(
                    builder: (context) => switch (tab) {
                      0 => controls(context),
                      1 => tasks(context),
                      _ => feedback(context),
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> options(BuildContext context) async {
    var nextDark = dark, nextReduce = reduce;
    var nextPalette = palette;
    var nextWidth = width;
    var nextSize = percent, nextCount = count;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: qhSheetMotion(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          Widget group<T>(
            String title,
            List<T> choices,
            T selected,
            String Function(T) label,
            ValueChanged<T> select,
          ) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              QhSettingsSectionTitle(title),
              QhSettingsChoiceGrid<T>(
                values: choices,
                selected: selected,
                labelOf: label,
                onSelected: (v) => refresh(() => select(v)),
              ),
            ],
          );
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(QhSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('预览设置', style: Theme.of(ctx).textTheme.titleLarge),
                  group(
                    '外观',
                    [false, true],
                    nextDark,
                    (v) => v ? '深色' : '浅色',
                    (v) => nextDark = v,
                  ),
                  group(
                    '主题色',
                    QhPaletteName.values,
                    nextPalette,
                    (v) => v.label,
                    (v) => nextPalette = v,
                  ),
                  group<double>(
                    '宽度上限',
                    [320, 390, 600],
                    nextWidth,
                    (v) => v.toInt().toString(),
                    (v) => nextWidth = v,
                  ),
                  group(
                    '字号',
                    [100, 150, 200],
                    nextSize,
                    (v) => '$v%',
                    (v) => nextSize = v,
                  ),
                  group(
                    '示例任务数',
                    [0, 1, 10, 50, 100],
                    nextCount,
                    (v) => '$v 项',
                    (v) => nextCount = v,
                  ),
                  QhSwitchTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('减少动态效果'),
                    value: nextReduce,
                    onChanged: (v) => refresh(() => nextReduce = v),
                  ),
                  OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: QhSpacing.xs,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('取消'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('应用'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (apply == true && mounted) {
      setState(() {
        dark = nextDark;
        reduce = nextReduce;
        palette = nextPalette;
        width = nextWidth;
        percent = nextSize;
        count = nextCount;
      });
    }
  }

  Widget controls(BuildContext context) => ListView(
    key: const PageStorageKey('controls'),
    padding: const EdgeInsets.all(QhSpacing.md),
    children: [
      Card(
        child: Column(
          children: [
            QhSwitchTile(
              title: const Text('显示已完成'),
              value: showDone,
              onChanged: (v) => setState(() => showDone = v),
            ),
            ListTile(
              title: const Text('工作日重点'),
              subtitle: Text(previewCondition),
              onTap: () async {
                final next = await showChoiceSheet<String>(
                  context,
                  title: '编辑筛选条件',
                  selected: previewCondition,
                  choices: const {
                    '高优先级': '高优先级',
                    '未来 7 天': '未来 7 天',
                    '未完成': '未完成',
                  },
                );
                if (mounted && next != null) {
                  setState(() => previewCondition = next);
                }
              },
              trailing: QhSwitch(
                key: const ValueKey('preview-filter-visible'),
                semanticLabel: '在侧栏显示工作日重点',
                value: filterVisible,
                onChanged: (v) => setState(() => filterVisible = v),
              ),
            ),
            const QhSwitchTile(
              title: Text('暂不可用'),
              value: false,
              onChanged: null,
            ),
            ListTile(
              title: const Text('草稿待办'),
              trailing: QhDraftCheck(
                value: checked,
                onChanged: (v) => setState(() => checked = v ?? false),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: QhSpacing.md),
      QhChoiceField<String>(
        label: '清单',
        value: project,
        active: project != 'inbox',
        choices: const {'inbox': '收集箱', 'school': '毕业设计', 'life': '生活'},
        onChanged: (v) => setState(() => project = v),
      ),
      const SizedBox(height: QhSpacing.md),
      QhPriorityChoices(
        value: priority,
        onChanged: (v) => setState(() => priority = v),
      ),
      const SizedBox(height: QhSpacing.sm),
      QhDateChoices(value: date, onChanged: (v) => setState(() => date = v)),
      const SizedBox(height: QhSpacing.sm),
      Wrap(
        spacing: QhSpacing.xs,
        runSpacing: QhSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const QhCategoryBadge(
            label: '学习',
            color: QhColors.oceanPrimary,
            icon: '📚',
          ),
          for (final label in ['#本周', '#待核对']) Chip(label: Text(label)),
        ],
      ),
    ],
  );

  void toggle(BuildContext context, int index) {
    if (pending.containsKey(index)) return;
    final restoring = done.contains(index);
    void setDone(bool completed) {
      if (!mounted) return;
      setState(() {
        pending.remove(index)?.cancel();
        if (completed) {
          done.add(index);
        } else {
          done.remove(index);
        }
      });
    }

    showCompletion(
      context,
      '${restoring ? '已恢复' : '已完成'}第 ${index + 1} 项',
      undo: () => setDone(restoring),
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      setDone(!restoring);
      return;
    }
    setState(
      () => pending[index] = Timer(
        Duration(
          milliseconds: restoring
              ? QhMotionMs.standardMs
              : QhInteractionRules.completionHoldMillis,
        ),
        () => setDone(!restoring),
      ),
    );
  }

  Widget tasks(BuildContext context) {
    final visible = [
      for (var i = 0; i < count; i++)
        if (showDone || !done.contains(i)) i,
    ];
    if (visible.isEmpty) {
      return SingleChildScrollView(
        child: QhEmptyState(
          icon: Symbols.task_alt_rounded,
          title: count == 0 ? '今天没有安排' : '待办都完成了',
          action: TextButton(
            onPressed: () => options(context),
            child: const Text('调整示例'),
          ),
        ),
      );
    }
    return ListView.builder(
      key: const PageStorageKey('tasks'),
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.sm,
        0,
        QhSpacing.sm,
        QhControl.boardTailInset,
      ),
      itemCount: visible.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return QhGroupHeading(
            title: '示例任务',
            count: visible.length,
            dotColor: QhPalette.of(context).primary,
          );
        }
        final id = visible[i - 1];
        final task = Task(
          id: 'sample-$id',
          title: id == 1 ? '整理本周项目计划与讨论纪要，核对调整后的截止日期和负责人' : '示例任务 ${id + 1}',
          note: id.isEven ? '核对日期和任务清单' : '',
          priority: TaskPriority.values[id % 4],
          dueDate: today.add(Duration(days: id % 3 - 1)),
          createdAt: today,
          updatedAt: today,
          status: done.contains(id) ? TaskStatus.completed : TaskStatus.open,
          labels: id.isEven ? const ['本周'] : const [],
        );
        return Card(
          key: ValueKey(task.id),
          margin: const EdgeInsets.only(bottom: QhSpacing.xs),
          child: TaskRow(
            task: task,
            today: today,
            category: const TaskCategory(
              id: 'life',
              name: '生活',
              color: '#0F7C83',
              icon: '🌿',
            ),
            completing: pending.containsKey(id) && !task.completed,
            restoring: pending.containsKey(id) && task.completed,
            onToggle: () => toggle(context, id),
            onLongPress: null,
            onTap: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(task.title),
                scrollable: true,
                content: Text(task.note.isEmpty ? '暂无备注' : task.note),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget feedback(BuildContext context) => ListView(
    key: const PageStorageKey('feedback'),
    padding: const EdgeInsets.all(QhSpacing.md),
    children: [
      Card(
        child: QhSettingsActionRow(
          icon: Symbols.settings_rounded,
          title: '预览设置',
          onTap: () => options(context),
        ),
      ),
      const SizedBox(height: QhSpacing.md),
      TextField(
        decoration: InputDecoration(
          labelText: '任务标题',
          errorText: invalid ? '标题不能为空' : null,
        ),
        onChanged: (value) => setState(() => invalid = value.trim().isEmpty),
      ),
      const SizedBox(height: QhSpacing.sm),
      Wrap(
        spacing: QhSpacing.xs,
        runSpacing: QhSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton(
            onPressed: () =>
                showQhMessage(ScaffoldMessenger.of(context), '已保存示例'),
            child: const Text('显示提示'),
          ),
          OutlinedButton(
            onPressed: () =>
                showChoiceSheet(
                  context,
                  title: '选择清单',
                  selected: project,
                  choices: const {'inbox': '收集箱', 'school': '毕业设计'},
                ).then((v) {
                  if (mounted && v != null) setState(() => project = v);
                }),
            child: const Text('打开面板'),
          ),
          QhMenuButton<String>(
            tooltip: '更多操作',
            icon: const Icon(Symbols.more_vert_rounded),
            itemBuilder: (_) => const [
              PopupMenuItem(value: '编辑', child: Text('编辑')),
              PopupMenuItem(value: '复制', child: Text('复制')),
            ],
            onSelected: (v) =>
                showQhMessage(ScaffoldMessenger.of(context), '已选择$v'),
          ),
          TextButton(
            onPressed: () => setState(() => invalid = !invalid),
            child: Text(invalid ? '清除错误' : '显示错误'),
          ),
          const FilledButton(onPressed: null, child: Text('不可用')),
        ],
      ),
      const SizedBox(height: QhSpacing.md),
      const LinearProgressIndicator(value: .6, semanticsLabel: '示例进度'),
      const QhEmptyState(icon: Symbols.search_off_rounded, title: '没有匹配结果'),
      Column(
        children: [
          ListTile(
            key: const ValueKey('gallery-button-samples'),
            title: const Text('按钮组件'),
            trailing: const Icon(Symbols.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ButtonGallery()),
            ),
          ),
          ListTile(
            key: const ValueKey('gallery-card-samples'),
            title: const Text('分组与空状态'),
            trailing: const Icon(Symbols.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CardGallery()),
            ),
          ),
          ListTile(
            key: const ValueKey('gallery-navigation-samples'),
            title: const Text('一级侧滑与底栏'),
            trailing: const Icon(Symbols.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const NavigationGallery(),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}
