// Matrix quadrant sections and task card presentation.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'matrix_page.dart';

class _MatrixSection {
  const _MatrixSection({
    required this.motion,
    required this.onExplain,
    required this.quadrant,
    required this.title,
    required this.color,
    required this.background,
    required this.tasks,
    required this.today,
  });

  final _MatrixMotion motion;
  final ValueChanged<Task> onExplain;
  final _Quadrant quadrant;
  final String title;
  final Color color;
  final Color background;
  final List<Task> tasks;
  final DateTime today;

  Widget _task(int index, bool largeText) {
    final task = tasks[index];
    return _Measured(
      key: ValueKey(motion.key(task)),
      motion: motion,
      id: motion.key(task),
      child: _MatrixTaskCard(
        task: task,
        color: color,
        today: today,
        largeText: largeText,
        onExplain: () => onExplain(task),
      ),
    );
  }

  Widget _header(BuildContext context, bool largeText) {
    final palette = QhPalette.of(context);
    return Padding(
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
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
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
    );
  }

  Widget sliver(BuildContext context) => DecoratedSliver(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(QhRadii.xl),
    ),
    sliver: SliverList.builder(
      itemCount: tasks.length + 1,
      itemBuilder: (context, i) => i == 0
          ? KeyedSubtree(
              key: ValueKey('matrix-${quadrant.name}'),
              child: _header(context, true),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.xs,
                0,
                QhSpacing.xs,
                QhSpacing.xs,
              ),
              child: _task(i - 1, true),
            ),
    ),
  );

  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.5;
    return Material(
      key: ValueKey('matrix-${quadrant.name}'),
      color: background,
      borderRadius: BorderRadius.circular(QhRadii.xl),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, largeText),
          Expanded(
            child: ListView.separated(
              key: PageStorageKey('matrix-list-${quadrant.name}'),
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
              itemBuilder: (_, i) => _task(i, largeText),
            ),
          ),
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
    required this.onExplain,
    required this.largeText,
  });

  final Task task;
  final Color color;
  final DateTime today;
  final VoidCallback onExplain;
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
        onTap: () => showTaskEntry(context, task, onMatrixReason: onExplain),
        onLongPress: onExplain,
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
