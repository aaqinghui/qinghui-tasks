// Completion holds, guarded undo and skip-one-occurrence feedback.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageCompletion on _TaskPageState {
  Object _completionAccount(SyncViewState state) =>
      (state.serverUrl, state.email, state.workspaceId, state.token);

  Task _setTaskCompleted(Task task, bool completed) {
    final controller = ref.read(taskControllerProvider.notifier);
    final occurrence = task.occurrenceDate;
    return occurrence == null
        ? controller.setCompleted(task.id, completed)
        : controller.setOccurrenceCompleted(task.id, occurrence, completed);
  }

  void _toggleTask(Task task, List<Task> source) {
    final key = _taskKey(task);
    if (_completionHolds.containsKey(key)) return;
    final completing = !task.completed;
    final messenger = ScaffoldMessenger.of(context);
    final account = _completionAccount(ref.read(syncControllerProvider));
    final repository = ref.read(taskRepositoryProvider);
    final Task saved;
    try {
      saved = _setTaskCompleted(task, completing);
    } on Exception {
      showQhMessage(messenger, '更新任务失败，请重试');
      return;
    }
    if (!completing) return;

    bool undoTargetIsCurrent() {
      if (!mounted ||
          _completionAccount(ref.read(syncControllerProvider)) != account ||
          !identical(ref.read(taskRepositoryProvider), repository)) {
        return false;
      }
      final current = ref
          .read(taskControllerProvider)
          .tasks
          .where((item) => item.id == saved.id)
          .firstOrNull;
      if (current == null || current.createdAt != saved.createdAt) return false;
      final occurrence = task.occurrenceDate;
      // A sibling completion updates the series version, not this occurrence.
      // Check the existing occurrence guard so the undo still targets one date.
      if (occurrence != null && saved.repeats) {
        return current.completedOccurrences.contains(occurrence) &&
            taskOccurrenceKeyFor(current, occurrence) ==
                taskOccurrenceKeyFor(saved, occurrence);
      }
      return current.completed &&
          current.updatedAt == saved.updatedAt &&
          current.version == saved.version;
    }

    void showUndo() {
      if (!undoTargetIsCurrent() ||
          (!widget.drawerSearch &&
              ref.read(mainTabProvider) != MainTab.tasks)) {
        return;
      }
      showQhMessage(
        messenger,
        '已完成「${task.title}」',
        duration: Duration(
          milliseconds: QhInteractionRules.completionFeedbackMillis,
        ),
        actionLabel: '撤销',
        replaceCurrent: false,
        onAction: () {
          if (!undoTargetIsCurrent()) {
            if (mounted) showQhMessage(messenger, '任务已更新，无法撤销');
            return;
          }
          try {
            repository.asHistoryUndo(() => _setTaskCompleted(task, false));
          } on Exception {
            showQhMessage(messenger, '撤销失败，请重试');
          }
        },
      );
    }

    final index = source.indexWhere((item) => _taskKey(item) == key);
    if (index < 0 || MediaQuery.disableAnimationsOf(context)) {
      showUndo();
      return;
    }
    late final Timer timer;
    timer = Timer(
      Duration(milliseconds: QhInteractionRules.completionHoldMillis),
      () {
        _completionTimers.remove(timer);
        if (!mounted) return;
        if (identical(_completionHolds[key]?.timer, timer)) {
          _updateState(() => _completionHolds.remove(key));
        }
        showUndo();
      },
    );
    _completionTimers.add(timer);
    _updateState(
      () => _completionHolds[key] = (
        row: task,
        index: index,
        nextKey: index + 1 < source.length ? _taskKey(source[index + 1]) : null,
        timer: timer,
      ),
    );
  }

  void _skipOccurrenceFromRow(Task task) {
    final occurrence = task.occurrenceDate;
    if (occurrence == null) return;
    ref.read(taskControllerProvider.notifier).setOccurrenceOverride(
      task.id,
      occurrence,
      const {'deleted': true},
    );
    final operation = ref
        .read(taskRepositoryProvider)
        .committedActivityOperation;
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已跳过本次',
      actionLabel: '撤销',
      onAction: () {
        ref
            .read(taskRepositoryProvider)
            .asHistoryUndo(
              () => ref
                  .read(taskControllerProvider.notifier)
                  .setOccurrenceOverride(task.id, occurrence, {
                    'deleted': null,
                  }),
              operation: operation,
            );
      },
    );
  }
}
