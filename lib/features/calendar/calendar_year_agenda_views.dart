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
    int? previewYear,
  }) {
    final scale = MediaQuery.textScalerOf(context);
    final largeFont = scale.scale(16) >= 22.4;
    final leftAligned = QhAppearanceScope.layoutOf(context, 'month') == 'left';
    final year = previewYear ?? _visibleMonth.year;
    final colors = QhPalette.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final two =
            largeFont || leftAligned || _largeYear || box.maxWidth < 360;
        final cols = box.maxWidth < 310 || (_largeYear && largeFont)
            ? 1
            : two
            ? 2
            : QhControl.calendarYearColumns.round();
        final width = (box.maxWidth - (cols + 1) * QhSpacing.xs) / cols;
        final row = math.max(_largeYear ? 24.0 : 16.0, scale.scale(13) + 2);
        final heading = math.max(QhControl.minTouch, scale.scale(21) + 6);
        return Material(
          color: colors.surface,
          child: CustomScrollView(
            key: const PageStorageKey('calendar-year-scroll'),
            primary: false,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(left: QhSpacing.md, right: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '每日安排',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            for (int n = 1; n <= 3; n++)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _yearMark(colors, n),
                                    ),
                                    child: SizedBox.square(
                                      dimension: scale.scale(14),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    n == 3 ? '3+' : '$n',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: _largeYear ? '缩小年历' : '放大年历',
                        icon: Icon(
                          _largeYear
                              ? Symbols.zoom_out_rounded
                              : Symbols.zoom_in_rounded,
                        ),
                        onPressed: () =>
                            _updateState(() => _largeYear = !_largeYear),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 100),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: QhSpacing.xs,
                    crossAxisSpacing: QhSpacing.xs,
                    mainAxisExtent: heading + row * 7 + 2,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    return _MiniMonth(
                      year: year,
                      month: index + 1,
                      today: today,
                      heading: heading,
                      compactDigits: width / 7 < scale.scale(12),
                      selectedDate: _selectedDate,
                      tasksByDate: tasksByDate,
                      eventsOn: _eventsOn,
                      onSelect: (date, {bool day = false}) {
                        _updateState(() {
                          _resetFocus();
                          _visibleMonth = DateTime(date.year, date.month);
                          _selectedDate = date;
                          _mode = day ? _CalendarMode.day : _CalendarMode.month;
                        });
                      },
                    );
                  }, childCount: 12),
                ),
              ),
            ],
          ),
        );
      },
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
          today: today,
          days: days,
          selectedDate: _selectedDate,
          tasksByDate: tasksByDate,
          eventsOn: _eventsOn,
          continuous: true,
          onSelect: (day) {
            if (day.isBefore(start) || day.isAfter(end)) {
              _shiftPeriod(calendarDayDifference(start, day));
            }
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
