// Year and agenda compositions over pre-projected events and tasks.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarYearAgendaViews on _CalendarPageState {
  Widget _buildYear(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final leftAligned = QhAppearanceScope.layoutOf(context, 'month') == 'left';
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.xs,
            QhSpacing.xs,
            QhSpacing.xs,
            96,
          ),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: largeFont || leftAligned
                  ? 2
                  : QhControl.calendarYearColumns.round(),
              mainAxisSpacing: QhSpacing.xs,
              crossAxisSpacing: QhSpacing.xs,
              childAspectRatio: largeFont ? 1.0 : 0.78,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final month = index + 1;
              return _MiniMonth(
                year: _visibleMonth.year,
                month: month,
                selectedDate: _selectedDate,
                tasksByDate: tasksByDate,
                eventsOn: _eventsOn,
                onSelect: (date) {
                  _updateState(() {
                    _visibleMonth = DateTime(date.year, date.month);
                    _selectedDate = date;
                    _mode = _CalendarMode.month;
                  });
                },
              );
            }, childCount: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildAgenda(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
    required Map<String, String> tagNames,
  }) {
    final palette = QhPalette.of(context);
    final start = dateOnly(_selectedDate);
    final end = addCalendarDays(start, 6);
    final days = List.generate(7, (index) => addCalendarDays(start, index));
    final eventsByDate = _eventsByDate(start, end);
    final dates = <DateTime>{
      ...tasksByDate.keys.where(
        (date) => !date.isBefore(start) && !date.isAfter(end),
      ),
      ...eventsByDate.keys,
    }.toList()..sort();
    final children = <Widget>[];
    for (final date in dates) {
      final dayTasks = tasksByDate[date] ?? const <Task>[];
      final dayEvents = eventsByDate[date] ?? const <ExternalEvent>[];
      if (dayTasks.isEmpty && dayEvents.isEmpty) continue;
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.sm,
            QhSpacing.md,
            QhSpacing.xs,
          ),
          child: Text(
            calendarAgendaDateLabel(date, today),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: date.isBefore(today) ? palette.highRed : palette.ink,
            ),
          ),
        ),
      );
      if (dayTasks.isNotEmpty) {
        children.add(
          _CalendarTaskCard(
            tasks: dayTasks,
            store: store,
            today: today,
            showDate: false,
            tagNames: tagNames,
            margin: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
          ),
        );
      }
      for (final event in dayEvents) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.xs,
            ),
            child: _ExternalEventCard(event: event),
          ),
        );
      }
    }
    return Column(
      children: [
        _CalendarDateStrip(
          days: days,
          selectedDate: _selectedDate,
          tasksByDate: tasksByDate,
          eventsOn: _eventsOn,
          onSelect: (day) => _updateState(() {
            _selectedDate = dateOnly(day);
            _visibleMonth = DateTime(day.year, day.month);
          }),
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: dates.isEmpty
              ? const QhEmptyState(
                  icon: Symbols.event_note_rounded,
                  title: '这一周没有日程',
                  message: '给任务设置日期后，会出现在这里。',
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 112),
                  children: children,
                ),
        ),
      ],
    );
  }
}
