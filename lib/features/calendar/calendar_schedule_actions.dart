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

  Future<void> _chooseSchedule(Task task) async {
    final current = taskScheduleWindow(task);
    final initialStart =
        current?.start ??
        DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, 9);
    final picked = await showCalendarSchedulePicker(
      context,
      task: task,
      initialStart: initialStart,
      initialDuration: defaultCalendarScheduleMinutes(task),
    );
    if (picked == null || !mounted) return;
    await _proposeSchedule(task, picked.start, picked.durationMinutes);
  }

  Future<void> _dropSchedule(Task task, DateTime date, int minutes) async {
    await _proposeSchedule(
      task,
      DateTime(date.year, date.month, date.day, minutes ~/ 60, minutes % 60),
      defaultCalendarScheduleMinutes(task),
    );
  }

  Future<void> _proposeSchedule(
    Task task,
    DateTime start,
    int durationMinutes,
  ) async {
    final proposed = proposedCalendarSchedule(
      start,
      durationMinutes: durationMinutes,
    );
    final conflicts = findCalendarScheduleConflicts(
      tasks: ref.read(taskControllerProvider).tasks,
      target: task,
      proposed: proposed,
    );
    if (!mounted) return;
    if (conflicts.isNotEmpty) {
      final accepted = await showCalendarScheduleConflictDialog(
        context,
        proposed: proposed,
        conflicts: conflicts,
      );
      if (accepted != true || !mounted) return;
    }
    final notifier = ref.read(taskControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final result = notifier.scheduleTaskInterval(
      taskId: task.id,
      occurrenceDate: task.occurrenceDate,
      start: proposed.start,
      durationMinutes: proposed.durationMinutes,
    );
    if (result == null) {
      showQhMessage(messenger, '任务已不可用，无法排期');
      return;
    }
    showQhMessage(
      messenger,
      '已安排「${result.task.title}」',
      actionLabel: '撤销',
      onAction: () {
        final restored = notifier.undoTaskSchedule([result.undo]);
        if (restored == 0) {
          showQhMessage(messenger, '排期已变化，无法撤销');
        }
      },
    );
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
