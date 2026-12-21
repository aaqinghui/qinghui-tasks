// Task row actions and confirmation dialogs, using existing command paths.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageActions on _TaskPageState {
  void _moveOverdueToToday(List<Task> tasks, DateTime today) {
    if (tasks.isEmpty) return;
    final controller = ref.read(taskControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final result = controller.rescheduleTasksWithUndo(tasks, today);
    showQhMessage(
      messenger,
      '已将 ${tasks.length} 项任务顺延到今天',
      actionLabel: '撤销',
      onAction: () {
        final int restored;
        try {
          restored = controller.undoTaskOrganization(result.undo);
        } on Exception {
          showQhMessage(messenger, '撤销失败，请重试');
          return;
        }
        showQhMessage(messenger, restored == 0 ? '任务已更新，无法撤销' : '已撤销本次操作');
      },
    );
  }

  void _deleteTask(Task task) {
    ref.read(taskControllerProvider.notifier).moveToTrash(task.id);
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已删除“${task.title}”',
      actionLabel: '撤销',
      onAction: () {
        ref.read(taskControllerProvider.notifier).restoreFromTrash(task.id);
      },
    );
  }

  void _showTaskActions(Task task) {
    final palette = QhPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.sm,
            QhSpacing.xs,
            QhSpacing.sm,
            QhSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.sm,
                  QhSpacing.md,
                  QhSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (task.occurrenceDate != null || task.repeats)
                      Text(
                        '重复任务',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: palette.mutedStrong),
                      ),
                  ],
                ),
              ),
              if (!task.completed)
                _QuickActionRow(
                  icon: Symbols.push_pin_rounded,
                  label: task.pinned ? '取消置顶' : '置顶任务',
                  color: palette.primary,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref
                        .read(taskControllerProvider.notifier)
                        .setPinned(task.id, !task.pinned);
                  },
                ),
              _QuickActionRow(
                icon: Symbols.edit_rounded,
                label: '编辑任务',
                color: palette.ink,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openTask(task);
                },
              ),
              if (task.occurrenceDate != null)
                _QuickActionRow(
                  icon: Symbols.skip_next_rounded,
                  label: '跳过本次',
                  color: palette.mutedStrong,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    final occurrence = task.occurrenceDate!;
                    ref
                        .read(taskControllerProvider.notifier)
                        .setOccurrenceOverride(task.id, occurrence, {
                          'deleted': true,
                        });
                    showQhMessage(
                      ScaffoldMessenger.of(context),
                      '已跳过本次',
                      actionLabel: '撤销',
                      onAction: () {
                        ref
                            .read(taskControllerProvider.notifier)
                            .setOccurrenceOverride(task.id, occurrence, {
                              'deleted': null,
                            });
                      },
                    );
                  },
                ),
              _QuickActionRow(
                icon: Symbols.delete_outline_rounded,
                label: task.occurrenceDate != null || task.repeats
                    ? '删除重复系列'
                    : '删除任务',
                color: palette.highRed,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _confirmDeleteTask(task);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteTask(Task task) async {
    final pageContext = context;
    final repeatingSeries = task.occurrenceDate != null || task.repeats;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => qhAppearanceOverlay(
        pageContext,
        Builder(
          builder: (context) => AlertDialog(
            title: Text(repeatingSeries ? '删除重复系列？' : '删除任务？'),
            content: Text(
              repeatingSeries
                  ? '这会删除「${task.title}」的整个重复系列，其他日期也不会再出现。'
                  : '删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。',
            ),
            actions: qhDialogActions(context, [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: TextButton.styleFrom(
                  foregroundColor: QhPalette.of(context).highRed,
                ),
                child: const Text('删除'),
              ),
            ]),
          ),
        ),
      ),
    );
    if (confirmed == true && mounted) _deleteTask(task);
  }
}
