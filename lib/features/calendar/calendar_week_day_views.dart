// Week, three-day and day compositions using the shared timeline.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarWeekDayViews on _CalendarPageState {
  Widget _buildWeekList(
    BuildContext context, {
    required bool sourcePending,
    required TaskStoreState store,
    required DateTime today,
    required Map<String, String> tagNames,
  }) {
    final preferences =
        _desktopPreferences ??
        ref.watch<AppPreferences>(appPreferencesProvider);
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    final sunday = addCalendarDays(monday, 6);
    final days = List.generate(7, (index) => addCalendarDays(monday, index));
    final tasks = _projectedTasks(
      store: store,
      preferences: preferences,
      start: monday,
      end: sunday,
      tagNames: tagNames,
      maxPerTask: 64,
    );
    final byDate = _tasksByDate(monday, sunday, tasks: tasks);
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
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _weekListKey.currentState?.locate(_selectedDate),
            icon: const Icon(Symbols.my_location_rounded, size: 18),
            label: Text('定位到${fullWeekdayLabel(_selectedDate)}'),
          ),
        ),
        Expanded(
          key: ValueKey('week-list-${isoDate(monday)}'),
          child: _CalendarAgendaList(
            key: _weekListKey,
            owner: this,
            week: true,
            selected: _selectedDate,
            revision: _jumpRevision,
            sourcePending: sourcePending,
            tasks: tasks,
            events: _events,
            rangeStart: monday,
            rangeEnd: sunday,
            today: today,
            store: store,
            tagNames: tagNames,
            completedMode: preferences.completedMode,
            emptyTitle: '这段时间没有安排',
            emptyMessage: '',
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
