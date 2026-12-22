// Matrix quadrant sections and task card presentation.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'matrix_page.dart';

class _MatrixSection {
  const _MatrixSection({
    required this.quadrant,
    required this.title,
    required this.color,
    required this.background,
    required this.tasks,
    required this.today,
  });

  final _Quadrant quadrant;
  final String title;
  final Color color;
  final Color background;
  final List<Task> tasks;
  final DateTime today;

  Widget build(BuildContext context, {required bool scrollable}) {
    final palette = QhPalette.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.5;
    final list = tasks.isEmpty
        ? const SizedBox.shrink()
        : scrollable
        ? ListView.separated(
            padding: EdgeInsets.fromLTRB(
              QhSpacing.xs,
              0,
              QhSpacing.xs,
              quadrant == _Quadrant.later
                  ? QhControl.bottomBarHeight + QhSpacing.md
                  : QhSpacing.sm,
            ),
            itemCount: tasks.length,
            separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.xxs),
            itemBuilder: (context, index) => _MatrixTaskCard(
              task: tasks[index],
              color: color,
              today: today,
              largeText: largeText,
            ),
          )
        : SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.xs,
              0,
              QhSpacing.xs,
              QhSpacing.xs,
            ),
            child: Column(
              children: [
                for (var index = 0; index < tasks.length; index++) ...[
                  if (index > 0) const SizedBox(height: QhSpacing.xxs),
                  _MatrixTaskCard(
                    task: tasks[index],
                    color: color,
                    today: today,
                    largeText: largeText,
                  ),
                ],
              ],
            ),
          );
    return Material(
      key: ValueKey('matrix-${quadrant.name}'),
      color: background,
      borderRadius: BorderRadius.circular(QhRadii.xl),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.sm,
              QhSpacing.xs,
              QhSpacing.sm,
              QhSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: largeText ? 4 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: palette.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: QhSpacing.xxs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${tasks.length}',
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: palette.ink),
                  ),
                ),
              ],
            ),
          ),
          if (scrollable) Expanded(child: list) else list,
        ],
      ),
    );
  }
}

class _MatrixTaskCard extends StatelessWidget {
  const _MatrixTaskCard({
    required this.task,
    required this.color,
    required this.today,
    required this.largeText,
  });

  final Task task;
  final Color color;
  final DateTime today;
  final bool largeText;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    String formatSchedule() {
      final start = task.dueDate ?? task.endDate;
      if (start == null) return '';
      final startDate = dateOnly(start);
      final startTime = task.dueDate != null
          ? task.dueTimeMinutes
          : task.endTimeMinutes;
      var label = taskRowDateLabel(startDate, today);
      if (startTime != null) label = '$label ${formatWallTime(startTime)}';
      final end = task.endDate;
      if (end != null) {
        final endDate = dateOnly(end);
        if (endDate != startDate) {
          var endLabel = taskRowDateLabel(endDate, today);
          if (task.endTimeMinutes != null) {
            endLabel = '$endLabel ${formatWallTime(task.endTimeMinutes!)}';
          }
          return '$label – $endLabel';
        }
        if (task.endTimeMinutes != null &&
            task.endTimeMinutes != task.dueTimeMinutes) {
          return '$label–${formatWallTime(task.endTimeMinutes!)}';
        }
      }
      return label;
    }

    final schedule = formatSchedule();
    final metadata = [
      if (schedule.isNotEmpty) schedule,
      if (task.priority != TaskPriority.none) '${task.priority.label}优先级',
    ].join(' · ');
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showTaskEntry(context, task),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: QhControl.minTouch),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: QhSpacing.xs),
                child: Container(
                  width: 3,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.xs,
                    QhSpacing.xxs,
                    QhSpacing.xs,
                    QhSpacing.xxs,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        task.title,
                        maxLines: largeText ? 6 : 2,
                        overflow: TextOverflow.clip,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (metadata.isNotEmpty)
                        Text(
                          metadata,
                          maxLines: largeText ? 4 : 2,
                          overflow: TextOverflow.clip,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
