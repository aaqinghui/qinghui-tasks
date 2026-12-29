// Schedules or opens tasks from the calendar while keeping conflict confirmation and undo together.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarScheduleActions on _CalendarPageState {
  Widget _buildTimelineWithScheduling(TaskStoreState store, Widget timeline) {
    final activeProjects = {
      for (final project in store.projects)
        if (!project.archived) project.id,
    };
    return Column(
      children: [
        CalendarSchedulingControls(
          key: ValueKey('calendar-scheduling-${_mode.name}-$_weekGrid'),
          unscheduled: unscheduledCalendarTasks(
            tasks: store.tasks,
            activeProjectIds: activeProjects,
          ),
          adjusting: _adjustSchedule,
          waiting: _waitingOpen,
          onWaitingChanged: (value) => _updateState(() => _waitingOpen = value),
          onChoose: _chooseSchedule,
          onAdjustChanged: (value) =>
              _updateState(() => _adjustSchedule = value),
        ),
        Expanded(child: timeline),
      ],
    );
  }

  void _openTimelineTask(Task task) {
    if (_adjustSchedule) {
      _chooseSchedule(task);
    } else {
      showTaskEntry(context, task);
    }
  }

  bool _canSchedule(TaskActionScope scope, Task task) {
    if (!mounted) return false;
    if (scope.current &&
        scope.repository.taskStillMatches(
          task,
          occurrenceDate: task.occurrenceDate,
        )) {
      return true;
    }
    showQhMessage(ScaffoldMessenger.of(context), '任务或工作区已变化，请重新选择');
    return false;
  }

  Future<bool> _confirmSeries(TaskActionScope scope, Task task) async {
    if (!_canSchedule(scope, task)) return false;
    if (!task.repeats || task.occurrenceDate != null) return true;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('安排整个重复系列？'),
        content: Text('「${task.title}」将修改整个系列的排期。如只需调整某一天，请从当天的日程选择。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('安排整个系列'),
          ),
        ],
      ),
    );
    return approved == true && _canSchedule(scope, task);
  }

  Future<void> _chooseSchedule(Task task) async {
    final scope = CalendarActionScope(
      ProviderScope.containerOf(context, listen: false),
    );
    if (!await _confirmSeries(scope, task) || !mounted) return;
    final current = taskScheduleWindow(task);
    final day = task.occurrenceDate == null
        ? _selectedDate
        : task.dueDate ?? _selectedDate;
    final picked = await showCalendarSchedulePicker(
      context,
      task: task,
      initialStart: current?.start ?? DateTime(day.year, day.month, day.day, 9),
      initialDuration: defaultCalendarScheduleMinutes(task),
    );
    if (picked == null || !mounted) return;
    await _proposeSchedule(scope, task, picked.start, picked.durationMinutes);
  }

  Future<void> _dropSchedule(
    CalendarScheduleDrag drag,
    DateTime date,
    int minutes,
  ) async {
    if (!await _confirmSeries(drag.scope, drag.task) || !mounted) return;
    await _proposeSchedule(
      drag.scope,
      drag.task,
      DateTime(date.year, date.month, date.day, minutes ~/ 60, minutes % 60),
      defaultCalendarScheduleMinutes(drag.task),
    );
  }

  Future<void> _proposeSchedule(
    TaskActionScope scope,
    Task task,
    DateTime start,
    int durationMinutes,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final proposed = proposedCalendarSchedule(
        start,
        durationMinutes: durationMinutes,
      );
      // Recheck against SQLite even if the provider has not published a pull.
      List<Object>? accepted;
      while (_canSchedule(scope, task)) {
        final conflicts = findCalendarScheduleConflicts(
          tasks: scope.repository.listActive(),
          target: task,
          proposed: proposed,
        );
        final identity = <Object>[
          for (final c in conflicts)
            (
              c.task.id,
              c.task.occurrenceDate,
              c.task.title,
              c.window.start,
              c.window.end,
            ),
        ];
        if (conflicts.isNotEmpty && !listEquals(identity, accepted)) {
          if (!mounted) return;
          final ok = await showCalendarScheduleConflictDialog(
            context,
            proposed: proposed,
            conflicts: conflicts,
          );
          if (ok != true || !mounted) return;
          accepted = identity;
          continue;
        }
        final result = scope.commands.scheduleTaskInterval(
          taskId: task.id,
          occurrenceDate: task.occurrenceDate,
          expected: task,
          start: proposed.start,
          durationMinutes: proposed.durationMinutes,
        );
        if (result == null) {
          showQhMessage(messenger, '任务已变化，请重新选择');
          return;
        }
        showQhMessage(
          messenger,
          '已安排「${task.title}」',
          actionLabel: '撤销',
          onAction: () {
            if (!mounted) return;
            try {
              if (!scope.current ||
                  !scope.repository.taskStillMatches(
                    result.task,
                    occurrenceDate: task.occurrenceDate,
                  ) ||
                  scope.commands.undoTaskSchedule([result.undo]) == 0) {
                showQhMessage(messenger, '排期或工作区已变化，无法撤销');
              }
            } on Exception {
              showQhMessage(messenger, '撤销排期失败，请重试');
            }
          },
        );
        return;
      }
    } on Exception {
      if (mounted) showQhMessage(messenger, '排期失败，请重试');
    }
  }

  void _showExternalEvent(ExternalEvent event) {
    showExternalEventDetail(context, event);
  }

  Future<void> _openSlotTask(DateTime date, int minutes) async {
    await showTaskEditor(
      context,
      null,
      initialDate: date,
      initialDueTimeMinutes: minutes,
    );
  }
}
