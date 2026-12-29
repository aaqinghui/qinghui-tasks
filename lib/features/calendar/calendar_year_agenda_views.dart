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
    required bool sourcePending,
    required TaskStoreState store,
    required DateTime today,
    required List<Task> tasks,
    required CompletedDisplayMode completedMode,
    required Map<String, String> tagNames,
  }) {
    final start = _agendaStart;
    final end = addCalendarDays(start, 6);
    final days = List.generate(7, (index) => addCalendarDays(start, index));
    final tasksByDate = _tasksByDate(start, end, tasks: tasks);
    return Column(
      children: [
        _CalendarDateStrip(
          days: days,
          selectedDate: _selectedDate,
          tasksByDate: tasksByDate,
          eventsOn: _eventsOn,
          continuous: true,
          onSelect: (day) {
            _selectReadingDay(day);
            _agendaKey.currentState?.locate(day);
          },
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: _CalendarAgendaList(
            key: _agendaKey,
            owner: this,
            selected: _selectedDate,
            revision: _jumpRevision,
            sourcePending: sourcePending,
            tasks: tasks,
            events: _events,
            rangeStart: start,
            rangeEnd: end,
            today: today,
            store: store,
            tagNames: tagNames,
            completedMode: completedMode,
            emptyTitle: '这一周没有日程',
            emptyMessage: '给任务设置日期后，会出现在这里。',
          ),
        ),
      ],
    );
  }
}
