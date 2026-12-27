import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../habits/habit_page.dart';
import '../../application/habit_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/weekly_review.dart';
import '../tasks/task_editor_sheet.dart';

class WeeklyReviewPage extends ConsumerStatefulWidget {
  const WeeklyReviewPage({super.key});

  @override
  ConsumerState<WeeklyReviewPage> createState() => _WeeklyReviewPageState();
}

class _WeeklyReviewPageState extends ConsumerState<WeeklyReviewPage> {
  late DateTime _weekStart;

  @override
  void initState() {
    super.initState();
    _weekStart = WeeklyReviewProjector.weekStartFor(DateTime.now());
  }

  void _shiftWeek(int direction) {
    setState(() {
      _weekStart = addCalendarDays(_weekStart, direction * 7);
    });
  }

  void _goCurrentWeek() {
    setState(() {
      _weekStart = WeeklyReviewProjector.weekStartFor(DateTime.now());
    });
  }

  Future<void> _reschedule(Task task) async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: task.dueDate == null
          ? today
          : dateOnly(task.dueDate!).isBefore(DateTime(2000))
          ? today
          : dateOnly(task.dueDate!),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    ref
        .read(taskControllerProvider.notifier)
        .saveTask(
          task.copyWith(dueDate: dateOnly(picked), updatedAt: DateTime.now()),
        );
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已安排到 ${picked.month}月${picked.day}日',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(taskControllerProvider);
    final palette = QhPalette.of(context);
    final plan = WeeklyReviewProjector.build(
      store.tasks,
      weekStart: _weekStart,
    );
    final today = dateOnly(DateTime.now());
    final currentWeekStart = WeeklyReviewProjector.weekStartFor(today);
    final isPastWeek = plan.weekEnd.isBefore(today);
    final hasHabits = ref
        .watch(habitRangeProvider((plan.weekStart, plan.weekEnd)))
        .any(
          (p) =>
              p.habit.deleted == null &&
              p.habit.start.compareTo(isoDate(plan.weekEnd)) <= 0 &&
              (p.habit.end == null ||
                  p.habit.end!.compareTo(isoDate(plan.weekStart)) >= 0),
        );
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('每周回顾'),
        actions: [
          if (_weekStart != currentWeekStart)
            TextButton(onPressed: _goCurrentWeek, child: const Text('本周')),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.xs,
              vertical: QhSpacing.xs,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: '上一周',
                  onPressed: () => _shiftWeek(-1),
                  icon: const Icon(Symbols.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    _weekLabel(plan.weekStart, plan.weekEnd, today),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: '下一周',
                  onPressed: () => _shiftWeek(1),
                  icon: const Icon(Symbols.chevron_right_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: plan.isEmpty && !hasHabits
                ? const QhEmptyState(
                    icon: Symbols.event_available_rounded,
                    title: '这周还没有可回顾的任务',
                    message: '新的一周可以慢慢安排，也可以回到任务页继续收集。',
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(0, 0, 0, QhSpacing.xxl),
                    children: [
                      if (hasHabits) HabitReview(monday: _weekStart),
                      for (final group in plan.groups)
                        ..._projectSection(
                          context,
                          group,
                          store.project(group.projectId).name,
                          isPastWeek: isPastWeek,
                          palette: palette,
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  List<Widget> _projectSection(
    BuildContext context,
    WeeklyReviewGroup group,
    String projectName, {
    required bool isPastWeek,
    required QhPalette palette,
  }) {
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.lg,
          QhSpacing.md,
          QhSpacing.lg,
          QhSpacing.xs,
        ),
        child: Text(projectName, style: Theme.of(context).textTheme.titleLarge),
      ),
      if (group.completed.isNotEmpty) ...[
        _ReviewHeading(title: '本周已完成', count: group.completed.length),
        _ReviewGroup(
          items: group.completed,
          onTap: (item) => showTaskEntry(context, item.task),
        ),
      ],
      if (group.unfinished.isNotEmpty) ...[
        _ReviewHeading(
          title: isPastWeek ? '周末未完成' : '待跟进',
          count: group.unfinished.length,
        ),
        _ReviewGroup(
          items: group.unfinished,
          onTap: (item) => showTaskEntry(context, item.task),
          onReschedule: (item) =>
              item.task.occurrenceDate == null && !item.task.completed
              ? () => _reschedule(item.task)
              : null,
        ),
      ],
      if (group.nextDeadlines.isNotEmpty) ...[
        _ReviewHeading(title: '下周到期', count: group.nextDeadlines.length),
        _ReviewGroup(
          items: group.nextDeadlines,
          onTap: (item) => showTaskEntry(context, item.task),
        ),
      ],
    ];
  }

  String _weekLabel(DateTime start, DateTime end, DateTime today) {
    final startLabel = _dateLabel(start, today.year);
    final endLabel = start.year != end.year
        ? _dateLabel(end, today.year)
        : start.month != end.month
        ? '${end.month}月${end.day}日'
        : '${end.day}日';
    return '$startLabel – $endLabel';
  }

  String _dateLabel(DateTime date, int referenceYear) {
    final year = date.year == referenceYear ? '' : '${date.year}年';
    return '$year${date.month}月${date.day}日';
  }
}

class _ReviewHeading extends StatelessWidget {
  const _ReviewHeading({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.lg,
        QhSpacing.sm,
        QhSpacing.lg,
        QhSpacing.xs,
      ),
      child: Row(
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: palette.mutedStrong),
          ),
          const SizedBox(width: QhSpacing.xs),
          Text(
            '$count',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: palette.muted),
          ),
        ],
      ),
    );
  }
}

class _ReviewGroup extends StatelessWidget {
  const _ReviewGroup({
    required this.items,
    required this.onTap,
    this.onReschedule,
  });

  final List<WeeklyReviewItem> items;
  final ValueChanged<WeeklyReviewItem> onTap;
  final VoidCallback? Function(WeeklyReviewItem)? onReschedule;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var index = 0; index < items.length; index++) ...[
              if (index > 0)
                Divider(height: 1, indent: 56, color: palette.line),
              Builder(
                builder: (context) {
                  final item = items[index];
                  final reschedule = onReschedule?.call(item);
                  return ListTile(
                    title: Text(item.task.title),
                    subtitle: item.detail.isEmpty ? null : Text(item.detail),
                    onTap: () => onTap(item),
                    trailing: reschedule == null
                        ? null
                        : IconButton(
                            tooltip: '重新安排',
                            onPressed: reschedule,
                            icon: const Icon(Symbols.edit_calendar_rounded),
                          ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
