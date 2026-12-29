// Agenda moves use the same two slots as the home task list. Coordinates
// belong to this window. The command and the undo belong to the tab host,
// so a page change cannot redirect an undo to a different occurrence.
part of 'calendar_page.dart';

mixin _AgendaCompletion
    on ConsumerState<_CalendarAgendaList>, _AgendaScroll, TickerProvider {
  final _moves = <String, TaskTransfer>{};
  final _held = <String>{};
  String? _sought;
  ({TaskTransfer move, int seq, VoidCallback reveal})? _pendingView;

  DateTime _day(Task t) {
    final date = dateOnly(t.dueDate ?? t.endDate ?? widget.rangeStart);
    return date.isBefore(widget.rangeStart) ? widget.rangeStart : date;
  }

  String? _recentTitle(DateTime day) {
    for (final move in _moves.values.toList().reversed) {
      if (move.toCompleted &&
          !_held.contains(move.key) &&
          _day(move.task) == day &&
          move.summary != null) {
        return move.task.title;
      }
    }
    return null;
  }

  Iterable<Task> _agendaTasks() sync* {
    for (final row in widget.tasks) {
      if (!_held.contains(taskSelectionKey(row))) yield row;
    }
    for (final key in _held) {
      yield _moves[key]!.task;
    }
    for (final move in _moves.values) {
      if (move.moving) yield move.task;
    }
  }

  void _forget(String key) {
    if (_pendingView?.move.key == key) _pendingView = null;
    if (_sought == key) _sought = null;
    _held.remove(key);
    _moves.remove(key)?.dispose();
  }

  void _cancelMoves() {
    for (final key in _moves.keys.toList()) {
      _forget(key);
    }
  }

  @override
  void dispose() {
    _cancelMoves();
    super.dispose();
  }

  void _toggle(Task task) {
    final id = taskSelectionKey(task);
    if (_held.contains(id) || _moves[id]?.moving == true) return;
    final scope = CalendarActionScope(
      ProviderScope.containerOf(context, listen: false),
    );
    final host = completionHost(context);
    final messenger = ScaffoldMessenger.of(context);
    final occurrence = task.occurrenceDate;
    final Task saved;
    try {
      saved = occurrence == null
          ? scope.commands.setCompleted(task.id, !task.completed)
          : scope.commands.setOccurrenceCompleted(
              task.id,
              occurrence,
              !task.completed,
            );
    } on Exception {
      showQhMessage(messenger, '更新任务失败，请重试');
      return;
    }
    final operation = scope.repository.committedActivityOperation;
    final start = widget.rangeStart;
    final revision = widget.revision;
    bool valid() =>
        host.mounted &&
        scope.current &&
        scope.repository.taskStillMatches(saved, occurrenceDate: occurrence);
    bool sameWindow() =>
        mounted && widget.rangeStart == start && widget.revision == revision;
    if (!task.completed) completionHaptic(context);
    final changed = task.copyWith(
      status: task.completed ? TaskStatus.open : TaskStatus.completed,
    );
    _move(task, valid);
    showCompletion(
      context,
      '${task.completed ? '已恢复' : '已完成'}「${task.title}」',
      view: () {
        if (!valid()) return;
        if (sameWindow() &&
            widget.tasks.any((t) => taskSelectionKey(t) == id)) {
          final move = _moves[id];
          if (move == null) {
            showTaskEntry(host, changed);
            return;
          }
          final seq = ++_sequence;
          void reveal() {
            if (seq != _sequence || !sameWindow() || !valid()) return;
            _revealRow(move, seq);
          }

          if (_held.contains(id) || move.moving) {
            _pendingView = (move: move, seq: seq, reveal: reveal);
          } else {
            reveal();
          }
        } else {
          showTaskEntry(host, changed);
        }
      },
      undo: () {
        if (!host.mounted) return;
        if (!valid()) {
          showQhMessage(messenger, '任务或工作区已更新，无法撤销');
          return;
        }
        try {
          final restored = scope.repository.asHistoryUndo(
            () =>
                scope.commands.undoCompletion(saved, occurrence, before: task),
            operation: operation,
          );
          if (!sameWindow()) return;
          if (_held.contains(id)) {
            setState(() => _forget(id));
            return;
          }
          _move(
            changed,
            () =>
                scope.current &&
                scope.repository.taskStillMatches(
                  restored,
                  occurrenceDate: occurrence,
                ),
            undo: true,
          );
        } on Exception {
          showQhMessage(messenger, '任务已更新，无法撤销');
        }
      },
    );
  }

  // A row seek owns the scroll until the target is visible. Starting a
  // separate date seek here would correct it back to the day heading.
  void _revealRow(TaskTransfer move, int seq) {
    final day = _day(move.task);
    if (!widget.week) widget.owner._selectReadingDay(day);
    setState(() {
      _seeking = true;
      _requested = day;
      _sought = move.key;
      if (move.toCompleted &&
          widget.completedMode == CompletedDisplayMode.collapse) {
        widget.owner._expandedDays.add((widget.week, day));
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      bool active() =>
          mounted &&
          seq == _sequence &&
          _scroll.hasClients &&
          identical(_moves[move.key], move);
      try {
        if (!active()) return;
        final reduced = MediaQuery.disableAnimationsOf(context);
        for (int pass = 0; pass < 2 && active(); pass++) {
          final box = move.destination.currentContext?.findRenderObject();
          if (box == null || !box.attached) return;
          await _scroll.position.ensureVisible(
            box,
            alignment: .42,
            duration: pass > 0 || reduced
                ? Duration.zero
                : const Duration(milliseconds: QhMotionMs.settleMs),
            curve: Curves.easeOutCubic,
          );
          await WidgetsBinding.instance.endOfFrame;
        }
        if (!active()) return;
        move.measure(_headers.putIfAbsent(day, GlobalKey.new));
        if (move.visible(_viewport)) move.highlight(reduced: reduced);
        if (!widget.week) {
          widget.owner._resumeAgendaDay = day;
          widget.owner._resumeAgendaOffset = math.max(
            0,
            _scroll.offset - _offset(day),
          );
        }
      } finally {
        if (mounted && seq == _sequence) _seeking = false;
      }
    });
  }

  void _move(Task from, bool Function() valid, {bool undo = false}) {
    final id = taskSelectionKey(from);
    final header = _headers.putIfAbsent(_day(from), GlobalKey.new);
    final previous = _moves[id];
    final reverse = previous?.moving == true;
    final start = reverse ? previous?.painted : previous?.returnOrigin(header);
    final initial = reverse ? 1 - previous!.progress.value : 0.0;
    _forget(id);
    final move = TaskTransfer(
      from,
      id,
      this,
      initial: initial == 1 ? 0 : initial,
    );
    _moves[id] = move;
    bool active() => mounted && identical(_moves[id], move);
    void settled() {
      if (!active()) return;
      move.measure(header);
      if (move.visible(_viewport)) {
        move.highlight(reduced: MediaQuery.disableAnimationsOf(context));
      }
      final pending = _pendingView;
      if (pending != null && identical(pending.move, move)) {
        _pendingView = null;
        if (_sequence == pending.seq) pending.reveal();
      }
      move.cleanup = Timer(
        Duration(
          milliseconds:
              QhInteractionRules.completionFeedbackMillis +
              QhMotionMs.arrivalMs,
        ),
        () {
          if (active()) setState(() => _forget(id));
        },
      );
    }

    void announce() {
      move.summary = Timer(
        const Duration(milliseconds: QhMotionMs.arrivalMs),
        () {
          if (active()) setState(() => move.summary = null);
        },
      );
    }

    if (MediaQuery.disableAnimationsOf(context) || initial == 1) {
      setState(announce);
      WidgetsBinding.instance.addPostFrameCallback((_) => settled());
      return;
    }
    void lift() {
      if (!active()) return;
      if (!valid()) {
        setState(() => _forget(id));
        return;
      }
      move.start = undo ? start : move.originRect;
      setState(() {
        _held.remove(id);
        move.moving = true;
        announce();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (active()) move.measure(header);
      });
      void finish() {
        if (!active() || move.progress.value < 1) return;
        move.progress.removeListener(finish);
        setState(() => move.moving = false);
        WidgetsBinding.instance.addPostFrameCallback((_) => settled());
      }

      move.progress.addListener(finish);
      move.progress.forward();
    }

    if (undo) {
      lift();
    } else {
      setState(() => _held.add(id));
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
}
