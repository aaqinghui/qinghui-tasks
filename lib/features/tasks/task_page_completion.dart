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
    if (!completing) {
      _forgetTransfer(key);
      return;
    }
    final operation = repository.committedActivityOperation;
    completionHaptic(context);
    final originalScope = _completionScope;

    bool undoTargetIsCurrent() {
      if (!mounted ||
          _completionAccount(ref.read(syncControllerProvider)) != account ||
          !identical(ref.read(taskRepositoryProvider), repository)) {
        return false;
      }
      return repository.taskStillMatches(
        saved,
        occurrenceDate: task.occurrenceDate,
      );
    }

    void showUndo() {
      if (!undoTargetIsCurrent() ||
          (!widget.drawerSearch &&
              ref.read(mainTabProvider) != MainTab.tasks)) {
        return;
      }
      final transfer = _transfers[key];
      showCompletion(
        context,
        '已完成「${task.title}」',
        view: transfer?.visible(_viewport) == true
            ? null
            : () {
                if (!undoTargetIsCurrent()) {
                  if (mounted) showQhMessage(messenger, '任务已更新，无法查看原结果');
                  return;
                }
                _locateCompleted(task, key, originalScope, undoTargetIsCurrent);
              },
        undo: () {
          _cancelLocate();
          if (!undoTargetIsCurrent()) {
            if (mounted) showQhMessage(messenger, '任务已更新，无法撤销');
            return;
          }
          try {
            repository.asHistoryUndo(
              () => ref
                  .read(taskControllerProvider.notifier)
                  .undoCompletion(saved, task.occurrenceDate),
              operation: operation,
            );
            _forgetTransfer(key);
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
    _forgetTransfer(key);
    final transfer = TaskTransfer(task, this);
    _transfers[key] = transfer;
    late final Timer timer;
    timer = Timer(
      Duration(milliseconds: QhInteractionRules.completionHoldMillis),
      () {
        _completionTimers.remove(timer);
        if (!mounted) return;
        if (!identical(_completionHolds[key]?.timer, timer) ||
            !identical(_transfers[key], transfer)) {
          showUndo();
          return;
        }
        if (!undoTargetIsCurrent()) {
          _forgetTransfer(key);
          return;
        }
        transfer.start = transfer.originRect;
        _updateState(() {
          transfer.moving = true;
          _recent = key;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(_transfers[key], transfer)) {
            transfer.measure(_completedHeader);
            showUndo();
          }
        });
        transfer.progress.forward().then((_) {
          if (!mounted || !identical(_transfers[key], transfer)) return;
          _updateState(() {
            transfer.moving = false;
            _completionHolds.remove(key);
          });
          _scheduleForget(key, transfer);
        });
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

  void _scheduleForget(String key, TaskTransfer transfer) {
    late final Timer hide;
    hide = Timer(const Duration(milliseconds: QhMotionMs.arrivalMs), () {
      _completionTimers.remove(hide);
      if (mounted && _recent == key && identical(_transfers[key], transfer)) {
        _updateState(() => _recent = null);
      }
    });
    _completionTimers.add(hide);
    late final Timer forget;
    forget = Timer(
      Duration(
        milliseconds:
            QhInteractionRules.completionFeedbackMillis + QhMotionMs.arrivalMs,
      ),
      () {
        _completionTimers.remove(forget);
        if (mounted && identical(_transfers[key], transfer)) {
          _forgetTransfer(key);
        }
      },
    );
    _completionTimers.add(forget);
  }

  void _forgetTransfer(String key) {
    if (!mounted || !_transfers.containsKey(key)) return;
    _updateState(() {
      _transfers.remove(key)?.dispose();
      _completionHolds.remove(key);
      if (_recent == key) _recent = null;
    });
  }

  void _locateCompleted(
    Task task,
    String key,
    Object? scope,
    bool Function() stillCurrent,
  ) {
    _cancelLocate();
    final generation = _locateGeneration;
    final route = ModalRoute.of(context);
    final transfer = _transfers[key];
    bool active() =>
        mounted &&
        generation == _locateGeneration &&
        (widget.drawerSearch || ref.read(mainTabProvider) == MainTab.tasks) &&
        (route == null || route.isCurrent) &&
        _completionScope == scope &&
        identical(_transfers[key], transfer) &&
        stillCurrent();
    if ((route != null && !route.isCurrent) || !stillCurrent()) return;
    // A fresh click in a different list may still open the original task.
    // Never seek in that new list using the previous list's coordinates.
    if (_completionScope != scope ||
        !_completedKeys.contains(key) ||
        transfer == null) {
      _openTask(task.copyWith(status: TaskStatus.completed));
      return;
    }
    _updateState(() {
      _completedExpanded = true;
      _recent = key;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!active() || !_taskScroll.hasClients) return;
      final position = _taskScroll.position;
      _locating = (position: position, origin: position.pixels);
      try {
        final duration = Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context)
              ? 0
              : QhMotionMs.emphasizedMs,
        );
        // Completed groups may never have been built in a long list. Seek only
        // on an explicit user request, then refine to the occurrence itself.
        if (_transfers[key]?.destination.currentContext == null &&
            _taskScroll.hasClients) {
          final limit = position.maxScrollExtent;
          if (duration == Duration.zero) {
            position.jumpTo(limit);
          } else {
            await position.animateTo(
              limit,
              duration: duration,
              curve: Curves.easeOutCubic,
            );
          }
          await WidgetsBinding.instance.endOfFrame;
        }
        if (!active() || !_completedKeys.contains(key)) return;
        final target = transfer.destination.currentContext;
        if (target == null || !target.mounted) {
          _openTask(task.copyWith(status: TaskStatus.completed));
          return;
        }
        final box = target.findRenderObject();
        if (box == null ||
            !box.attached ||
            !_taskScroll.positions.contains(position)) {
          return;
        }
        await position.ensureVisible(
          box,
          alignment: .4,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      } finally {
        if (generation == _locateGeneration) _locating = null;
      }
    });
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
