// Calendar rows share the same visual hold and occurrence-specific undo.
// Visible day and agenda projections may change while a local write completes.
// A view change clears temporary rows without changing the committed task.
part of 'calendar_page.dart';

mixin _CalendarCompletion<W extends ConsumerStatefulWidget>
    on ConsumerState<W> {
  final _holds = <String, ({Task row, Timer timer})>{};
  String? _latest;
  Timer? _flash;
  bool _holding(Task task) => _holds.containsKey(taskSelectionKey(task));
  Iterable<Task> _visibleTasks(List<Task> tasks) =>
      tasks.map((t) => _holds[taskSelectionKey(t)]?.row ?? t);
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
    final repo = ref.read(taskRepositoryProvider);
    final occurrence = task.occurrenceDate;
    final messenger = ScaffoldMessenger.of(context);
    final account = ref.read(syncControllerProvider);
    Task commit(bool done) {
      final api = ref.read(taskControllerProvider.notifier);
      return occurrence == null
          ? api.setCompleted(task.id, done)
          : api.setOccurrenceCompleted(task.id, occurrence, done);
    }

    final Task saved;
    try {
      saved = commit(!task.completed);
    } on Exception {
      showQhMessage(messenger, '更新任务失败，请重试');
      return;
    }
    if (task.completed) return;
    completionHaptic(context);
    bool current() {
      if (!mounted || !identical(repo, ref.read(taskRepositoryProvider))) {
        return false;
      }
      final now = ref.read(syncControllerProvider);
      if (account.workspaceId != now.workspaceId ||
          account.serverUrl != now.serverUrl ||
          account.token != now.token ||
          account.email != now.email) {
        return false;
      }
      final value = repo.findById(task.id);
      if (value == null ||
          value.deleted ||
          value.purged ||
          value.createdAt != saved.createdAt) {
        return false;
      }
      if (occurrence != null && saved.repeats) {
        return value.completedOccurrences.contains(occurrence) &&
            taskOccurrenceKeyFor(value, occurrence) ==
                taskOccurrenceKeyFor(saved, occurrence);
      }
      return value.completed &&
          value.version == saved.version &&
          value.updatedAt == saved.updatedAt;
    }

    void finish() {
      if (!mounted) return;
      setState(() {
        _holds.remove(id);
      });
      if (!current() || ref.read(mainTabProvider) != MainTab.calendar) return;
      _flash?.cancel();
      _latest = id;
      _flash = Timer(const Duration(milliseconds: QhMotionMs.arrivalMs), () {
        if (mounted) setState(() => _latest = null);
      });
      showCompletion(
        context,
        '已完成“${task.title}”',
        view: () {
          if (current()) {
            showTaskEntry(context, task.copyWith(status: TaskStatus.completed));
          }
        },
        undo: () {
          if (!current()) {
            if (messenger.mounted) showQhMessage(messenger, '任务已更新，无法撤销');
            return;
          }
          try {
            commit(false);
          } on Exception {
            showQhMessage(messenger, '撤销失败，请重试');
          }
        },
      );
    }

    if (MediaQuery.disableAnimationsOf(context)) {
      finish();
      return;
    }
    setState(
      () => _holds[id] = (
        row: task,
        timer: Timer(
          Duration(milliseconds: QhInteractionRules.completionHoldMillis),
          finish,
        ),
      ),
    );
  }
}
