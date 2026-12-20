// Week, three-day and day compositions using the shared timeline.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarWeekDayViews on _CalendarPageState {
  Widget _buildWeekList(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<String, String> tagNames,
  }) {
    final preferences = ref.watch(appPreferencesProvider);
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    final days = List.generate(7, (index) => addCalendarDays(monday, index));
    final tasks = _projectedTasks(
      store: store,
      preferences: preferences,
      start: monday,
      end: addCalendarDays(monday, 6),
      tagNames: tagNames,
      maxPerTask: 64,
    );
    final byDate = _tasksByDate(
      monday,
      addCalendarDays(monday, 6),
      tasks: tasks,
    );
    final eventsByDate = _eventsByDate(monday, addCalendarDays(monday, 6));
    final palette = QhPalette.of(context);
    return Column(
      children: [
        _CalendarDateStrip(
          days: days.map(dateOnly).toList(growable: false),
          selectedDate: _selectedDate,
          tasksByDate: byDate,
          eventsOn: _eventsOn,
          onSelect: (day) => _updateState(() {
            _selectedDate = dateOnly(day);
            _visibleMonth = DateTime(day.year, day.month);
          }),
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: tasks.isEmpty && eventsByDate.isEmpty
              ? const QhEmptyState(
                  icon: Symbols.event_note_rounded,
                  title: '这段时间没有安排',
                )
              : ListView(
                  padding: const EdgeInsets.only(
                    top: QhSpacing.xs,
                    bottom: 112,
                  ),
                  children: [
                    for (final day in days)
                      if ((byDate[dateOnly(day)] ?? const []).isNotEmpty ||
                          (eventsByDate[dateOnly(day)] ?? const [])
                              .isNotEmpty) ...[
                        QhGroupHeading(
                          title: calendarAgendaDateLabel(day, today),
                          count:
                              (byDate[dateOnly(day)] ?? const []).length +
                              (eventsByDate[dateOnly(day)] ?? const []).length,
                          dotColor: palette.primary,
                        ),
                        if ((byDate[dateOnly(day)] ?? const []).isNotEmpty)
                          QhSectionCard(
                            showDividers: false,
                            children: [
                              for (final task in byDate[dateOnly(day)]!)
                                TaskRow(
                                  task: task,
                                  category: store.category(task.categoryId),
                                  today: today,
                                  tagNames: tagNames,
                                  groupDate: isoDate(day),
                                  onTap: () => showTaskEntry(context, task),
                                  onToggle: () {
                                    if (task.occurrenceDate == null) {
                                      ref
                                          .read(taskControllerProvider.notifier)
                                          .setCompleted(
                                            task.id,
                                            !task.completed,
                                          );
                                    } else {
                                      ref
                                          .read(taskControllerProvider.notifier)
                                          .setOccurrenceCompleted(
                                            task.id,
                                            task.occurrenceDate!,
                                            !task.completed,
                                          );
                                    }
                                  },
                                  onLongPress: () =>
                                      showTaskEntry(context, task),
                                ),
                            ],
                          ),
                        for (final event
                            in eventsByDate[dateOnly(day)] ??
                                const <ExternalEvent>[])
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              QhSpacing.md,
                              QhSpacing.xs,
                              QhSpacing.md,
                              QhSpacing.xs,
                            ),
                            child: _ExternalEventCard(event: event),
                          ),
                      ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildWeekGrid(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    final days = List.generate(
      7,
      (index) => dateOnly(addCalendarDays(monday, index)),
    );
    return Column(
      children: [
        _CalendarDateStrip(
          days: days,
          selectedDate: _selectedDate,
          tasksByDate: tasksByDate,
          eventsOn: _eventsOn,
          onSelect: (day) => _updateState(() {
            _selectedDate = day;
            _visibleMonth = DateTime(day.year, day.month);
          }),
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: _buildTimelineWithScheduling(
            store,
            _CalendarTimeline(
              days: days,
              tasksByDate: tasksByDate,
              eventsByDate: {for (final day in days) day: _eventsOn(day)},
              today: today,
              store: store,
              scrollController: _timelineController,
              onOpenTask: _openTimelineTask,
              onAddSlot: _openSlotTask,
              onExternalTap: _showExternalEvent,
              schedulingEnabled: true,
              onScheduleDrop: _dropSchedule,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildThreeDays(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final days = List.generate(
      3,
      (index) => addCalendarDays(_selectedDate, index),
    );
    return Column(
      children: [
        _CalendarDateStrip(
          days: days,
          selectedDate: _selectedDate,
          tasksByDate: tasksByDate,
          eventsOn: _eventsOn,
          onSelect: (day) => _updateState(() {
            _selectedDate = day;
            _visibleMonth = DateTime(day.year, day.month);
          }),
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: _CalendarTimeline(
            days: days,
            tasksByDate: tasksByDate,
            eventsByDate: {for (final day in days) day: _eventsOn(day)},
            today: today,
            store: store,
            scrollController: _timelineController,
            onOpenTask: (task) => showTaskEntry(context, task),
            onAddSlot: _openSlotTask,
            onExternalTap: _showExternalEvent,
          ),
        ),
      ],
    );
  }

  Widget _buildDay(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final tasks = tasksByDate[_selectedDate] ?? const <Task>[];
    return _buildTimelineWithScheduling(
      store,
      _CalendarTimeline(
        days: [_selectedDate],
        tasksByDate: {_selectedDate: tasks},
        eventsByDate: {_selectedDate: _eventsOn(_selectedDate)},
        today: today,
        store: store,
        scrollController: _timelineController,
        onOpenTask: _openTimelineTask,
        onAddSlot: _openSlotTask,
        onSwipeRange: _shiftPeriod,
        onExternalTap: _showExternalEvent,
        schedulingEnabled: true,
        onScheduleDrop: _dropSchedule,
      ),
    );
  }
}
