// Task delete, single-instance skip and discard confirmation flows.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorDeleteActions on _TaskEditorSheetState {
  Future<void> _delete() async {
    final taskId = widget.taskId;
    if (taskId == null) return;
    final task = _task;
    if (task == null) {
      _updateState(() => _error = '任务已移除，无法继续操作');
      return;
    }
    final pageContext = context;
    final repeatingSeries = task.repeats;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => qhAppearanceOverlay(
        pageContext,
        Builder(
          builder: (context) => AlertDialog(
            title: Text(repeatingSeries ? '删除重复系列？' : '删除任务？'),
            content: Text(
              repeatingSeries
                  ? '这会删除整个重复系列，其他日期也不会再出现。'
                  : '删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。',
            ),
            actions: qhDialogActions(context, [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('删除'),
              ),
            ]),
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(taskControllerProvider.notifier);
    final fromReview = widget.fromReview;
    final original = widget.reviewOriginal;
    final valid = widget.reviewActive;
    final Task deleted;
    try {
      if (valid?.call() == false) throw const FormatException('任务或工作区已变化');
      deleted = fromReview
          ? controller.trashReviewedTask(
              _openedTask ?? task,
              original: original,
            )
          : controller.moveToTrash(taskId);
    } on Exception catch (error) {
      _updateState(() => _error = error.toString());
      return;
    }
    Navigator.of(context).pop(true);
    showQhMessage(
      messenger,
      repeatingSeries ? '已删除重复系列' : '已删除任务',
      actionLabel: '撤销',
      onAction: () {
        if (valid?.call() == false) return;
        try {
          if (fromReview) {
            controller.restoreReviewedTask(deleted, original: original);
          } else {
            controller.restoreFromTrash(taskId);
          }
        } on Exception {
          if (messenger.mounted) showQhMessage(messenger, '任务已变化，无法撤销删除');
        }
      },
    );
  }

  Future<void> _skipOccurrence() async {
    final taskId = widget.taskId;
    final occurrence = widget.occurrenceDate;
    if (taskId == null || occurrence == null) return;
    final pageContext = context;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => qhAppearanceOverlay(
        pageContext,
        Builder(
          builder: (context) => AlertDialog(
            title: const Text('跳过本次？'),
            content: const Text('这只会跳过当前日期的一次重复任务，其他日期不受影响。'),
            actions: qhDialogActions(context, [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('跳过本次'),
              ),
            ]),
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    ref.read(taskControllerProvider.notifier).setOccurrenceOverride(
      taskId,
      occurrence,
      const {'deleted': true},
    );
    Navigator.of(context).pop(true);
  }

  Future<bool> _handleBack() async {
    if (!_dirty) return true;
    final pageContext = context;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => qhAppearanceOverlay(
        pageContext,
        Builder(
          builder: (context) => AlertDialog(
            title: const Text('放弃未保存的修改？'),
            content: const Text('当前编辑内容还没有保存，保存或放弃后再关闭。'),
            actions: qhDialogActions(context, [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('继续编辑'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: TextButton.styleFrom(
                  foregroundColor: QhPalette.of(context).highRed,
                ),
                child: const Text('放弃修改'),
              ),
            ]),
          ),
        ),
      ),
    );
    return discard ?? false;
  }
}
