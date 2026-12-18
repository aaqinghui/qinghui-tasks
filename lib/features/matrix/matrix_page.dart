import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../tasks/task_editor_sheet.dart';

enum _Quadrant { importantUrgent, importantLater, urgentOnly, later }

class MatrixPage extends ConsumerWidget {
  const MatrixPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(taskControllerProvider);
    final today = dateOnly(DateTime.now());
    final buckets = <_Quadrant, List<Task>>{
      for (final quadrant in _Quadrant.values) quadrant: [],
    };
    for (final task in store.tasks.where((task) => task.isOpen)) {
      final important =
          task.priority == TaskPriority.high ||
          task.priority == TaskPriority.medium;
      final due = task.dueDate == null ? null : dateOnly(task.dueDate!);
      final urgent =
          due != null && !due.isAfter(today.add(const Duration(days: 3)));
      final quadrant = switch ((important, urgent)) {
        (true, true) => _Quadrant.importantUrgent,
        (true, false) => _Quadrant.importantLater,
        (false, true) => _Quadrant.urgentOnly,
        _ => _Quadrant.later,
      };
      buckets[quadrant]!.add(task);
    }
    for (final tasks in buckets.values) {
      tasks.sort((left, right) {
        final leftDate = left.dueDate ?? DateTime(9999);
        final rightDate = right.dueDate ?? DateTime(9999);
        final date = leftDate.compareTo(rightDate);
        if (date != 0) return date;
        return left.title.compareTo(right.title);
      });
    }
    final palette = QhPalette.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return Column(
      children: [
        const QhPageHeader(title: '矩阵'),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final sections = [
                _QuadrantSection(
                  quadrant: _Quadrant.importantUrgent,
                  title: '重要且紧急',
                  color: palette.highRed,
                  tasks: buckets[_Quadrant.importantUrgent]!,
                  store: store,
                  today: today,
                ),
                _QuadrantSection(
                  quadrant: _Quadrant.importantLater,
                  title: '重要不紧急',
                  color: palette.amber,
                  tasks: buckets[_Quadrant.importantLater]!,
                  store: store,
                  today: today,
                ),
                _QuadrantSection(
                  quadrant: _Quadrant.urgentOnly,
                  title: '紧急不重要',
                  color: palette.violet,
                  tasks: buckets[_Quadrant.urgentOnly]!,
                  store: store,
                  today: today,
                ),
                _QuadrantSection(
                  quadrant: _Quadrant.later,
                  title: '不紧急不重要',
                  color: palette.mutedStrong,
                  tasks: buckets[_Quadrant.later]!,
                  store: store,
                  today: today,
                ),
              ];
              if (largeText || narrow) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.md,
                    0,
                    QhSpacing.md,
                    112,
                  ),
                  children: [
                    for (final section in sections) ...[
                      section,
                      const SizedBox(height: QhSpacing.sm),
                    ],
                  ],
                );
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  0,
                  QhSpacing.md,
                  112,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          sections[0],
                          const SizedBox(height: QhSpacing.sm),
                          sections[2],
                        ],
                      ),
                    ),
                    const SizedBox(width: QhSpacing.sm),
                    Expanded(
                      child: Column(
                        children: [
                          sections[1],
                          const SizedBox(height: QhSpacing.sm),
                          sections[3],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _QuadrantSection extends ConsumerWidget {
  const _QuadrantSection({
    required this.quadrant,
    required this.title,
    required this.color,
    required this.tasks,
    required this.store,
    required this.today,
  });

  final _Quadrant quadrant;
  final String title;
  final Color color;
  final List<Task> tasks;
  final TaskStoreState store;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = QhPalette.of(context);
    return Material(
      key: ValueKey('matrix-${quadrant.name}'),
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.lg),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.sm,
          QhSpacing.sm,
          QhSpacing.sm,
          QhSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: QhSpacing.xs),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(
                      context,
                    ).textTheme.titleSmall?.copyWith(color: color),
                  ),
                ),
                Text(
                  '${tasks.length}',
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium?.copyWith(color: palette.muted),
                ),
              ],
            ),
            const SizedBox(height: QhSpacing.xs),
            if (tasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: QhSpacing.md),
                child: Text(
                  '暂无任务',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.muted),
                ),
              )
            else
              for (final task in tasks)
                Padding(
                  padding: const EdgeInsets.only(bottom: QhSpacing.xs),
                  child: Material(
                    color: color.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(QhRadii.sm),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(QhRadii.sm),
                      onTap: () => showTaskEditor(context, task.id),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              task.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    task.dueDate == null
                                        ? '未安排'
                                        : taskDateLabel(task.dueDate!, today),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(color: palette.mutedStrong),
                                  ),
                                ),
                                QhCategoryBadge(
                                  label: store.category(task.categoryId).name,
                                  color: colorFromHex(
                                    store.category(task.categoryId).color,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
