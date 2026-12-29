// Week, three-day and day compositions using the shared timeline.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarWeekDayViews on _CalendarPageState {
  Widget _buildWeekList(
    BuildContext context, {
    required bool sourcePending,
    DateTime? previewStart,
    required TaskStoreState store,
    required DateTime today,
    required Map<String, String> tagNames,
  }) {
    final preferences =
        _desktopPreferences ?? ref.read<AppPreferences>(appPreferencesProvider);
    final monday =
        previewStart ??
        addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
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
    final byDate = _tasksByDate(
      monday,
      sunday,
      tasks: tasks,
      exclusiveMidnight: true,
    );
    return Column(
      children: [
        _CalendarDateStrip(
          today: today,
          days: days.map(dateOnly).toList(growable: false),
          selectedDate: addCalendarDays(monday, _selectedDate.weekday - 1),
          tasksByDate: byDate,
          eventsOn: _eventsOn,
          onSelect: _selectReadingDay,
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
            key: previewStart == null ? _weekListKey : null,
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

  Widget _timeView(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required DateTime start,
    required DateTime selected,
    required Map<DateTime, List<Task>> tasksByDate,
    required ScrollController controller,
    required Map<String, String> tagNames,
    bool preview = false,
  }) {
    final length = switch (_mode) {
      _CalendarMode.week => 7,
      _CalendarMode.threeDay => 3,
      _ => 1,
    };
    final days = List.generate(length, (i) => addCalendarDays(start, i));
    final canSchedule = length != 3;
    final large = MediaQuery.textScalerOf(context).scale(16) >= 22.4;
    final gutter = large
        ? QhControl.timelineGutterWidthLarge
        : QhControl.timelineGutterWidth;
    final events = {for (final day in days) day: _eventsOn(day)};
    final timeline = _CalendarTimeline(
      key: preview ? null : _timelineKey,
      anchor: preview ? _timelineKey.currentState?.anchor : _searchAnchor,
      days: days,
      selected: selected,
      tasksByDate: tasksByDate,
      eventsByDate: events,
      today: today,
      scrollController: controller,
      clock: ref.read(calendarClockProvider),
      revision: _jumpRevision,
      preview: preview,
      gutter: gutter,
      onOpenTask: canSchedule
          ? _openTimelineTask
          : (task) => showTaskEntry(context, task),
      onAddSlot: _openSlotTask,
      onExternalTap: _showExternalEvent,
      onScheduleDrop: canSchedule ? _dropSchedule : null,
      onDetails: (date, entries) => _showDayItems(date, entries, tagNames),
    );
    return Column(
      children: [
        if (length > 1)
          _CalendarDateStrip(
            today: today,
            days: days,
            leading: gutter,
            selectedDate: selected,
            tasksByDate: tasksByDate,
            eventsOn: _eventsOn,
            onSelect: (date) {
              _selectReadingDay(date);
              if (length == 7) {
                _showDayItems(
                  date,
                  _entriesFor(date, tasksByDate, events),
                  tagNames,
                );
              }
            },
            onSwipeRange: _shiftPeriod,
          ),
        Expanded(
          child: canSchedule
              ? _buildTimelineWithScheduling(store, timeline)
              : timeline,
        ),
      ],
    );
  }

  // An adjacent preview can read projections already in memory but must
  // never own navigation, device requests, or the active scroll position.
  Widget _neighbor(
    BuildContext context,
    int direction,
    TaskStoreState store,
    AppPreferences prefs,
    DateTime today,
    Map<String, String> names,
  ) {
    final range = _rangeForMode(today);
    final year = _selectedDate.year + direction;
    final step = switch (_mode) {
      _CalendarMode.week => 7,
      _CalendarMode.threeDay => 3,
      _ => 1,
    };
    final start = _mode == _CalendarMode.year
        ? DateTime(year)
        : addCalendarDays(range.start, step * direction);
    final end = _mode == _CalendarMode.year
        ? DateTime(year, 12, 31)
        : addCalendarDays(start, step - 1);
    if (_mode == _CalendarMode.week && !_weekGrid) {
      return _buildWeekList(
        context,
        sourcePending: false,
        store: store,
        today: today,
        tagNames: names,
        previewStart: start,
      );
    }
    final projected = _projectedTasks(
      store: store,
      preferences: prefs,
      start: start,
      end: end,
      tagNames: names,
    );
    final map = _tasksByDate(
      start,
      end,
      tasks: projected,
      exclusiveMidnight: true,
    );
    if (_mode == _CalendarMode.year) {
      return _buildYear(
        context,
        store: store,
        today: today,
        tasksByDate: map,
        previewYear: year,
      );
    }
    return _timeView(
      context,
      store: store,
      today: today,
      start: start,
      selected: addCalendarDays(_selectedDate, step * direction),
      tasksByDate: map,
      controller: _timelineController,
      tagNames: names,
      preview: true,
    );
  }
}
