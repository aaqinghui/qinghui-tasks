// Agenda task cards and their controller-backed actions.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

class _CalendarTaskCard extends ConsumerWidget {
  const _CalendarTaskCard({
    required this.tasks,
    required this.store,
    required this.today,
    required this.showDate,
    this.tagNames = const {},
    this.margin = const EdgeInsets.symmetric(horizontal: QhSpacing.md),
  });

  final List<Task> tasks;
  final TaskStoreState store;
  final DateTime today;
  final bool showDate;
  final Map<String, String> tagNames;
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
                tagNames: tagNames,
                onTap: () => showTaskEntry(context, tasks[index]),
                onToggle: () {
                  final task = tasks[index];
                  final completed = !task.completed;
                  if (task.occurrenceDate == null) {
                    ref
                        .read(taskControllerProvider.notifier)
                        .setCompleted(task.id, completed);
                  } else {
                    ref
                        .read(taskControllerProvider.notifier)
                        .setOccurrenceCompleted(
                          task.id,
                          task.occurrenceDate!,
                          completed,
                        );
                  }
                  if (completed) {
                    showQhMessage(
                      ScaffoldMessenger.of(context),
                      '已完成“${task.title}”',
                      actionLabel: '撤销',
                      onAction: () {
                        if (task.occurrenceDate == null) {
                          ref
                              .read(taskControllerProvider.notifier)
                              .setCompleted(task.id, false);
                        } else {
                          ref
                              .read(taskControllerProvider.notifier)
                              .setOccurrenceCompleted(
                                task.id,
                                task.occurrenceDate!,
                                false,
                              );
                        }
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
                onLongPress: () => showTaskEntry(context, tasks[index]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
