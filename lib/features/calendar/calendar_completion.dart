// The visual hold belongs to the current day. A completed write and its undo
// belong to the stable calendar host, even after the day or week is replaced.
// A hidden item keeps its original position only for the short hold interval.
part of 'calendar_page.dart';

mixin _CalendarCompletion<W extends ConsumerStatefulWidget>
    on ConsumerState<W> {
  final _holds = <String, ({Task row, int index, Timer timer})>{};
  String? _latest;
  Timer? _flash;
  bool _holding(Task task) => _holds.containsKey(taskSelectionKey(task));
  List<Task> get _calendarRows;
  Iterable<Task> _visibleTasks(List<Task> tasks) {
    if (_holds.isEmpty) return tasks;
    final result = tasks.where((t) => !_holding(t)).toList();
    final held = _holds.values.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    for (final h in held) {
      result.insert(h.index.clamp(0, result.length), h.row);
    }
    return result;
  }

  void _resetCompletions() {
    for (final record in _holds.values) {
      record.timer.cancel();
    }
    _holds.clear();
    _flash?.cancel();
    _latest = null;
  }

  @override
  void dispose() {
    _resetCompletions();
    super.dispose();
  }

  void _toggleCalendar(Task task) {
    final id = taskSelectionKey(task);
    if (_holds.containsKey(id)) return;
    final index = _visibleTasks(
      _calendarRows,
    ).toList().indexWhere((t) => taskSelectionKey(t) == id);
    final scope = TaskActionScope(
      ProviderScope.containerOf(context, listen: false),
    );
    final host = completionHost(context);
    final date = task.occurrenceDate;
    final messenger = ScaffoldMessenger.of(context);
    final Task saved;
    try {
      saved = date == null
          ? scope.commands.setCompleted(task.id, !task.completed)
          : scope.commands.setOccurrenceCompleted(
              task.id,
              date,
              !task.completed,
            );
    } on Exception {
      showQhMessage(messenger, '更新任务失败，请重试');
      return;
    }
    if (task.completed) return;
    completionHaptic(context);
    void finish() {
      if (!mounted) return;
      setState(() {
        _holds.remove(id);
        _latest = id;
      });
      _flash?.cancel();
      _flash = Timer(const Duration(milliseconds: QhMotionMs.arrivalMs), () {
        if (mounted) setState(() => _latest = null);
      });
    }

    if (MediaQuery.disableAnimationsOf(context)) {
      finish();
    } else {
      setState(
        () => _holds[id] = (
          row: task,
          index: index,
          timer: Timer(
            Duration(milliseconds: QhInteractionRules.completionHoldMillis),
            finish,
          ),
        ),
      );
    }
    // Publish immediately. Replacing the date must not cancel the success action.
    showCompletion(
      context,
      '已完成“${task.title}”',
      view: () {
        if (host.mounted &&
            scope.current &&
            scope.repository.taskStillMatches(saved, occurrenceDate: date)) {
          showTaskEntry(host, task.copyWith(status: TaskStatus.completed));
        }
      },
      undo: () {
        if (!host.mounted) return;
        if (!scope.current) {
          showQhMessage(messenger, '当前工作区已切换，无法撤销');
          return;
        }
        try {
          scope.commands.undoCompletion(saved, date);
          if (mounted) {
            setState(() {
              _holds.remove(id)?.timer.cancel();
              if (_latest == id) _latest = null;
            });
          }
        } on Exception {
          showQhMessage(messenger, '任务已更新，无法撤销');
        }
      },
    );
  }
}
