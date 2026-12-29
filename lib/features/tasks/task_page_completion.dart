// List rows follow the committed projection in both directions. An undo
// belongs to one account, task revision and original occurrence date.
// Only an explicit seek may scroll or expand a collapsed group.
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

  // Only hold the source. The real projection owns every destination,
  // including day-plan order, filters, manual order and repeat exceptions.
  List<Task> _rowsForStatus(Iterable<Task> scoped, {required bool completed}) {
    final rows = <Task>[];
    for (final task in scoped) {
      if (completed ? !task.completed : !task.isOpen) continue;
      final key = _taskKey(task);
      if (!_completionHolds.containsKey(key) ||
          (_transfers[key]?.moving == true &&
              _transfers[key]?.toCompleted == completed)) {
        rows.add(task);
      }
    }
    final holds =
        _completionHolds.values
            .where((h) => h.row.completed == completed)
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    for (final hold in holds) {
      rows.insert(hold.index.clamp(0, rows.length), hold.row);
    }
    for (final hold in holds.reversed) {
      if (hold.nextKey == null) continue;
      final index = rows.indexWhere((task) => _taskKey(task) == hold.nextKey);
      if (index < 0) continue;
      final oldIndex = rows.indexOf(hold.row);
      rows.removeAt(oldIndex);
      rows.insert(index > oldIndex ? index - 1 : index, hold.row);
    }
    return rows;
  }

  void _toggleTask(Task task) {
    final key = _taskKey(task);
    if (_completionHolds.containsKey(key)) return;
    _pendingNotice?.cancel();
    final completing = !task.completed;
    final messenger = ScaffoldMessenger.of(context);
    final account = _completionAccount(ref.read(syncControllerProvider));
    final repository = ref.read(taskRepositoryProvider);
    final originalScope = _completionScope;
    bool currentAccount() =>
        mounted &&
        _completionAccount(ref.read(syncControllerProvider)) == account &&
        identical(ref.read(taskRepositoryProvider), repository);
    bool current(Task expected) =>
        currentAccount() &&
        repository.taskStillMatches(
          expected,
          occurrenceDate: task.occurrenceDate,
        );
    final Task saved;
    try {
      saved = _setTaskCompleted(task, completing);
    } on Exception {
      showQhMessage(
        messenger,
        '更新任务失败',
        actionLabel: '重试',
        onAction: () {
          if (!mounted) return;
          if (_completionScope == originalScope && current(task)) {
            _toggleTask(task);
          } else {
            showQhMessage(messenger, '任务已更新，请重新操作');
          }
        },
      );
      return;
    }
    final operation = repository.committedActivityOperation;
    if (completing) completionHaptic(context);
    final offerView = ValueNotifier(MediaQuery.disableAnimationsOf(context));
    bool valid() => current(saved);
    final changed = task.copyWith(
      status: completing ? TaskStatus.completed : TaskStatus.open,
    );
    _moveTask(task, valid, offerView: offerView);

    void undo() {
      if (!mounted) return;
      _cancelLocate();
      if (!valid()) {
        showQhMessage(messenger, '任务已更新，无法撤销');
        return;
      }
      final Task restored;
      try {
        restored = repository.asHistoryUndo(
          () => ref
              .read(taskControllerProvider.notifier)
              .undoCompletion(saved, task.occurrenceDate, before: task),
          operation: operation,
        );
      } on Exception {
        showQhMessage(messenger, '撤销失败', actionLabel: '重试', onAction: undo);
        return;
      }
      // A notice may outlive a search or list. Never animate the old
      // coordinates in the new scope, even if the write is still valid.
      if (_completionScope != originalScope) return;
      final previous = _transfers[key];
      if (_completionHolds.containsKey(key) && previous?.moving != true) {
        _forgetTransfer(key);
        return;
      }
      _moveTask(changed, () => current(restored), undoing: true);
    }

    void announce() {
      if (!valid() ||
          (!widget.drawerSearch &&
              ref.read(mainTabProvider) != MainTab.tasks)) {
        return;
      }
      final date = task.occurrenceDate;
      final label = date == null ? task.title : '$date · ${task.title}';
      showCompletion(
        context,
        '${completing ? '已完成' : '已恢复'}「$label」',
        offerView: offerView,
        view: () {
          if (!valid()) {
            if (mounted) showQhMessage(messenger, '任务已更新，无法查看原结果');
            return;
          }
          _locateResult(changed, key, originalScope, valid);
        },
        undo: undo,
      );
    }

    // A closed group still shows the previous receipt while the check is
    // drawn. Its undo must keep addressing that date, even within one series.
    final collapsed =
        ref.read(appPreferencesProvider).completedMode ==
            CompletedDisplayMode.collapse &&
        !_completedExpanded &&
        !(_searchOpen && _searchCriteria.includeCompleted);
    if (completing && collapsed && !MediaQuery.disableAnimationsOf(context)) {
      _pendingNotice = Timer(
        const Duration(milliseconds: QhMotionMs.emphasizedMs),
        announce,
      );
    } else {
      announce();
    }
  }

  void _moveTask(
    Task source,
    bool Function() valid, {
    bool undoing = false,
    ValueNotifier<bool>? offerView,
  }) {
    final key = _taskKey(source), scope = _completionScope;
    final before = _transfers[key];
    final interrupt = before?.moving == true;
    final start = interrupt
        ? before?.painted
        : before?.returnOrigin(_completedHeader);
    final initial = interrupt
        ? (1 - before!.progress.value).clamp(0.0, 1.0)
        : 0.0;
    final rows = source.completed ? _doneRows : _openRows;
    final index = rows.indexWhere((row) => _taskKey(row) == key);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final move = TaskTransfer(
      source,
      key,
      this,
      initial: initial == 1 ? 0 : initial,
    );
    _forgetTransfer(key);
    _transfers[key] = move;
    bool active() => mounted && identical(_transfers[key], move);
    void settled() {
      if (!active()) return;
      move.measure(_completedHeader);
      final visible = move.visible(_viewport);
      if (offerView != null) offerView.value = !visible;
      if (visible && _locating == null) {
        move.highlight(reduced: MediaQuery.disableAnimationsOf(context));
      }
      if (undoing &&
          !visible &&
          valid() &&
          (widget.drawerSearch || ref.read(mainTabProvider) == MainTab.tasks)) {
        final result = source.copyWith(
          status: move.toCompleted ? TaskStatus.completed : TaskStatus.open,
        );
        showQhMessage(
          ScaffoldMessenger.of(context),
          '已撤销「${source.title}」',
          actionLabel: '查看',
          onAction: () {
            if (valid()) _locateResult(result, key, scope, valid);
          },
        );
      }
      _scheduleForget(key, move);
    }

    if (reduce || index < 0 || initial == 1) {
      _updateState(() {
        if (move.toCompleted) _recent = key;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => settled());
      return;
    }

    _completionHolds[key] = (
      row: rows[index],
      index: index,
      nextKey: index + 1 < rows.length ? _taskKey(rows[index + 1]) : null,
    );

    void lift() {
      if (!active()) return;
      if (!valid()) {
        _forgetTransfer(key);
        return;
      }
      move.start = undoing ? start : move.originRect;
      _updateState(() {
        move.moving = true;
        if (move.toCompleted) _recent = key;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!active()) return;
        move.measure(_completedHeader);
        if (offerView != null) offerView.value = !move.visible(_viewport);
      });
      // The controller's future can resolve one frame after the final
      // position. Hand over on the painted endpoint, even on a slow frame.
      void atDestination() {
        if (!active() || move.progress.value < 1) return;
        move.progress.removeListener(atDestination);
        _updateState(() {
          move.moving = false;
          _completionHolds.remove(key);
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => settled());
      }

      move.progress.addListener(atDestination);
      move.progress.forward();
    }

    if (undoing) {
      lift();
    } else {
      _updateState(() {});
      move.hold = Timer(
        Duration(
          milliseconds: move.toCompleted
              ? QhInteractionRules.completionHoldMillis
              : QhMotionMs.standardMs,
        ),
        lift,
      );
    }
  }

  void _scheduleForget(String key, TaskTransfer move) {
    if (_recent == key) {
      move.summary = Timer(
        const Duration(milliseconds: QhMotionMs.arrivalMs),
        () {
          if (mounted && _recent == key) _updateState(() => _recent = null);
        },
      );
    }
    move.cleanup = Timer(
      Duration(
        milliseconds:
            QhInteractionRules.completionFeedbackMillis + QhMotionMs.arrivalMs,
      ),
      () {
        if (mounted && identical(_transfers[key], move)) _forgetTransfer(key);
      },
    );
  }

  void _forgetTransfer(String key) {
    if (!mounted || !_transfers.containsKey(key)) return;
    _updateState(() {
      _transfers.remove(key)?.dispose();
      _completionHolds.remove(key);
      if (_recent == key) _recent = null;
    });
  }

  void _locateResult(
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
        !_landingKeys.contains(key) ||
        transfer == null) {
      _openTask(task);
      return;
    }
    if (task.completed) _updateState(() => _completedExpanded = true);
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
        // Either group can be unbuilt in a long list. Seek only
        // on an explicit user request, then refine to the occurrence itself.
        if (_transfers[key]?.destination.currentContext == null &&
            _taskScroll.hasClients) {
          final limit = task.completed
              ? position.maxScrollExtent
              : position.minScrollExtent;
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
        if (!active() || !_landingKeys.contains(key)) return;
        final target = transfer.destination.currentContext;
        if (target == null || !target.mounted) {
          _openTask(task);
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
        await WidgetsBinding.instance.endOfFrame;
        if (active() && !transfer.moving) {
          transfer.measure(_completedHeader);
          if (transfer.visible(_viewport)) {
            transfer.highlight(reduced: duration == Duration.zero);
          }
        }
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
