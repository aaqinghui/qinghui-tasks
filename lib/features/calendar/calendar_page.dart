import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../tasks/quick_add_sheet.dart';
import '../tasks/task_editor_sheet.dart';
import '../tasks/task_row.dart';

enum _CalendarMode { month, agenda }

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  _CalendarMode _mode = _CalendarMode.month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _visibleMonth = DateTime(now.year, now.month);
  }

  void _goToday() {
    final now = DateTime.now();
    setState(() {
      _selectedDate = DateTime(now.year, now.month, now.day);
      _visibleMonth = DateTime(now.year, now.month);
    });
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
      if (_selectedDate.year != _visibleMonth.year ||
          _selectedDate.month != _visibleMonth.month) {
        _selectedDate = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
      }
    });
  }

  String _quickAddPrefix(DateTime date) {
    return '${date.year}年${date.month}月${date.day}日 ';
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(taskControllerProvider);
    final today = dateOnly(DateTime.now());
    final tasksByDate = <DateTime, List<Task>>{};
    for (final task in store.tasks) {
      if (task.completed || task.dueDate == null) continue;
      final date = dateOnly(task.dueDate!);
      (tasksByDate[date] ??= []).add(task);
    }
    for (final tasks in tasksByDate.values) {
      tasks.sort((left, right) {
        final time = (left.dueTimeMinutes ?? 1440).compareTo(
          right.dueTimeMinutes ?? 1440,
        );
        if (time != 0) return time;
        return left.id.compareTo(right.id);
      });
    }
    final selectedTasks = tasksByDate[_selectedDate] ?? const <Task>[];
    return Column(
      children: [
        QhPageHeader(
          title: '日历',
          actions: [
            IconButton(
              tooltip: '回到今天',
              onPressed: _goToday,
              icon: const Icon(Symbols.today_rounded),
            ),
            PopupMenuButton<_CalendarMode>(
              tooltip: '切换日历视图',
              initialValue: _mode,
              onSelected: (mode) => setState(() => _mode = mode),
              itemBuilder: (context) => const [
                PopupMenuItem(value: _CalendarMode.month, child: Text('月视图')),
                PopupMenuItem(value: _CalendarMode.agenda, child: Text('日程列表')),
              ],
              icon: const Icon(Symbols.calendar_view_month_rounded),
            ),
          ],
        ),
        Expanded(
          child: _mode == _CalendarMode.month
              ? _buildMonth(
                  context,
                  store: store,
                  today: today,
                  tasksByDate: tasksByDate,
                  selectedTasks: selectedTasks,
                )
              : _buildAgenda(
                  context,
                  store: store,
                  today: today,
                  tasksByDate: tasksByDate,
                ),
        ),
      ],
    );
  }

  Widget _buildMonth(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
    required List<Task> selectedTasks,
  }) {
    final palette = QhPalette.of(context);
    final first = DateTime(_visibleMonth.year, _visibleMonth.month);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final days = List.generate(42, (index) => start.add(Duration(days: index)));
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              0,
              QhSpacing.md,
              QhSpacing.sm,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: '上个月',
                  onPressed: () => _shiftMonth(-1),
                  icon: const Icon(Symbols.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    '${_visibleMonth.year}年${_visibleMonth.month}月',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: '下个月',
                  onPressed: () => _shiftMonth(1),
                  icon: const Icon(Symbols.chevron_right_rounded),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
            child: Row(
              children: [
                for (final weekday in const ['一', '二', '三', '四', '五', '六', '日'])
                  Expanded(
                    child: Center(
                      child: Text(
                        weekday,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: palette.mutedStrong),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 70,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final date = days[index];
              final inMonth = date.month == _visibleMonth.month;
              final selected = date == _selectedDate;
              final isToday = date == today;
              final taskCount = tasksByDate[date]?.length ?? 0;
              return Semantics(
                button: true,
                selected: selected,
                label:
                    '${date.month}月${date.day}日${isToday ? '，今天' : ''}${taskCount > 0 ? '，$taskCount 项任务' : ''}',
                child: InkWell(
                  borderRadius: BorderRadius.circular(QhRadii.sm),
                  onTap: () => setState(() => _selectedDate = date),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected
                              ? palette.primary
                              : Colors.transparent,
                          border: isToday && !selected
                              ? Border.all(color: palette.primary, width: 1.5)
                              : null,
                        ),
                        child: Text(
                          '${date.day}',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: selected
                                    ? Colors.white
                                    : inMonth
                                    ? date.weekday >= 6
                                          ? palette.holidayRed
                                          : palette.ink
                                    : palette.muted.withValues(alpha: 0.55),
                              ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var dot = 0; dot < taskCount.clamp(0, 3); dot++)
                            Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 1.5,
                              ),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: selected
                                    ? palette.primary
                                    : palette.green,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }, childCount: days.length),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.md,
              QhSpacing.md,
              QhSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    taskDateLabel(_selectedDate, today),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showQuickAddSheet(
                    context,
                    initialText: _quickAddPrefix(_selectedDate),
                  ),
                  icon: const Icon(Symbols.add_rounded, size: 18),
                  label: const Text('添加'),
                ),
              ],
            ),
          ),
        ),
        if (selectedTasks.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: QhSpacing.xl),
              child: Text(
                '这一天没有安排',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
              ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: _CalendarTaskCard(
              tasks: selectedTasks,
              store: store,
              today: today,
              showDate: false,
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 112)),
      ],
    );
  }

  Widget _buildAgenda(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final palette = QhPalette.of(context);
    final start = today.subtract(const Duration(days: 7));
    final end = today.add(const Duration(days: 45));
    final dates =
        tasksByDate.keys
            .where((date) => !date.isBefore(start) && !date.isAfter(end))
            .toList()
          ..sort();
    if (dates.isEmpty) {
      return const QhEmptyState(
        icon: Symbols.event_note_rounded,
        title: '近期没有日程',
        message: '给任务设置日期后，会出现在这里。',
      );
    }
    final children = <Widget>[];
    for (final date in dates) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.sm,
            QhSpacing.md,
            QhSpacing.xs,
          ),
          child: Text(
            taskDateLabel(date, today),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: date.isBefore(today) ? palette.highRed : palette.ink,
            ),
          ),
        ),
      );
      children.add(
        _CalendarTaskCard(
          tasks: tasksByDate[date]!,
          store: store,
          today: today,
          showDate: false,
          margin: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 112),
      children: children,
    );
  }
}

class _CalendarTaskCard extends ConsumerWidget {
  const _CalendarTaskCard({
    required this.tasks,
    required this.store,
    required this.today,
    required this.showDate,
    this.margin = const EdgeInsets.symmetric(horizontal: QhSpacing.md),
  });

  final List<Task> tasks;
  final TaskStoreState store;
  final DateTime today;
  final bool showDate;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: margin,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var index = 0; index < tasks.length; index++) ...[
              if (index > 0)
                Divider(height: 1, indent: 64, color: palette.line),
              TaskRow(
                task: tasks[index],
                category: store.category(tasks[index].categoryId),
                today: today,
                showDate: showDate,
                onTap: () => showTaskEditor(context, tasks[index].id),
                onToggle: () {
                  final task = tasks[index];
                  final completed = !task.completed;
                  ref
                      .read(taskControllerProvider.notifier)
                      .setCompleted(task.id, completed);
                  if (completed) {
                    showQhMessage(
                      ScaffoldMessenger.of(context),
                      '已完成“${task.title}”',
                      actionLabel: '撤销',
                      onAction: () {
                        ref
                            .read(taskControllerProvider.notifier)
                            .setCompleted(task.id, false);
                      },
                    );
                  }
                },
                onDelete: () {
                  final task = tasks[index];
                  ref
                      .read(taskControllerProvider.notifier)
                      .moveToTrash(task.id);
                  showQhMessage(
                    ScaffoldMessenger.of(context),
                    '已删除“${task.title}”',
                    actionLabel: '撤销',
                    onAction: () {
                      ref
                          .read(taskControllerProvider.notifier)
                          .restoreFromTrash(task.id);
                    },
                  );
                },
                onLongPress: () => showTaskEditor(context, tasks[index].id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
